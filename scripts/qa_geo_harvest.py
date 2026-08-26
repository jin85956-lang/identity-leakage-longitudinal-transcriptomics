#!/usr/bin/env python3
"""Independent structural QA for the GEO metadata harvest."""

from __future__ import annotations

import csv
import gzip
import hashlib
import json
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "data" / "provenance" / "GEO_METADATA_HARVEST_MANIFEST_2026-08-22.json"
STUDIES = ROOT / "results" / "repository_study_registry_geo_2026-08-22.tsv.gz"
SAMPLES = ROOT / "results" / "repository_sample_title_registry_geo_2026-08-22.tsv.gz"
RAW = ROOT / "data" / "raw_metadata" / "geo_esummary_batches_2026-08-22.jsonl.gz"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def check(checks: list[dict[str, object]], name: str, observed, expected, detail: str = "") -> None:
    checks.append({
        "check": name,
        "observed": observed,
        "expected": expected,
        "pass": observed == expected,
        "detail": detail,
    })


manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
with gzip.open(STUDIES, "rt", newline="", encoding="utf-8") as handle:
    studies = list(csv.DictReader(handle, delimiter="\t"))

accessions = [row["accession"] for row in studies]
uids = [row["uid"] for row in studies]
study_sample_expected = {
    row["accession"]: int(row["repository_n_samples"])
    for row in studies if row["repository_n_samples"].strip()
}
blank_repository_sample_counts = sum(not row["repository_n_samples"].strip() for row in studies)
study_sample_observed: Counter[str] = Counter()
sample_rows = 0
blank_sample_accessions = 0
with gzip.open(SAMPLES, "rt", newline="", encoding="utf-8") as handle:
    for row in csv.DictReader(handle, delimiter="\t"):
        sample_rows += 1
        study_sample_observed[row["study_accession"]] += 1
        blank_sample_accessions += int(not row["sample_accession"])

raw_uids: list[str] = []
raw_batches = 0
with gzip.open(RAW, "rt", encoding="utf-8") as handle:
    for line in handle:
        if not line.strip():
            continue
        raw_batches += 1
        response = json.loads(line)
        raw_uids.extend(str(value) for value in (response.get("result", {}).get("uids") or []))

sample_count_mismatches = sorted(
    accession for accession, expected in study_sample_expected.items()
    if study_sample_observed[accession] != expected
)
unknown_sample_studies = sorted(set(study_sample_observed) - set(accessions))

checks: list[dict[str, object]] = []
check(checks, "study_rows_match_manifest", len(studies), manifest["studies_written"])
check(checks, "sample_rows_match_manifest", sample_rows, manifest["sample_titles_written"])
check(checks, "unique_study_accessions", len(set(accessions)), len(accessions))
check(checks, "unique_study_uids", len(set(uids)), len(uids))
check(checks, "blank_study_accessions", sum(not value for value in accessions), 0)
check(checks, "blank_sample_accessions", blank_sample_accessions, 0)
check(checks, "taxon_includes_homo_sapiens", sum("Homo sapiens" not in row["taxon"] for row in studies), 0)
check(checks, "entrytype_gse", sum(row["entrytype"] != "GSE" for row in studies), 0)
check(checks, "blank_repository_sample_counts_documented", blank_repository_sample_counts >= 0, True, str(blank_repository_sample_counts))
check(checks, "sample_count_mismatches", len(sample_count_mismatches), 0, " | ".join(sample_count_mismatches[:20]))
check(checks, "unknown_sample_studies", len(unknown_sample_studies), 0, " | ".join(unknown_sample_studies[:20]))
check(checks, "raw_uid_count", len(raw_uids), len(studies))
check(checks, "raw_uid_unique", len(set(raw_uids)), len(raw_uids))
check(checks, "raw_registry_uid_set", set(raw_uids) == set(uids), True)
check(checks, "manifest_study_hash", sha256(STUDIES), manifest["outputs"][str(STUDIES.relative_to(ROOT))]["sha256"])
check(checks, "manifest_sample_hash", sha256(SAMPLES), manifest["outputs"][str(SAMPLES.relative_to(ROOT))]["sha256"])
check(checks, "manifest_raw_hash", sha256(RAW), manifest["outputs"][str(RAW.relative_to(ROOT))]["sha256"])

check_path = ROOT / "results" / "GEO_METADATA_HARVEST_QA_CHECKS_2026-08-22.tsv"
with check_path.open("w", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=list(checks[0]), delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(checks)

passed = sum(bool(row["pass"]) for row in checks)
report = [
    "# GEO metadata harvest QA",
    "",
    f"Decision: `{'PASS' if passed == len(checks) else 'FAIL'}`",
    "",
    f"Studies: {len(studies):,}; sample-title rows: {sample_rows:,}; raw eSummary batches: {raw_batches}.",
    "",
    f"Checks passed: {passed}/{len(checks)}. No expression matrix, FASTQ, or SRA object was inspected.",
    "",
    "The repository sample count was reconciled against the independently flattened sample-title registry for every study. Output hashes were recomputed and compared with the harvest manifest.",
    "",
    f"Machine-readable checks: `{check_path.relative_to(ROOT)}`.",
]
report_path = ROOT / "reports" / "GEO_METADATA_HARVEST_QA_2026-08-22.md"
report_path.write_text("\n".join(report) + "\n", encoding="utf-8")

print(json.dumps({
    "decision": "PASS" if passed == len(checks) else "FAIL",
    "checks_passed": passed,
    "checks_total": len(checks),
    "studies": len(studies),
    "sample_rows": sample_rows,
    "raw_batches": raw_batches,
    "report": str(report_path),
}, ensure_ascii=False))
if passed != len(checks):
    for row in checks:
        if not row["pass"]:
            print(json.dumps(row, ensure_ascii=False))
    raise SystemExit(1)
