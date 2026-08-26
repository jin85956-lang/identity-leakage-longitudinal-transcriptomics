# Phase-0 lock: unit-of-analysis and temporal leakage benchmark in public clinical transcriptomics

Version: 1.0  
Locked: 2026-08-22 (Asia/Shanghai), before task-specific expression retrieval or performance estimation  
Track: reusable methods/resource benchmark allowed by the Round-0 protocol

## Primary question

Across publicly reusable human clinical transcriptomic prediction tasks with repeated samples, how much optimistic performance is introduced by treating repository rows as independent observations rather than preserving participant, visit, technical-replicate, temporal-origin, and study boundaries?

This is an empirical benchmark of real public datasets and published modeling tasks. It is not a new leakage-detection software package and will not select examples because they produce a large performance drop.

## Fixed contribution boundary

The intended contribution is the combination of:

1. a repository-scale, auditable sampling frame derived from 12,913 GEO studies, 833,217 sample titles, 1,811 standardized study–modality rows, and 308 collision clusters;
2. manual reconstruction of participant–sample–visit–outcome lineage in every included task;
3. paired reanalysis of actual clinical prediction tasks under row-wise, participant-grouped, temporal-landmark, and study-held-out evaluation;
4. extraction of the validation unit and reported sample size from the associated publication;
5. a public task manifest and minimum reporting checklist.

The benchmark is distinct from `bioLeak` (arXiv:2604.10965), which contributes software, simulations, and one 14-study ovarian-survival case study, and from the 2026 GEO reprocessability audit (bioRxiv DOI 10.64898/2026.08.05.742891), which studies data availability and donor-count inflation but does not estimate prediction-performance inflation across clinical tasks.

## Sampling frame and inclusion

Start from every non-stopped collision in `candidate_registry.tsv`; do not nominate datasets from remembered performance. A task is eligible only when all are true:

- human primary participant material;
- bulk transcriptomic or targeted transcriptomic processed matrix is public and <=2 GB;
- participant-level clinical response, recurrence, progression, toxicity, survival, vaccine response, or microbiological response is public;
- at least 30 participants and at least 10 participants per outcome class for binary tasks, or an analyzable continuous/time-to-event outcome;
- at least two rows per participant for some or all participants (technical replicates, tissues, visits, or lesions), or at least two compatible independent studies for study-held-out evaluation;
- participant and visit linkage is deterministic without expression values;
- a plausible deployment time can be defined before the outcome;
- reuse terms permit secondary analysis.

Exclude diagnostic case-control tasks with one sample per participant and no external-study component, animal/model-system studies, cell lines/organoids, and tasks whose outcomes require guessing. Include null and inconvenient tasks once they meet the metadata gates.

## Result-blind task selection

Tasks are ranked only by linkage completeness, number of participants, repeated-measure structure, endpoint precision, processed-data accessibility, and independence of external cohorts. No AUC, p value, effect size, class separation, or published claim magnitude is used for inclusion.

The benchmark opens only if at least eight eligible tasks from at least four disease/intervention families are identified. The target is 12–20 tasks. Every screened task and exclusion reason remains in a benchmark eligibility ledger.

## Fixed evaluation arms

For each eligible binary task, use the same outcome and feature universe across arms:

1. `ROW_GLOBAL`: stratified row-wise five-fold CV with normalization/variance filtering estimated globally; included as a deliberately common but invalid comparator.
2. `ROW_NESTED`: row-wise five-fold CV with all preprocessing and feature filtering estimated inside training folds.
3. `PARTICIPANT_NESTED`: participant-grouped five-fold CV with nested preprocessing; all rows from one participant remain in one fold.
4. `LANDMARK_PARTICIPANT`: one prespecified sample/aggregate per participant available at the deployment landmark, with participant-grouped nested CV.
5. `STUDY_HELD_OUT`: leave-one-study-out evaluation when at least two compatible studies exist; no target-study labels are used for feature selection, scaling, thresholding, or calibration.

Technical replicates are averaged within biological sample before arms 3–5. Multiple tissues or visits are never averaged across a time boundary unless the aggregation is available at the locked deployment time.

## Models and preprocessing

The primary learner is ridge logistic regression. Secondary learners are unpenalized/simple logistic regression on prespecified low-dimensional signature scores and random forest. The benchmark is about evaluation design, not finding the best algorithm.

- Gene identifiers are mapped without outcome information.
- Platform-specific normalization already supplied by the repository is retained; additional centering/scaling is training-fold only.
- Variance filtering and any univariate filtering are training-fold only.
- Hyperparameter tuning is nested within each training fold.
- No synthetic oversampling is used in the primary analysis.
- Class weights, when needed, are learned from the training fold.
- Random seeds and complete specification curves are retained.

## Estimands

Primary estimand: within-task change in participant-level AUROC from `ROW_GLOBAL` to `PARTICIPANT_NESTED`, summarized across all eligible tasks by median, interquartile range, full range, sign consistency, and a task-level random-effects estimate.

Secondary estimands:

- decomposition into global-preprocessing and split-unit components using `ROW_NESTED`;
- change in AUPRC, Brier score, calibration slope/intercept, and balanced accuracy;
- change from internal participant-grouped CV to study-held-out performance;
- feature/signature stability across folds and studies;
- association of inflation with rows per participant, technical-replicate fraction, number of visits, batch–outcome association, and class imbalance;
- discrepancy between publication-reported `n` and reconstructable participant `n`.

Confidence intervals use participant-level bootstrap or study-level bootstrap as appropriate. No cell-, row-, or replicate-level bootstrap is allowed for participant-level claims.

## Negative controls

- labels permuted at the participant level, never row level;
- participant identifiers permuted within outcome strata to test the dependence mechanism;
- study-label prediction as a batch/domain-shift diagnostic;
- duplicate and near-duplicate detection before splitting;
- a label-free pipeline test confirming that task inclusion and feature harmonization do not depend on performance.

## Literature and paper audit

For each task, extract from the associated paper: claimed prediction time, outcome definition, stated `n`, true participant denominator where recoverable, validation unit, preprocessing position relative to splitting, feature-selection nesting, external-cohort independence, metrics, uncertainty, and code/data availability. Ambiguous reporting is coded `UNCLEAR`, not inferred as compliant or noncompliant.

Search PubMed, OpenAlex, Semantic Scholar, Crossref, arXiv, bioRxiv, and medRxiv through 2026-08-22 for direct empirical benchmarks. A direct collision is a study evaluating at least eight public human transcriptomic clinical tasks and estimating paired performance inflation from row-level versus participant/study-aware validation. Reviews, general guidelines, simulations, software papers, imaging-only audits, and single-dataset demonstrations are related work but not direct collisions.

## Stop rules

Stop this benchmark before matrix retrieval if fewer than eight eligible tasks exist, deterministic linkage cannot be achieved without author contact, or a direct equal-or-stronger empirical benchmark is found. After opening tasks, no task may be removed because leakage inflation is small, reversed, or null. The primary estimand and learner cannot be changed to make the benchmark look more dramatic.
