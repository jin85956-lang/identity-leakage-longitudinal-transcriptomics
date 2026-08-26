# Phase-0 opening decision: GO

Decision date: 2026-08-22  
Decision made before downloading any task expression matrix or estimating any predictive performance.

## Gate results

The repaired result-blind sampling frame contains all 12,913 harvested GEO studies. Automated screening nominated 68 high-priority studies for manual linkage audit. Compact GEO metadata were retrieved for 25 priority studies, stripped of expression-table previews, and the temporary source files were deleted after sample-count reconciliation.

Twelve tasks were locked and reconstructed from public metadata. They span Crohn disease, ulcerative colitis, asthma, lupus nephritis, typhoid challenge, melanoma, multiple sclerosis, prostate cancer, tuberculosis, ovarian cancer, atopic dermatitis, and acute respiratory viral infection. Participant denominators range from 30 to 617. Each binary task has at least 30 analyzable participants and at least 10 participants in each outcome class at the deployment landmark; two tasks use prespecified continuous outcomes. Every task has deterministic participant linkage and a public processed matrix or count table below 2 GB. Two tasks have planned study-held-out components.

The formal literature audit found no study meeting the locked direct-collision definition. The field is crowded, and several recent single-dataset, simulation, software, imaging and cell-line studies are close precedents, but none combines at least eight public human clinical transcriptomic tasks with paired row-, participant-, temporal- and study-aware evaluation.

The opening criteria are therefore met: 12 eligible tasks, 12 disease/intervention families, deterministic linkage, accessible processed data, and no direct equal-or-stronger collision.

## Conditions of the GO decision

All 12 tasks remain in the benchmark even if leakage inflation is zero, small, reversed, or inconvenient. Borderline tasks are retained with flags: the melanoma responder class is exactly 10, and the multiple-sclerosis task has exactly 30 analyzable participants. Expression retrieval is limited to the locked processed files; no FASTQ, SRA or raw archive is authorized. The 7.5 GB GSE207465 raw archive remains excluded. Model, primary estimand, and task definitions cannot be changed in response to performance.

Evidence: `results/benchmark_task_metadata_audit_2026-08-22.tsv`, `protocol/LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv`, `data/provenance/LEAKAGE_CANDIDATE_GEO_FILE_INDEX_2026-08-22.tsv`, and `reports/LEAKAGE_BENCHMARK_COLLISION_AUDIT_2026-08-22.md`.
