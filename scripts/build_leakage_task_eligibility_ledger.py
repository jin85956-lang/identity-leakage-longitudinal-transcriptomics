#!/usr/bin/env python3
"""Build a result-blind study ledger for the leakage benchmark.

Only repository metadata and sample titles are used.  This script deliberately
does not read expression matrices, outcome values, effect sizes, or reported
predictive performance.  Automated nominations always require manual audit.
"""

from __future__ import annotations

import argparse
import csv
import gzip
import re
from collections import Counter, defaultdict
from pathlib import Path


TODAY = "2026-08-22"

TIME_RE = re.compile(
    r"(?i)(?:\bbaseline\b|\bpre[- _]?treat|\bpretreat|\bpre[- _]?dose|"
    r"\bpost[- _]?treat|\bfollow[- _]?up|\bvisit\s*\d+|\b(?:day|week|month|hour)\s*[-_:]?\s*\d+|"
    r"\b[wdmh]\s*[-_:]?\s*\d+|\bcycle\s*\d+|\bdose\s*\d+|\bsampling\s*\d+)"
)
REPLICATE_RE = re.compile(r"(?i)\b(?:rep(?:licate)?|technical replicate|lane)\s*[-_:]?\s*\d+")
OUTCOME_RE = re.compile(
    r"(?i)(?:response|respond(?:er|ing|ed|s)?|non[- _]?respond|\bNR\b|\bCR\b|\bPR\b|"
    r"relaps|recurr|progress|surviv|symptom|asymptom|treatment failure|cured|culture convert|"
    r"remission|adverse event|toxicity|immunogenic|antibody titre|antibody titer|seroconvert)"
)
MODEL_RE = re.compile(
    r"(?i)(?:\bcell line\b|\borganoid|\bxenograft|\bPDX\b|\bin vitro\b|\bmouse\b|\bmice\b|"
    r"\bmurine\b|\brat\b|\bmacrophages?\b|\bfibroblasts?\b|\bHEK[- ]?293\b)"
)

# Ordered from study-specific but general structural forms to broad labels.
# The rule name is retained so every extraction can be audited.
PARTICIPANT_PATTERNS = [
    (
        "viral_challenge_cohort_subject",
        re.compile(r"(?i)\b((?:RSV|H1N1|H3N2|HRV)\s+DEE\s*\d+\s+Subject\s+\d+)"),
    ),
    (
        "leading_S_before_time",
        re.compile(r"(?i)^\s*(S\d+)[_-](?:day|week|month|baseline|pre|post|visit|d\d|w\d|m\d)"),
    ),
    (
        "JR_before_time",
        re.compile(r"(?i)(?<![A-Za-z0-9])(JR\d+)[_-](?:day\d+|baseline|spring|visit\d+)"),
    ),
    (
        "Pt_before_status",
        re.compile(r"(?i)\b(Pt\d+)[_-](?:pre|post|on|baseline|week|day|visit)"),
    ),
    (
        "status_before_P",
        re.compile(r"(?i)\b(?:pre|post|on|baseline)[_-](P\d+)\b"),
    ),
    (
        "Bp_prefix",
        re.compile(r"(?i)^\s*(Bp\d+)[_-]"),
    ),
    (
        "hours_subject_suffix",
        re.compile(r"(?i)\b(?:\d+hours[_ -])subject[_ -]?([A-Za-z0-9]+)\b"),
    ),
    (
        "compact_subject_suffix",
        re.compile(r"(?i)(?<![A-Za-z0-9])subject([A-Za-z])\b"),
    ),
    (
        "explicit_person_label",
        re.compile(
            r"(?i)\b(?:patient(?:\s*id)?|subject|participant|donor|individual|volunteer)"
            r"\s*(?:id|number|no\.?)?\s*[:#=_-]?\s*\[?([A-Za-z]{0,10}\d[A-Za-z0-9.-]*|\d+[A-Za-z0-9.-]*|[A-Za-z])\b"
        ),
    ),
    (
        "coded_person_before_time",
        re.compile(
            r"(?i)\b((?:P|PT|PAT|SUBJ|ID)[_-]?[A-Za-z0-9]*\d[A-Za-z0-9.-]*)"
            r"[_ -](?:day|week|month|baseline|pre|post|visit|d\d|w\d|m\d)"
        ),
    ),
]


def open_tsv(path: Path):
    if path.suffix == ".gz":
        return gzip.open(path, "rt", encoding="utf-8", newline="")
    return path.open("r", encoding="utf-8", newline="")


def clean_identifier(value: str) -> str:
    return re.sub(r"[^a-z0-9.-]+", "", value.casefold().strip("[](){}._- "))


def extract_participant(title: str) -> tuple[str, str]:
    for rule, pattern in PARTICIPANT_PATTERNS:
        match = pattern.search(title)
        if match:
            identifier = clean_identifier(match.group(1))
            if identifier and identifier not in {"0", "1", "2", "3"}:
                return identifier, rule
    return "", ""


def infer_bulk(gdstype: str, title: str) -> bool:
    text = f"{gdstype} {title}".casefold()
    if any(x in text for x in ("single-cell", "single cell", "spatial transcript", "methylation")):
        return False
    return "expression profiling by array" in text or "expression profiling by high throughput sequencing" in text or "nanostring" in text


def processed_signal(gdstype: str, supplementary: str) -> str:
    values = {x.strip().upper() for x in supplementary.split(",") if x.strip()}
    processed_extensions = {"TXT", "TSV", "CSV", "XLS", "XLSX", "RDS", "H5", "H5AD"}
    if values & processed_extensions:
        return "YES_SUPPLEMENTARY_PROCESSED_SIGNAL"
    if "expression profiling by array" in gdstype.casefold():
        return "LIKELY_GEO_SERIES_MATRIX_ARRAY"
    return "UNCLEAR"


def group_key(row: dict[str, str]) -> str:
    pmids = [x.strip() for x in row.get("pubmed_ids", "").split("|") if x.strip()]
    if pmids:
        return "PMID:" + pmids[0]
    if row.get("bioproject", "").strip():
        return "BIOPROJECT:" + row["bioproject"].strip()
    return "GEO:" + row["accession"]


def read_candidates(path: Path):
    by_study: dict[str, list[dict[str, str]]] = defaultdict(list)
    with path.open("r", encoding="utf-8", newline="") as handle:
        for row in csv.DictReader(handle, delimiter="\t"):
            for member in row["study_accessions"].split(" | "):
                if member.startswith("GEO:"):
                    by_study[member[4:]].append(row)
    return by_study


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--geo-registry", required=True, type=Path)
    parser.add_argument("--sample-titles", required=True, type=Path)
    parser.add_argument("--candidate-registry", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()

    candidates = read_candidates(args.candidate_registry)

    title_stats: dict[str, dict[str, object]] = defaultdict(
        lambda: {
            "rows": 0,
            "with_id": 0,
            "ids": Counter(),
            "rules": Counter(),
            "time_rows": 0,
            "replicate_rows": 0,
            "outcome_rows": 0,
            "model_rows": 0,
        }
    )
    with open_tsv(args.sample_titles) as handle:
        for row in csv.DictReader(handle, delimiter="\t"):
            accession = row["study_accession"]
            title = row["sample_title"]
            stat = title_stats[accession]
            stat["rows"] += 1
            identifier, rule = extract_participant(title)
            if identifier:
                stat["with_id"] += 1
                stat["ids"][identifier] += 1
                stat["rules"][rule] += 1
            stat["time_rows"] += bool(TIME_RE.search(title))
            stat["replicate_rows"] += bool(REPLICATE_RE.search(title))
            stat["outcome_rows"] += bool(OUTCOME_RE.search(title))
            stat["model_rows"] += bool(MODEL_RE.search(title))

    rows = []
    with open_tsv(args.geo_registry) as handle:
        for source in csv.DictReader(handle, delimiter="\t"):
            accession = source["accession"]
            stat = title_stats.get(accession, {})
            ids: Counter = stat.get("ids", Counter())
            rules: Counter = stat.get("rules", Counter())
            n_rows = int(source.get("repository_n_samples") or stat.get("rows", 0) or 0)
            n_with_id = int(stat.get("with_id", 0))
            n_unique = len(ids)
            n_repeated = sum(count > 1 for count in ids.values())
            max_per_person = max(ids.values(), default=0)
            linkage_coverage = n_with_id / n_rows if n_rows else 0.0
            repeated_coverage = sum(count for count in ids.values() if count > 1) / n_rows if n_rows else 0.0

            combined_text = " ".join(
                [
                    source.get("title", ""),
                    source.get("summary", ""),
                    source.get("query_families", ""),
                ]
            )
            bulk = infer_bulk(source.get("gdstype", ""), source.get("title", ""))
            human = source.get("taxon", "").strip().casefold() == "homo sapiens"
            model_fraction = int(stat.get("model_rows", 0)) / n_rows if n_rows else 0.0
            clinical_outcome_signal = bool(OUTCOME_RE.search(combined_text)) or any(
                key in source.get("query_families", "")
                for key in ("treatment_response", "relapse_remission_progression", "toxicity_adverse_event", "vaccine_challenge")
            )
            temporal_signal = int(stat.get("time_rows", 0)) > 0 or "longitudinal" in source.get("query_families", "")
            processed = processed_signal(source.get("gdstype", ""), source.get("supplementary_file_types", ""))

            linked_candidates = candidates.get(accession, [])
            candidate_ids = " | ".join(sorted({x["candidate_id"] for x in linked_candidates}))
            candidate_states = " | ".join(sorted({x["state"] for x in linked_candidates}))
            nonstopped_collision = any(x["state"] != "STOP" for x in linked_candidates)

            if not human:
                status, reason = "AUTO_EXCLUDE", "NON_HUMAN_TAXON"
            elif not bulk:
                status, reason = "AUTO_EXCLUDE", "NOT_BULK_OR_TARGETED_TRANSCRIPTOMICS"
            elif n_rows < 30:
                status, reason = "AUTO_EXCLUDE", "REPOSITORY_ROWS_LT30"
            elif model_fraction >= 0.5 or (MODEL_RE.search(combined_text) and n_unique < 10):
                status, reason = "AUTO_EXCLUDE", "LIKELY_MODEL_SYSTEM_OR_IN_VITRO"
            elif not clinical_outcome_signal:
                status, reason = "AUTO_DEFER", "NO_CLINICAL_OUTCOME_SIGNAL_IN_HARVESTED_METADATA"
            elif n_unique >= 30 and n_repeated >= 10 and linkage_coverage >= 0.40:
                status, reason = "PRIORITY_MANUAL_AUDIT", "WITHIN_STUDY_REPETITION_AND_N_GE30"
            elif n_unique >= 30 and max_per_person == 1 and nonstopped_collision:
                status, reason = "MANUAL_EXTERNAL_STUDY_AUDIT", "N_GE30_WITH_NONSTOPPED_COLLISION_BUT_NO_WITHIN_STUDY_REPETITION"
            elif nonstopped_collision and n_rows >= 60:
                status, reason = "MANUAL_LINKAGE_AUDIT", "COLLISION_MEMBER_WITH_POSSIBLE_UNEXTRACTED_PARTICIPANT_STRUCTURE"
            elif n_repeated >= 5 or temporal_signal:
                status, reason = "MANUAL_LINKAGE_AUDIT", "REPETITION_OR_TEMPORAL_SIGNAL_BUT_AUTOMATED_N_OR_LINKAGE_UNRESOLVED"
            else:
                status, reason = "AUTO_DEFER", "NO_DETERMINISTIC_REPETITION_OR_EXTERNAL_COMPONENT_YET"

            rows.append(
                {
                    "screening_id": f"LEAK-GEO-{accession}",
                    "repository": "GEO",
                    "source_id": accession,
                    "study_group_key": group_key(source),
                    "title": source.get("title", ""),
                    "publication_date": source.get("publication_date", ""),
                    "taxon": source.get("taxon", ""),
                    "gdstype": source.get("gdstype", ""),
                    "query_families": source.get("query_families", ""),
                    "repository_n_rows": n_rows,
                    "processed_data_signal": processed,
                    "pubmed_ids": source.get("pubmed_ids", ""),
                    "bioproject": source.get("bioproject", ""),
                    "candidate_ids": candidate_ids,
                    "candidate_states": candidate_states,
                    "participant_extraction_rules": " | ".join(f"{key}:{value}" for key, value in rules.most_common()),
                    "n_rows_with_participant_id": n_with_id,
                    "n_unique_participants_extracted": n_unique,
                    "n_participants_with_gt1_rows": n_repeated,
                    "max_rows_per_participant": max_per_person,
                    "linkage_coverage": f"{linkage_coverage:.6f}",
                    "repeated_row_coverage": f"{repeated_coverage:.6f}",
                    "time_signal_rows": int(stat.get("time_rows", 0)),
                    "technical_replicate_signal_rows": int(stat.get("replicate_rows", 0)),
                    "outcome_signal_rows": int(stat.get("outcome_rows", 0)),
                    "automated_status": status,
                    "primary_reason": reason,
                    "manual_status": "PENDING" if status.startswith("PRIORITY") or status.startswith("MANUAL") else "NOT_STARTED",
                    "manual_notes": "",
                    "evidence_path": "results/repository_sample_title_registry_geo_2026-08-22.tsv.gz",
                    "screened_on": TODAY,
                }
            )

    priority = {
        "PRIORITY_MANUAL_AUDIT": 0,
        "MANUAL_EXTERNAL_STUDY_AUDIT": 1,
        "MANUAL_LINKAGE_AUDIT": 2,
        "AUTO_DEFER": 3,
        "AUTO_EXCLUDE": 4,
    }
    rows.sort(
        key=lambda x: (
            priority[x["automated_status"]],
            -int(x["n_unique_participants_extracted"]),
            -int(x["n_participants_with_gt1_rows"]),
            x["source_id"],
        )
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)

    counts = Counter(row["automated_status"] for row in rows)
    print(f"wrote {len(rows)} rows to {args.output}")
    for key in priority:
        print(f"{key}\t{counts[key]}")


if __name__ == "__main__":
    main()
