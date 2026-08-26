#!/usr/bin/env python3
"""Harvest GEO study metadata through official NCBI E-utilities.

This script retrieves metadata only. It does not download expression matrices,
FASTQ, SRA, or GEO supplementary payloads.
"""

from __future__ import annotations

import argparse
import csv
import gzip
import hashlib
import http.client
import json
import random
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path


BASE = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils"
TOOL = "codex_bioinformatics_scout"
USER_AGENT = "CodexBioinformaticsScout/1.0 (metadata-only research audit)"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


class NCBIClient:
    def __init__(self, minimum_interval: float = 0.37, retries: int = 6) -> None:
        self.minimum_interval = minimum_interval
        self.retries = retries
        self.last_request = 0.0

    def request_json(self, endpoint: str, params: dict[str, str], post: bool = False) -> dict:
        params = dict(params)
        params["tool"] = TOOL
        encoded = urllib.parse.urlencode(params).encode("utf-8")
        url = f"{BASE}/{endpoint}"
        if post:
            request = urllib.request.Request(url, data=encoded, headers={"User-Agent": USER_AGENT})
        else:
            request = urllib.request.Request(f"{url}?{encoded.decode('utf-8')}", headers={"User-Agent": USER_AGENT})
        for attempt in range(self.retries):
            elapsed = time.monotonic() - self.last_request
            if elapsed < self.minimum_interval:
                time.sleep(self.minimum_interval - elapsed)
            try:
                with urllib.request.urlopen(request, timeout=90) as response:
                    payload = response.read()
                self.last_request = time.monotonic()
                return json.loads(payload)
            except (
                urllib.error.HTTPError,
                urllib.error.URLError,
                TimeoutError,
                json.JSONDecodeError,
                http.client.IncompleteRead,
                http.client.RemoteDisconnected,
                ConnectionError,
            ) as error:
                self.last_request = time.monotonic()
                if attempt + 1 == self.retries:
                    raise RuntimeError(f"NCBI request failed after {self.retries} attempts: {endpoint}: {error}") from error
                delay = min(30.0, 1.5 * (2**attempt)) + random.random()
                time.sleep(delay)
        raise AssertionError("unreachable")


def load_queries(path: Path) -> list[dict[str, str]]:
    with path.open(newline="", encoding="utf-8-sig") as handle:
        rows = list(csv.DictReader(handle, delimiter="\t"))
    if not rows or any(not row.get("query_family") or not row.get("query") for row in rows):
        raise ValueError("Query manifest must contain nonempty query_family and query columns")
    if len({row["query_family"] for row in rows}) != len(rows):
        raise ValueError("query_family values must be unique")
    return rows


def write_tsv_gz(path: Path, fieldnames: list[str], rows) -> int:
    count = 0
    with gzip.open(path, "wt", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames, delimiter="\t", extrasaction="ignore", lineterminator="\n")
        writer.writeheader()
        for row in rows:
            writer.writerow(row)
            count += 1
    return count


def iter_raw_responses(path: Path):
    if not path.exists():
        return
    with gzip.open(path, "rt", encoding="utf-8") as handle:
        for line_number, line in enumerate(handle, start=1):
            if not line.strip():
                continue
            try:
                yield json.loads(line)
            except json.JSONDecodeError as error:
                raise RuntimeError(f"Invalid JSON in resumable raw file {path} line {line_number}") from error


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--query-manifest", type=Path, required=True)
    parser.add_argument("--batch-size", type=int, default=200)
    parser.add_argument("--max-studies", type=int, default=0, help="Development-only cap; zero means all unique hits")
    args = parser.parse_args()

    if args.batch_size < 1 or args.batch_size > 500:
        raise ValueError("batch-size must be between 1 and 500")

    root = args.root.resolve()
    raw_dir = root / "data" / "raw_metadata"
    prov_dir = root / "data" / "provenance"
    results_dir = root / "results"
    logs_dir = root / "logs"
    for directory in (raw_dir, prov_dir, results_dir, logs_dir):
        directory.mkdir(parents=True, exist_ok=True)

    queries = load_queries(args.query_manifest)
    client = NCBIClient()
    started = datetime.now(timezone.utc)
    id_to_families: dict[str, set[str]] = defaultdict(set)
    search_counts: dict[str, int] = {}
    search_files: list[Path] = []

    for index, row in enumerate(queries, start=1):
        family = row["query_family"]
        print(f"[{index}/{len(queries)}] GEO eSearch: {family}", flush=True)
        first = client.request_json("esearch.fcgi", {
            "db": "gds", "term": row["query"], "retmode": "json", "retmax": "0"
        })
        count = int(first["esearchresult"]["count"])
        search_counts[family] = count
        response = client.request_json("esearch.fcgi", {
            "db": "gds", "term": row["query"], "retmode": "json", "retmax": str(count)
        })
        path = raw_dir / f"geo_esearch_{family}_2026-08-22.json"
        path.write_text(json.dumps(response, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        search_files.append(path)
        for uid in response["esearchresult"]["idlist"]:
            id_to_families[str(uid)].add(family)

    ordered_ids = sorted(id_to_families, key=int, reverse=True)
    if args.max_studies:
        ordered_ids = ordered_ids[: args.max_studies]
    total = len(ordered_ids)
    print(f"Unique GEO studies to summarize: {total}", flush=True)

    raw_summary_path = raw_dir / "geo_esummary_batches_2026-08-22.jsonl.gz"
    existing_uids: set[str] = set()
    if raw_summary_path.exists():
        for response in iter_raw_responses(raw_summary_path):
            result = response.get("result", {})
            existing_uids.update(str(uid) for uid in (result.get("uids") or []))
        existing_uids.intersection_update(ordered_ids)
        print(f"Resume checkpoint: {len(existing_uids)}/{total} GEO summaries already present", flush=True)

    remaining_ids = [uid for uid in ordered_ids if uid not in existing_uids]
    raw_mode = "at" if raw_summary_path.exists() else "wt"
    with gzip.open(raw_summary_path, raw_mode, encoding="utf-8") as raw_handle:
        for offset in range(0, len(remaining_ids), args.batch_size):
            batch = remaining_ids[offset : offset + args.batch_size]
            response = client.request_json("esummary.fcgi", {
                "db": "gds", "id": ",".join(batch), "retmode": "json"
            }, post=True)
            raw_handle.write(json.dumps(response, ensure_ascii=False, separators=(",", ":")) + "\n")
            raw_handle.flush()
            completed = len(existing_uids) + min(offset + len(batch), len(remaining_ids))
            if completed == total or completed % 1000 < args.batch_size:
                print(f"GEO eSummary progress: {completed}/{total}", flush=True)

    # Rebuild normalized tables from the complete append-only raw response log.
    item_by_uid: dict[str, dict] = {}
    for response in iter_raw_responses(raw_summary_path):
        result = response.get("result", {})
        for uid in result.get("uids") or []:
            item = result.get(str(uid))
            if isinstance(item, dict):
                item_by_uid[str(uid)] = item

    study_rows: list[dict[str, object]] = []
    sample_rows: list[dict[str, object]] = []
    missing_uids: list[str] = []
    compiled_utc = datetime.now(timezone.utc).isoformat()
    for uid in ordered_ids:
        item = item_by_uid.get(uid)
        if not isinstance(item, dict):
            missing_uids.append(uid)
            continue
        samples = item.get("samples") or []
        sample_titles = [str(sample.get("title", "")) for sample in samples if isinstance(sample, dict)]
        study_rows.append({
            "repository": "GEO",
            "uid": uid,
            "accession": item.get("accession", ""),
            "title": item.get("title", ""),
            "summary": item.get("summary", ""),
            "taxon": item.get("taxon", ""),
            "entrytype": item.get("entrytype", ""),
            "gdstype": item.get("gdstype", ""),
            "publication_date": item.get("pdat", ""),
            "supplementary_file_types": item.get("suppfile", ""),
            "repository_n_samples": item.get("n_samples", len(samples)),
            "sample_title_excerpt": " | ".join(sample_titles[:12]),
            "query_families": " | ".join(sorted(id_to_families[uid])),
            "platform_accessions": item.get("gpl", ""),
            "pubmed_ids": " | ".join(str(value) for value in (item.get("pubmedids") or [])),
            "bioproject": item.get("bioproject", ""),
            "repository_link": item.get("ftplink", ""),
            "retrieved_utc": compiled_utc,
        })
        for position, sample in enumerate(samples, start=1):
            if not isinstance(sample, dict):
                continue
            sample_rows.append({
                "study_accession": item.get("accession", ""),
                "sample_position": position,
                "sample_accession": sample.get("accession", ""),
                "sample_title": sample.get("title", ""),
            })

    study_path = results_dir / "repository_study_registry_geo_2026-08-22.tsv.gz"
    sample_path = results_dir / "repository_sample_title_registry_geo_2026-08-22.tsv.gz"
    study_fields = [
        "repository", "uid", "accession", "title", "summary", "taxon", "entrytype", "gdstype",
        "publication_date", "supplementary_file_types", "repository_n_samples", "sample_title_excerpt",
        "query_families", "platform_accessions", "pubmed_ids", "bioproject", "repository_link", "retrieved_utc",
    ]
    sample_fields = ["study_accession", "sample_position", "sample_accession", "sample_title"]
    n_studies = write_tsv_gz(study_path, study_fields, study_rows)
    n_samples = write_tsv_gz(sample_path, sample_fields, sample_rows)

    finished = datetime.now(timezone.utc)
    manifest = {
        "stage": "GEO metadata harvest",
        "metadata_only": True,
        "started_utc": started.isoformat(),
        "finished_utc": finished.isoformat(),
        "query_manifest": str(args.query_manifest.resolve()),
        "query_manifest_sha256": sha256(args.query_manifest),
        "query_counts": search_counts,
        "unique_ids_before_cap": len(id_to_families),
        "max_studies_cap": args.max_studies or None,
        "resumed_existing_summaries": len(existing_uids),
        "studies_written": n_studies,
        "sample_titles_written": n_samples,
        "missing_uids": missing_uids,
        "batch_size": args.batch_size,
        "outputs": {
            str(study_path.relative_to(root)): {"bytes": study_path.stat().st_size, "sha256": sha256(study_path)},
            str(sample_path.relative_to(root)): {"bytes": sample_path.stat().st_size, "sha256": sha256(sample_path)},
            str(raw_summary_path.relative_to(root)): {"bytes": raw_summary_path.stat().st_size, "sha256": sha256(raw_summary_path)},
        },
        "search_files": [
            {"path": str(path.relative_to(root)), "bytes": path.stat().st_size, "sha256": sha256(path)}
            for path in search_files
        ],
    }
    manifest_path = prov_dir / "GEO_METADATA_HARVEST_MANIFEST_2026-08-22.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({
        "studies": n_studies,
        "sample_titles": n_samples,
        "missing_uids": len(missing_uids),
        "duration_seconds": round((finished - started).total_seconds(), 1),
        "manifest": str(manifest_path),
    }, ensure_ascii=False), flush=True)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        print("Interrupted", file=sys.stderr)
        raise SystemExit(130)
