# Phase-0 stop report: postoperative Crohn recurrence transcriptomics

Candidate: `CAND-ALL-F7957FF4CEAC`  
Decision date: 2026-08-22  
Decision: **STOP — do not download or analyze expression matrices**

## Decision

The data are real and individually valuable, but they do not support a sufficiently novel, leakage-free cross-cohort manuscript under the locked design. Two non-repairable failures are present.

First, the proposed prediction architecture is not transportable. GSE186582 has transcriptomes from resection-time tissue and a six-month recurrence outcome, so it can support development of a surgery-time predictor. GSE344060 and the postoperative subset of GSE102133 contain biopsies collected at the same postoperative endoscopy that determines recurrence. They can classify or describe existing recurrence, but cannot externally validate prediction from the time of surgery. Calling this external prognostic validation would introduce temporal leakage.

Second, the exact scientific space is already occupied. The GSE344060 discovery paper used GSE186582 as its Affymetrix replication cohort for the sex-conditioned recurrence finding. A separate 2026 paper, CrohnTwin-X, already used GSE186582 and GSE102133 to construct a 17-gene recurrence model with claimed external validation. In addition, a 2026 Gastroenterology paper identified GPX4 and validated it in three independent ileocolic-resection cohorts totaling 241 participants plus experimental models. A new analysis of the same public cohorts would be weaker and incremental even if executed with stricter statistics.

## Hard-gate audit

| locked gate | result | evidence |
| --- | --- | --- |
| deterministic participant/visit linkage | **fail** | GSE344060 contains 339 samples from 267 participants in the abstract/methods (268 elsewhere in the paper), including 70 serially sampled people, but GEO brief metadata do not expose the participant mapping |
| postoperative endpoint | pass for three datasets | GSE186582, GSE102133, and GSE344060 all contain postoperative endoscopic recurrence; GSE221161 does not |
| compatible time architecture | **fail for prediction** | only GSE186582 has surgery-time expression followed by a six-month outcome; the other two measure expression concurrently with the recurrence-defining endoscopy |
| Rutgeerts compatibility | pass/limited | GSE186582 has raw i0–i4 categories; GSE102133 has i0, i1, and >=i2b groups; GSE344060 publishes only the i2b+ versus i2a-or-lower dichotomy |
| effective participant count | fail as a clean three-study validation design | GSE186582 has 204 CD participants and 121 M6 biopsies; GSE102133 has only 33 postoperative participants; GSE344060 has adequate paper-level size but unreconstructable public linkage |
| processed-data accessibility | pass | public processed files are 37M, 14M, and 9.9M; none was downloaded because later gates failed |
| recent-literature whitespace | **fail** | direct same-dataset and same-claim publications exist in 2026 |

## Reconstructed data structure

- GSE186582: 489 repository samples, 204 reconstructable CD participants, 121 participants with M6 biopsies. M6 categories are i0=37, i1=21, i2a=17, i2b=19, i3=11, and i4=16. The author-defined `>i0` recurrence field is not the same as the locked `>=i2b` primary endpoint, but raw categories permit prespecified harmonization.
- GSE102133: 77 total samples, of which only 33 are postoperative: i0=3, i1=6, and >=i2b=24. The other samples are controls, newly diagnosed CD, or late-stage CD.
- GSE344060: 339 postoperative biopsies, with 237 first, 95 second, and 7 third-or-later endoscopies. GEO gives 96 recurrent, 241 nonrecurrent, and 2 missing/dot labels. The paper states that 70 participants were sampled serially, but the public GEO sample labels do not deterministically reveal those repeats.
- GSE221161: diagnostic pediatric biopsies with later complications or surgery; it is not a postoperative recurrence cohort and is excluded.

The complete 905-row metadata-only reconstruction is in `results/cand_f7957/sample_manifest_metadata_only_2026-08-22.tsv`.

## Literature collision audit

Databases searched were PubMed, PMC, OpenAlex, Crossref, and Semantic Scholar. PubMed returned 10 records for the main transcriptomic query, 1 for the validation-restricted query, 17 for exact accession searches, and 7 for the prediction query; the deduplicated union was 31 records. OpenAlex returned 72, 4, 0, and 101 records respectively. Crossref returned broad ranked result sets and the first 50 per query were preserved. Semantic Scholar returned 38 records for Q1; Q2–Q4 returned HTTP 429 both initially and on the single permitted retry, which is recorded rather than hidden.

Decisive records are:

1. Gettler et al. *Postoperative Ileum Transcriptomics Implicate Sex-Biased Mechanisms in Crohn's Disease Recurrence.* Gastroenterology. DOI `10.1053/j.gastro.2025.08.038`; PMID `41251630`. GSE344060 paper; explicitly replicates sex effects in the GSE186582 Affymetrix cohort.
2. *CrohnTwin-X: An explainable digital twin framework for predicting postoperative recurrence in Crohn's disease using multi-omics and clinical features.* Computer Methods and Programs in Biomedicine. DOI `10.1016/j.cmpb.2026.109379`; PMID `42030700`. Uses GSE186582 and GSE102133 directly.
3. *Identification of a Druggable Target That Predicts Postoperative Crohn's Disease Recurrence.* Gastroenterology. DOI `10.1053/j.gastro.2026.02.035`; PMID `41850538`. Transcriptomic discovery plus three independent cohorts and experimental validation.
4. *Identification of Potential Genes and Critical Pathways in Postoperative Recurrence of Crohn's Disease by Machine Learning And WGCNA Network Analysis.* DOI `10.2174/1389202924666230601122334`; PMID `37994325`. Prior GSE186582 reanalysis.
5. *Predicting Risk of Postoperative Disease Recurrence in Crohn's Disease: Patients With Indolent Crohn's Disease Have Distinct Whole Transcriptome Profiles at the Time of First Surgery.* DOI `10.1093/ibd/izy228`; PMID `29982468`. Independent surgery-time transcriptomic prior art.

Raw database responses and the 31-record screening table are retained under `data/raw_metadata/cand_f7957/` and `results/cand_f7957/literature_screening_2026-08-22.tsv`.

## Data and storage decision

No series expression matrix, CEL archive, count matrix, FASTQ, or SRA file was downloaded. Only GEO brief metadata, small directory listings, PubMed/OpenAlex/Crossref/Semantic Scholar metadata, and one PMC JATS article were retained. The large 2.2G raw GSE186582 archive was never downloaded. There are no temporary or failed zero-byte download files in the candidate directory.

## Reusable methodological signal

This failure reveals a potentially broader benchmark question: public postoperative transcriptomic papers may conflate biopsies with participants, mix surgery-time prediction with concurrent recurrence classification, or label an endpoint-cohort split as external validation despite incompatible time origins. That observation is not promoted as a new candidate here. It should compete, under the same result-blind rules, against the remaining candidate pool before any broader benchmark protocol is opened.
