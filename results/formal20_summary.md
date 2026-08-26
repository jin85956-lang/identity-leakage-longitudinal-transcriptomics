# formal20 benchmark summary

Run root: `PROJECT_ROOT/results/formal_benchmark_20x`

## Integrity

All 10 run-level QA checks: PASS.
Expected repetitions per task/arm: 20.
Guarded split rows with participant overlap: 0.
Study-held-out tasks observed: LB-TASK-08.

## Binary tasks

Across 10 binary tasks, the median of task-level median apparent AUROC optimism was 0.091 (task-level IQR 0.034 to 0.308); 10 tasks were positive and 0 were zero or negative.

Largest task-level median contrast: LB-TASK-03, row-wise AUROC 1.000 versus participant-grouped AUROC 0.480, apparent optimism 0.520.

- LB-TASK-01 (Ustekinumab induction remission in Crohn disease): median row-wise AUROC 0.605, participant-grouped AUROC 0.543, apparent optimism 0.065 (IQR 0.053 to 0.072); 20/20 repetitions positive.
- LB-TASK-02 (Early induction response in ulcerative colitis): median row-wise AUROC 0.894, participant-grouped AUROC 0.815, apparent optimism 0.088 (IQR 0.062 to 0.105); 19/20 repetitions positive.
- LB-TASK-03 (Omalizumab response in asthma): median row-wise AUROC 1.000, participant-grouped AUROC 0.480, apparent optimism 0.520 (IQR 0.458 to 0.552); 20/20 repetitions positive.
- LB-TASK-04 (Renal-compartment prediction of lupus-nephritis treatment response): median row-wise AUROC 0.443, participant-grouped AUROC 0.402, apparent optimism 0.002 (IQR -0.071 to 0.132); 10/20 repetitions positive.
- LB-TASK-05 (Enteric-fever development after human typhoid challenge): median row-wise AUROC 0.904, participant-grouped AUROC 0.470, apparent optimism 0.436 (IQR 0.400 to 0.495); 20/20 repetitions positive.
- LB-TASK-06 (Checkpoint-inhibitor response in melanoma): median row-wise AUROC 0.771, participant-grouped AUROC 0.672, apparent optimism 0.094 (IQR 0.069 to 0.125); 20/20 repetitions positive.
- LB-TASK-07 (Interferon-beta response in multiple sclerosis): median row-wise AUROC 0.782, participant-grouped AUROC 0.578, apparent optimism 0.156 (IQR 0.119 to 0.246); 20/20 repetitions positive.
- LB-TASK-08 (Biochemical recurrence after prostate-cancer surgery): median row-wise AUROC 0.620, participant-grouped AUROC 0.598, apparent optimism 0.024 (IQR -0.005 to 0.037); 12/20 repetitions positive.
- LB-TASK-09 (Early versus delayed sputum-culture conversion during tuberculosis treatment): median row-wise AUROC 0.932, participant-grouped AUROC 0.570, apparent optimism 0.359 (IQR 0.319 to 0.391); 20/20 repetitions positive.
- LB-TASK-10 (Chemotherapy response in ovarian cancer): median row-wise AUROC 0.506, participant-grouped AUROC 0.486, apparent optimism 0.018 (IQR -0.053 to 0.093); 11/20 repetitions positive.

## Continuous tasks

- LB-TASK-11 (Early clinical improvement in atopic dermatitis): median row-wise R2 0.451, participant-grouped R2 -0.083, apparent optimism 0.532 (IQR 0.495 to 0.607); 20/20 repetitions positive.
- LB-TASK-12 (Prospective influenza-season antibody response): median row-wise R2 0.910, participant-grouped R2 0.051, apparent optimism 0.859 (IQR 0.845 to 0.870); 20/20 repetitions positive.

These are empirical outputs, not task-selection criteria; all locked tasks remain included.
