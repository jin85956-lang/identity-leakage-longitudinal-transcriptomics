#!/usr/bin/env python3
"""Generate the result-blind Phase-0 audit for CAND-ALL-F7957FF4CEAC.

The script reads only GEO brief metadata, repository directory listings, and
literature metadata/abstracts. It never opens an expression matrix.
"""

from __future__ import annotations

import csv
import hashlib
import html
import json
import re
import xml.etree.ElementTree as ET
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[2]
RAW = PROJECT / "data" / "raw_metadata" / "cand_f7957"
RESULTS = PROJECT / "results" / "cand_f7957"
PROVENANCE = PROJECT / "data" / "provenance" / "cand_f7957"
DATE = "2026-08-22"


def write_tsv(path: Path, rows: list[dict], fieldnames: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames, delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def parse_soft_samples(path: Path) -> list[dict]:
    samples: list[dict] = []
    current: dict | None = None
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.rstrip("\r")
        if line.startswith("^SAMPLE = "):
            if current is not None:
                samples.append(current)
            current = {"gsm": line.split("=", 1)[1].strip(), "characteristics": defaultdict(list)}
        elif current is not None and line.startswith("!Sample_") and " = " in line:
            key, value = line[1:].split(" = ", 1)
            if key == "Sample_characteristics_ch1":
                if ": " in value:
                    char_key, char_value = value.split(": ", 1)
                else:
                    char_key, char_value = "UNPARSED", value
                current["characteristics"][char_key].append(char_value)
            else:
                current.setdefault(key, []).append(value)
    if current is not None:
        samples.append(current)
    return samples


def first(record: dict, key: str, default: str = "") -> str:
    value = record.get(key, [])
    return value[0] if value else default


def characteristic(record: dict, key: str) -> str:
    values = record["characteristics"].get(key, [])
    return " | ".join(values)


def classify_gse102133(source: str) -> tuple[str, str, str]:
    if "≥i2b" in source:
        return "postoperative_>=i2b", ">=i2b", "YES"
    if "score i1" in source:
        return "postoperative_i1", "i1", "YES"
    if "score i0" in source:
        return "postoperative_i0", "i0", "YES"
    if "normal" in source:
        return "non_ibd_control", "control", "NO_CONTROL"
    if "newly diagnosed" in source:
        return "newly_diagnosed_cd", "not_postoperative", "NO_WRONG_CONTEXT"
    if "late stage" in source:
        return "late_stage_cd", "not_postoperative", "NO_WRONG_CONTEXT"
    return "unclassified", "unknown", "UNRESOLVED"


def build_sample_manifest() -> tuple[list[dict], dict[str, list[dict]]]:
    by_accession: dict[str, list[dict]] = {}
    output: list[dict] = []
    for accession in ("GSE344060", "GSE186582", "GSE102133"):
        path = RAW / f"{accession}_gsm_brief_{DATE}.soft"
        samples = parse_soft_samples(path)
        by_accession[accession] = samples
        for sample in samples:
            title = first(sample, "Sample_title")
            source = first(sample, "Sample_source_name_ch1")
            library_stem = title.split(",", 1)[0]
            participant = ""
            linkage = ""
            visit = ""
            recurrence = ""
            rutgeerts = ""
            sex = ""
            anti_tnf = ""
            smoking = ""
            eligible = ""
            endpoint_scope = ""
            exclusion_reason = ""

            if accession == "GSE344060":
                # SB/R identifiers label libraries/biopsies. The public brief record
                # does not provide the 267-person mapping for 339 longitudinal samples.
                linkage = "NOT_DETERMINISTIC_FROM_GEO_BRIEF"
                visit = characteristic(sample, "endoscopy")
                recurrence = characteristic(sample, "recurrence")
                sex = characteristic(sample, "Sex")
                anti_tnf = characteristic(sample, "current antitnf")
                smoking = characteristic(sample, "current smoking")
                rutgeerts = "author_dichotomy_i2b_plus_vs_i2a_or_lower_only"
                eligible = "UNDETERMINED_PARTICIPANT_LINKAGE" if recurrence not in {"", "."} else "NO_MISSING_OUTCOME"
                endpoint_scope = "concurrent_postoperative_endoscopy"
            elif accession == "GSE186582":
                match = re.match(r"^(P_\d+)_M(?:0|I|6)$", title)
                participant = match.group(1) if match else title
                linkage = "DETERMINISTIC_FROM_SAMPLE_TITLE"
                visit = characteristic(sample, "location")
                recurrence = characteristic(sample, "rutgeertrec")
                rutgeerts = characteristic(sample, "rutgeerts")
                sex = characteristic(sample, "gender")
                anti_tnf = characteristic(sample, "postoperative anti tnf treatment")
                smoking = characteristic(sample, "smoking")
                eligible = "YES_CD" if rutgeerts != "Ctrl" else "NO_CONTROL"
                endpoint_scope = "six_month_endoscopic_outcome_carried_to_surgery_and_M6_samples"
                if rutgeerts == "Ctrl":
                    exclusion_reason = "non_IBD_control"
            else:
                group, rutgeerts, eligible = classify_gse102133(source)
                participant = title
                linkage = "PROVISIONAL_ONE_BIOPSY_PER_SAMPLE_TITLE"
                visit = group
                recurrence = "Yes" if rutgeerts == ">=i2b" else ("No" if rutgeerts in {"i0", "i1"} else "")
                endpoint_scope = "postoperative_endoscopy_time_not_public_in_GEO_brief"
                if eligible != "YES":
                    exclusion_reason = eligible

            output.append(
                {
                    "accession": accession,
                    "gsm": sample["gsm"],
                    "repository_sample_title": title,
                    "library_or_sample_stem": library_stem,
                    "provisional_participant_id": participant,
                    "participant_linkage_status": linkage,
                    "visit_or_group": visit,
                    "source_name": source,
                    "tissue": characteristic(sample, "tissue") or source,
                    "sex": sex,
                    "recurrence_raw": recurrence,
                    "rutgeerts_raw": rutgeerts,
                    "anti_tnf_raw": anti_tnf,
                    "smoking_raw": smoking,
                    "endpoint_scope": endpoint_scope,
                    "primary_candidate_eligibility": eligible,
                    "exclusion_reason": exclusion_reason,
                    "source_metadata_path": str(path.relative_to(PROJECT)),
                }
            )
    return output, by_accession


def build_count_summary(by_accession: dict[str, list[dict]]) -> list[dict]:
    g344 = by_accession["GSE344060"]
    g186 = by_accession["GSE186582"]
    g102 = by_accession["GSE102133"]

    def pid186(sample: dict) -> str:
        title = first(sample, "Sample_title")
        match = re.match(r"^(P_\d+)_M(?:0|I|6)$", title)
        return match.group(1) if match else title

    cd186 = [s for s in g186 if characteristic(s, "rutgeerts") != "Ctrl"]
    m6 = [s for s in cd186 if characteristic(s, "location") == "M6"]
    g102_groups = Counter(classify_gse102133(first(s, "Sample_source_name_ch1"))[0] for s in g102)
    g344_visits = Counter(characteristic(s, "endoscopy") for s in g344)

    return [
        {
            "accession": "GSE186582",
            "repository_samples": len(g186),
            "unique_participants_reconstructable": len({pid186(s) for s in cd186}),
            "eligible_postoperative_participants_or_samples": len({pid186(s) for s in m6}),
            "repeated_measure_structure": "204 CD participants; 98 with 2 samples, 81 with 3, 25 with 1; 121 M6 biopsies",
            "primary_threshold_counts": "M6: i0=37;i1=21;i2a=17;i2b=19;i3=11;i4=16",
            "linkage_gate": "PASS",
            "evidence": "GEO brief sample titles and characteristics; PMID 35143619",
        },
        {
            "accession": "GSE102133",
            "repository_samples": len(g102),
            "unique_participants_reconstructable": "33 postoperative provisional",
            "eligible_postoperative_participants_or_samples": sum(g102_groups[k] for k in ("postoperative_i0", "postoperative_i1", "postoperative_>=i2b")),
            "repeated_measure_structure": "one biopsy per postoperative sample title; explicit subject IDs absent",
            "primary_threshold_counts": "i0=3;i1=6;>=i2b=24",
            "linkage_gate": "LIMITED; BELOW_40_EXTERNAL_THRESHOLD",
            "evidence": "GEO source-name and sample-title metadata; PMID 30657881",
        },
        {
            "accession": "GSE344060",
            "repository_samples": len(g344),
            "unique_participants_reconstructable": "NO (paper reports 267 in abstract/methods and 268 in results/discussion)",
            "eligible_postoperative_participants_or_samples": sum(characteristic(s, "recurrence") in {"Yes", "No"} for s in g344),
            "repeated_measure_structure": f"first={g344_visits['First Endoscopy']};second={g344_visits['Second Endoscopy']};third_or_more={g344_visits['Third (or Greater) Endoscopies']};paper states 70 serially sampled",
            "primary_threshold_counts": "sample-level: i2b+=96;i2a_or_lower=241;missing_or_dot=2",
            "linkage_gate": "FAIL_FROM_PUBLIC_GEO_BRIEF",
            "evidence": "GEO brief characteristics; PMC12812310",
        },
        {
            "accession": "GSE221161",
            "repository_samples": 203,
            "unique_participants_reconstructable": "not audited after endpoint exclusion",
            "eligible_postoperative_participants_or_samples": 0,
            "repeated_measure_structure": "diagnostic ileal/colonic biopsies with later clinical follow-up",
            "primary_threshold_counts": "not applicable",
            "linkage_gate": "STOP_WRONG_ENDPOINT_TIMING",
            "evidence": "GEO series brief; PMID 38302662",
        },
    ]


def build_endpoint_crosswalk() -> list[dict]:
    return [
        {
            "accession": "GSE186582",
            "sample_time": "surgery (M0I/M0M) and 6-month endoscopy (M6)",
            "outcome_time": "6-month postoperative endoscopy",
            "public_raw_endpoint": "i0,i1,i2a,i2b,i3,i4 per sample/participant",
            "author_definition": "recurrence >i0",
            "locked_primary_i2b_compatibility": "YES; derive >=i2b, exclude i2a, comparator i0-i1",
            "valid_role": "surgery-time prediction development or M6 cross-sectional biology",
            "fatal_or_material_issue": "none for endpoint; repeated tissues require participant-level modeling",
            "evidence": "GSE186582 series/sample brief; PMID 35143619",
        },
        {
            "accession": "GSE102133",
            "sample_time": "postoperative endoscopy; exact interval absent from GEO brief",
            "outcome_time": "same endoscopy/biopsy",
            "public_raw_endpoint": "group labels i0,i1,>=i2b",
            "author_definition": ">=i2b recurrent",
            "locked_primary_i2b_compatibility": "YES",
            "valid_role": "small cross-sectional biological replication only",
            "fatal_or_material_issue": "n=33 postoperative; below external threshold and no surgery-time predictor samples",
            "evidence": "GSE102133 sample brief; PMID 30657881",
        },
        {
            "accession": "GSE344060",
            "sample_time": "first/second/third-or-later postoperative surveillance endoscopy",
            "outcome_time": "same endoscopy/biopsy",
            "public_raw_endpoint": "Yes/No only; paper maps Yes=i2b+, No=i2a or lower",
            "author_definition": "i2b+ recurrent versus i2a or lower nonrecurrent",
            "locked_primary_i2b_compatibility": "YES at dichotomy level; raw score unavailable",
            "valid_role": "cross-sectional recurrence biology; NOT external validation of surgery-time prediction",
            "fatal_or_material_issue": "267/268-person mapping for 339 samples not deterministic in GEO; outcome concurrent with expression",
            "evidence": "GSE344060 brief; PMC12812310",
        },
        {
            "accession": "GSE221161",
            "sample_time": "diagnosis before treatment",
            "outcome_time": "future complications/remission/surgery over mean 6 years",
            "public_raw_endpoint": "future complication/progression outcomes",
            "author_definition": "not postoperative endoscopic recurrence",
            "locked_primary_i2b_compatibility": "NO",
            "valid_role": "none in this collision",
            "fatal_or_material_issue": "wrong clinical state and endpoint",
            "evidence": "GSE221161 series brief; PMID 38302662",
        },
    ]


def parse_directory_manifest() -> list[dict]:
    rows: list[dict] = []
    pattern = re.compile(r'<a href="([^"/][^"]*)">[^<]+</a>\s+([0-9-]+)\s+([0-9:]+)\s+([0-9.]+[KMG]|-)')
    for path in sorted(RAW.glob("GSE*_directory_2026-08-22.html")):
        accession, kind = path.name.split("_", 2)[:2]
        content = path.read_text(encoding="utf-8")
        for filename, modified, modified_time, size in pattern.findall(content):
            rows.append(
                {
                    "accession": accession,
                    "repository_area": kind,
                    "filename": filename,
                    "reported_size": size,
                    "last_modified_utc": f"{modified} {modified_time}",
                    "processed_or_raw": "processed" if ("matrix" in filename or "countData" in filename) else "raw_or_filelist",
                    "downloaded": "NO",
                    "decision": "NOT_DOWNLOADED_CANDIDATE_STOPPED",
                    "source_listing": str(path.relative_to(PROJECT)),
                }
            )
    return rows


def article_text(node: ET.Element | None) -> str:
    return "" if node is None else " ".join("".join(node.itertext()).split())


def literature_screening() -> list[dict]:
    xml_path = RAW / f"pubmed_Q1-Q4_unique_efetch_{DATE}.xml"
    root = ET.parse(xml_path).getroot()
    query_hits: dict[str, list[str]] = defaultdict(list)
    for search_path in sorted(RAW.glob("pubmed_Q*_esearch_2026-08-22.json")):
        search_id = search_path.name.split("_")[1]
        payload = json.loads(search_path.read_text(encoding="utf-8"))["esearchresult"]
        for pmid in payload["idlist"]:
            query_hits[pmid].append(search_id)

    manual = {
        "41251630": ("DIRECT_COLLISION", "GSE344060 discovery paper already replicates sex-conditioned recurrence effects in the GSE186582 Affymetrix cohort."),
        "42030700": ("DIRECT_COLLISION", "CrohnTwin-X already uses exact GSE186582 and GSE102133 datasets for a 17-gene postoperative recurrence model with claimed external validation."),
        "41850538": ("STRONGER_ADJACENT", "2026 Gastroenterology study validates a GPX4 signal in three independent ICR cohorts (N=241) and experimental models; substantially stronger biological competition."),
        "35143619": ("ORIGINAL_COHORT_PAPER", "Original GSE186582 recurrence-prediction/transcriptomics paper."),
        "30657881": ("ORIGINAL_COHORT_PAPER", "Original GSE102133 postoperative recurrence/early-lesion transcriptomics paper."),
        "37994325": ("SINGLE_COHORT_REANALYSIS", "Published ML/WGCNA recurrence reanalysis of the 121 M6 GSE186582 samples."),
        "29982468": ("INDEPENDENT_PREOPERATIVE_PRIOR_ART", "Independent surgery-margin whole-transcriptome prediction study."),
        "30792246": ("RELATED_REMIND_PRIOR_ART", "Prospective postoperative cohort linking surgery-time TCR/mRNA features to recurrence."),
        "39215865": ("SINGLE_COHORT_RELATED", "Transcriptomic analysis of concurrent recurrence and postoperative infectious complications."),
        "34698823": ("ADJACENT_PROTEOMICS", "Large multicentre serum proteomic recurrence study."),
        "42419822": ("STRONGER_ADJACENT", "Mechanistic and validation-cohort SMOC2 study in Gut with experimental work."),
        "41592952": ("RECENT_REVIEW", "2026 Gut review frames AI and multi-omics postoperative recurrence as crowded and in need of prospective validation."),
        "40465476": ("RECENT_REVIEW", "Recent postoperative recurrence management review."),
    }

    rows: list[dict] = []
    for article in root.findall("./PubmedArticle"):
        citation = article.find("./MedlineCitation")
        record = citation.find("./Article") if citation is not None else None
        pmid = citation.findtext("PMID") if citation is not None else ""
        title = article_text(record.find("ArticleTitle") if record is not None else None)
        abstract = " ".join(article_text(x) for x in record.findall("./Abstract/AbstractText")) if record is not None else ""
        ids = {x.attrib.get("IdType"): x.text for x in article.findall("./PubmedData/ArticleIdList/ArticleId")}
        year = ""
        if record is not None:
            year = record.findtext("./Journal/JournalIssue/PubDate/Year") or record.findtext("./Journal/JournalIssue/PubDate/MedlineDate") or ""
        accessions = sorted(set(re.findall(r"GSE\d+", title + " " + abstract)))
        decision, reason = manual.get(pmid, ("OTHER_OR_IRRELEVANT", "No direct equal-or-stronger collision identified from title/abstract screening."))
        rows.append(
            {
                "pmid": pmid,
                "doi": ids.get("doi", ""),
                "year": year,
                "title": title,
                "query_hits": " | ".join(sorted(query_hits.get(pmid, []))),
                "geo_accessions_in_record": " | ".join(accessions),
                "screening_class": decision,
                "screening_reason": reason,
                "abstract_evidence_excerpt": abstract[:800],
                "raw_source": str(xml_path.relative_to(PROJECT)),
            }
        )
    return rows


def write_provenance_manifest() -> None:
    raw_files = []
    for path in sorted(RAW.iterdir()):
        if path.is_file():
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            raw_files.append({"path": str(path.relative_to(PROJECT)), "bytes": path.stat().st_size, "sha256": digest})
    manifest = {
        "candidate_id": "CAND-ALL-F7957FF4CEAC",
        "generated_utc": datetime.now(timezone.utc).isoformat(),
        "data_boundary": "GEO brief metadata, directory listings, and literature metadata/full text only; no expression matrix downloaded",
        "databases_queried": {
            "PubMed": "E-utilities esearch Q1-Q4 and efetch for unique records",
            "PMC": "E-utilities efetch PMC12812310",
            "OpenAlex": "works search Q1-Q4",
            "Crossref": "works query.bibliographic Q1-Q4",
            "Semantic Scholar": "paper search Q1 succeeded; Q2-Q4 returned HTTP 429 on initial call and one retry",
        },
        "raw_files": raw_files,
    }
    path = PROVENANCE / f"CAND_F7957_PHASE0_MANIFEST_{DATE}.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main() -> None:
    RESULTS.mkdir(parents=True, exist_ok=True)
    sample_rows, by_accession = build_sample_manifest()
    write_tsv(
        RESULTS / f"sample_manifest_metadata_only_{DATE}.tsv",
        sample_rows,
        [
            "accession", "gsm", "repository_sample_title", "library_or_sample_stem",
            "provisional_participant_id", "participant_linkage_status", "visit_or_group",
            "source_name", "tissue", "sex", "recurrence_raw", "rutgeerts_raw",
            "anti_tnf_raw", "smoking_raw", "endpoint_scope", "primary_candidate_eligibility",
            "exclusion_reason", "source_metadata_path",
        ],
    )
    write_tsv(
        RESULTS / f"participant_count_summary_{DATE}.tsv",
        build_count_summary(by_accession),
        [
            "accession", "repository_samples", "unique_participants_reconstructable",
            "eligible_postoperative_participants_or_samples", "repeated_measure_structure",
            "primary_threshold_counts", "linkage_gate", "evidence",
        ],
    )
    write_tsv(
        RESULTS / f"endpoint_crosswalk_{DATE}.tsv",
        build_endpoint_crosswalk(),
        [
            "accession", "sample_time", "outcome_time", "public_raw_endpoint",
            "author_definition", "locked_primary_i2b_compatibility", "valid_role",
            "fatal_or_material_issue", "evidence",
        ],
    )
    write_tsv(
        RESULTS / f"processed_file_manifest_{DATE}.tsv",
        parse_directory_manifest(),
        [
            "accession", "repository_area", "filename", "reported_size", "last_modified_utc",
            "processed_or_raw", "downloaded", "decision", "source_listing",
        ],
    )
    write_tsv(
        RESULTS / f"literature_screening_{DATE}.tsv",
        literature_screening(),
        [
            "pmid", "doi", "year", "title", "query_hits", "geo_accessions_in_record",
            "screening_class", "screening_reason", "abstract_evidence_excerpt", "raw_source",
        ],
    )
    write_provenance_manifest()


if __name__ == "__main__":
    main()
