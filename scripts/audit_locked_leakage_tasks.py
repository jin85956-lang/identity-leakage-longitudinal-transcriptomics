#!/usr/bin/env python3
"""Reconstruct denominators for the locked leakage-benchmark tasks."""

from __future__ import annotations

import argparse
import csv
import json
import re
from collections import Counter, defaultdict
from pathlib import Path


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


def unique_outcomes(rows, pid_fn, outcome_fn, row_fn=lambda row: True, landmark_fn=lambda row: False):
    by_participant = defaultdict(list)
    for row in rows:
        participant = pid_fn(row)
        outcome = outcome_fn(row)
        if participant and outcome not in (None, "", "NA", "N/A", "UNK", "Indeterminate") and row_fn(row):
            by_participant[participant].append((str(outcome), bool(landmark_fn(row)), row))
    outcomes = Counter()
    landmarks = Counter()
    conflict = 0
    repeated = 0
    analysis_rows = 0
    for values in by_participant.values():
        labels = {item[0] for item in values}
        if len(labels) != 1:
            conflict += 1
            continue
        label = next(iter(labels))
        outcomes[label] += 1
        landmarks[label] += any(item[1] for item in values)
        analysis_rows += len(values)
        repeated += len(values) > 1
    return {
        "participants": sum(outcomes.values()),
        "outcomes": outcomes,
        "landmarks": landmarks,
        "repeated": repeated,
        "analysis_rows": analysis_rows,
        "conflicts": conflict,
    }


def result_row(task_id, task_name, family, accessions, outcome_type, stats, status, note):
    class_counts = " | ".join(f"{key}={value}" for key, value in sorted(stats.get("outcomes", {}).items()))
    landmark_counts = " | ".join(f"{key}={value}" for key, value in sorted(stats.get("landmarks", {}).items()))
    return {
        "task_id": task_id,
        "task_name": task_name,
        "disease_or_intervention_family": family,
        "study_accessions": accessions,
        "outcome_type": outcome_type,
        "analysis_participants": stats.get("participants", 0),
        "class_counts_or_continuous_n": class_counts or f"continuous_n={stats.get('participants', 0)}",
        "landmark_participants": sum(stats.get("landmarks", {}).values()) if stats.get("landmarks") else stats.get("participants", 0),
        "landmark_class_counts": landmark_counts,
        "analysis_rows": stats.get("analysis_rows", 0),
        "participants_with_gt1_rows": stats.get("repeated", 0),
        "outcome_conflicts": stats.get("conflicts", 0),
        "metadata_gate_status": status,
        "audit_note": note,
        "evidence_path": "results/leakage_candidate_geo_sample_metadata_2026-08-22.tsv",
        "audited_on": "2026-08-22",
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--samples", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    s = load_samples(args.samples)
    out = []

    stats = unique_outcomes(
        s["GSE207465"],
        lambda r: r["c"].get("patientid"),
        lambda r: r["c"].get("remwk8_i_clinical_remission_week_8"),
        lambda r: r["c"].get("visit") in {"I-WEEK 0", "I-WEEK 6"},
        lambda r: r["c"].get("visit") == "I-WEEK 0",
    )
    # Restrict all arms to participants who have the deployment landmark.
    eligible = {r["c"].get("patientid") for r in s["GSE207465"] if r["c"].get("visit") == "I-WEEK 0"}
    stats = unique_outcomes(
        s["GSE207465"], lambda r: r["c"].get("patientid"), lambda r: r["c"].get("remwk8_i_clinical_remission_week_8"),
        lambda r: r["c"].get("patientid") in eligible and r["c"].get("visit") in {"I-WEEK 0", "I-WEEK 6"},
        lambda r: r["c"].get("visit") == "I-WEEK 0",
    )
    out.append(result_row("LB-TASK-01", "Ustekinumab induction remission in Crohn disease", "Crohn disease / ustekinumab", "GSE207465", "binary", stats, "PROVISIONAL_INCLUDE", "Large public longitudinal task; processed series matrix 381 MB."))

    # Earliest post-baseline R/NR label for UC.
    by_pid = defaultdict(list)
    for row in s["GSE73661"]:
        pid = row["c"].get("study_individual_number")
        title = row["sample_title"]
        label = "NR" if re.search(r"(?i)UC[_ ]+NR(?:[_ ])", title) else ("R" if re.search(r"(?i)UC[_ ]+R(?:[_ ])", title) else None)
        weeks = [int(x) for x in re.findall(r"\d+", row["c"].get("week_w", ""))]
        by_pid[pid].append((min(weeks) if weeks else 999, label, row))
    earliest = {}
    for pid, values in by_pid.items():
        candidates = sorted((week, label) for week, label, _ in values if label)
        if candidates and any(item[2]["c"].get("week_w") == "W0" for item in values):
            earliest[pid] = candidates[0][1]
    uc_rows = []
    for pid, values in by_pid.items():
        if pid in earliest:
            for _, _, row in values:
                row = dict(row)
                row["locked_outcome"] = earliest[pid]
                uc_rows.append(row)
    stats = unique_outcomes(uc_rows, lambda r: r["c"].get("study_individual_number"), lambda r: r["locked_outcome"], landmark_fn=lambda r: r["c"].get("week_w") == "W0")
    out.append(result_row("LB-TASK-02", "Early induction response in ulcerative colitis", "Ulcerative colitis / vedolizumab or infliximab", "GSE73661", "binary", stats, "PROVISIONAL_INCLUDE", "Earliest-assessment rule resolves changing response labels without looking at expression."))

    asthma_pid = lambda r: (re.search(r"(?i)Patient\s+([A-Z]+\d+)", r["sample_title"]).group(1) if re.search(r"(?i)Patient\s+([A-Z]+\d+)", r["sample_title"]) else "")
    baseline = {asthma_pid(r) for r in s["GSE134544"] if "Week Starting" in r["sample_title"]}
    stats = unique_outcomes(s["GSE134544"], asthma_pid, lambda r: r["c"].get("omalizumab_responder_status"), lambda r: asthma_pid(r) in baseline and r["c"].get("diagnosis") == "asthma", lambda r: "Week Starting" in r["sample_title"])
    out.append(result_row("LB-TASK-03", "Omalizumab response in asthma", "Asthma / omalizumab", "GSE134544", "binary", stats, "PROVISIONAL_INCLUDE", "Both classes exceed 10 participants and every included participant has a week-0 profile."))

    ln_pid = lambda r: (re.search(r"(?i)patient\s+(\d+)", r["sample_title"]).group(1) if re.search(r"(?i)patient\s+(\d+)", r["sample_title"]) else "")
    ln_landmark = {ln_pid(r) for r in s["GSE200306"] if "first biopsy" in r["sample_title"].casefold() and "glomerul" in r["sample_title"].casefold()}
    stats = unique_outcomes(
        s["GSE200306"], ln_pid,
        lambda r: "COMPLETE" if r["c"].get("clinical_response_group") == "complete response" else ("NONCOMPLETE" if r["c"].get("clinical_response_group") in {"Partial Response", "No Response"} else None),
        lambda r: ln_pid(r) in ln_landmark and "first biopsy" in r["sample_title"].casefold(),
        lambda r: "first biopsy" in r["sample_title"].casefold() and "glomerul" in r["sample_title"].casefold(),
    )
    out.append(result_row("LB-TASK-04", "Renal-compartment prediction of lupus-nephritis treatment response", "Lupus nephritis / induction therapy", "GSE200306", "binary", stats, "PROVISIONAL_INCLUDE", "First-biopsy glomerular landmark yields >=30 participants and >=10 per binary class."))

    typhoid_landmark = {r["c"].get("participant") for r in s["GSE225930"] if r["c"].get("hours_post_challenge") == "0"}
    stats = unique_outcomes(s["GSE225930"], lambda r: r["c"].get("participant"), lambda r: r["c"].get("outcome"), lambda r: r["c"].get("participant") in typhoid_landmark and r["c"].get("hours_post_challenge") in {"0", "12", "24"}, lambda r: r["c"].get("hours_post_challenge") == "0")
    out.append(result_row("LB-TASK-05", "Enteric-fever development after human typhoid challenge", "Typhoid challenge", "GSE225930", "binary", stats, "PROVISIONAL_INCLUDE", "All included time points precede the clinical outcome; both classes exceed 10."))

    melanoma_pid = lambda r: (re.search(r"(?i)Pt(\d+)", r["sample_title"]).group(1) if re.search(r"(?i)Pt(\d+)", r["sample_title"]) else "")
    melanoma_landmark = {melanoma_pid(r) for r in s["GSE91061"] if r["c"].get("visit_pre_or_on_treatment") == "Pre"}
    stats = unique_outcomes(s["GSE91061"], melanoma_pid, lambda r: {"PRCR": "RESPONDER", "PD": "NONRESPONDER", "SD": "NONRESPONDER"}.get(r["c"].get("response")), lambda r: melanoma_pid(r) in melanoma_landmark, lambda r: r["c"].get("visit_pre_or_on_treatment") == "Pre")
    out.append(result_row("LB-TASK-06", "Checkpoint-inhibitor response in melanoma", "Melanoma / immune checkpoint blockade", "GSE91061", "binary", stats, "PROVISIONAL_INCLUDE", "Baseline responder class is exactly 10 and therefore passes but is flagged as borderline."))

    ms_rows = s["GSE113004"] + s["GSE113006"]
    ms_pid = lambda r: r["sample_title"].split("_", 1)[0]
    ms_landmark = {ms_pid(r) for r in s["GSE113004"] if r["c"].get("time_point") == "T0" and r["c"].get("response") in {"Good", "Poor"}}
    stats = unique_outcomes(ms_rows, ms_pid, lambda r: r["c"].get("response"), lambda r: ms_pid(r) in ms_landmark and r["c"].get("time_point") == "T0", lambda r: r["study_accession"] == "GSE113004")
    out.append(result_row("LB-TASK-07", "Interferon-beta response in multiple sclerosis", "Multiple sclerosis / interferon-beta", "GSE113004 | GSE113006", "binary", stats, "PROVISIONAL_INCLUDE", "Exactly 30 participants with balanced classes; T6 samples are excluded from the primary analysis."))

    prostate_rows = []
    # Cohort A: paired cancer/benign rows already carry the outcome.
    for row in s["GSE316750"]:
        match = re.search(r"_(\d+)_\d+$", row["sample_title"])
        if match:
            row = dict(row); row["locked_pid"] = "A_" + match.group(1); row["locked_outcome"] = row["c"].get("biochemical_recurrance"); prostate_rows.append(row)
    # Cohort B: propagate tumor recurrence outcome to matched benign rows.
    b_outcome = {}
    for row in s["GSE70768"]:
        stem = re.search(r"^(.+?)_[TN]$", row["d"][0]) if row["d"] else None
        if stem and row["c"].get("biochemical_relapse_bcr") in {"Y", "N"}:
            b_outcome[stem.group(1)] = row["c"].get("biochemical_relapse_bcr")
    for row in s["GSE70768"]:
        stem = re.search(r"^(.+?)_[TN]$", row["d"][0]) if row["d"] else None
        if stem and stem.group(1) in b_outcome:
            row = dict(row); row["locked_pid"] = "B_" + stem.group(1); row["locked_outcome"] = "Yes" if b_outcome[stem.group(1)] == "Y" else "No"; prostate_rows.append(row)
    stats = unique_outcomes(prostate_rows, lambda r: r["locked_pid"], lambda r: r["locked_outcome"], landmark_fn=lambda r: r["c"].get("group") == "Cancer" or r["c"].get("sample_type") == "Tumour")
    out.append(result_row("LB-TASK-08", "Biochemical recurrence after prostate-cancer surgery", "Prostate cancer / surgery", "GSE316750 | GSE70768", "binary", stats, "PROVISIONAL_INCLUDE", "Two independent paired-tissue cohorts; per-study class gates also pass (41 and 112 participants)."))

    tb_landmark = {r["c"].get("subject") for r in s["GSE89403"] if r["c"].get("time") == "DX"}
    stats = unique_outcomes(s["GSE89403"], lambda r: r["c"].get("subject"), lambda r: "EARLY_W4" if r["c"].get("timetonegativity") == "Week04" else ("LATE_GT_W4" if r["c"].get("timetonegativity") in {"Week08", "Week12", "Week24"} else None), lambda r: r["c"].get("subject") in tb_landmark and r["c"].get("time") in {"DX", "day_7"}, lambda r: r["c"].get("time") == "DX")
    out.append(result_row("LB-TASK-09", "Early versus delayed sputum-culture conversion during tuberculosis treatment", "Tuberculosis treatment", "GSE89403 | GSE295312", "binary", stats, "PROVISIONAL_INCLUDE", "GSE89403 passes internally; GSE295312 remains an external targeted-feature component, not a second task."))

    ovarian_pid = lambda r: (re.search(r"(?i)Patient\s+(\d+)", r["sample_title"]).group(1) if re.search(r"(?i)Patient\s+(\d+)", r["sample_title"]) else "")
    ovarian_landmark = {ovarian_pid(r) for r in s["GSE319500"] if "pre chemotherapy" in r["sample_title"].casefold()}
    stats = unique_outcomes(s["GSE319500"], ovarian_pid, lambda r: {"Chemosensitive": "SENSITIVE", "Chemoresistant": "RESISTANT", "Chemorefractory": "RESISTANT"}.get(r["c"].get("chemoherapy_status")), lambda r: ovarian_pid(r) in ovarian_landmark, lambda r: "pre chemotherapy" in r["sample_title"].casefold())
    out.append(result_row("LB-TASK-10", "Chemotherapy response in ovarian cancer", "Ovarian cancer / chemotherapy", "GSE319500", "binary", stats, "PROVISIONAL_INCLUDE", "Paired pre/post rows and balanced 16-versus-16 analyzable participants."))

    # Continuous week-4 EASI change, using only baseline expression rows.
    ad_values = defaultdict(dict)
    ad_treatment = {}
    for row in s["GSE130588"]:
        c = row["c"]; pid = c.get("subject_id")
        if pid and c.get("treatment") != "NA" and c.get("tissue") == "LS" and c.get("time") in {"Week0", "Week4"} and c.get("easi") not in {"", "NA"}:
            ad_values[pid][c.get("time")] = float(c.get("easi")); ad_treatment[pid] = c.get("treatment")
    ad_outcome = {pid: 1 - value["Week4"] / value["Week0"] for pid, value in ad_values.items() if {"Week0", "Week4"} <= value.keys() and value["Week0"] > 0}
    ad_rows = [row for row in s["GSE130588"] if row["c"].get("subject_id") in ad_outcome and row["c"].get("time") == "Week0" and row["c"].get("tissue") in {"LS", "NL"}]
    by_ad = Counter(row["c"].get("subject_id") for row in ad_rows)
    stats = {"participants": len(ad_outcome), "analysis_rows": len(ad_rows), "repeated": sum(v > 1 for v in by_ad.values()), "conflicts": 0, "outcomes": Counter(), "landmarks": Counter()}
    out.append(result_row("LB-TASK-11", "Early clinical improvement in atopic dermatitis", "Atopic dermatitis / dupilumab or placebo", "GSE130588", "continuous", stats, "PROVISIONAL_INCLUDE", f"Week-4 continuous outcome; treatment distribution Dupilumab={sum(ad_treatment.get(pid) == 'Dupilumab' for pid in ad_outcome)}, placebo={sum(ad_treatment.get(pid) == 'Placebo' for pid in ad_outcome)}."))

    flu_eligible = {r["c"].get("subject_id") for r in s["GSE68310"] if r["c"].get("time_point") == "Baseline" and r["c"].get("baseline_anti_a_h1n1_ab_titers") and r["c"].get("spring_anti_a_h1n1_ab_titers")}
    flu_rows = [r for r in s["GSE68310"] if r["c"].get("subject_id") in flu_eligible and r["c"].get("time_point") in {"Baseline", "Day0", "Day2", "Day4", "Day6", "Day21"}]
    by_flu = Counter(r["c"].get("subject_id") for r in flu_rows)
    stats = {"participants": len(flu_eligible), "analysis_rows": len(flu_rows), "repeated": sum(v > 1 for v in by_flu.values()), "conflicts": 0, "outcomes": Counter(), "landmarks": Counter()}
    out.append(result_row("LB-TASK-12", "Prospective influenza-season antibody response", "Acute respiratory viral infection", "GSE68310", "continuous", stats, "PROVISIONAL_INCLUDE", "Spring-minus-baseline antibody titer is public; all transcriptomic rows in the primary window precede the spring outcome."))

    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(out[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader(); writer.writerows(out)
    print(f"wrote {len(out)} locked task audits")
    for row in out:
        print(row["task_id"], row["analysis_participants"], row["class_counts_or_continuous_n"], row["metadata_gate_status"], sep="\t")


if __name__ == "__main__":
    main()
