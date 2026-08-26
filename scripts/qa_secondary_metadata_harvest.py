#!/usr/bin/env python3
"""Structural QA for ImmPort and CELLxGENE metadata harvests."""

from __future__ import annotations

import csv
import gzip
import hashlib
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def read_tsv_gz(path: Path) -> list[dict[str, str]]:
    with gzip.open(path, "rt", newline="", encoding="utf-8") as handle:
        return list(csv.DictReader(handle, delimiter="\t"))


checks: list[dict[str, object]] = []


def add(name: str, observed, expected, detail: str = "") -> None:
    checks.append({"check": name, "observed": observed, "expected": expected, "pass": observed == expected, "detail": detail})


imm_manifest_path = ROOT / "data/provenance/IMMPORT_METADATA_HARVEST_MANIFEST_2026-08-22.json"
imm_manifest = json.loads(imm_manifest_path.read_text(encoding="utf-8"))
imm_raw = ROOT / "data/raw_metadata/immport_all_study_search_2026-08-22.tsv"
imm_out = ROOT / "results/repository_study_registry_immport_2026-08-22.tsv.gz"
imm_rows = read_tsv_gz(imm_out)
add("immport_rows", len(imm_rows), imm_manifest["source_rows"])
add("immport_unique_accessions", len({row["accession"] for row in imm_rows}), len(imm_rows))
add("immport_blank_accessions", sum(not row["accession"] for row in imm_rows), 0)
add("immport_human_count", sum("Homo sapiens" in row["species"] for row in imm_rows), imm_manifest["human_species_rows"])
add("immport_clinical_trial_count", sum(row["clinical_trial"] == "Y" for row in imm_rows), imm_manifest["clinical_trial_yes_rows"])
add("immport_raw_hash", sha256(imm_raw), imm_manifest["outputs"][str(imm_raw.relative_to(ROOT))]["sha256"])
add("immport_registry_hash", sha256(imm_out), imm_manifest["outputs"][str(imm_out.relative_to(ROOT))]["sha256"])

cxg_manifest_path = ROOT / "data/provenance/CELLXGENE_METADATA_HARVEST_MANIFEST_2026-08-22.json"
cxg_manifest = json.loads(cxg_manifest_path.read_text(encoding="utf-8"))
cxg_raw = ROOT / "data/raw_metadata/cellxgene_collections_2026-08-22.json"
cxg_col = ROOT / "results/repository_collection_registry_cellxgene_2026-08-22.tsv.gz"
cxg_dat = ROOT / "results/repository_dataset_registry_cellxgene_2026-08-22.tsv.gz"
cxg_col_rows = read_tsv_gz(cxg_col)
cxg_dat_rows = read_tsv_gz(cxg_dat)
collection_ids = {row["collection_id"] for row in cxg_col_rows}
add("cellxgene_collection_rows", len(cxg_col_rows), cxg_manifest["collections"])
add("cellxgene_dataset_rows", len(cxg_dat_rows), cxg_manifest["datasets"])
add("cellxgene_unique_collection_ids", len(collection_ids), len(cxg_col_rows))
add("cellxgene_unique_dataset_ids", len({row["dataset_id"] for row in cxg_dat_rows}), len(cxg_dat_rows))
add("cellxgene_orphan_dataset_collections", sum(row["collection_id"] not in collection_ids for row in cxg_dat_rows), 0)
add("cellxgene_human_dataset_count", sum("Homo sapiens" in row["organisms"] for row in cxg_dat_rows), cxg_manifest["human_datasets"])
add("cellxgene_raw_hash", sha256(cxg_raw), cxg_manifest["outputs"][str(cxg_raw.relative_to(ROOT))]["sha256"])
add("cellxgene_collection_hash", sha256(cxg_col), cxg_manifest["outputs"][str(cxg_col.relative_to(ROOT))]["sha256"])
add("cellxgene_dataset_hash", sha256(cxg_dat), cxg_manifest["outputs"][str(cxg_dat.relative_to(ROOT))]["sha256"])

check_path = ROOT / "results/SECONDARY_REPOSITORY_METADATA_QA_CHECKS_2026-08-22.tsv"
with check_path.open("w", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=list(checks[0]), delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(checks)

passed = sum(bool(row["pass"]) for row in checks)
report_path = ROOT / "reports/SECONDARY_REPOSITORY_METADATA_QA_2026-08-22.md"
report_path.write_text(
    "# ImmPort and CELLxGENE metadata QA\n\n"
    f"Decision: `{'PASS' if passed == len(checks) else 'FAIL'}`\n\n"
    f"Checks passed: {passed}/{len(checks)}. ImmPort studies: {len(imm_rows):,}; "
    f"CELLxGENE collections: {len(cxg_col_rows):,}; CELLxGENE datasets: {len(cxg_dat_rows):,}.\n\n"
    "Only repository metadata were inspected. No assay matrix was downloaded.\n",
    encoding="utf-8",
)
print(json.dumps({"decision": "PASS" if passed == len(checks) else "FAIL", "passed": passed, "total": len(checks)}))
if passed != len(checks):
    for row in checks:
        if not row["pass"]:
            print(json.dumps(row, ensure_ascii=False))
    raise SystemExit(1)
