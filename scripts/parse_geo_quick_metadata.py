#!/usr/bin/env python3
"""Strip GEO quick-view responses down to sample metadata only.

The quick-view endpoint includes a short preview of each expression table.  This
parser discards every table line and retains only sample identifiers, titles,
characteristics, descriptions, and treatment protocols.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import re
from collections import Counter, defaultdict
from pathlib import Path


def normalise_key(value: str) -> str:
    value = value.casefold().strip()
    value = re.sub(r"[^a-z0-9]+", "_", value).strip("_")
    return value or "unparsed_characteristic"


def parse_characteristic(value: str) -> tuple[str, str]:
    if ":" in value:
        key, item = value.split(":", 1)
        return normalise_key(key), item.strip()
    return "unparsed_characteristic", value.strip()


def parse_file(path: Path):
    study = path.name.split("_", 1)[0]
    samples = []
    current = None
    in_table = False

    def finish():
        nonlocal current
        if current is not None:
            current["study_accession"] = study
            samples.append(current)
            current = None

    with path.open("r", encoding="utf-8", errors="replace") as handle:
        for raw in handle:
            line = raw.rstrip("\r\n")
            if line.startswith("^SAMPLE = "):
                finish()
                current = {
                    "sample_accession": line.split("=", 1)[1].strip(),
                    "sample_title": "",
                    "source_names": [],
                    "characteristics": defaultdict(list),
                    "descriptions": [],
                    "treatment_protocols": [],
                }
                in_table = False
                continue
            if current is None:
                continue
            if line == "!sample_table_begin":
                in_table = True
                continue
            if line == "!sample_table_end":
                in_table = False
                continue
            if in_table:
                continue
            if line.startswith("!Sample_title = "):
                current["sample_title"] = line.split("=", 1)[1].strip()
            elif line.startswith("!Sample_source_name_ch"):
                current["source_names"].append(line.split("=", 1)[1].strip())
            elif line.startswith("!Sample_characteristics_ch"):
                key, value = parse_characteristic(line.split("=", 1)[1].strip())
                current["characteristics"][key].append(value)
            elif line.startswith("!Sample_description = "):
                current["descriptions"].append(line.split("=", 1)[1].strip())
            elif line.startswith("!Sample_treatment_protocol_ch"):
                current["treatment_protocols"].append(line.split("=", 1)[1].strip())
    finish()
    return samples


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input-dir", required=True, type=Path)
    parser.add_argument("--sample-output", required=True, type=Path)
    parser.add_argument("--field-output", required=True, type=Path)
    parser.add_argument("--manifest-output", required=True, type=Path)
    args = parser.parse_args()

    files = sorted(args.input_dir.glob("GSE*_gsm_quick.txt"))
    all_samples = []
    manifest = []
    for path in files:
        content_hash = hashlib.sha256(path.read_bytes()).hexdigest()
        samples = parse_file(path)
        all_samples.extend(samples)
        manifest.append(
            {
                "study_accession": path.name.split("_", 1)[0],
                "source_url": "https://www.ncbi.nlm.nih.gov/geo/query/acc.cgi?acc="
                + path.name.split("_", 1)[0]
                + "&targ=gsm&form=text&view=quick",
                "raw_bytes": path.stat().st_size,
                "raw_sha256": content_hash,
                "parsed_samples": len(samples),
                "retained_raw_file": "NO_DELETED_AFTER_METADATA_STRIPPING",
                "retrieved_on": "2026-08-22",
            }
        )

    args.sample_output.parent.mkdir(parents=True, exist_ok=True)
    sample_fields = [
        "study_accession",
        "sample_accession",
        "sample_title",
        "source_names_json",
        "characteristics_json",
        "descriptions_json",
        "treatment_protocols_json",
    ]
    with args.sample_output.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=sample_fields, delimiter="\t", lineterminator="\n")
        writer.writeheader()
        for sample in all_samples:
            writer.writerow(
                {
                    "study_accession": sample["study_accession"],
                    "sample_accession": sample["sample_accession"],
                    "sample_title": sample["sample_title"],
                    "source_names_json": json.dumps(sample["source_names"], ensure_ascii=False, separators=(",", ":")),
                    "characteristics_json": json.dumps(sample["characteristics"], ensure_ascii=False, sort_keys=True, separators=(",", ":")),
                    "descriptions_json": json.dumps(sample["descriptions"], ensure_ascii=False, separators=(",", ":")),
                    "treatment_protocols_json": json.dumps(sample["treatment_protocols"], ensure_ascii=False, separators=(",", ":")),
                }
            )

    field_values = defaultdict(lambda: defaultdict(list))
    for sample in all_samples:
        for key, values in sample["characteristics"].items():
            field_values[sample["study_accession"]][key].extend(values)
    with args.field_output.open("w", encoding="utf-8", newline="") as handle:
        fields = ["study_accession", "characteristic_key", "n_values", "n_unique_values", "top_values"]
        writer = csv.DictWriter(handle, fieldnames=fields, delimiter="\t", lineterminator="\n")
        writer.writeheader()
        for study in sorted(field_values):
            for key in sorted(field_values[study]):
                values = field_values[study][key]
                counts = Counter(values)
                writer.writerow(
                    {
                        "study_accession": study,
                        "characteristic_key": key,
                        "n_values": len(values),
                        "n_unique_values": len(counts),
                        "top_values": " | ".join(f"{value} [{count}]" for value, count in counts.most_common(20)),
                    }
                )

    with args.manifest_output.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(manifest[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(manifest)

    print(f"parsed {len(files)} studies and {len(all_samples)} samples")
    print(args.sample_output)
    print(args.field_output)
    print(args.manifest_output)


if __name__ == "__main__":
    main()
