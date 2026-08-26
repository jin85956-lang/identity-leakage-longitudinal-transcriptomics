#!/usr/bin/env python3
"""Standardize GEO, ImmPort, and CELLxGENE metadata and build strict collisions."""

from __future__ import annotations

import csv
import gzip
import hashlib
import json
import re
import statistics
from collections import Counter, defaultdict
from datetime import date
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GEO_SCREEN = ROOT / "results/GEO_RESULT_BLIND_STUDY_SCREEN_2026-08-22.tsv.gz"
IMMPORT = ROOT / "results/repository_study_registry_immport_2026-08-22.tsv.gz"
CXG_COLLECTIONS = ROOT / "results/repository_collection_registry_cellxgene_2026-08-22.tsv.gz"
CXG_DATASETS = ROOT / "results/repository_dataset_registry_cellxgene_2026-08-22.tsv.gz"
GEO_FAILURES = ROOT / "results/failure_ledger_geo_2026-08-22.tsv.gz"

STANDARD = ROOT / "results/repository_study_registry_standardized_2026-08-22.tsv.gz"
COLLISIONS = ROOT / "results/collision_registry_all_repositories_2026-08-22.tsv"
CANDIDATES = ROOT / "results/candidate_registry.tsv"
FAILURES = ROOT / "results/failure_ledger.tsv"
REPORT = ROOT / "reports/CROSS_REPOSITORY_COLLISION_REPORT_2026-08-22.md"
MANIFEST = ROOT / "data/provenance/CROSS_REPOSITORY_COLLISION_MANIFEST_2026-08-22.json"


def rx(pattern: str) -> re.Pattern[str]:
    return re.compile(pattern, re.I)


DISEASES = [
    ("glioblastoma", rx(r"glioblastoma|\bGBM\b|brain glioma")),
    ("melanoma", rx(r"melanoma")),
    ("lung_cancer", rx(r"lung (cancer|carcinoma|adenocarcinoma)|\bNSCLC\b|\bSCLC\b")),
    ("breast_cancer", rx(r"breast (cancer|carcinoma)|\bTNBC\b")),
    ("colorectal_cancer", rx(r"colorectal|colon cancer|rectal cancer|\bCRC\b")),
    ("pancreatic_cancer", rx(r"pancreatic (cancer|carcinoma)|\bPDAC\b")),
    ("prostate_cancer", rx(r"prostate (cancer|carcinoma)")),
    ("ovarian_cancer", rx(r"ovarian (cancer|carcinoma)|\bHGSOC\b")),
    ("renal_cancer", rx(r"renal cell carcinoma|kidney cancer")),
    ("bladder_cancer", rx(r"bladder cancer|urothelial")),
    ("leukemia", rx(r"leukemia|leukaemia|\bAML\b|\bALL\b|\bCLL\b|\bCML\b")),
    ("lymphoma", rx(r"lymphoma|\bDLBCL\b|Hodgkin")),
    ("multiple_myeloma", rx(r"multiple myeloma")),
    ("other_cancer", rx(r"cancer|carcinoma|sarcoma|tumou?r|malignan|neoplasm|oncology")),
    ("crohn_ibd", rx(r"Crohn|inflammatory bowel disease|\bIBD\b|\bCD patients\b")),
    ("ulcerative_colitis", rx(r"ulcerative colitis")),
    ("rheumatoid_arthritis", rx(r"rheumatoid arthritis|juvenile rheumatoid")),
    ("systemic_lupus", rx(r"systemic lupus|lupus erythematosus|lupus nephritis")),
    ("psoriasis", rx(r"psoriasis|psoriatic arthritis")),
    ("multiple_sclerosis", rx(r"multiple sclerosis")),
    ("asthma", rx(r"asthma")),
    ("atopic_dermatitis", rx(r"atopic dermatitis|eczema")),
    ("type1_diabetes", rx(r"type 1 diabetes|type I diabetes|\bT1D\b")),
    ("type2_diabetes", rx(r"type 2 diabetes|type II diabetes|\bT2D\b")),
    ("covid19", rx(r"COVID-?19|SARS-CoV-2")),
    ("influenza", rx(r"influenza|flu vaccin")),
    ("hiv", rx(r"human immunodeficiency|\bHIV\b|acquired immunodeficiency")),
    ("tuberculosis", rx(r"tuberculosis|Mycobacterium tuberculosis")),
    ("sepsis", rx(r"sepsis|septic shock")),
    ("viral_hepatitis", rx(r"hepatitis [ABC]|\bHBV\b|\bHCV\b")),
    ("rsv", rx(r"respiratory syncytial|\bRSV\b")),
    ("malaria", rx(r"malaria|Plasmodium")),
    ("parkinson", rx(r"Parkinson")),
    ("alzheimer", rx(r"Alzheimer")),
    ("obesity_bariatric", rx(r"obesity|obese|bariatric")),
    ("masld_nash", rx(r"MASLD|NAFLD|NASH|steatohepatitis|fatty liver")),
    ("chronic_kidney_disease", rx(r"chronic kidney disease|kidney failure|\bCKD\b")),
    ("cardiovascular_disease", rx(r"myocardial infarction|heart failure|coronary|atherosclerosis|cardiovascular")),
    ("pregnancy_complication", rx(r"preeclampsia|pre-eclampsia|preterm birth|gestational diabetes")),
    ("solid_organ_transplant", rx(r"kidney transplantation|renal transplant|liver transplant|heart transplant|lung transplant|solid organ transplant")),
    ("hematopoietic_transplant", rx(r"hematopoietic|bone marrow transplant|\bHSCT\b")),
]

INTERVENTIONS = [
    ("immune_checkpoint_blockade", rx(r"checkpoint|anti-PD-?1|PD-?L1|CTLA-?4|nivolumab|pembrolizumab|atezolizumab|ipilimumab|durvalumab")),
    ("anti_tnf", rx(r"anti-TNF|infliximab|adalimumab|etanercept|golimumab|certolizumab")),
    ("jak_inhibitor", rx(r"JAK inhibitor|tofacitinib|baricitinib|upadacitinib|ruxolitinib")),
    ("b_cell_targeted", rx(r"rituximab|ocrelizumab|ofatumumab|anti-CD20|belimumab")),
    ("interleukin_targeted", rx(r"ustekinumab|secukinumab|ixekizumab|dupilumab|tocilizumab|anti-IL")),
    ("glucocorticoid", rx(r"glucocorticoid|corticosteroid|dexamethasone|prednisone|prednisolone")),
    ("chemotherapy", rx(r"chemotherapy|neoadjuvant|cisplatin|carboplatin|paclitaxel|docetaxel|FOLFOX|FOLFIRI")),
    ("radiotherapy", rx(r"radiotherapy|radiation therapy")),
    ("targeted_cancer_therapy", rx(r"targeted therapy|tyrosine kinase inhibitor|\bTKI\b|EGFR inhibitor|BRAF inhibitor|MEK inhibitor|PARP inhibitor")),
    ("car_t_cell", rx(r"CAR[- ]?T|chimeric antigen receptor")),
    ("vaccination", rx(r"vaccin|immuniz")),
    ("antiviral", rx(r"antiviral|antiretroviral|\bART\b|remdesivir")),
    ("antibiotic", rx(r"antibiotic|antimicrobial treatment")),
    ("surgery", rx(r"surgery|surgical|resection|bariatric|postoperative|post-operative")),
    ("diet_exercise", rx(r"dietary intervention|exercise intervention|weight loss intervention|physical activity intervention")),
    ("transplantation", rx(r"transplant|allogeneic|autologous stem cell")),
    ("other_therapy", rx(r"treat(?:ed|ment)|therapy|therapeutic intervention")),
]

ENDPOINTS = [
    ("toxicity_adverse_event", rx(r"toxicity|adverse event|immune-related adverse|irAE")),
    ("vaccine_immunogenicity", rx(r"vaccin|immuniz|antibody response|seroconversion|neutraliz|hemagglutination inhibition|\bHAI\b")),
    ("response_resistance", rx(r"responder|nonresponder|non-responder|treatment response|therapy response|drug response|resistance")),
    ("relapse_remission_recurrence", rx(r"relapse|remission|recurrence|recurrent")),
    ("progression_survival", rx(r"progression|survival|mortality|clinical outcome|graft rejection|transplant outcome")),
    ("pre_post_intervention", rx(r"pre-treatment|post-treatment|before and after|before and following|baseline.*follow|longitudinal|pre and post")),
    ("challenge_infection_response", rx(r"human challenge|challenge study|infection challenge")),
]

BIOSPECIMENS = [
    ("pbmc", rx(r"\bPBMC\b|peripheral blood mononuclear")),
    ("whole_blood", rx(r"whole blood|blood RNA|blood transcript|PBL|leukocytes")),
    ("plasma_serum", rx(r"plasma|serum")),
    ("tumor", rx(r"tumou?r tissue|tumou?r biopsy")),
    ("intestinal_tissue", rx(r"ileum|colon|intestinal|intestinal mucosa|gut mucosa|jejunum")),
    ("liver_tissue", rx(r"liver|hepatic")),
    ("skin", rx(r"skin|dermis")),
    ("airway_lung", rx(r"lung|bronchoalveolar|airway|nasal|sputum")),
    ("csf_brain", rx(r"cerebrospinal|\bCSF\b|brain|cortex|optic nerve")),
    ("bone_marrow", rx(r"bone marrow")),
    ("other_tissue", rx(r"biopsy|tissue|resection|kidney|placenta|lymph node")),
]

HUMAN_SIGNAL = rx(r"Homo sapiens|\bhuman\b|participant|patient|subject|donor|volunteer|adult|children|infant")
ANIMAL_SIGNAL = rx(r"mouse|mice|murine|hamster|ferret|macaque|monkey|rat|swine|pig|animal model")
OUTCOME_SIGNAL = rx(r"response|responder|relapse|remission|recurrence|progression|survival|toxicity|adverse|longitudinal|postoperative|post-operative|pre[- ]?treatment|post[- ]?treatment|before and after|vaccin|challenge|graft rejection")


def first_match(patterns, text: str) -> str:
    for label, pattern in patterns:
        if pattern.search(text):
            return label
    return "unspecified"


def normalize_doi(value: str) -> str:
    value = value.strip().lower()
    value = re.sub(r"^https?://(?:dx\.)?doi\.org/", "", value)
    return value.rstrip("/.,; ")


def tokens(value: str) -> set[str]:
    stop = {"the", "and", "of", "in", "to", "for", "a", "an", "with", "by", "from", "study", "analysis", "human"}
    return {word for word in re.findall(r"[a-z0-9]+", value.lower()) if len(word) > 2 and word not in stop}


def jaccard(a: str, b: str) -> float:
    ta, tb = tokens(a), tokens(b)
    return len(ta & tb) / len(ta | tb) if ta and tb else 0.0


def safe_number(value: str) -> int:
    match = re.search(r"\d+(?:\.\d+)?", str(value))
    return int(float(match.group(0))) if match else 0


def read_gz(path: Path) -> list[dict[str, str]]:
    with gzip.open(path, "rt", newline="", encoding="utf-8") as handle:
        return list(csv.DictReader(handle, delimiter="\t"))


def modalities_immport(text: str) -> list[str]:
    values = []
    if re.search(r"scRNA|CITE-Seq|single.cell", text, re.I):
        values.append("single_cell_transcriptomics")
    if re.search(r"RNA sequencing|Bulk RNA|Transcription profiling|Nanostring|DNA microarray|transcription profiling assay", text, re.I):
        values.append("bulk_transcriptomics")
    if re.search(r"methylation", text, re.I):
        values.append("methylation")
    if re.search(r"Mass Spectrometry|Olink|SOMAscan|protein microarray|LC_MS|NMR|metabol", text, re.I):
        values.append("proteomics_or_metabolomics")
    return list(dict.fromkeys(values))


standard_rows: list[dict[str, object]] = []
new_failures: list[dict[str, object]] = []
reason_counts: Counter[str] = Counter()

# GEO labels were created in the earlier result-blind screen.
for row in read_gz(GEO_SCREEN):
    if row["preliminary_status"] != "METADATA_PRELIMINARY":
        continue
    standard_rows.append({
        "repository": "GEO",
        "source_id": row["accession"],
        "title": row["title"],
        "disease_context": row["disease_context"],
        "intervention_context": row["intervention_context"],
        "endpoint_family": row["endpoint_family"],
        "biospecimen": row["biospecimen"],
        "modality": row["modality"],
        "repository_sample_or_enrollment_count": row["repository_n_samples"],
        "count_type": "repository_samples_UNVERIFIED_PARTICIPANTS",
        "planned_visit_count": row["visit_signal_count"],
        "clinical_trial": row["trial_signal"],
        "processed_data_signal": row["processed_file_signal"],
        "pubmed_ids": row["pubmed_ids"],
        "doi": "",
        "independence_key": row["pubmed_ids"] or row["bioproject"] or f"GEO:{row['accession']}",
        "source_evidence_path": "results/GEO_RESULT_BLIND_STUDY_SCREEN_2026-08-22.tsv.gz",
    })

# ImmPort uses structured study fields and exact enrollment when provided.
immport_rows = read_gz(IMMPORT)
for row in immport_rows:
    text = " ".join(row.get(field, "") for field in (
        "title", "summary", "species", "condition_or_disease", "research_focus", "arm_names", "biosample_types", "assay_methods"
    ))
    human = bool(HUMAN_SIGNAL.search(text)) and not (ANIMAL_SIGNAL.search(text) and not re.search(r"participant|patient|subject|donor|Homo sapiens", text, re.I))
    modalities = modalities_immport(text)
    disease = first_match(DISEASES, text)
    intervention = first_match(INTERVENTIONS, text)
    endpoint = first_match(ENDPOINTS, text)
    if "Vaccine Response" in row["research_focus"]:
        intervention, endpoint = "vaccination", "vaccine_immunogenicity"
    if "Transplantation" in row["research_focus"] or disease in {"solid_organ_transplant", "hematopoietic_transplant"}:
        intervention = "transplantation"
        if endpoint == "unspecified":
            endpoint = "progression_survival"
    biospecimen = first_match(BIOSPECIMENS, row["biosample_types"] + " " + text)
    reason = ""
    if not human:
        reason = "IMMPORT_NO_HUMAN_PARTICIPANT_SIGNAL"
    elif not modalities:
        reason = "IMMPORT_NO_SUPPORTED_OMICS_MODALITY"
    elif disease == "unspecified":
        reason = "IMMPORT_NO_STANDARDIZED_DISEASE_CONTEXT"
    elif endpoint == "unspecified" or not OUTCOME_SIGNAL.search(text):
        reason = "IMMPORT_NO_ENDPOINT_OR_LONGITUDINAL_SIGNAL"
    elif intervention == "unspecified" and endpoint not in {"relapse_remission_recurrence", "progression_survival"}:
        reason = "IMMPORT_NO_STANDARDIZED_INTERVENTION"
    elif biospecimen == "unspecified":
        reason = "IMMPORT_NO_STANDARDIZED_BIOSPECIMEN"
    if reason:
        reason_counts[reason] += 1
        new_failures.append({
            "failure_id": f"FAIL-IMMPORT-{row['accession']}", "candidate_or_study_id": row["accession"],
            "stage": "CROSS_REPOSITORY_METADATA_STANDARDIZATION", "primary_reason_code": reason,
            "detail": f"modalities={'|'.join(modalities)}; disease={disease}; intervention={intervention}; endpoint={endpoint}; biospecimen={biospecimen}",
            "evidence_path": "results/repository_study_registry_immport_2026-08-22.tsv.gz", "decision_date": date.today().isoformat(),
        })
        continue
    doi = normalize_doi(row["doi"])
    independence_key = doi or row["pubmed_ids"].strip() or f"ImmPort:{row['accession']}"
    for modality in modalities:
        standard_rows.append({
            "repository": "ImmPort", "source_id": row["accession"], "title": row["title"],
            "disease_context": disease, "intervention_context": intervention, "endpoint_family": endpoint,
            "biospecimen": biospecimen, "modality": modality,
            "repository_sample_or_enrollment_count": safe_number(row["actual_enrollment"]),
            "count_type": "actual_enrollment" if safe_number(row["actual_enrollment"]) else "unknown",
            "planned_visit_count": safe_number(row["planned_visit_total_count"]),
            "clinical_trial": row["clinical_trial"], "processed_data_signal": True,
            "pubmed_ids": row["pubmed_ids"], "doi": doi, "independence_key": independence_key,
            "source_evidence_path": "results/repository_study_registry_immport_2026-08-22.tsv.gz",
        })

# CELLxGENE collection is the study-like unit; dataset counts are never donor counts.
cxg_collections = read_gz(CXG_COLLECTIONS)
cxg_datasets = read_gz(CXG_DATASETS)
datasets_by_collection: dict[str, list[dict[str, str]]] = defaultdict(list)
for row in cxg_datasets:
    datasets_by_collection[row["collection_id"]].append(row)
for row in cxg_collections:
    human_datasets = [item for item in datasets_by_collection[row["collection_id"]] if "Homo sapiens" in item["organisms"]]
    structured = " ".join(
        item[field] for item in human_datasets for field in ("diseases", "tissues", "assays", "perturbation_types")
    )
    text = " ".join((row["name"], row["description"], structured))
    disease = first_match(DISEASES, text)
    intervention = first_match(INTERVENTIONS, text)
    endpoint = first_match(ENDPOINTS, text)
    biospecimen = first_match(BIOSPECIMENS, text)
    modality = "spatial_transcriptomics" if re.search(r"spatial|visium|slide-seq", text, re.I) else "single_cell_transcriptomics"
    reason = ""
    if not human_datasets:
        reason = "CELLXGENE_NO_HUMAN_DATASET"
    elif not HUMAN_SIGNAL.search(text):
        reason = "CELLXGENE_NO_PARTICIPANT_SIGNAL"
    elif disease == "unspecified":
        reason = "CELLXGENE_NO_STANDARDIZED_DISEASE_CONTEXT"
    elif endpoint == "unspecified" or not OUTCOME_SIGNAL.search(text):
        reason = "CELLXGENE_NO_ENDPOINT_OR_LONGITUDINAL_SIGNAL"
    elif intervention == "unspecified" and endpoint not in {"relapse_remission_recurrence", "progression_survival"}:
        reason = "CELLXGENE_NO_STANDARDIZED_INTERVENTION"
    elif biospecimen == "unspecified":
        reason = "CELLXGENE_NO_STANDARDIZED_BIOSPECIMEN"
    if reason:
        reason_counts[reason] += 1
        new_failures.append({
            "failure_id": f"FAIL-CELLXGENE-{row['collection_id']}", "candidate_or_study_id": row["collection_id"],
            "stage": "CROSS_REPOSITORY_METADATA_STANDARDIZATION", "primary_reason_code": reason,
            "detail": f"human_datasets={len(human_datasets)}; disease={disease}; intervention={intervention}; endpoint={endpoint}; biospecimen={biospecimen}",
            "evidence_path": "results/repository_collection_registry_cellxgene_2026-08-22.tsv.gz", "decision_date": date.today().isoformat(),
        })
        continue
    doi = normalize_doi(row["doi"])
    standard_rows.append({
        "repository": "CELLxGENE", "source_id": row["collection_id"], "title": row["name"],
        "disease_context": disease, "intervention_context": intervention, "endpoint_family": endpoint,
        "biospecimen": biospecimen, "modality": modality,
        "repository_sample_or_enrollment_count": 0, "count_type": "donor_count_unavailable_in_collection_api",
        "planned_visit_count": 0, "clinical_trial": False, "processed_data_signal": True,
        "pubmed_ids": "", "doi": doi, "independence_key": doi or f"CELLxGENE:{row['collection_id']}",
        "source_evidence_path": "results/repository_collection_registry_cellxgene_2026-08-22.tsv.gz",
    })

standard_fields = list(standard_rows[0])
with gzip.open(STANDARD, "wt", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=standard_fields, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(standard_rows)

clusters: dict[tuple[str, str, str, str, str], list[dict[str, object]]] = defaultdict(list)
for row in standard_rows:
    clusters[(
        str(row["disease_context"]), str(row["intervention_context"]), str(row["endpoint_family"]),
        str(row["biospecimen"]), str(row["modality"]),
    )].append(row)

collision_rows = []
candidate_rows = []
for key, members in sorted(clusters.items()):
    source_ids = {(str(row["repository"]), str(row["source_id"])) for row in members}
    if len(source_ids) < 2:
        continue
    # Do not count the same source study more than once when it contributed several modality records.
    unique_members = []
    seen = set()
    for row in members:
        member_key = (str(row["repository"]), str(row["source_id"]))
        if member_key not in seen:
            unique_members.append(row)
            seen.add(member_key)
    members = unique_members
    if len(members) < 2:
        continue
    repositories = sorted({str(row["repository"]) for row in members})
    independence_groups = {str(row["independence_key"]) for row in members}
    title_duplicate_pairs = 0
    for index, left in enumerate(members):
        for right in members[index + 1 :]:
            if left["repository"] != right["repository"] and jaccard(str(left["title"]), str(right["title"])) >= 0.60:
                title_duplicate_pairs += 1
    collision_key = "::".join(key)
    candidate_id = "CAND-ALL-" + hashlib.sha1(collision_key.encode("utf-8")).hexdigest()[:12].upper()
    exact_enrollments = sorted(
        [safe_number(str(row["repository_sample_or_enrollment_count"])) for row in members if row["count_type"] == "actual_enrollment"],
        reverse=True,
    )
    all_counts = [safe_number(str(row["repository_sample_or_enrollment_count"])) for row in members]
    independence_n = len(independence_groups)
    independence_points = 25 if independence_n >= 4 else 20 if independence_n == 3 else 12 if independence_n == 2 else 0
    endpoint_points = 20 if key[2] in {"toxicity_adverse_event", "vaccine_immunogenicity", "response_resistance"} else 15
    linkage_points = 10 if len(exact_enrollments) >= 2 else 7 if len(exact_enrollments) == 1 else 3
    access_points = 12 if len(repositories) >= 2 else 10
    if len(exact_enrollments) >= 2 and exact_enrollments[0] >= 80 and exact_enrollments[1] >= 40:
        sample_points = 10
    elif exact_enrollments and exact_enrollments[0] >= 40:
        sample_points = 6
    elif sorted(all_counts, reverse=True)[1] >= 20:
        sample_points = 3
    else:
        sample_points = 1
    prelit = independence_points + endpoint_points + linkage_points + access_points + sample_points + 5
    status = "NEEDS_SAMPLE_MANIFEST_AND_LITERATURE_AUDIT" if independence_n >= 2 else "FAIL_PROVISIONAL_INDEPENDENCE"
    collision_rows.append({
        "candidate_id": candidate_id, "collision_key": collision_key,
        "disease_context": key[0], "intervention_context": key[1], "endpoint_family": key[2],
        "biospecimen": key[3], "modality": key[4], "repository_set": " | ".join(repositories),
        "study_count": len(members), "provisional_independence_groups": independence_n,
        "cross_repository_title_duplicate_pairs": title_duplicate_pairs,
        "members": " | ".join(f"{row['repository']}:{row['source_id']}" for row in members),
        "member_counts": " | ".join(f"{row['count_type']}={row['repository_sample_or_enrollment_count']}" for row in members),
        "exact_enrollment_count_available": len(exact_enrollments),
        "pre_literature_score": prelit, "hard_gate_status": status,
    })
    candidate_rows.append({
        "candidate_id": candidate_id, "state": "COLLISION_MATCHED", "collision_key": collision_key,
        "study_accessions": " | ".join(f"{row['repository']}:{row['source_id']}" for row in members),
        "repository_set": " | ".join(repositories), "modality": key[4],
        "provisional_participant_unit": "participant_or_donor_UNVERIFIED", "endpoint_family": key[2],
        "pre_literature_score": prelit, "literature_whitespace_score": "NA", "total_score": "NA",
        "hard_gate_status": status,
        "primary_blocker": "participant linkage, endpoint compatibility, duplicate deposits, and literature collision not yet verified",
        "evidence_path": "results/collision_registry_all_repositories_2026-08-22.tsv",
        "last_updated": date.today().isoformat(),
    })

collision_rows.sort(key=lambda row: (-int(row["pre_literature_score"]), -len(str(row["repository_set"]).split(" | ")), -int(row["study_count"]), str(row["candidate_id"])))
candidate_rows.sort(key=lambda row: (-int(row["pre_literature_score"]), str(row["candidate_id"])))
with COLLISIONS.open("w", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=list(collision_rows[0]), delimiter="\t", lineterminator="\n")
    writer.writeheader(); writer.writerows(collision_rows)
with CANDIDATES.open("w", newline="", encoding="utf-8") as handle:
    fields = ["candidate_id", "state", "collision_key", "study_accessions", "repository_set", "modality", "provisional_participant_unit", "endpoint_family", "pre_literature_score", "literature_whitespace_score", "total_score", "hard_gate_status", "primary_blocker", "evidence_path", "last_updated"]
    writer = csv.DictWriter(handle, fieldnames=fields, delimiter="\t", lineterminator="\n")
    writer.writeheader(); writer.writerows(candidate_rows)

geo_failures = read_gz(GEO_FAILURES)
all_failures = geo_failures + new_failures
with FAILURES.open("w", newline="", encoding="utf-8") as handle:
    fields = ["failure_id", "candidate_or_study_id", "stage", "primary_reason_code", "detail", "evidence_path", "decision_date"]
    writer = csv.DictWriter(handle, fieldnames=fields, delimiter="\t", lineterminator="\n")
    writer.writeheader(); writer.writerows(all_failures)

cross_repo = [row for row in collision_rows if " | " in str(row["repository_set"])]
report = [
    "# Cross-repository result-blind collision report", "",
    f"Standardized study-modality rows: {len(standard_rows):,}; all strict collisions: {len(collision_rows):,}; cross-repository collisions: {len(cross_repo):,}.", "",
    "Repository sample counts, ImmPort enrollment, and CELLxGENE dataset counts retain different meanings. Only ImmPort `actual_enrollment` is treated as an exact enrollment field; no CELLxGENE cell or dataset count is treated as a donor count.", "",
    "## Highest result-blind cross-repository collisions", "",
]
for row in cross_repo[:25]:
    report.append(
        f"- `{row['candidate_id']}` score {row['pre_literature_score']}: {row['collision_key']}; "
        f"repositories {row['repository_set']}; studies {row['study_count']}; provisional independent groups {row['provisional_independence_groups']}."
    )
report.extend(["", "All entries remain provisional. Shared DOI/PubMed identifiers and high title similarity are treated as possible duplicate deposits, not external validation.", "", "## New structured-repository exclusions", ""])
for reason, count in reason_counts.most_common():
    report.append(f"- `{reason}`: {count:,}")
REPORT.write_text("\n".join(report) + "\n", encoding="utf-8")


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


manifest = {
    "stage": "cross-repository result-blind standardization and collision",
    "standardized_rows": len(standard_rows), "strict_collisions": len(collision_rows),
    "cross_repository_collisions": len(cross_repo), "new_failures": len(new_failures),
    "repository_standardized_counts": dict(Counter(str(row["repository"]) for row in standard_rows)),
    "new_failure_reason_counts": dict(reason_counts), "result_blind": True,
    "outputs": {str(path.relative_to(ROOT)): {"bytes": path.stat().st_size, "sha256": sha256(path)} for path in (STANDARD, COLLISIONS, CANDIDATES, FAILURES, REPORT)},
}
MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(json.dumps({
    "standardized_rows": len(standard_rows), "strict_collisions": len(collision_rows),
    "cross_repository_collisions": len(cross_repo), "new_failures": len(new_failures),
    "top_cross_repository_score": max((int(row["pre_literature_score"]) for row in cross_repo), default=None),
    "report": str(REPORT),
}, ensure_ascii=False))
