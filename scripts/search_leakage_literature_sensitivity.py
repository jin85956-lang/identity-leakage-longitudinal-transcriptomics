#!/usr/bin/env python3
"""Sensitivity search for sparse PubMed and blocked preprint-server pages."""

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
from datetime import datetime, timezone
from pathlib import Path


USER_AGENT = "clinical-transcriptomics-leakage-audit/1.0"


def fetch(url: str, attempts: int = 2):
    error = ""
    for attempt in range(attempts):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "*/*"})
            with urllib.request.urlopen(request, timeout=90) as response:
                return response.status, response.read(), ""
        except urllib.error.HTTPError as exc:
            payload = exc.read()
            error = f"HTTP {exc.code}: {payload[:500].decode('utf-8', errors='replace')}"
            if exc.code != 429 or attempt + 1 == attempts:
                return exc.code, payload, error
        except Exception as exc:
            payload = b""
            error = f"{type(exc).__name__}: {exc}"
        if attempt + 1 < attempts:
            time.sleep(3)
    return 0, payload, error


def clean(value: str) -> str:
    return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", html.unescape(value or ""))).strip()


def parse_pubmed(payload: bytes, query_id: str):
    root = ET.fromstring(payload)
    for article in root.findall(".//PubmedArticle"):
        pmid = article.findtext(".//MedlineCitation/PMID", default="")
        title_node = article.find(".//Article/ArticleTitle")
        title = "".join(title_node.itertext()) if title_node is not None else ""
        abstract = " ".join("".join(node.itertext()) for node in article.findall(".//Article/Abstract/AbstractText"))
        doi = ""
        for node in article.findall(".//PubmedData/ArticleIdList/ArticleId"):
            if node.attrib.get("IdType") == "doi":
                doi = node.text or ""
                break
        yield {
            "database": "pubmed_sensitivity",
            "query_id": query_id,
            "identifier": pmid,
            "doi": doi,
            "title": clean(title),
            "abstract": clean(abstract),
            "url": f"https://pubmed.ncbi.nlm.nih.gov/{pmid}/",
        }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--queries", type=Path, required=True)
    parser.add_argument("--raw-dir", type=Path, required=True)
    parser.add_argument("--master-output", type=Path, required=True)
    parser.add_argument("--manifest-output", type=Path, required=True)
    args = parser.parse_args()
    args.raw_dir.mkdir(parents=True, exist_ok=True)
    queries = list(csv.DictReader(args.queries.open(encoding="utf-8", newline=""), delimiter="\t"))
    records, manifest = [], []

    def archive(database, query_id, url, suffix, status, payload, error):
        path = args.raw_dir / f"{database}_{query_id}.{suffix}"
        path.write_bytes(payload)
        manifest.append(
            {
                "database": database,
                "query_id": query_id,
                "endpoint": url,
                "http_status": status,
                "response_bytes": len(payload),
                "sha256": hashlib.sha256(payload).hexdigest(),
                "error": error,
                "raw_path": str(path),
                "retrieved_utc": datetime.now(timezone.utc).isoformat(),
            }
        )

    for query in queries:
        query_id = query["query_id"]
        date_clause = '("2000"[Date - Publication] : "2026/08/22"[Date - Publication])'
        pubmed_url = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi?" + urllib.parse.urlencode(
            {"db": "pubmed", "term": f"({query['pubmed_query']}) AND {date_clause}", "retmode": "json", "retmax": 500, "sort": "relevance", "tool": "leakage_benchmark_audit"}
        )
        status, payload, error = fetch(pubmed_url)
        archive("pubmed_sensitivity_esearch", query_id, pubmed_url, "json", status, payload, error)
        pmids = json.loads(payload).get("esearchresult", {}).get("idlist", []) if status == 200 else []
        if pmids:
            efetch_url = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi?" + urllib.parse.urlencode(
                {"db": "pubmed", "id": ",".join(pmids), "retmode": "xml", "tool": "leakage_benchmark_audit"}
            )
            e_status, e_payload, e_error = fetch(efetch_url)
            archive("pubmed_sensitivity_efetch", query_id, efetch_url, "xml", e_status, e_payload, e_error)
            if e_status == 200:
                records.extend(parse_pubmed(e_payload, query_id))
        time.sleep(0.4)

        europe_query = f"SRC:PPR AND FIRST_PDATE:[2000-01-01 TO 2026-08-22] AND ({query['preprint_query']})"
        europe_url = "https://www.ebi.ac.uk/europepmc/webservices/rest/search?" + urllib.parse.urlencode(
            {"query": europe_query, "format": "json", "pageSize": 1000, "resultType": "core"}
        )
        status, payload, error = fetch(europe_url)
        archive("europepmc_preprints", query_id, europe_url, "json", status, payload, error)
        if status == 200:
            for item in json.loads(payload).get("resultList", {}).get("result", []):
                doi = item.get("doi", "")
                records.append(
                    {
                        "database": "europepmc_preprints",
                        "query_id": query_id,
                        "identifier": item.get("id", ""),
                        "doi": doi,
                        "title": clean(item.get("title", "")),
                        "abstract": clean(item.get("abstractText", "")),
                        "url": f"https://doi.org/{doi}" if doi else "",
                    }
                )

        for prefix in ("10.1101", "10.64898"):
            crossref_url = "https://api.crossref.org/works?" + urllib.parse.urlencode(
                {
                    "query": query["preprint_query"],
                    "filter": f"prefix:{prefix},from-pub-date:2000-01-01,until-pub-date:2026-08-22",
                    "rows": 200,
                    "select": "DOI,title,abstract,published,URL,type,container-title",
                }
            )
            status, payload, error = fetch(crossref_url)
            db = "crossref_preprint_" + prefix.replace(".", "_")
            archive(db, query_id, crossref_url, "json", status, payload, error)
            if status == 200:
                for item in json.loads(payload).get("message", {}).get("items", []):
                    records.append(
                        {
                            "database": db,
                            "query_id": query_id,
                            "identifier": item.get("DOI", ""),
                            "doi": item.get("DOI", ""),
                            "title": clean(" ".join(item.get("title", []))),
                            "abstract": clean(item.get("abstract", "")),
                            "url": item.get("URL", ""),
                        }
                    )

    for record in records:
        searchable = (record["title"] + " " + record["abstract"]).casefold()
        record["preliminary_relevance_score"] = sum(
            weight
            for term, weight in {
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
                "pseudoreplication": 2,
            }.items()
            if term in searchable
        )
        record["direct_collision_status"] = "UNSCREENED"
        record["screening_note"] = ""
    records.sort(key=lambda x: (-int(x["preliminary_relevance_score"]), x["title"].casefold(), x["database"]))
    args.master_output.parent.mkdir(parents=True, exist_ok=True)
    with args.master_output.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(records[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(records)
    with args.manifest_output.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(manifest[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(manifest)
    print(f"responses: {len(manifest)}; records: {len(records)}")


if __name__ == "__main__":
    main()
