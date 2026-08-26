#!/usr/bin/env python3
"""Build expression-linkable manifests for the 12 locked benchmark tasks.

The script implements only metadata-locked rules. It never reads expression values.
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import re
from collections import Counter, defaultdict
from pathlib import Path


LOCK_DATE = "2026-08-22"


def first(value):
    return value[0] if isinstance(value, list) and value else ""


def load_samples(path: Path):
    by_study = defaultdict(list)
    with path.open(encoding="utf-8", newline="") as handle:
        for row in csv.DictReader(handle, delimiter="\t"):
            row["c"] = {key: first(value) for key, value in json.loads(row["characteristics_json"]).items()}
            row["d"] = json.loads(row["descriptions_json"])
            by_study[row["study_accession"]].append(row)
    return by_study


def to_float(value):
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    return number if math.isfinite(number) else None


def bracket_code(title):
    match = re.search(r"\[([^\]]+)\]", title)
    return match.group(1).strip() if match else ""


def sample_row(
    task_id,
    row,
    participant_id,
    outcome,
    landmark,
    matrix_column=None,
    matrix_file=None,
    biological_sample_id=None,
    include_primary=True,
    technical_source_rows=1,
    source_accessions=None,
):
    matrix_column = matrix_column or row["sample_accession"]
    sample_id = f"{row['study_accession']}:{matrix_column}"
    return {
        "task_id": task_id,
        "sample_id": sample_id,
        "sample_accession": row["sample_accession"],
        "source_accessions": source_accessions or row["sample_accession"],
        "sample_title": row["sample_title"],
        "participant_id": str(participant_id),
        "biological_sample_id": biological_sample_id or sample_id,
        "study_id": row["study_accession"],
        "outcome": outcome,
        "landmark": "TRUE" if landmark else "FALSE",
        "include_primary": "TRUE" if include_primary else "FALSE",
        "matrix_file": matrix_file or f"{row['study_accession']}_series_matrix.txt.gz",
        "matrix_column": matrix_column,
        "technical_source_rows": technical_source_rows,
        "lock_date": LOCK_DATE,
    }


def build_manifests(samples):
    output = defaultdict(list)

    # LB-TASK-01: Crohn disease / ustekinumab.
    rows = samples["GSE207465"]
    eligible = {r["c"].get("patientid") for r in rows if r["c"].get("visit") == "I-WEEK 0"}
    for row in rows:
        c = row["c"]
        if c.get("patientid") not in eligible or c.get("visit") not in {"I-WEEK 0", "I-WEEK 6"}:
            continue
        outcome = {"N": 0, "Y": 1}.get(c.get("remwk8_i_clinical_remission_week_8"))
        if outcome is not None:
            output["LB-TASK-01"].append(sample_row("LB-TASK-01", row, c["patientid"], outcome, c.get("visit") == "I-WEEK 0"))

    # LB-TASK-02: earliest observed post-baseline UC response label.
    rows = samples["GSE73661"]
    by_pid = defaultdict(list)
    for row in rows:
        c = row["c"]
        pid = c.get("study_individual_number")
        label = 0 if re.search(r"(?i)UC[_ ]+NR(?:[_ ])", row["sample_title"]) else (1 if re.search(r"(?i)UC[_ ]+R(?:[_ ])", row["sample_title"]) else None)
        weeks = [int(value) for value in re.findall(r"\d+", c.get("week_w", ""))]
        by_pid[pid].append((min(weeks) if weeks else 999, label, row))
    earliest = {}
    for pid, values in by_pid.items():
        candidates = sorted((week, label) for week, label, _ in values if label is not None)
        if candidates and any(item[2]["c"].get("week_w") == "W0" for item in values):
            earliest[pid] = candidates[0][1]
    for pid, values in by_pid.items():
        if pid in earliest:
            for _, _, row in values:
                output["LB-TASK-02"].append(sample_row("LB-TASK-02", row, pid, earliest[pid], row["c"].get("week_w") == "W0"))

    # LB-TASK-03: asthma / omalizumab.
    rows = samples["GSE134544"]
    pid_fn = lambda r: (re.search(r"(?i)Patient\s+([A-Z]+\d+)", r["sample_title"]).group(1) if re.search(r"(?i)Patient\s+([A-Z]+\d+)", r["sample_title"]) else "")
    eligible = {pid_fn(r) for r in rows if "Week Starting" in r["sample_title"]}
    for row in rows:
        pid = pid_fn(row)
        outcome = {"Non-responder": 0, "Responder": 1}.get(row["c"].get("omalizumab_responder_status"))
        if pid in eligible and row["c"].get("diagnosis") == "asthma" and outcome is not None:
            output["LB-TASK-03"].append(sample_row("LB-TASK-03", row, pid, outcome, "Week Starting" in row["sample_title"]))

    # LB-TASK-04: lupus nephritis, first biopsy only.
    rows = samples["GSE200306"]
    pid_fn = lambda r: (re.search(r"(?i)patient\s+(\d+)", r["sample_title"]).group(1) if re.search(r"(?i)patient\s+(\d+)", r["sample_title"]) else "")
    eligible = {pid_fn(r) for r in rows if "first biopsy" in r["sample_title"].casefold() and "glomerul" in r["sample_title"].casefold()}
    for row in rows:
        title = row["sample_title"]
        pid = pid_fn(row)
        response = row["c"].get("clinical_response_group")
        outcome = 1 if response == "complete response" else (0 if response in {"Partial Response", "No Response"} else None)
        if pid in eligible and "first biopsy" in title.casefold() and outcome is not None:
            is_glom = "glomerul" in title.casefold()
            filename = "GSE200306_normalized_Glom_expression_data.txt.gz" if is_glom else "GSE200306_normalized_TI_expression_Data.txt.gz"
            output["LB-TASK-04"].append(sample_row("LB-TASK-04", row, pid, outcome, is_glom, bracket_code(title), filename))

    # LB-TASK-05: typhoid challenge, all prespecified pre-outcome rows.
    rows = samples["GSE225930"]
    eligible = {r["c"].get("participant") for r in rows if r["c"].get("hours_post_challenge") == "0"}
    for row in rows:
        c = row["c"]
        outcome = {"Remained healthy": 0, "Developed enteric fever": 1}.get(c.get("outcome"))
        if c.get("participant") in eligible and c.get("hours_post_challenge") in {"0", "12", "24"} and outcome is not None:
            matrix_column = f"{int(c['participant']):03d}_{c['hours_post_challenge']}_{c['batch']}"
            output["LB-TASK-05"].append(sample_row("LB-TASK-05", row, c["participant"], outcome, c.get("hours_post_challenge") == "0", matrix_column, "GSE225930_normalized.txt.gz"))

    # LB-TASK-06: melanoma immune-checkpoint blockade.
    rows = samples["GSE91061"]
    pid_fn = lambda r: (re.search(r"(?i)Pt(\d+)", r["sample_title"]).group(1) if re.search(r"(?i)Pt(\d+)", r["sample_title"]) else "")
    eligible = {pid_fn(r) for r in rows if r["c"].get("visit_pre_or_on_treatment") == "Pre"}
    for row in rows:
        pid = pid_fn(row)
        outcome = {"PD": 0, "SD": 0, "PRCR": 1}.get(row["c"].get("response"))
        if pid in eligible and outcome is not None:
            output["LB-TASK-06"].append(sample_row("LB-TASK-06", row, pid, outcome, row["c"].get("visit_pre_or_on_treatment") == "Pre", row["sample_title"], "GSE91061_BMS038109Sample.hg19KnownGene.raw.csv.gz"))

    # LB-TASK-07: paired pre-injection / 12-hour post-injection MS studies.
    rows = samples["GSE113004"] + samples["GSE113006"]
    pid_fn = lambda r: r["sample_title"].split("_", 1)[0]
    eligible = {pid_fn(r) for r in samples["GSE113004"] if r["c"].get("time_point") == "T0" and r["c"].get("response") in {"Good", "Poor"}}
    for row in rows:
        pid = pid_fn(row)
        outcome = {"Poor": 0, "Good": 1}.get(row["c"].get("response"))
        if pid in eligible and row["c"].get("time_point") == "T0" and outcome is not None:
            output["LB-TASK-07"].append(sample_row("LB-TASK-07", row, pid, outcome, row["study_accession"] == "GSE113004"))

    # LB-TASK-08: two paired-tissue prostate cohorts.
    for row in samples["GSE316750"]:
        match = re.search(r"_(\d+)_\d+$", row["sample_title"])
        outcome = {"No": 0, "Yes": 1}.get(row["c"].get("biochemical_recurrance"))
        if match and outcome is not None:
            matrix_column = re.sub(r"^(?:Cancer|Benign)_", "", row["sample_title"])
            output["LB-TASK-08"].append(sample_row("LB-TASK-08", row, "A_" + match.group(1), outcome, row["c"].get("group") == "Cancer", matrix_column, "GSE316750_RawData_XLSX.xlsx"))
    b_outcome = {}
    for row in samples["GSE70768"]:
        match = re.search(r"^(.+?)_[TN]$", first(row["d"]))
        if match and row["c"].get("biochemical_relapse_bcr") in {"Y", "N"}:
            b_outcome[match.group(1)] = 1 if row["c"].get("biochemical_relapse_bcr") == "Y" else 0
    for row in samples["GSE70768"]:
        match = re.search(r"^(.+?)_[TN]$", first(row["d"]))
        if match and match.group(1) in b_outcome:
            output["LB-TASK-08"].append(sample_row("LB-TASK-08", row, "B_" + match.group(1), b_outcome[match.group(1)], row["c"].get("sample_type") == "Tumour"))

    # LB-TASK-09: aggregate the two sequencing lanes already represented by one count column.
    rows = samples["GSE89403"]
    eligible = {r["c"].get("subject") for r in rows if r["c"].get("time") == "DX"}
    grouped = defaultdict(list)
    for row in rows:
        c = row["c"]
        if c.get("subject") in eligible and c.get("time") in {"DX", "day_7"}:
            grouped[c.get("sample_code")].append(row)
    for sample_code, lane_rows in sorted(grouped.items()):
        row = lane_rows[0]
        c = row["c"]
        outcome = 1 if c.get("timetonegativity") == "Week04" else (0 if c.get("timetonegativity") in {"Week08", "Week12", "Week24"} else None)
        if outcome is not None:
            accessions = ";".join(sorted(r["sample_accession"] for r in lane_rows))
            output["LB-TASK-09"].append(sample_row("LB-TASK-09", row, c["subject"], outcome, c.get("time") == "DX", sample_code, "GSE89403_rawCounts_GeneNames_AllSamples.csv.gz", technical_source_rows=len(lane_rows), source_accessions=accessions))

    # LB-TASK-10: ovarian chemotherapy response.
    rows = samples["GSE319500"]
    pid_fn = lambda r: (re.search(r"(?i)Patient\s+(\d+)", r["sample_title"]).group(1) if re.search(r"(?i)Patient\s+(\d+)", r["sample_title"]) else "")
    eligible = {pid_fn(r) for r in rows if "pre chemotherapy" in r["sample_title"].casefold()}
    for row in rows:
        pid = pid_fn(row)
        outcome = {"Chemoresistant": 0, "Chemorefractory": 0, "Chemosensitive": 1}.get(row["c"].get("chemoherapy_status"))
        is_pre = "pre chemotherapy" in row["sample_title"].casefold()
        is_post = "post chemotherapy" in row["sample_title"].casefold()
        if pid in eligible and outcome is not None and (is_pre or is_post):
            matrix_column = f"Patient {pid} {'Pre' if is_pre else 'Post'}"
            output["LB-TASK-10"].append(sample_row("LB-TASK-10", row, pid, outcome, is_pre, matrix_column, "GSE319500_Normalized_signal_intensities.txt.gz"))

    # LB-TASK-11: continuous proportional EASI improvement at week 4.
    rows = samples["GSE130588"]
    values = defaultdict(dict)
    for row in rows:
        c = row["c"]
        if c.get("subject_id") and c.get("treatment") != "NA" and c.get("tissue") == "LS" and c.get("time") in {"Week0", "Week4"}:
            value = to_float(c.get("easi"))
            if value is not None:
                values[c["subject_id"]][c["time"]] = value
    outcome_by_pid = {pid: 1 - value["Week4"] / value["Week0"] for pid, value in values.items() if {"Week0", "Week4"} <= value.keys() and value["Week0"] > 0}
    for row in rows:
        c = row["c"]
        pid = c.get("subject_id")
        if pid in outcome_by_pid and c.get("time") == "Week0" and c.get("tissue") in {"LS", "NL"}:
            output["LB-TASK-11"].append(sample_row("LB-TASK-11", row, pid, outcome_by_pid[pid], c.get("tissue") == "LS"))

    # LB-TASK-12: spring-minus-baseline H1N1 antibody response.
    rows = samples["GSE68310"]
    eligible = {}
    for row in rows:
        c = row["c"]
        baseline = to_float(c.get("baseline_anti_a_h1n1_ab_titers"))
        spring = to_float(c.get("spring_anti_a_h1n1_ab_titers"))
        if c.get("time_point") == "Baseline" and baseline is not None and spring is not None:
            eligible[c.get("subject_id")] = spring - baseline
    allowed = {"Baseline", "Day0", "Day2", "Day4", "Day6", "Day21"}
    for row in rows:
        c = row["c"]
        pid = c.get("subject_id")
        if pid in eligible and c.get("time_point") in allowed:
            output["LB-TASK-12"].append(sample_row("LB-TASK-12", row, pid, eligible[pid], c.get("time_point") == "Baseline"))

    return output


def validate_and_write(manifests, output_dir: Path, summary_path: Path):
    output_dir.mkdir(parents=True, exist_ok=True)
    fields = [
        "task_id", "sample_id", "sample_accession", "source_accessions", "sample_title",
        "participant_id", "biological_sample_id", "study_id", "outcome", "landmark",
        "include_primary", "matrix_file", "matrix_column", "technical_source_rows", "lock_date",
    ]
    summary = []
    for task_id in sorted(manifests):
        rows = manifests[task_id]
        if not rows:
            raise RuntimeError(f"{task_id} has no rows")
        if len({row["sample_id"] for row in rows}) != len(rows):
            raise RuntimeError(f"{task_id} has duplicate sample_id values")
        participant_outcomes = defaultdict(set)
        landmarks = Counter()
        for row in rows:
            participant_outcomes[row["participant_id"]].add(str(row["outcome"]))
            if row["landmark"] == "TRUE":
                landmarks[row["participant_id"]] += 1
        conflicts = sum(len(values) != 1 for values in participant_outcomes.values())
        duplicate_landmarks = sum(count != 1 for count in landmarks.values()) + sum(pid not in landmarks for pid in participant_outcomes)
        if conflicts or duplicate_landmarks:
            raise RuntimeError(f"{task_id}: outcome_conflicts={conflicts}; participants_without_exactly_one_landmark={duplicate_landmarks}")
        path = output_dir / f"{task_id}_manifest_locked_2026-08-22.tsv"
        with path.open("w", encoding="utf-8", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=fields, delimiter="\t", lineterminator="\n")
            writer.writeheader()
            writer.writerows(rows)
        outcomes = Counter(str(row["outcome"]) for row in {row["participant_id"]: row for row in rows}.values())
        summary.append({
            "task_id": task_id,
            "analysis_rows_after_technical_aggregation": len(rows),
            "source_metadata_rows": sum(int(row["technical_source_rows"]) for row in rows),
            "participants": len(participant_outcomes),
            "landmark_rows": sum(row["landmark"] == "TRUE" for row in rows),
            "outcome_counts": " | ".join(f"{key}={value}" for key, value in sorted(outcomes.items())),
            "outcome_conflicts": conflicts,
            "participants_without_exactly_one_landmark": duplicate_landmarks,
            "status": "PASS",
        })
    with summary_path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(summary[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(summary)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--samples", required=True, type=Path)
    parser.add_argument("--output-dir", required=True, type=Path)
    parser.add_argument("--summary", required=True, type=Path)
    args = parser.parse_args()
    manifests = build_manifests(load_samples(args.samples))
    if set(manifests) != {f"LB-TASK-{number:02d}" for number in range(1, 13)}:
        raise RuntimeError(f"Expected 12 tasks, found {sorted(manifests)}")
    validate_and_write(manifests, args.output_dir, args.summary)
    print(f"wrote {len(manifests)} locked task manifests")


if __name__ == "__main__":
    main()
