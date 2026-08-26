# Feature-cap specification curve

Date: 2026-08-24  
Status: complete for all 12 locked tasks at maximum fold-local feature counts of 250, 500, 1,000, 2,000, and 5,000.

## Design

The sensitivity analysis compares `ROW_NESTED` with `PARTICIPANT_NESTED`, so missingness handling, variance ranking, imputation, centering, scaling, and ridge tuning are estimated only in training data for both arms. The 250-2,000-feature runs use five repetitions. The first five repetitions of the locked 5,000-feature formal analysis are the reference. All caps reuse exactly the same fold maps.

## Cross-task results

| Outcome type | Feature cap | Tasks | Median task optimism | Task IQR | Positive tasks |
|---|---:|---:|---:|---:|---:|
| Binary AUROC | 250 | 10 | 0.126 | 0.077 to 0.311 | 8/10 |
| Binary AUROC | 500 | 10 | 0.113 | 0.078 to 0.283 | 9/10 |
| Binary AUROC | 1,000 | 10 | 0.128 | 0.072 to 0.278 | 9/10 |
| Binary AUROC | 2,000 | 10 | 0.110 | 0.062 to 0.290 | 9/10 |
| Binary AUROC | 5,000 | 10 | 0.083 | 0.057 to 0.303 | 9/10 |
| Continuous R2 | 250 | 2 | 0.345 | 0.335 to 0.355 | 2/2 |
| Continuous R2 | 500 | 2 | 0.539 | 0.528 to 0.550 | 2/2 |
| Continuous R2 | 1,000 | 2 | 0.644 | 0.627 to 0.661 | 2/2 |
| Continuous R2 | 2,000 | 2 | 0.708 | 0.646 to 0.769 | 2/2 |
| Continuous R2 | 5,000 | 2 | 0.723 | 0.661 to 0.786 | 2/2 |

## Direction stability

Crohn disease, ulcerative colitis, asthma, typhoid challenge, melanoma, multiple sclerosis, tuberculosis, ovarian cancer, and both continuous tasks had positive split-unit optimism at all five feature caps. Prostate cancer was positive at four of five caps and remained a small-effect task. Lupus nephritis was negative at all five caps in the five-repetition split-unit specification, providing a retained counterexample.

The two continuous tasks show a clear magnitude dependence on the number of available features, but their direction does not change. This should be reported as model-capacity heterogeneity rather than hidden behind a single robustness claim. The binary cross-task conclusion is not driven by the 5,000-feature cap; its median effect is similar or larger at smaller caps.

## QA

All six checks passed: 12 tasks and five caps were present, every task/cap contained repetitions 1-5, participant-grouped folds had zero participant overlap, all fold maps matched the 5,000-feature reference, and no runtime warnings were recorded.

## Machine-readable outputs

- `results/feature_cap_sensitivity_5x/feature_cap_task_estimates.tsv`
- `results/feature_cap_sensitivity_5x/feature_cap_cross_task_summary.tsv`
- `results/feature_cap_sensitivity_5x/feature_cap_direction_stability.tsv`
- `results/feature_cap_sensitivity_5x/feature_cap_qa.tsv`
