# Phase-0 feasibility lock: blood transcriptomic transport across tuberculosis treatment cohorts

Version: 1.0  
Locked: 2026-08-22 (Asia/Shanghai), before expression-matrix retrieval or expression–outcome inspection  
Candidate: `CAND-ALL-6237394FD579`

## Candidate question

Can an early whole-blood transcriptomic trajectory during standard tuberculosis treatment, developed in GSE89403, be tested without refitting in the newer GSE295312 cohort for participant-level unfavorable treatment outcome or objectively defined delayed response?

The preferred contribution is a rigorous external transportability study, not a newly optimized gene signature. A null transport result remains reportable if the cohorts and endpoints pass the feasibility gates.

## Provisional roles

- GSE89403: discovery/method-development cohort.
- GSE295312: provisional sealed external cohort. Metadata, sample linkage, outcomes, time points, platform, and file manifests may be inspected; no expression–outcome association or feature ranking may be inspected before a later holdout lock.

## Phase-0 extraction

For both studies reconstruct participant ID, sample ID, treatment day/week/month, baseline disease state, drug-sensitive versus resistant disease, treatment regimen, culture/smear conversion, final WHO-style outcome where available, recurrence/relapse, clinical covariates, technical batch, platform, and processed-file availability. Repository sample counts are not participant counts.

## Hard gates

1. Deterministic participant–sample–visit linkage from public metadata.
2. At least 40 discovery and 30 external participants with the locked outcome; alternatively at least 40 and 30 participants with a common quantitative longitudinal response endpoint.
3. A common prediction origin before the outcome occurs. The primary origin is baseline; the fixed early-treatment landmark is week 2 (allowed window days 7–21) if both cohorts contain it. Later landmarks may be sensitivity analyses only.
4. A common primary endpoint. Priority order fixed now: unfavorable final treatment outcome; relapse after apparent cure; delayed culture conversion at a common time; then a prespecified continuous microbiological burden slope. Surrogate labels cannot be substituted after expression is seen.
5. Comparable active-TB population and treatment context. Latent infection, vaccine/challenge studies, animal studies, in-vitro drug exposure, and purely diagnostic case-control samples are excluded.
6. Processed participant-level whole-blood expression is public and manageable without FASTQ/SRA or files over 2 GB.
7. GSE295312 is independent of GSE89403 and is not a repackaged subset, platform panel derived using its own outcomes, or cohort already used to tune the proposed signature.
8. No recent paper already performs equal-or-stronger external validation on these same cohorts and endpoint.

## Fixed analysis boundary if Phase 0 passes

The discovery stage must compare prespecified published TB response/risk signatures and simple clinical/time baselines. Any de-novo model is secondary and nested entirely in GSE89403. GSE295312 receives frozen feature definitions, transformations, coefficients, thresholds, and missing-data rules. Performance is participant-level and reported with calibration and decision-curve uncertainty; repeated samples never cross folds.

No matrix may be downloaded until Phase 0 confirms the outcome and participant denominators and completes the literature collision search.

## Literature collision search

Search PubMed, OpenAlex, Semantic Scholar, and Crossref through 2026-08-22 for:

1. `(tuberculosis OR TB) AND (treatment response OR treatment outcome OR culture conversion OR relapse) AND (whole blood OR blood) AND (transcriptom* OR RNA signature OR gene expression)`;
2. the same concepts plus `(external validation OR validation OR multicohort OR cross-cohort OR transportability)`;
3. exact accessions `GSE89403` and `GSE295312`, BioProject `PRJNA1254172`, PMID `29050771`, and exact associated titles;
4. citing and related works for the GSE89403 paper and any publication linked to GSE295312.

## Stop rules

Stop immediately if GSE295312 lacks public participant outcomes or deterministic linkage, contains fewer than 30 eligible participants, measures only cross-sectional diagnosis, or is a targeted panel selected using the same cohort outcome in a way that prevents an honest external test. Stop if the primary endpoints or prediction origins cannot be aligned without post hoc relabeling, or if a recent same-data validation already answers the question.
