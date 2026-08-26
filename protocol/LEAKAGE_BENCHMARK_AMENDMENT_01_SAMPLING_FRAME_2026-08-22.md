# Leakage benchmark amendment 01: repair of the study sampling frame

Version: 1.0  
Registered: 2026-08-22 (Asia/Shanghai), before retrieval of any task-specific expression matrix or estimation of any predictive performance  
Applies to: `LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md`

## Reason for the amendment

The locked protocol says both that a task may qualify through repeated samples within one study and that screening starts from non-stopped rows of `candidate_registry.tsv`. These statements are operationally inconsistent because `candidate_registry.tsv` was constructed from multi-study semantic collision clusters. A single GEO study with deterministic participant repetition can therefore satisfy the scientific inclusion rule but be absent from the collision registry. This was detected from repository metadata alone; no task-specific expression values, labels, AUCs, p values, or performance contrasts had been accessed.

For example, the existing title registry contains studies with explicit participant and time labels that are not collision rows. Their existence demonstrates the sampling-frame defect but does not establish their final eligibility. They must pass the same endpoint, participant-count, temporal-landmark, processed-data, and reuse checks as every other study.

## Locked repair

The benchmark screening frame is expanded to the union of:

1. every non-stopped collision in `candidate_registry.tsv`; and
2. every study in the already harvested result-blind GEO registry that has a human bulk or targeted transcriptomic signal and either deterministic within-study participant repetition or a plausible compatible study group.

All 12,913 harvested GEO studies receive an automated ledger row. Automated rules may nominate a row for manual audit but cannot declare a task eligible. Studies sharing a PMID or BioProject are grouped before task counting so that assay splits and duplicate deposits cannot inflate the number of tasks or independent cohorts.

## Unchanged rules

The minimum opening gate remains at least eight eligible tasks spanning at least four disease/intervention families. All original participant-count, class-size, public-outcome, deterministic-linkage, deployment-time, processed-matrix, and reuse requirements remain unchanged. The fixed evaluation arms, primary learner, estimands, negative controls, direct-collision definition, and stop rules remain unchanged. A task cannot be included or excluded because of observed predictive performance or leakage magnitude.

## Audit consequence

The machine-generated `benchmark_task_eligibility_ledger.tsv` is a screening ledger, not proof of eligibility. Final `INCLUDE` decisions require a metadata evidence file documenting the participant key, visit key, outcome, deployment landmark, participant denominator, processed-data location, and independence grouping. Unresolved fields are coded `UNCLEAR` and do not pass the opening gate.
