#!/usr/bin/env python3
"""Metadata/literature-only audit for CAND-ALL-6237394FD579."""

from __future__ import annotations

import csv
import hashlib
import json
import re
import xml.etree.ElementTree as ET
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[2]
RAW = PROJECT / "data" / "raw_metadata" / "cand_6237394f"
RESULTS = PROJECT / "results" / "cand_6237394f"
PROVENANCE = PROJECT / "data" / "provenance" / "cand_6237394f"
DATE = "2026-08-22"


def write_tsv(path: Path, rows: list[dict], fields: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, delimiter="\t", fieldnames=fields, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def parse_soft(path: Path) -> list[dict]:
    rows, current = [], None
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.rstrip("\r")
        if line.startswith("^SAMPLE = "):
            if current:
                rows.append(current)
            current = {"gsm": line.split("=", 1)[1].strip(), "chars": defaultdict(list)}
        elif current and line.startswith("!Sample_") and " = " in line:
            key, value = line[1:].split(" = ", 1)
            if key == "Sample_characteristics_ch1":
                ckey, cvalue = value.split(": ", 1) if ": " in value else ("UNPARSED", value)
                current["chars"][ckey].append(cvalue)
            else:
                current.setdefault(key, []).append(value)
    if current:
        rows.append(current)
    return rows


def one(record: dict, key: str, default: str = "") -> str:
    value = record.get(key, [])
    return value[0] if value else default


def char(record: dict, key: str) -> str:
    return " | ".join(record["chars"].get(key, []))


def sample_manifest() -> tuple[list[dict], dict[str, list[dict]]]:
    parsed = {
        accession: parse_soft(RAW / f"{accession}_gsm_brief_{DATE}.soft")
        for accession in ("GSE89403", "GSE295312")
    }
    output = []
    for accession, samples in parsed.items():
        for sample in samples:
            if accession == "GSE89403":
                participant = char(sample, "subject")
                visit = char(sample, "time")
                biological_sample = char(sample, "sample_code")
                response = char(sample, "timetonegativity")
                outcome = char(sample, "treatmentresult")
                disease = char(sample, "disease state")
                replicate_status = "TECHNICAL_REPLICATES_BY_SAMPLE_CODE"
            else:
                participant = char(sample, "paticipant")
                visit = char(sample, "timepoint")
                biological_sample = participant + "_" + visit
                response = char(sample, "response")
                outcome = char(sample, "outcome")
                disease = "microbiologically_confirmed_TB"
                replicate_status = "ONE_REPOSITORY_SAMPLE_PER_PARTICIPANT_VISIT"
            output.append(
                {
                    "accession": accession,
                    "gsm": sample["gsm"],
                    "title": one(sample, "Sample_title"),
                    "participant_id": participant,
                    "biological_sample_or_visit_id": biological_sample,
                    "visit": visit,
                    "disease_state": disease,
                    "response_raw": response,
                    "outcome_raw": outcome,
                    "technical_replicate_status": replicate_status,
                    "tissue": char(sample, "tissue") or one(sample, "Sample_source_name_ch1"),
                    "source_metadata_path": f"data/raw_metadata/cand_6237394f/{accession}_gsm_brief_{DATE}.soft",
                }
            )
    return output, parsed


def non_na(values: set[str]) -> set[str]:
    return {x for x in values if x not in {"", "NA"}}


def participant_summary(parsed: dict[str, list[dict]]) -> list[dict]:
    old = parsed["GSE89403"]
    old_people: dict[str, dict[str, set[str]]] = defaultdict(lambda: defaultdict(set))
    old_biological = Counter()
    old_tb_biological = Counter()
    for sample in old:
        pid = char(sample, "subject")
        for key in ("disease state", "treatmentresult", "timetonegativity", "time"):
            old_people[pid][key].add(char(sample, key))
        old_biological[char(sample, "sample_code")] += 1
        if char(sample, "disease state") == "TB Subjects":
            old_tb_biological[char(sample, "sample_code")] += 1
    old_tb = {pid: data for pid, data in old_people.items() if data["disease state"] == {"TB Subjects"}}
    old_outcomes = Counter(next(iter(non_na(data["treatmentresult"])), "NA") for data in old_tb.values())
    old_conversion = Counter(next(iter(non_na(data["timetonegativity"])), "NA") for data in old_tb.values())

    new = parsed["GSE295312"]
    new_people: dict[str, dict[str, set[str]]] = defaultdict(lambda: defaultdict(set))
    for sample in new:
        pid = char(sample, "paticipant")
        for key in ("outcome", "response", "timepoint"):
            new_people[pid][key].add(char(sample, key))
    new_baseline_people = {pid: data for pid, data in new_people.items() if "Baseline" in data["timepoint"]}
    new_outcomes = Counter(next(iter(non_na(data["outcome"])), "NA") for data in new_baseline_people.values())
    new_response = Counter(next(iter(non_na(data["response"])), "NA") for data in new_baseline_people.values())

    return [
        {
            "accession": "GSE89403",
            "repository_samples": len(old),
            "unique_all_participants": len(old_people),
            "eligible_TB_participants": len(old_tb),
            "biological_participant_visits": len(old_tb_biological),
            "replicate_structure": "TB participant-visits each have 2 technical replicates; all records=" + str(dict(sorted(Counter(old_biological.values()).items()))),
            "final_outcomes": str(dict(old_outcomes)),
            "response_endpoint": str(dict(old_conversion)),
            "baseline_n": sum("DX" in d["time"] for d in old_tb.values()),
            "early_landmark_n": sum("day_7" in d["time"] for d in old_tb.values()),
            "endpoint_gate": "PASS_FOR_MONTH2_CULTURE_CONVERSION; ONLY_8_NOT_CURED_EVENTS",
        },
        {
            "accession": "GSE295312",
            "repository_samples": len(new),
            "unique_all_participants": len(new_people),
            "eligible_TB_participants": len(new_baseline_people),
            "biological_participant_visits": len(new),
            "replicate_structure": "one sample per participant-visit in GEO brief",
            "final_outcomes": str(dict(new_outcomes)),
            "response_endpoint": str(dict(new_response)),
            "baseline_n": len(new_baseline_people),
            "early_landmark_n": sum("Week_2" in d["timepoint"] for d in new_people.values()),
            "endpoint_gate": "PASS_FOR_MONTH2_CULTURE_CONVERSION; ONLY_10_POOR_OUTCOME_EVENTS",
        },
    ]


def endpoint_crosswalk() -> list[dict]:
    return [
        {
            "accession": "GSE89403",
            "prediction_origin": "DX baseline; day 7 early landmark",
            "treatment_visits": "DX, day 7, week 4, week 24; limited week 8",
            "primary_response_definition": "time to MGIT negativity: Week04/08/12/24",
            "harmonized_fast": "negative by week 8 (Week04 or Week08)",
            "harmonized_slow": "negative after week 8 (Week12 or Week24)",
            "final_outcome": "Definite/Probable/Possible Cure, Not Cured, Unevaluable",
            "compatibility": "month-2 conversion compatible; final poor-outcome labels only approximately compatible",
            "evidence": "GEO series/sample metadata; PMID 29050771",
        },
        {
            "accession": "GSE295312",
            "prediction_origin": "Baseline; week 2 early landmark",
            "treatment_visits": "Baseline, week 2, months 2, 4, 6",
            "primary_response_definition": "Fast=negative culture by month 2; Slow=negative only after month 2",
            "harmonized_fast": "negative by month 2",
            "harmonized_slow": "negative after month 2",
            "final_outcome": "Cure, treatment failure, recurrent TB within one year",
            "compatibility": "month-2 conversion compatible; stronger final-outcome ascertainment than GSE89403",
            "evidence": "GEO metadata; DOI 10.3389/ftubr.2025.1540194",
        },
    ]


def file_manifest() -> list[dict]:
    pattern = re.compile(r'<a href="([^"/][^"]*)">[^<]+</a>\s+([0-9-]+)\s+([0-9:]+)\s+([0-9.]+[KMG]|-)')
    rows = []
    for path in sorted(RAW.glob("GSE*_directory_2026-08-22.html")):
        accession, area = path.name.split("_", 2)[:2]
        for filename, date, time, size in pattern.findall(path.read_text(encoding="utf-8")):
            rows.append(
                {
                    "accession": accession,
                    "repository_area": area,
                    "filename": filename,
                    "reported_size": size,
                    "last_modified_utc": f"{date} {time}",
                    "processed_or_raw": "processed" if ("matrix" in filename or "log2Exp" in filename) else "raw_or_filelist",
                    "downloaded": "NO",
                    "decision": "NOT_DOWNLOADED_PHASE0_NOVELTY_STOP",
                    "source_listing": str(path.relative_to(PROJECT)),
                }
            )
    return rows


def text(node: ET.Element | None) -> str:
    return "" if node is None else " ".join("".join(node.itertext()).split())


def literature_rows() -> list[dict]:
    query_hits: dict[str, list[str]] = defaultdict(list)
    for path in sorted(RAW.glob("pubmed_Q*_esearch_2026-08-22.json")):
        qid = path.name.split("_")[1]
        payload = json.loads(path.read_text(encoding="utf-8"))["esearchresult"]
        for pmid in payload["idlist"]:
            query_hits[pmid].append(qid)

    manual = {
        "29050771": ("ORIGINAL_GSE89403", "Original Catalysis-cohort signature paper."),
        "41691044": ("STRONGER_RECENT_DIRECT", "2026 recurrence/failure biomarker study within Pan-African TB Sequel with matched cases and longitudinal sampling."),
        "42085241": ("STRONGER_RECENT_DIRECT", "Brazil five-site study benchmarks 22 signatures in 296 recurrence-free cures and 66 unfavorable outcomes against WHO TPP."),
        "41282706": ("PREPRINT_OF_STRONGER_RECENT_DIRECT", "Preprint version of PMID 42085241."),
        "37471455": ("STRONGER_SYSTEMATIC_MULTICOHORT", "Systematic model discovery/validation across 57 transcriptomic studies for prognosis and treatment response."),
        "39911144": ("STRONGER_EXTERNAL_CULTURE_CONVERSION", "TB27 predicts time to culture conversion with an independent 34-patient validation cohort."),
        "35841871": ("STRONGER_EXTERNAL_POOR_OUTCOME", "Baseline and week-2 outcome signatures externally validated in an independent cohort."),
        "42419448": ("RECENT_DIRECT_MONITORING", "2026 longitudinal host-transcript/bacteriological treatment-monitoring comparison."),
        "42245132": ("RECENT_MULTICOHORT_MODEL", "2026 five-GEO culture-conversion model; crowded modeling landscape."),
        "34801869": ("RELATED_VALIDATED_SIGNATURE", "Published treatment monitoring/outcome biosignature."),
        "32451443": ("RELATED_VALIDATED_SIGNATURE", "RISK6 evaluated for risk, diagnosis and treatment response."),
        "35118358": ("RELATED_LONGITUDINAL_SIGNATURE", "Independent longitudinal R9 treatment-monitoring signature."),
    }
    xml_path = RAW / f"pubmed_Q1-Q4_unique_efetch_{DATE}.xml"
    root = ET.parse(xml_path).getroot()
    rows = []
    for article in root.findall("./PubmedArticle"):
        citation = article.find("./MedlineCitation")
        record = citation.find("./Article")
        pmid = citation.findtext("PMID") or ""
        title = text(record.find("ArticleTitle"))
        abstract = " ".join(text(x) for x in record.findall("./Abstract/AbstractText"))
        ids = {x.attrib.get("IdType"): x.text for x in article.findall("./PubmedData/ArticleIdList/ArticleId")}
        year = record.findtext("./Journal/JournalIssue/PubDate/Year") or record.findtext("./Journal/JournalIssue/PubDate/MedlineDate") or ""
        classification, reason = manual.get(pmid, ("OTHER_SCREENED", "No equal-or-stronger collision assigned from title/abstract."))
        rows.append(
            {
                "pmid": pmid,
                "doi": ids.get("doi", ""),
                "year": year,
                "title": title,
                "query_hits": " | ".join(sorted(query_hits.get(pmid, []))),
                "screening_class": classification,
                "screening_reason": reason,
                "abstract_excerpt": abstract[:800],
                "raw_source": str(xml_path.relative_to(PROJECT)),
            }
        )
    rows.append(
        {
            "pmid": "",
            "doi": "10.3389/ftubr.2025.1540194",
            "year": "2025",
            "title": "Targeted transcriptomic analyses of tuberculosis treatment response and outcomes in The Gambia",
            "query_hits": "Q3 | Q4 (web/Crossref/OpenAlex)",
            "screening_class": "ORIGINAL_GSE295312",
            "screening_reason": "Original publication for the proposed external cohort; develops 6- and 7-gene random-forest signatures and explicitly calls for external validation.",
            "abstract_excerpt": "GSE295312; 59 cure, 7 failure, 3 recurrent TB; fast versus slow response defined by month-2 culture conversion.",
            "raw_source": "data/raw_metadata/cand_6237394f/frontiers_gambia_fulltext_2026-08-22.html",
        }
    )
    return rows


def provenance() -> None:
    files = []
    for path in sorted(RAW.iterdir()):
        if path.is_file():
            files.append(
                {
                    "path": str(path.relative_to(PROJECT)),
                    "bytes": path.stat().st_size,
                    "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                }
            )
    payload = {
        "candidate_id": "CAND-ALL-6237394FD579",
        "generated_utc": datetime.now(timezone.utc).isoformat(),
        "data_boundary": "metadata/literature only; no expression matrix, RCC, FASTQ, or SRA downloaded",
        "databases": {
            "PubMed": "Q1-Q4 esearch; 55-record efetch union",
            "OpenAlex": "Q1-Q4 works searches",
            "Crossref": "Q1-Q4 works searches",
            "Semantic Scholar": "Q1-Q4 HTTP 429 on initial request and one retry",
            "GEO": "series brief, sample brief, and directory listings",
        },
        "raw_files": files,
    }
    PROVENANCE.mkdir(parents=True, exist_ok=True)
    (PROVENANCE / f"CAND_6237394F_PHASE0_MANIFEST_{DATE}.json").write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


def main() -> None:
    samples, parsed = sample_manifest()
    write_tsv(
        RESULTS / f"sample_manifest_metadata_only_{DATE}.tsv",
        samples,
        ["accession", "gsm", "title", "participant_id", "biological_sample_or_visit_id", "visit", "disease_state", "response_raw", "outcome_raw", "technical_replicate_status", "tissue", "source_metadata_path"],
    )
    write_tsv(
        RESULTS / f"participant_summary_{DATE}.tsv",
        participant_summary(parsed),
        ["accession", "repository_samples", "unique_all_participants", "eligible_TB_participants", "biological_participant_visits", "replicate_structure", "final_outcomes", "response_endpoint", "baseline_n", "early_landmark_n", "endpoint_gate"],
    )
    write_tsv(
        RESULTS / f"endpoint_crosswalk_{DATE}.tsv",
        endpoint_crosswalk(),
        ["accession", "prediction_origin", "treatment_visits", "primary_response_definition", "harmonized_fast", "harmonized_slow", "final_outcome", "compatibility", "evidence"],
    )
    write_tsv(
        RESULTS / f"processed_file_manifest_{DATE}.tsv",
        file_manifest(),
        ["accession", "repository_area", "filename", "reported_size", "last_modified_utc", "processed_or_raw", "downloaded", "decision", "source_listing"],
    )
    write_tsv(
        RESULTS / f"literature_screening_{DATE}.tsv",
        literature_rows(),
        ["pmid", "doi", "year", "title", "query_hits", "screening_class", "screening_reason", "abstract_excerpt", "raw_source"],
    )
    provenance()


if __name__ == "__main__":
    main()
