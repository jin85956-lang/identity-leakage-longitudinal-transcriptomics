#!/usr/bin/env python3
"""Result-blind rule-based classification and collision generation for GEO metadata."""

from __future__ import annotations

import csv
import gzip
import hashlib
import json
import math
import re
import statistics
from collections import Counter, defaultdict
from datetime import date
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
INPUT = ROOT / "results" / "repository_study_registry_geo_2026-08-22.tsv.gz"
STUDY_OUTPUT = ROOT / "results" / "GEO_RESULT_BLIND_STUDY_SCREEN_2026-08-22.tsv.gz"
COLLISION_OUTPUT = ROOT / "results" / "collision_registry_geo_2026-08-22.tsv"
CANDIDATE_OUTPUT = ROOT / "results" / "candidate_registry.tsv"
FAILURE_OUTPUT = ROOT / "results" / "failure_ledger.tsv"
REPORT_OUTPUT = ROOT / "reports" / "GEO_RESULT_BLIND_COLLISION_REPORT_2026-08-22.md"
MANIFEST_OUTPUT = ROOT / "data" / "provenance" / "GEO_COLLISION_MANIFEST_2026-08-22.json"


def rx(pattern: str) -> re.Pattern[str]:
    return re.compile(pattern, re.I)


POSITIVE_CLINICAL = rx(
    r"\b(patient|patients|participant|participants|subject|subjects|donor|donors|cohort|clinical trial|"
    r"volunteer|volunteers|individual|individuals|biopsy|biopsies|peripheral blood|whole blood|pbmc|"
    r"plasma|serum|cerebrospinal fluid|bronchoalveolar|resection|transplant recipient)s?\b|\bNCT\d{8}\b"
)
NEGATIVE_MODEL = rx(
    r"\b(cell line|cell lines|organoid|organoids|xenograft|xenografts|in vitro|cultured|co-culture|"
    r"transfected|transfection|knockout|knockdown|overexpress|over-expression|siRNA|shRNA|CRISPR|"
    r"mouse|mice|murine|rat|rats|drosophila|zebrafish|HEK293|HeLa|MCF-7|A549|THP-1|Jurkat|K562|"
    r"Caco-2|U2OS|HCT116|cell culture)\b"
)
INTERVENTION_OR_LONGITUDINAL = rx(
    r"\b(treat|treated|treatment|therapy|therapeutic|intervention|vaccin|immuniz|challenge|baseline|"
    r"follow-up|follow up|longitudinal|pre-treatment|post-treatment|postoperative|post-operative|before treatment|after treatment|"
    r"relapse|remission|recurrence|progression|response|responder|nonresponder|toxicity|adverse event)s?\b"
)


DISEASE_PATTERNS: list[tuple[str, re.Pattern[str]]] = [
    ("glioblastoma", rx(r"glioblastoma|\bGBM\b")),
    ("melanoma", rx(r"melanoma")),
    ("lung_cancer", rx(r"lung (cancer|carcinoma)|\bNSCLC\b|\bSCLC\b")),
    ("breast_cancer", rx(r"breast (cancer|carcinoma)|\bTNBC\b")),
    ("colorectal_cancer", rx(r"colorectal|colon (cancer|carcinoma)|rectal (cancer|carcinoma)|\bCRC\b")),
    ("pancreatic_cancer", rx(r"pancrea(?:tic|s) (cancer|carcinoma)|\bPDAC\b")),
    ("prostate_cancer", rx(r"prostate (cancer|carcinoma)|\bPCa\b")),
    ("ovarian_cancer", rx(r"ovarian (cancer|carcinoma)|high.grade serous ovarian|\bHGSOC\b")),
    ("renal_cancer", rx(r"renal cell carcinoma|kidney cancer|\bRCC\b")),
    ("bladder_cancer", rx(r"bladder (cancer|carcinoma)|urothelial carcinoma")),
    ("gastric_cancer", rx(r"gastric (cancer|carcinoma)|stomach (cancer|carcinoma)")),
    ("liver_cancer", rx(r"hepatocellular carcinoma|liver cancer|\bHCC\b")),
    ("head_neck_cancer", rx(r"head and neck|head & neck|oral squamous|\bHNSCC\b")),
    ("leukemia", rx(r"leukemia|leukaemia|\bAML\b|\bALL\b|\bCLL\b|\bCML\b")),
    ("lymphoma", rx(r"lymphoma|\bDLBCL\b|Hodgkin")),
    ("multiple_myeloma", rx(r"multiple myeloma|plasma cell myeloma")),
    ("other_cancer", rx(r"cancer|carcinoma|sarcoma|tumou?r|malignan|neoplasm")),
    ("crohn_ibd", rx(r"Crohn|inflammatory bowel disease|\bIBD\b|\bCD patients\b")),
    ("ulcerative_colitis", rx(r"ulcerative colitis")),
    ("rheumatoid_arthritis", rx(r"rheumatoid arthritis|\bRA\b")),
    ("systemic_lupus", rx(r"systemic lupus|lupus erythematosus|\bSLE\b")),
    ("psoriasis", rx(r"psoriasis|psoriatic arthritis")),
    ("multiple_sclerosis", rx(r"multiple sclerosis|\bMS\b")),
    ("asthma", rx(r"asthma")),
    ("atopic_dermatitis", rx(r"atopic dermatitis|eczema")),
    ("type1_diabetes", rx(r"type 1 diabetes|type I diabetes|\bT1D\b")),
    ("type2_diabetes", rx(r"type 2 diabetes|type II diabetes|\bT2D\b")),
    ("covid19", rx(r"COVID-?19|SARS-CoV-2")),
    ("influenza", rx(r"influenza|flu vaccin")),
    ("hiv", rx(r"\bHIV\b|human immunodeficiency")),
    ("tuberculosis", rx(r"tuberculosis|\bTB\b")),
    ("sepsis", rx(r"sepsis|septic shock")),
    ("viral_hepatitis", rx(r"hepatitis [BC]|\bHBV\b|\bHCV\b")),
    ("rsv", rx(r"respiratory syncytial|\bRSV\b")),
    ("malaria", rx(r"malaria|Plasmodium")),
    ("parkinson", rx(r"Parkinson")),
    ("alzheimer", rx(r"Alzheimer")),
    ("huntington", rx(r"Huntington")),
    ("als", rx(r"amyotrophic lateral sclerosis|\bALS\b")),
    ("depression", rx(r"major depressive|depression")),
    ("obesity_bariatric", rx(r"obesity|obese|bariatric")),
    ("masld_nash", rx(r"MASLD|NAFLD|NASH|steatohepatitis|fatty liver")),
    ("chronic_kidney_disease", rx(r"chronic kidney disease|\bCKD\b|renal failure")),
    ("cardiovascular_disease", rx(r"myocardial infarction|heart failure|coronary artery|atherosclerosis")),
    ("pregnancy_complication", rx(r"preeclampsia|pre-eclampsia|gestational diabetes|preterm birth")),
    ("solid_organ_transplant", rx(r"kidney transplant|renal transplant|liver transplant|heart transplant|lung transplant")),
    ("hematopoietic_transplant", rx(r"hematopoietic stem cell transplant|bone marrow transplant|\bHSCT\b")),
]

INTERVENTION_PATTERNS: list[tuple[str, re.Pattern[str]]] = [
    ("immune_checkpoint_blockade", rx(r"checkpoint|anti-PD-?1|PD-?L1|CTLA-?4|nivolumab|pembrolizumab|atezolizumab|ipilimumab|durvalumab")),
    ("anti_tnf", rx(r"anti-TNF|infliximab|adalimumab|etanercept|golimumab|certolizumab")),
    ("jak_inhibitor", rx(r"JAK inhibitor|tofacitinib|baricitinib|upadacitinib|ruxolitinib")),
    ("b_cell_targeted", rx(r"rituximab|ocrelizumab|ofatumumab|anti-CD20|belimumab")),
    ("interleukin_targeted", rx(r"ustekinumab|secukinumab|ixekizumab|dupilumab|tocilizumab|anti-IL")),
    ("glucocorticoid", rx(r"glucocorticoid|corticosteroid|dexamethasone|prednisone|prednisolone|methylprednisolone")),
    ("chemotherapy", rx(r"chemotherapy|neoadjuvant|adjuvant chemo|cisplatin|carboplatin|paclitaxel|docetaxel|FOLFOX|FOLFIRI")),
    ("radiotherapy", rx(r"radiotherapy|radiation therapy|irradiation")),
    ("targeted_cancer_therapy", rx(r"targeted therapy|tyrosine kinase inhibitor|\bTKI\b|EGFR inhibitor|BRAF inhibitor|MEK inhibitor|PARP inhibitor")),
    ("car_t_cell", rx(r"CAR[- ]?T|chimeric antigen receptor")),
    ("vaccination", rx(r"vaccin|immuniz")),
    ("antiviral", rx(r"antiviral|antiretroviral|\bART\b|remdesivir|interferon treatment")),
    ("antibiotic", rx(r"antibiotic|antimicrobial treatment")),
    ("surgery", rx(r"surgery|surgical|resection|bariatric|postoperative|post-operative")),
    ("diet_exercise", rx(r"dietary intervention|diet intervention|exercise intervention|weight loss intervention|caloric restriction")),
    ("transplantation", rx(r"transplant|allogeneic|autologous stem cell")),
    ("cell_or_gene_therapy", rx(r"gene therapy|cell therapy|stem cell therapy")),
    ("other_therapy", rx(r"treat(?:ed|ment)|therapy|therapeutic intervention")),
]

ENDPOINT_PATTERNS: list[tuple[str, re.Pattern[str]]] = [
    ("toxicity_adverse_event", rx(r"toxicity|adverse event|immune-related adverse|irAE|treatment-related adverse")),
    ("vaccine_immunogenicity", rx(r"vaccin|immuniz|antibody response|seroconversion|neutralizing antibody|HAI")),
    ("response_resistance", rx(r"responder|nonresponder|non-responder|treatment response|therapy response|drug response|resistance|sensitive to")),
    ("relapse_remission_recurrence", rx(r"relapse|remission|recurrence|recurrent")),
    ("progression_survival", rx(r"progression|overall survival|progression-free|disease-free survival|mortality|clinical outcome")),
    ("pre_post_intervention", rx(r"pre-treatment|post-treatment|before treatment|after treatment|baseline and follow|pre and post|paired samples|longitudinal")),
    ("challenge_infection_response", rx(r"human challenge|infection challenge|challenge study")),
]

BIOSPECIMEN_PATTERNS: list[tuple[str, re.Pattern[str]]] = [
    ("pbmc", rx(r"\bPBMC\b|peripheral blood mononuclear")),
    ("whole_blood", rx(r"whole blood|blood RNA|blood transcript")),
    ("plasma_serum", rx(r"plasma|serum")),
    ("tumor", rx(r"tumou?r biopsy|tumou?r tissue|resected tumou?r|malignant tissue")),
    ("intestinal_tissue", rx(r"ileum|ileal|colon biopsy|colonic biopsy|intestinal biopsy|intestinal mucosa|gut mucosa")),
    ("liver_tissue", rx(r"liver biopsy|hepatic tissue|liver tissue")),
    ("skin", rx(r"skin biopsy|lesional skin|non-lesional skin")),
    ("airway_lung", rx(r"bronchoalveolar|airway|nasal swab|lung tissue|sputum")),
    ("csf_brain", rx(r"cerebrospinal|\bCSF\b|brain tissue|cortex")),
    ("bone_marrow", rx(r"bone marrow")),
    ("other_tissue", rx(r"biopsy|tissue|resection")),
]

PROCESSED_FORMAT = rx(r"CSV|TSV|TXT|XLSX|XLS|H5|HDF5|MTX|RDS|RESULTS|TAR")
TRIAL_SIGNAL = rx(r"\bNCT\d{8}\b|clinical trial|randomi[sz]ed|phase [I1-4V]+ trial|window-of-opportunity")
LINKAGE_SIGNAL = rx(r"\b(patient|subject|donor|participant|individual)[ _#:-]*[A-Za-z0-9-]+|\b(Pt|ID)[ _#:-]*\d+")
VISIT_SIGNAL = rx(r"\b(day|week|month|visit|baseline|pre|post|follow.?up)[ _:-]*-?\d*\b")


def first_match(patterns: list[tuple[str, re.Pattern[str]]], text: str) -> tuple[str, str]:
    for label, pattern in patterns:
        match = pattern.search(text)
        if match:
            return label, match.group(0)
    return "unspecified", ""


def classify_modality(row: dict[str, str], text: str) -> tuple[str, str]:
    if re.search(r"spatial transcript|visium|slide-seq|spatial RNA", text, re.I):
        return "spatial_transcriptomics", "spatial"
    if re.search(r"single[- ]cell|single[- ]nucleus|scRNA|snRNA|CITE-seq|10x genomics", text, re.I):
        return "single_cell_transcriptomics", "single-cell"
    if re.search(r"methylation|DNA methyl|methylome", text, re.I) or "methylation" in row["gdstype"].lower():
        return "methylation", "methylation"
    if "expression profiling" in row["gdstype"].lower() or re.search(r"RNA[- ]?seq|transcriptom|gene expression|microarray", text, re.I):
        return "bulk_transcriptomics", "expression"
    return "unsupported_other", row["gdstype"]


def safe_int(value: str) -> int:
    try:
        return int(value)
    except (TypeError, ValueError):
        return 0


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


with gzip.open(INPUT, "rt", newline="", encoding="utf-8") as handle:
    source_rows = list(csv.DictReader(handle, delimiter="\t"))

screen_rows: list[dict[str, object]] = []
eligible_rows: list[dict[str, object]] = []
failure_rows: list[dict[str, object]] = []
reason_counts: Counter[str] = Counter()

for row in source_rows:
    text = " ".join((row["title"], row["summary"], row["sample_title_excerpt"]))
    clinical_hits = sorted(set(match.group(0) for match in POSITIVE_CLINICAL.finditer(text)))
    negative_hits = sorted(set(match.group(0) for match in NEGATIVE_MODEL.finditer(text)))
    has_intervention_longitudinal = bool(INTERVENTION_OR_LONGITUDINAL.search(text))
    disease, disease_evidence = first_match(DISEASE_PATTERNS, text)
    intervention, intervention_evidence = first_match(INTERVENTION_PATTERNS, text)
    endpoint, endpoint_evidence = first_match(ENDPOINT_PATTERNS, text)
    biospecimen, biospecimen_evidence = first_match(BIOSPECIMEN_PATTERNS, text)
    modality, modality_evidence = classify_modality(row, text)
    linkage_matches = sorted(set(match.group(0) for match in LINKAGE_SIGNAL.finditer(row["sample_title_excerpt"])))
    visit_matches = sorted(set(match.group(0) for match in VISIT_SIGNAL.finditer(row["sample_title_excerpt"])))
    n_samples = safe_int(row["repository_n_samples"])

    reason = ""
    if modality == "unsupported_other":
        reason = "UNSUPPORTED_MODALITY"
    elif not clinical_hits:
        reason = "NO_HUMAN_PARTICIPANT_SIGNAL"
    elif len(negative_hits) >= 2 and len(clinical_hits) < 2:
        reason = "LIKELY_MODEL_SYSTEM_OR_IN_VITRO"
    elif not has_intervention_longitudinal:
        reason = "NO_INTERVENTION_OR_LONGITUDINAL_SIGNAL"
    elif disease == "unspecified":
        reason = "NO_STANDARDIZED_DISEASE_CONTEXT"
    elif endpoint == "unspecified":
        reason = "NO_STANDARDIZED_ENDPOINT_FAMILY"
    elif intervention == "unspecified" and endpoint not in {"relapse_remission_recurrence", "progression_survival"}:
        reason = "NO_STANDARDIZED_INTERVENTION"
    elif biospecimen == "unspecified":
        reason = "NO_STANDARDIZED_BIOSPECIMEN"
    elif n_samples and n_samples < 10:
        reason = "REPOSITORY_SAMPLE_COUNT_BELOW_10"

    prelim_eligible = not reason
    status = "METADATA_PRELIMINARY" if prelim_eligible else "SCREENED_OUT"
    screen = {
        "repository": row["repository"],
        "accession": row["accession"],
        "title": row["title"],
        "publication_date": row["publication_date"],
        "repository_n_samples": n_samples,
        "query_families": row["query_families"],
        "modality": modality,
        "disease_context": disease,
        "intervention_context": intervention,
        "endpoint_family": endpoint,
        "biospecimen": biospecimen,
        "clinical_signal_count": len(clinical_hits),
        "negative_model_signal_count": len(negative_hits),
        "linkage_signal_count": len(linkage_matches),
        "visit_signal_count": len(visit_matches),
        "processed_file_signal": bool(PROCESSED_FORMAT.search(row["supplementary_file_types"])),
        "trial_signal": bool(TRIAL_SIGNAL.search(text)),
        "pubmed_ids": row["pubmed_ids"],
        "bioproject": row["bioproject"],
        "supplementary_file_types": row["supplementary_file_types"],
        "disease_evidence": disease_evidence,
        "intervention_evidence": intervention_evidence,
        "endpoint_evidence": endpoint_evidence,
        "biospecimen_evidence": biospecimen_evidence,
        "modality_evidence": modality_evidence,
        "preliminary_status": status,
        "primary_screen_reason": reason,
    }
    screen_rows.append(screen)
    if prelim_eligible:
        eligible_rows.append({**row, **screen})
    else:
        reason_counts[reason] += 1
        failure_rows.append({
            "failure_id": f"FAIL-GEO-{row['accession']}",
            "candidate_or_study_id": row["accession"],
            "stage": "RESULT_BLIND_METADATA_SCREEN",
            "primary_reason_code": reason,
            "detail": f"modality={modality}; disease={disease}; intervention={intervention}; endpoint={endpoint}; biospecimen={biospecimen}",
            "evidence_path": "results/GEO_RESULT_BLIND_STUDY_SCREEN_2026-08-22.tsv.gz",
            "decision_date": date.today().isoformat(),
        })

screen_fields = list(screen_rows[0])
with gzip.open(STUDY_OUTPUT, "wt", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=screen_fields, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(screen_rows)

# Strict collision clusters. PubMed/BioProject grouping is retained for duplicate review.
clusters: dict[tuple[str, str, str, str, str], list[dict[str, object]]] = defaultdict(list)
for row in eligible_rows:
    key = (
        str(row["disease_context"]),
        str(row["intervention_context"]),
        str(row["endpoint_family"]),
        str(row["biospecimen"]),
        str(row["modality"]),
    )
    clusters[key].append(row)

collision_rows: list[dict[str, object]] = []
candidate_rows: list[dict[str, object]] = []
matched_accessions: set[str] = set()
for key, members in sorted(clusters.items()):
    if len(members) < 2:
        continue
    members = sorted(members, key=lambda row: (-safe_int(str(row["repository_n_samples"])), str(row["accession"])))
    accessions = [str(row["accession"]) for row in members]
    matched_accessions.update(accessions)
    pubmed_groups = {str(row["pubmed_ids"]).strip() for row in members if str(row["pubmed_ids"]).strip()}
    bioproject_groups = {str(row["bioproject"]).strip() for row in members if str(row["bioproject"]).strip()}
    independence_groups = {
        str(row["pubmed_ids"]).strip() or str(row["bioproject"]).strip() or str(row["accession"])
        for row in members
    }
    n_values = [safe_int(str(row["repository_n_samples"])) for row in members]
    collision_key = "::".join(key)
    candidate_hash = hashlib.sha1(collision_key.encode("utf-8")).hexdigest()[:12].upper()
    candidate_id = f"CAND-GEO-{candidate_hash}"

    independent_count = len(independence_groups)
    independence_points = 25 if independent_count >= 4 else 20 if independent_count == 3 else 12 if independent_count == 2 else 0
    endpoint_points = 15
    if key[2] in {"toxicity_adverse_event", "vaccine_immunogenicity", "response_resistance"}:
        endpoint_points += 2
    if any(bool(row["trial_signal"]) for row in members):
        endpoint_points += 3
    endpoint_points = min(20, endpoint_points)
    max_linkage = max(int(row["linkage_signal_count"]) for row in members)
    max_visits = max(int(row["visit_signal_count"]) for row in members)
    linkage_points = min(8, 2 + min(3, max_linkage) + min(3, max_visits))
    processed_fraction = sum(bool(row["processed_file_signal"]) for row in members) / len(members)
    access_points = 10 if processed_fraction == 1 else 7 if processed_fraction >= 0.5 else 3
    max_n = max(n_values)
    second_n = sorted(n_values, reverse=True)[1]
    sample_points = 5 if max_n >= 80 and second_n >= 40 else 3 if max_n >= 40 and second_n >= 20 else 1
    cost_points = 5
    pre_literature_score = independence_points + endpoint_points + linkage_points + access_points + sample_points + cost_points

    duplicate_flag = len(members) > independent_count
    hard_gate_status = "NEEDS_INDEPENDENCE_AND_SAMPLE_MANIFEST_AUDIT"
    if independent_count < 2:
        hard_gate_status = "FAIL_PROVISIONAL_INDEPENDENCE"
    collision_rows.append({
        "candidate_id": candidate_id,
        "collision_key": collision_key,
        "disease_context": key[0],
        "intervention_context": key[1],
        "endpoint_family": key[2],
        "biospecimen": key[3],
        "modality": key[4],
        "study_count": len(members),
        "provisional_independence_groups": independent_count,
        "possible_duplicate_deposits": duplicate_flag,
        "study_accessions": " | ".join(accessions),
        "repository_sample_counts": " | ".join(str(value) for value in n_values),
        "total_repository_samples": sum(n_values),
        "median_repository_samples": statistics.median(n_values),
        "minimum_repository_samples": min(n_values),
        "maximum_repository_samples": max(n_values),
        "distinct_pubmed_groups": len(pubmed_groups),
        "distinct_bioproject_groups": len(bioproject_groups),
        "processed_file_study_fraction": processed_fraction,
        "pre_literature_score": pre_literature_score,
        "hard_gate_status": hard_gate_status,
    })
    candidate_rows.append({
        "candidate_id": candidate_id,
        "state": "COLLISION_MATCHED",
        "collision_key": collision_key,
        "study_accessions": " | ".join(accessions),
        "repository_set": "GEO",
        "modality": key[4],
        "provisional_participant_unit": "participant_or_donor_UNVERIFIED",
        "endpoint_family": key[2],
        "pre_literature_score": pre_literature_score,
        "literature_whitespace_score": "NA",
        "total_score": "NA",
        "hard_gate_status": hard_gate_status,
        "primary_blocker": "sample-to-participant linkage, endpoint semantics, and cohort independence not yet verified",
        "evidence_path": "results/collision_registry_geo_2026-08-22.tsv",
        "last_updated": date.today().isoformat(),
    })

# Eligible studies without any strict collision partner are retained as failures at this stage.
for row in eligible_rows:
    accession = str(row["accession"])
    if accession in matched_accessions:
        continue
    reason_counts["NO_STRICT_COLLISION_PARTNER"] += 1
    failure_rows.append({
        "failure_id": f"FAIL-GEO-{accession}-NO-COLLISION",
        "candidate_or_study_id": accession,
        "stage": "STRICT_COLLISION_GENERATION",
        "primary_reason_code": "NO_STRICT_COLLISION_PARTNER",
        "detail": "No second GEO study shared disease, intervention, endpoint, biospecimen, and modality keys.",
        "evidence_path": "results/GEO_RESULT_BLIND_STUDY_SCREEN_2026-08-22.tsv.gz",
        "decision_date": date.today().isoformat(),
    })

collision_fields = list(collision_rows[0]) if collision_rows else [
    "candidate_id", "collision_key", "disease_context", "intervention_context", "endpoint_family",
    "biospecimen", "modality", "study_count", "provisional_independence_groups", "possible_duplicate_deposits",
    "study_accessions", "repository_sample_counts", "total_repository_samples", "median_repository_samples",
    "minimum_repository_samples", "maximum_repository_samples", "distinct_pubmed_groups", "distinct_bioproject_groups",
    "processed_file_study_fraction", "pre_literature_score", "hard_gate_status",
]
with COLLISION_OUTPUT.open("w", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=collision_fields, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(sorted(collision_rows, key=lambda row: (-int(row["pre_literature_score"]), -int(row["study_count"]), str(row["candidate_id"]))))

candidate_fields = [
    "candidate_id", "state", "collision_key", "study_accessions", "repository_set", "modality",
    "provisional_participant_unit", "endpoint_family", "pre_literature_score", "literature_whitespace_score",
    "total_score", "hard_gate_status", "primary_blocker", "evidence_path", "last_updated",
]
with CANDIDATE_OUTPUT.open("w", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=candidate_fields, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(sorted(candidate_rows, key=lambda row: (-int(row["pre_literature_score"]), str(row["candidate_id"]))))

failure_fields = ["failure_id", "candidate_or_study_id", "stage", "primary_reason_code", "detail", "evidence_path", "decision_date"]
with FAILURE_OUTPUT.open("w", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=failure_fields, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(failure_rows)

top_candidates = sorted(collision_rows, key=lambda row: (-int(row["pre_literature_score"]), -int(row["study_count"])))[:20]
report = [
    "# GEO result-blind screen and strict collision report",
    "",
    f"Source studies: {len(source_rows):,}; metadata-preliminary studies: {len(eligible_rows):,}; strict collision clusters: {len(collision_rows):,}.",
    "",
    "No expression value, outcome association, p-value, effect size, enrichment result, or model performance was used. Repository sample counts remain provisional and are not participant counts.",
    "",
    "## Primary screening exclusions",
    "",
]
for reason, count in reason_counts.most_common():
    report.append(f"- `{reason}`: {count:,}")
report.extend(["", "## Highest pre-literature collision scores", ""])
for row in top_candidates:
    report.append(
        f"- `{row['candidate_id']}` score {row['pre_literature_score']}: {row['disease_context']} / "
        f"{row['intervention_context']} / {row['endpoint_family']} / {row['biospecimen']} / {row['modality']}; "
        f"{row['study_count']} deposits, {row['provisional_independence_groups']} provisional independence groups."
    )
report.extend([
    "",
    "These are candidate-generating lexical collisions only. No cluster passes the participant, endpoint, or independence gate until source-level sample manifests and associated publications are audited.",
])
REPORT_OUTPUT.write_text("\n".join(report) + "\n", encoding="utf-8")

manifest = {
    "stage": "GEO result-blind screen and strict collision",
    "input_sha256": sha256(INPUT),
    "source_studies": len(source_rows),
    "metadata_preliminary_studies": len(eligible_rows),
    "strict_collision_clusters": len(collision_rows),
    "candidate_rows": len(candidate_rows),
    "failure_rows": len(failure_rows),
    "reason_counts": dict(reason_counts),
    "outputs": {
        str(path.relative_to(ROOT)): {"bytes": path.stat().st_size, "sha256": sha256(path)}
        for path in (STUDY_OUTPUT, COLLISION_OUTPUT, CANDIDATE_OUTPUT, FAILURE_OUTPUT, REPORT_OUTPUT)
    },
    "result_blind": True,
}
MANIFEST_OUTPUT.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(json.dumps({
    "source_studies": len(source_rows),
    "metadata_preliminary": len(eligible_rows),
    "strict_collisions": len(collision_rows),
    "failures_logged": len(failure_rows),
    "top_pre_literature_score": max((int(row["pre_literature_score"]) for row in collision_rows), default=None),
    "report": str(REPORT_OUTPUT),
}, ensure_ascii=False))
