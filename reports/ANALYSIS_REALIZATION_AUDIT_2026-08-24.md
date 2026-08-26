# Analysis-realization audit

Date: 2026-08-24

This audit maps the Phase-0 protocol to the analyses actually performed. It is intentionally explicit about substitutions and non-implemented secondary items. None of the changes below alters the 12 locked tasks, their outcomes, or the primary ridge estimand.

| Protocol item | Status | Realization or disposition |
|---|---|---|
| Result-blind sampling frame and locked task inclusion | COMPLETE | Twelve tasks were locked before expression-based performance inspection; null, small, and reversed secondary results were retained. |
| `ROW_GLOBAL`, `ROW_NESTED`, `PARTICIPANT_NESTED`, and `LANDMARK_PARTICIPANT` | COMPLETE | Twenty repetitions of five-fold cross-validation per arm; paired row folds and paired participant folds were aligned. |
| `STUDY_HELD_OUT` when compatible independent studies exist | COMPLETE WHERE ELIGIBLE | Implemented for the two-cohort prostate task. The paired MS deposits contain the same participants and are not independent. GSE295312 was not admitted to the TB task object because its targeted 773-transcript platform did not provide the same locked feature universe as GSE89403; the benchmark did not retrofit a signature after inspecting results. |
| Primary ridge learner | COMPLETE | Nested ridge logistic or linear regression with fold-local preprocessing and tuning. |
| AUROC/R2 primary metrics and AUPRC, Brier, calibration, balanced accuracy, RMSE and MAE secondary metrics | COMPLETE | All are present in task-level machine-readable outputs; the main cross-task synthesis emphasizes AUROC or R2. |
| Participant bootstrap, task bootstrap, and random-effects synthesis | COMPLETE | Two thousand resamples; REML/Hartung-Knapp primary random-effects sensitivity and DerSimonian-Laird secondary sensitivity. |
| Random forest secondary learner | COMPLETE POST-PRIMARY SENSITIVITY | A fixed five-repetition `ranger` analysis was specified on 2026-08-24 before any random-forest result was inspected. All 12 task point estimates were positive and all QA checks passed. It is labeled post-primary because primary ridge results were already known. |
| Prespecified low-dimensional signature-score models | NOT IMPLEMENTED | No defensible common signature exists across 12 unrelated diseases and platforms. Constructing task-specific signatures after task assembly would change the project into outcome-specific model development and create unequal evidence across tasks. |
| Feature/signature stability across folds and studies | PARTLY SUPERSEDED | Ridge feature selection is variance-based and coefficients are dense, so a selected-gene stability estimand is not meaningful. Feature-cap specification curves test dependence on feature-space size; no biological signature-stability claim will be made. |
| Inflation associations with repeated-row structure, technical-replicate fraction, visit count, batch-outcome association, and class imbalance | PARTLY SUPERSEDED | The direct label-free same-participant-neighbor fraction was available in every task and was tested against arbitrary-label optimism. With only 10 binary tasks, a multi-predictor ecological analysis would be unstable. Simple task descriptors may be reported descriptively, but no causal moderator model will be claimed. |
| Discrepancy between publication-reported sample size and reconstructable participant count | NOT ESTIMABLE FOR THE LOCKED TASKS | Most source papers did not model the benchmark's locked outcome, so their reported denominators are not commensurable with the reconstructed prediction tasks. Source-paper validation units were audited without accusing original data generators. |
| Participant-level label permutation | COMPLETE | One hundred permutations per task; labels were shuffled across participants and propagated to all samples of each participant. |
| Participant-identifier permutation within outcome strata | NOT IMPLEMENTED; REPLACED BY DIRECT CONTROL | Identifier scrambling has ambiguous semantics: row-wise prediction does not use identifiers, whereas grouped CV would use synthetic groups. Participant-label permutation directly asks whether identity can retrieve arbitrary labels and is therefore the primary mechanism control. |
| Study-label prediction | NOT IMPLEMENTED AS A SEPARATE MODEL | Only one task had eligible independent studies. Its study-held-out AUROC and calibration failure directly quantify cross-study transport failure; the manuscript will not generalize a one-task batch classifier. |
| Duplicate and near-duplicate detection | COMPLETE | No exact duplicate sample IDs, biological-sample IDs, or expression fingerprints; no nearest correlations above 0.9999. |
| Feature-cap specification curve | COMPLETE | All 12 tasks at 250, 500, 1,000, 2,000, and 5,000 features with fold-map identity QA. |
| Exact computational environment and code/protocol checksums | COMPLETE | R environment, package versions, session information, and SHA-256 checksums captured under `results/reproducibility`. |

## Reporting consequence

The manuscript will distinguish the result-blind primary ridge benchmark, analyses added before their own results were inspected, and analyses not implemented. It will not describe all Phase-0 secondary ideas as completed or prespecified confirmatory analyses.
