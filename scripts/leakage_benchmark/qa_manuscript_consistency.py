#!/usr/bin/env python3
"""Deterministic cross-file QA for the leakage benchmark manuscript package."""

from __future__ import annotations

import csv
import re
import sys
from pathlib import Path


TOLERANCE = 1e-12


def read_tsv(path: Path) -> list[dict[str, str]]:
    with path.open("r", encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle, delimiter="\t"))


def write_tsv(path: Path, rows: list[dict[str, str]]) -> None:
    if not rows:
        raise ValueError("cannot write empty QA table")
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def as_float(value: str) -> float:
    return float(value)


def close(left: str, right: str) -> bool:
    return abs(as_float(left) - as_float(right)) <= TOLERANCE


def main() -> int:
    if len(sys.argv) != 2:
        raise SystemExit("Usage: qa_manuscript_consistency.py PROJECT_DIR")
    project = Path(sys.argv[1]).resolve()
    manuscript = project / "manuscript"
    output = project / "results" / "manuscript_qa"
    output.mkdir(parents=True, exist_ok=True)

    full_path = manuscript / "draft" / "FULL_MAIN_MANUSCRIPT_DRAFT_2026-08-24.md"
    result_path = manuscript / "draft" / "RESULTS_DRAFT_2026-08-24.md"
    reference_path = manuscript / "references" / "REFERENCES_CORE_DRAFT.md"
    caption_path = manuscript / "FIGURE_CAPTIONS_DRAFT_2026-08-24.md"
    supplement_path = manuscript / "SUPPLEMENTARY_METHODS_DRAFT_2026-08-25.md"
    full_text = full_path.read_text(encoding="utf-8")
    result_text = result_path.read_text(encoding="utf-8")
    reference_text = reference_path.read_text(encoding="utf-8")
    caption_text = caption_path.read_text(encoding="utf-8")
    supplement_text = supplement_path.read_text(encoding="utf-8")

    checks: list[dict[str, str]] = []

    def add(check: str, passed: bool, observed: object, expected: object, detail: str = "") -> None:
        checks.append({
            "check": check,
            "observed": str(observed),
            "expected": str(expected),
            "status": "PASS" if passed else "FAIL",
            "detail": detail,
        })

    citation_keys = set(re.findall(r"@([A-Za-z0-9_]+)", full_text))
    reference_keys = set(re.findall(r"\[@([A-Za-z0-9_]+)\]", reference_text))
    missing_citations = sorted(citation_keys - reference_keys)
    unused_references = sorted(reference_keys - citation_keys)
    add("citation_keys_resolve", not missing_citations, len(missing_citations), 0, " | ".join(missing_citations))
    add("core_references_are_cited", not unused_references, len(unused_references), 0, " | ".join(unused_references))

    expected_main_figures = [f"Figure {index}" for index in range(1, 7)]
    expected_supplementary_figures = [f"Supplementary Figure S{index}" for index in range(1, 9)]
    missing_caption_labels = [
        label for label in expected_main_figures + expected_supplementary_figures
        if label not in caption_text
    ]
    add("all_figure_captions_present", not missing_caption_labels, len(missing_caption_labels), 0, " | ".join(missing_caption_labels))

    missing_main_figure_refs = [label for label in expected_main_figures if label not in result_text]
    add("all_main_figures_cited_in_results", not missing_main_figure_refs, len(missing_main_figure_refs), 0, " | ".join(missing_main_figure_refs))
    add("both_main_tables_cited", "Table 1" in result_text and "Table 2" in result_text, "Table 1" in result_text and "Table 2" in result_text, True)

    expected_assets = [
        "FIGURE_1_WORKFLOW_TASKS_VALIDATION",
        "FIGURE_2_PRIMARY_EFFECT_FOREST",
        "FIGURE_3_FAILURE_LOCALIZATION",
        "FIGURE_4_VALIDATION_ARM_PERFORMANCE",
        "FIGURE_5_IDENTITY_MECHANISM",
        "FIGURE_6_PROSTATE_STUDY_TRANSPORT",
        "FIGURE_S1_TASK_STRUCTURE",
        "FIGURE_S2_REPETITION_DISTRIBUTIONS",
        "FIGURE_S3_SECONDARY_METRICS",
        "FIGURE_S4_FEATURE_CAP_CURVES",
        "FIGURE_S5_MODEL_FAMILY_SENSITIVITY",
        "FIGURE_S6_IDENTITY_CONTRASTS_ALL_TASKS",
        "FIGURE_S7_FINGERPRINT_AUDIT",
        "FIGURE_S8_LANDMARK_PERFORMANCE",
    ]
    missing_asset_files: list[str] = []
    for stem in expected_assets:
        for suffix in (".png", ".svg"):
            path = manuscript / "figures" / f"{stem}{suffix}"
            if not path.exists() or path.stat().st_size == 0:
                missing_asset_files.append(path.name)
    add("all_main_and_supplementary_figure_pairs_exist", not missing_asset_files, len(missing_asset_files), 0, " | ".join(missing_asset_files))

    facts = {row["task_id"]: row for row in read_tsv(manuscript / "facts" / "locked_task_characteristics_and_primary_effects.tsv")}
    table1 = {row["task_id"]: row for row in read_tsv(manuscript / "tables" / "TABLE_1_TASK_CHARACTERISTICS.tsv")}
    table2 = {row["task_id"]: row for row in read_tsv(manuscript / "tables" / "TABLE_2_PRIMARY_EFFECTS.tsv")}
    figure1 = {row["task_id"]: row for row in read_tsv(manuscript / "figures" / "source_data" / "FIGURE_1_SOURCE_DATA.tsv")}
    figure2 = {row["task_id"]: row for row in read_tsv(manuscript / "figures" / "source_data" / "FIGURE_2_SOURCE_DATA.tsv")}

    task_sets_match = set(facts) == set(table1) == set(table2) == set(figure1) == set(figure2)
    add("task_sets_match_across_facts_tables_figures", task_sets_match, len(set(facts)), 12)

    table1_mismatches: list[str] = []
    table2_mismatches: list[str] = []
    figure_mismatches: list[str] = []
    if task_sets_match:
        for task_id, fact in facts.items():
            if any([
                table1[task_id]["participants"] != fact["participants"],
                table1[task_id]["included_rows"] != fact["included_rows"],
                table1[task_id]["outcome_type"] != fact["outcome_type"],
                table1[task_id]["outcome"] != fact["outcome_definition"],
                table1[task_id]["accessions"] != fact["study_accessions"],
            ]):
                table1_mismatches.append(task_id)
            for table_field, fact_field in (
                ("row_global", "row_global"),
                ("participant_nested", "participant_nested"),
                ("apparent_optimism", "apparent_optimism"),
                ("ci_low", "apparent_optimism_ci_low"),
                ("ci_high", "apparent_optimism_ci_high"),
                ("positive_probability", "probability_optimism_positive"),
            ):
                if not close(table2[task_id][table_field], fact[fact_field]):
                    table2_mismatches.append(f"{task_id}:{table_field}")
            for figure_row, mappings in (
                (figure1[task_id], (("participants", "participants"), ("included_rows", "included_rows"))),
                (figure2[task_id], (
                    ("apparent_optimism", "apparent_optimism"),
                    ("apparent_optimism_ci_low", "apparent_optimism_ci_low"),
                    ("apparent_optimism_ci_high", "apparent_optimism_ci_high"),
                )),
            ):
                for figure_field, fact_field in mappings:
                    if not close(figure_row[figure_field], fact[fact_field]):
                        figure_mismatches.append(f"{task_id}:{figure_field}")

    add("table_1_matches_locked_facts", not table1_mismatches, len(table1_mismatches), 0, " | ".join(table1_mismatches))
    add("table_2_matches_locked_facts", not table2_mismatches, len(table2_mismatches), 0, " | ".join(table2_mismatches))
    add("figure_1_and_2_source_data_match_locked_facts", not figure_mismatches, len(figure_mismatches), 0, " | ".join(figure_mismatches))

    meta = read_tsv(project / "results" / "formal_benchmark_20x" / "participant_and_task_bootstrap_meta_summary.tsv")[0]
    random_effects = read_tsv(project / "results" / "formal_benchmark_20x" / "random_effects_meta_analysis.tsv")
    expected_text_values = [
        f"{as_float(meta['point_estimate']):.3f}",
        f"{as_float(meta['ci_low']):.3f}",
        f"{as_float(meta['ci_high']):.3f}",
        "I2=97.7%",
        "rho=0.976",
        "p=0.000040",
        "0.330",
        "0.532",
        "0.859",
    ]
    missing_key_values = [value for value in expected_text_values if value not in full_text]
    add("key_summary_values_present_in_manuscript", not missing_key_values, len(missing_key_values), 0, " | ".join(missing_key_values))
    add("both_random_effects_estimators_present", len(random_effects) == 2, len(random_effects), 2)

    novelty_report = (project / "reports" / "LEAKAGE_BENCHMARK_COLLISION_AUDIT_2026-08-22.md").read_text(encoding="utf-8")
    novelty_boundary_ok = all(token in full_text for token in (
        "prespecified search through 2026-08-22",
        "2137 DOI/title-deduplicated records",
        "predefined direct-collision criterion",
        "bounded empirical gap",
    )) and "2,137 DOI/title-deduplicated records" in novelty_report
    add("novelty_claim_retains_search_boundary", novelty_boundary_ok, novelty_boundary_ok, True)

    supplement_required = [
        "post-primary sensitivity",
        "GSE295312",
        "contributed no formal tuberculosis prediction result",
        "not implemented",
        "zero participant overlap",
    ]
    missing_supplement_boundaries = [value for value in supplement_required if value not in supplement_text]
    add("supplement_preserves_analysis_boundaries", not missing_supplement_boundaries, len(missing_supplement_boundaries), 0, " | ".join(missing_supplement_boundaries))

    qa_rows = read_tsv(manuscript / "tables" / "TABLE_S7_ANALYSIS_QA.tsv")
    qa_failures = [f"{row['analysis']}:{row['check']}" for row in qa_rows if row["status"] != "PASS"]
    add("analysis_qa_table_contains_only_pass", not qa_failures, len(qa_failures), 0, " | ".join(qa_failures))

    unresolved_pattern = re.compile(r"\[[A-Z][A-Z0-9 +/.,'’-]*?(?:REQUIRED|CONFIRMATION|REVIEW|ADD THE|COMPLETE WITH|AFFILIATIONS|AUTHOR NAMES)[^\]]*\]")
    unresolved = sorted(set(unresolved_pattern.findall(full_text)))
    author_rows = [{"item": value, "status": "AUTHOR_REQUIRED"} for value in unresolved]
    author_path = output / "author_required_placeholders_2026-08-25.tsv"
    if author_rows:
        write_tsv(author_path, author_rows)
    else:
        write_tsv(author_path, [{"item": "none", "status": "PASS"}])

    write_tsv(output / "manuscript_consistency_qa_2026-08-25.tsv", checks)
    failures = [row for row in checks if row["status"] == "FAIL"]
    report_lines = [
        "# Manuscript consistency QA",
        "",
        "Date: 2026-08-25",
        "",
        f"Deterministic checks passed: {len(checks) - len(failures)}/{len(checks)}.",
        f"Author-required placeholders remaining: {len(unresolved)}.",
        "",
        "The author-required items are submission blockers but are not analysis failures. They are listed in `author_required_placeholders_2026-08-25.tsv`.",
    ]
    if failures:
        report_lines.extend(["", "## Failed checks", ""])
        report_lines.extend(f"- {row['check']}: {row['detail']}" for row in failures)
    (output / "MANUSCRIPT_CONSISTENCY_QA_REPORT_2026-08-25.md").write_text("\n".join(report_lines) + "\n", encoding="utf-8")

    if failures:
        print(f"manuscript consistency QA failed: {len(failures)}/{len(checks)} checks")
        return 1
    print(f"manuscript consistency QA passed: {len(checks)}/{len(checks)} checks; {len(unresolved)} author items remain")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
