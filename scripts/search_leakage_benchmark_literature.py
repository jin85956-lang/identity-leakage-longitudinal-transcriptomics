#!/usr/bin/env python3
"""Run and archive the preregistered leakage-benchmark literature searches."""

from __future__ import annotations

import argparse
import csv
import hashlib
import html
import json
import re
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path


USER_AGENT = "clinical-transcriptomics-leakage-audit/1.0"
DATE_MIN = "2000-01-01"
DATE_MAX = "2026-08-22"


def request(url: str, attempts: int = 2) -> tuple[int, bytes, str]:
    last_error = ""
    for attempt in range(attempts):
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "*/*"})
        try:
            with urllib.request.urlopen(req, timeout=90) as response:
                return response.status, response.read(), ""
        except urllib.error.HTTPError as exc:
            payload = exc.read()
            last_error = f"HTTP {exc.code}: {payload[:500].decode('utf-8', errors='replace')}"
            if exc.code != 429 or attempt + 1 >= attempts:
                return exc.code, payload, last_error
            time.sleep(5)
        except Exception as exc:  # network failures must be retained in the manifest
            last_error = f"{type(exc).__name__}: {exc}"
            if attempt + 1 < attempts:
                time.sleep(3)
    return 0, b"", last_error


def save_response(raw_dir: Path, database: str, query_id: str, suffix: str, payload: bytes) -> Path:
    path = raw_dir / f"{database}_{query_id}.{suffix}"
    path.write_bytes(payload)
    return path


def clean_markup(value: str) -> str:
    return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", html.unescape(value or ""))).strip()


def openalex_abstract(index) -> str:
    if not index:
        return ""
    words = {}
    for word, positions in index.items():
        for position in positions:
            words[position] = word
    return " ".join(words[key] for key in sorted(words))


def parse_pubmed_xml(payload: bytes, query_id: str):
    root = ET.fromstring(payload)
    for article in root.findall(".//PubmedArticle"):
        pmid = article.findtext(".//PMID", default="")
        title_node = article.find(".//ArticleTitle")
        title = "".join(title_node.itertext()) if title_node is not None else ""
        abstract = " ".join("".join(node.itertext()) for node in article.findall(".//Abstract/AbstractText"))
        doi = ""
        for node in article.findall(".//ArticleId"):
            if node.attrib.get("IdType") == "doi":
                doi = node.text or ""
        yield {
            "database": "pubmed",
            "query_id": query_id,
            "identifier": pmid,
            "doi": doi,
            "date_or_year": article.findtext(".//PubDate/Year", default=""),
            "title": clean_markup(title),
            "abstract": clean_markup(abstract),
            "url": f"https://pubmed.ncbi.nlm.nih.gov/{pmid}/" if pmid else "",
        }


def parse_arxiv(payload: bytes, query_id: str):
    root = ET.fromstring(payload)
    ns = {"a": "http://www.w3.org/2005/Atom", "x": "http://arxiv.org/schemas/atom"}
    for entry in root.findall("a:entry", ns):
        entry_url = entry.findtext("a:id", default="", namespaces=ns)
        yield {
            "database": "arxiv",
            "query_id": query_id,
            "identifier": entry_url.rsplit("/", 1)[-1],
            "doi": entry.findtext("x:doi", default="", namespaces=ns),
            "date_or_year": entry.findtext("a:published", default="", namespaces=ns),
            "title": clean_markup(entry.findtext("a:title", default="", namespaces=ns)),
            "abstract": clean_markup(entry.findtext("a:summary", default="", namespaces=ns)),
            "url": entry_url,
        }


def parse_preprint_html(payload: bytes, database: str, query_id: str):
    text = payload.decode("utf-8", errors="replace")
    # Highwire search pages expose citation-title anchors. Retain a conservative
    # parser; a zero-result or changed layout remains visible in raw HTML.
    pattern = re.compile(
        r'<span class="highwire-cite-title">\s*<a href="([^"]+)"[^>]*>(.*?)</a>\s*</span>',
        re.I | re.S,
    )
    domain = "https://www.biorxiv.org" if database == "biorxiv" else "https://www.medrxiv.org"
    for index, match in enumerate(pattern.finditer(text), start=1):
        path, title = match.groups()
        yield {
            "database": database,
            "query_id": query_id,
            "identifier": f"{query_id}-{index}",
            "doi": "",
            "date_or_year": "",
            "title": clean_markup(title),
            "abstract": "",
            "url": urllib.parse.urljoin(domain, html.unescape(path)),
        }


def add_manifest(manifest, database, query_id, endpoint, status, payload, error, path):
    manifest.append(
        {
            "database": database,
            "query_id": query_id,
            "endpoint": endpoint,
            "http_status": status,
            "response_bytes": len(payload),
            "sha256": hashlib.sha256(payload).hexdigest(),
            "error": error,
            "raw_path": str(path),
            "retrieved_utc": datetime.now(timezone.utc).isoformat(),
        }
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--queries", required=True, type=Path)
    parser.add_argument("--raw-dir", required=True, type=Path)
    parser.add_argument("--master-output", required=True, type=Path)
    parser.add_argument("--manifest-output", required=True, type=Path)
    args = parser.parse_args()
    args.raw_dir.mkdir(parents=True, exist_ok=True)
    args.master_output.parent.mkdir(parents=True, exist_ok=True)
    queries = list(csv.DictReader(args.queries.open(encoding="utf-8", newline=""), delimiter="\t"))

    records = []
    manifest = []
    for query in queries:
        query_id, text = query["query_id"], query["query_text"]

        pubmed_term = f'({text}) AND ("{DATE_MIN[:4]}"[Date - Publication] : "{DATE_MAX}"[Date - Publication])'
        pubmed_url = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi?" + urllib.parse.urlencode(
            {"db": "pubmed", "term": pubmed_term, "retmode": "json", "retmax": 200, "sort": "relevance", "tool": "leakage_benchmark_audit"}
        )
        status, payload, error = request(pubmed_url)
        path = save_response(args.raw_dir, "pubmed_esearch", query_id, "json", payload)
        add_manifest(manifest, "pubmed", query_id, pubmed_url, status, payload, error, path)
        pmids = []
        if status == 200:
            pmids = json.loads(payload).get("esearchresult", {}).get("idlist", [])
        if pmids:
            efetch_url = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi?" + urllib.parse.urlencode(
                {"db": "pubmed", "id": ",".join(pmids), "retmode": "xml", "tool": "leakage_benchmark_audit"}
            )
            e_status, e_payload, e_error = request(efetch_url)
            e_path = save_response(args.raw_dir, "pubmed_efetch", query_id, "xml", e_payload)
            add_manifest(manifest, "pubmed", query_id, efetch_url, e_status, e_payload, e_error, e_path)
            if e_status == 200:
                records.extend(parse_pubmed_xml(e_payload, query_id))
        time.sleep(0.4)

        openalex_url = "https://api.openalex.org/works?" + urllib.parse.urlencode(
            {
                "search": text,
                "filter": f"from_publication_date:{DATE_MIN},to_publication_date:{DATE_MAX}",
                "per_page": 100,
                "select": "id,doi,title,publication_date,abstract_inverted_index,primary_location",
            }
        )
        status, payload, error = request(openalex_url)
        path = save_response(args.raw_dir, "openalex", query_id, "json", payload)
        add_manifest(manifest, "openalex", query_id, openalex_url, status, payload, error, path)
        if status == 200:
            for item in json.loads(payload).get("results", []):
                records.append(
                    {
                        "database": "openalex",
                        "query_id": query_id,
                        "identifier": item.get("id", "").rsplit("/", 1)[-1],
                        "doi": (item.get("doi") or "").removeprefix("https://doi.org/"),
                        "date_or_year": item.get("publication_date") or "",
                        "title": clean_markup(item.get("title") or ""),
                        "abstract": clean_markup(openalex_abstract(item.get("abstract_inverted_index"))),
                        "url": item.get("doi") or item.get("id") or "",
                    }
                )

        crossref_url = "https://api.crossref.org/works?" + urllib.parse.urlencode(
            {
                "query": text,
                "filter": f"from-pub-date:{DATE_MIN},until-pub-date:{DATE_MAX}",
                "rows": 100,
                "select": "DOI,title,abstract,published,URL,type,container-title",
            }
        )
        status, payload, error = request(crossref_url)
        path = save_response(args.raw_dir, "crossref", query_id, "json", payload)
        add_manifest(manifest, "crossref", query_id, crossref_url, status, payload, error, path)
        if status == 200:
            for item in json.loads(payload).get("message", {}).get("items", []):
                date_parts = item.get("published", {}).get("date-parts", [[]])[0]
                records.append(
                    {
                        "database": "crossref",
                        "query_id": query_id,
                        "identifier": item.get("DOI", ""),
                        "doi": item.get("DOI", ""),
                        "date_or_year": "-".join(str(x) for x in date_parts),
                        "title": clean_markup(" ".join(item.get("title", []))),
                        "abstract": clean_markup(item.get("abstract", "")),
                        "url": item.get("URL", ""),
                    }
                )

        s2_url = "https://api.semanticscholar.org/graph/v1/paper/search?" + urllib.parse.urlencode(
            {
                "query": text,
                "limit": 100,
                "publicationDateOrYear": f"{DATE_MIN}:{DATE_MAX}",
                "fields": "paperId,externalIds,title,abstract,year,publicationDate,url",
            }
        )
        status, payload, error = request(s2_url, attempts=2)
        path = save_response(args.raw_dir, "semantic_scholar", query_id, "json", payload)
        add_manifest(manifest, "semantic_scholar", query_id, s2_url, status, payload, error, path)
        if status == 200:
            for item in json.loads(payload).get("data", []):
                records.append(
                    {
                        "database": "semantic_scholar",
                        "query_id": query_id,
                        "identifier": item.get("paperId", ""),
                        "doi": (item.get("externalIds") or {}).get("DOI", ""),
                        "date_or_year": item.get("publicationDate") or item.get("year") or "",
                        "title": clean_markup(item.get("title") or ""),
                        "abstract": clean_markup(item.get("abstract") or ""),
                        "url": item.get("url") or "",
                    }
                )

        arxiv_query = " AND ".join(f'all:"{part}"' for part in re.findall(r"[A-Za-z][A-Za-z-]+", text)[:7])
        arxiv_url = "https://export.arxiv.org/api/query?" + urllib.parse.urlencode(
            {"search_query": arxiv_query, "start": 0, "max_results": 100, "sortBy": "relevance", "sortOrder": "descending"}
        )
        status, payload, error = request(arxiv_url)
        path = save_response(args.raw_dir, "arxiv", query_id, "xml", payload)
        add_manifest(manifest, "arxiv", query_id, arxiv_url, status, payload, error, path)
        if status == 200:
            records.extend(parse_arxiv(payload, query_id))
        time.sleep(3.1)

        # The official bioRxiv/medRxiv APIs do not support keyword search. Their
        # official Highwire search pages are therefore queried and archived.
        server_terms = urllib.parse.quote(text.replace('"', ""), safe="")
        for server in ("biorxiv", "medrxiv"):
            domain = "www.biorxiv.org" if server == "biorxiv" else "www.medrxiv.org"
            server_url = f"https://{domain}/search/{server_terms}%20numresults%3A100%20sort%3Arelevance-rank"
            status, payload, error = request(server_url)
            path = save_response(args.raw_dir, server, query_id, "html", payload)
            add_manifest(manifest, server, query_id, server_url, status, payload, error, path)
            if status == 200:
                records.extend(parse_preprint_html(payload, server, query_id))

    relevance_terms = {
        "leakage": 4,
        "cross-validation": 3,
        "cross validation": 3,
        "participant": 2,
        "patient-level": 2,
        "subject-wise": 2,
        "repeated measures": 2,
        "transcriptom": 2,
        "gene expression": 1,
        "benchmark": 1,
        "leave-one-study-out": 2,
        "pseudoreplication": 2,
    }
    for record in records:
        searchable = f"{record['title']} {record['abstract']}".casefold()
        record["preliminary_relevance_score"] = sum(weight for term, weight in relevance_terms.items() if term in searchable)
        record["direct_collision_status"] = "UNSCREENED"
        record["screening_note"] = ""

    records.sort(key=lambda x: (-int(x["preliminary_relevance_score"]), x["title"].casefold(), x["database"], x["query_id"]))
    fields = [
        "database",
        "query_id",
        "identifier",
        "doi",
        "date_or_year",
        "title",
        "abstract",
        "url",
        "preliminary_relevance_score",
        "direct_collision_status",
        "screening_note",
    ]
    with args.master_output.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(records)
    with args.manifest_output.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(manifest[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(manifest)
    print(f"responses: {len(manifest)}; records: {len(records)}")
    print(args.master_output)
    print(args.manifest_output)


if __name__ == "__main__":
    main()
