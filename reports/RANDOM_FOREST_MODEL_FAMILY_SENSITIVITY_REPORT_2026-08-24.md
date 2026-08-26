# Random-forest model-family sensitivity

Date: 2026-08-24  
Status: complete for all 12 locked tasks; five repetitions per evaluation arm; all QA checks pass.

## Design and analysis status

This sensitivity analysis was specified after the primary ridge results were known but before any random-forest result was computed or inspected. It is therefore a post-primary model-family sensitivity, not a result-blind confirmatory analysis.

Each task was evaluated with a fixed `ranger` random forest under `ROW_NESTED` and `PARTICIPANT_NESTED`. The first five locked repetition seeds and the same fold-generation rules as the primary analysis were used. Preprocessing was fitted within each outer training fold, at most 500 variance-ranked features were retained, and the forest used 500 trees, `mtry=floor(sqrt(p))`, and minimum node size 5 without outcome-driven hyperparameter search.

## Results

Across the 10 binary tasks, the median task-level row-wise minus participant-grouped AUROC contrast was **0.148** (task IQR 0.054 to 0.307). All 10 binary-task point estimates were positive. The two continuous-task R2 contrasts were 0.157 for atopic dermatitis and 0.158 for influenza-season antibody response.

| Task | Row-nested | Participant-nested | Split-unit optimism | Positive repetitions |
|---|---:|---:|---:|---:|
| Crohn disease | 0.662 | 0.553 | 0.108 | 5/5 |
| Ulcerative colitis | 0.895 | 0.874 | 0.024 | 4/5 |
| Asthma | 1.000 | 0.586 | 0.414 | 5/5 |
| Lupus nephritis | 0.518 | 0.471 | 0.068 | 5/5 |
| Typhoid challenge | 0.879 | 0.435 | 0.469 | 5/5 |
| Melanoma | 0.731 | 0.528 | 0.203 | 5/5 |
| Multiple sclerosis | 0.680 | 0.640 | 0.049 | 4/5 |
| Prostate cancer | 0.675 | 0.660 | 0.015 | 3/5 |
| Tuberculosis | 0.957 | 0.593 | 0.341 | 5/5 |
| Ovarian cancer | 0.477 | 0.340 | 0.188 | 5/5 |
| Atopic dermatitis (R2) | 0.115 | -0.034 | 0.157 | 5/5 |
| Influenza-season response (R2) | 0.254 | 0.096 | 0.158 | 5/5 |

The binary result is comparable in direction and broad magnitude to the 500-feature ridge specification curve, whose cross-task median was 0.113. The continuous random-forest effects are smaller than their ridge counterparts, demonstrating model-family heterogeneity in magnitude while preserving the direction of the split-unit failure.

## Interpretation boundary

The sensitivity analysis shows that the row-wise advantage is not confined to ridge regression. It does not establish one universal inflation magnitude across algorithms, and it does not replace the result-blind primary ridge analysis.

## QA and machine-readable outputs

All six checks passed: all 12 tasks and five repetitions were present, both arms were complete, participant-grouped folds had zero participant overlap, no fold exceeded the 500-feature cap, and no runtime warnings were recorded.

- `results/random_forest_sensitivity_5x/random_forest_task_estimates.tsv`
- `results/random_forest_sensitivity_5x/random_forest_cross_task_summary.tsv`
- `results/random_forest_sensitivity_5x/random_forest_qa.tsv`
