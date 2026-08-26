#!/usr/bin/env python3
"""Harvest all public ImmPort study-search metadata from the official TSV endpoint."""

from __future__ import annotations

import csv
import gzip
import hashlib
import http.client
import json
import random
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
URL = "https://www.immport.org/data/query/api/search/study/download"
RAW = ROOT / "data" / "raw_metadata" / "immport_all_study_search_2026-08-22.tsv"
OUTPUT = ROOT / "results" / "repository_study_registry_immport_2026-08-22.tsv.gz"
MANIFEST = ROOT / "data" / "provenance" / "IMMPORT_METADATA_HARVEST_MANIFEST_2026-08-22.json"
USER_AGENT = "CodexBioinformaticsScout/1.0 (metadata-only research audit)"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def download() -> bytes:
    request = urllib.request.Request(URL, headers={"User-Agent": USER_AGENT})
    errors = []
    for attempt in range(6):
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                return response.read()
        except (
            urllib.error.HTTPError,
            urllib.error.URLError,
            TimeoutError,
            http.client.IncompleteRead,
            http.client.RemoteDisconnected,
            ConnectionError,
        ) as error:
            errors.append(str(error))
            if attempt == 5:
                raise RuntimeError(f"ImmPort metadata download failed: {errors}") from error
            time.sleep(min(30, 1.5 * 2**attempt) + random.random())
    raise AssertionError("unreachable")


started = datetime.now(timezone.utc)
payload = download()
RAW.write_bytes(payload)

with RAW.open(newline="", encoding="utf-8-sig") as handle:
    source_rows = list(csv.DictReader(handle, delimiter="\t"))
if not source_rows:
    raise RuntimeError("ImmPort TSV contained no study rows")

output_fields = [
    "repository", "accession", "title", "summary", "species", "condition_or_disease", "research_focus",
    "clinical_trial", "clinical_trial_links", "actual_enrollment", "planned_visit_total_count", "arm_names",
    "arm_accessions", "biosample_types", "assay_methods", "assay_method_counts", "has_lab_test", "has_assessment",
    "pubmed_ids", "doi", "program_names", "study_pi", "study_size", "study_size_bytes", "latest_release_date",
    "latest_release_version", "initial_release_date", "repository_link", "retrieved_utc",
]
retrieved_utc = datetime.now(timezone.utc).isoformat()
normalized = []
for row in source_rows:
    accession = row.get("study_accession", "").strip()
    normalized.append({
        "repository": "ImmPort",
        "accession": accession,
        "title": row.get("brief_title", ""),
        "summary": row.get("brief_description", ""),
        "species": row.get("species", ""),
        "condition_or_disease": row.get("condition_or_disease", ""),
        "research_focus": row.get("research_focus", ""),
        "clinical_trial": row.get("clinical_trial", ""),
        "clinical_trial_links": row.get("clinicaltrials_link", ""),
        "actual_enrollment": row.get("actual_enrollment", ""),
        "planned_visit_total_count": row.get("planned_visit_total_count", ""),
        "arm_names": row.get("arm_name", ""),
        "arm_accessions": row.get("arm_accession", ""),
        "biosample_types": row.get("biosample_type", ""),
        "assay_methods": row.get("assay_method", ""),
        "assay_method_counts": row.get("assay_method_count", ""),
        "has_lab_test": row.get("has_lab_test", ""),
        "has_assessment": row.get("has_assessment", ""),
        "pubmed_ids": row.get("pubmed_id", ""),
        "doi": row.get("doi", ""),
        "program_names": row.get("program_name", ""),
        "study_pi": row.get("study_pi", ""),
        "study_size": row.get("study_size", ""),
        "study_size_bytes": row.get("study_size_number", ""),
        "latest_release_date": row.get("latest_data_release_date", ""),
        "latest_release_version": row.get("latest_data_release_version", ""),
        "initial_release_date": row.get("initial_data_release_date", ""),
        "repository_link": f"https://www.immport.org/shared/study/{accession}" if accession else "",
        "retrieved_utc": retrieved_utc,
    })

with gzip.open(OUTPUT, "wt", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=output_fields, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(normalized)

finished = datetime.now(timezone.utc)
manifest = {
    "stage": "ImmPort all-study search metadata harvest",
    "metadata_only": True,
    "source_url": URL,
    "started_utc": started.isoformat(),
    "finished_utc": finished.isoformat(),
    "source_rows": len(source_rows),
    "unique_accessions": len({row["accession"] for row in normalized}),
    "human_species_rows": sum("Homo sapiens" in row["species"] for row in normalized),
    "clinical_trial_yes_rows": sum(row["clinical_trial"] == "Y" for row in normalized),
    "outputs": {
        str(RAW.relative_to(ROOT)): {"bytes": RAW.stat().st_size, "sha256": sha256(RAW)},
        str(OUTPUT.relative_to(ROOT)): {"bytes": OUTPUT.stat().st_size, "sha256": sha256(OUTPUT)},
    },
}
MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(json.dumps({
    "studies": len(normalized),
    "human_species_rows": manifest["human_species_rows"],
    "clinical_trials": manifest["clinical_trial_yes_rows"],
    "manifest": str(MANIFEST),
}, ensure_ascii=False))
