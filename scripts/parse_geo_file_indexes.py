#!/usr/bin/env python3
"""Parse cached GEO Apache directory indexes into a size manifest."""

from __future__ import annotations

import argparse
import csv
import re
from pathlib import Path
from urllib.parse import unquote


LINE_RE = re.compile(
    r'<a href="([^"]+)">[^<]*</a>\s+(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})\s+([0-9.]+[KMGT]?)'
)


def size_bytes(value: str) -> int:
    units = {"": 1, "K": 1024, "M": 1024**2, "G": 1024**3, "T": 1024**4}
    match = re.fullmatch(r"([0-9.]+)([KMGT]?)", value)
    if not match:
        return -1
    return round(float(match.group(1)) * units[match.group(2)])


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input-dir", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()

    rows = []
    for path in sorted(args.input_dir.glob("GSE*_*_index.html")):
        match = re.fullmatch(r"(GSE\d+)_(matrix|suppl)_index\.html", path.name)
        if not match:
            continue
        accession, category = match.groups()
        bucket = re.sub(r"\d{3}$", "nnn", accession)
        base = f"https://ftp.ncbi.nlm.nih.gov/geo/series/{bucket}/{accession}/{category}/"
        text = path.read_text(encoding="utf-8", errors="replace")
        found = 0
        for item in LINE_RE.finditer(text):
            filename, modified, human_size = item.groups()
            if filename.startswith("/") or filename == "../":
                continue
            found += 1
            nbytes = size_bytes(human_size)
            rows.append(
                {
                    "study_accession": accession,
                    "category": category,
                    "filename": unquote(filename),
                    "last_modified": modified,
                    "size_text": human_size,
                    "size_bytes_approx": nbytes,
                    "within_2gb_gate": "YES" if 0 <= nbytes <= 2 * 1024**3 else "NO",
                    "url": base + filename,
                    "retrieved_on": "2026-08-22",
                }
            )
        if not found:
            rows.append(
                {
                    "study_accession": accession,
                    "category": category,
                    "filename": "",
                    "last_modified": "",
                    "size_text": "",
                    "size_bytes_approx": "",
                    "within_2gb_gate": "UNCLEAR_NO_FILE_LISTED",
                    "url": base,
                    "retrieved_on": "2026-08-22",
                }
            )

    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    print(f"wrote {len(rows)} rows to {args.output}")


if __name__ == "__main__":
    main()
