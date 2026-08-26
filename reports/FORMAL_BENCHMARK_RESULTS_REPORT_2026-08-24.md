# Formal repeated benchmark results

Date: 2026-08-24  
Status: complete for 12/12 locked tasks; 20/20 repeated nested-CV runs per cross-validation arm; all formal-run and bootstrap QA checks pass.

## Primary binary-task synthesis

Across the 10 binary tasks, the median of task-level median apparent AUROC optimism (`ROW_GLOBAL - PARTICIPANT_NESTED`) was **0.091** (task-level IQR 0.034 to 0.308). A participant-within-task and task-resampling bootstrap gave a 95% confidence interval of **0.036 to 0.359**. All 10 task point estimates were positive, although lupus nephritis and ovarian cancer were effectively null with intervals spanning zero.

The secondary random-effects mean was 0.164 (95% CI 0.034 to 0.295) using REML with Hartung-Knapp inference. Heterogeneity was very high (I2=97.7%, tau2=0.0290), so the primary interpretation remains the task median, full task distribution, and explicit counterexamples rather than a universal common effect. The prespecified DerSimonian-Laird sensitivity estimate was 0.145 (95% CI 0.085 to 0.205).

## Task-level estimates

Binary rows report AUROC; continuous rows report R2. Performance columns are medians across 20 repetitions. The optimism estimate and confidence interval use paired arm contrasts and participant-level bootstrap, respectively.

| Task | Row-global | Participant-nested | Apparent optimism | Participant-bootstrap 95% CI | Positive repetitions |
|---|---:|---:|---:|---:|---:|
| Crohn disease | 0.605 | 0.543 | 0.065 | 0.040 to 0.086 | 20/20 |
| Ulcerative colitis | 0.894 | 0.815 | 0.088 | 0.036 to 0.133 | 19/20 |
| Asthma | 1.000 | 0.480 | 0.520 | 0.338 to 0.692 | 20/20 |
| Lupus nephritis | 0.443 | 0.402 | 0.002 | -0.059 to 0.102 | 10/20 |
| Typhoid challenge | 0.904 | 0.470 | 0.436 | 0.287 to 0.595 | 20/20 |
| Melanoma | 0.771 | 0.672 | 0.094 | 0.036 to 0.183 | 20/20 |
| Multiple sclerosis | 0.782 | 0.578 | 0.156 | 0.115 to 0.240 | 20/20 |
| Prostate cancer | 0.620 | 0.598 | 0.024 | -0.010 to 0.043 | 12/20 |
| Tuberculosis | 0.932 | 0.570 | 0.359 | 0.268 to 0.463 | 20/20 |
| Ovarian cancer | 0.506 | 0.486 | 0.018 | -0.063 to 0.098 | 11/20 |
| Atopic dermatitis (continuous) | 0.451 | -0.083 | 0.532 | 0.057 to 0.822 | 20/20 |
| Influenza-season response (continuous) | 0.910 | 0.051 | 0.859 | 0.808 to 0.927 | 20/20 |

The arm medians and median paired contrast need not be algebraically identical because the primary contrast is calculated within repetition before taking its median. This is most visible in small heterogeneous tasks such as lupus nephritis and is why the paired estimate, not the difference of two marginal medians, is the estimand.

## Localization of the failure

The median `ROW_GLOBAL - ROW_NESTED` preprocessing component was close to zero in every task (range approximately -0.006 to 0.003). In contrast, the median `ROW_NESTED - PARTICIPANT_NESTED` split-unit component was 0.061 in Crohn disease, 0.520 in asthma, 0.443 in typhoid challenge, 0.360 in tuberculosis, 0.574 R2 in atopic dermatitis, and 0.855 R2 in the influenza task. Thus, the dominant failure is the unit assigned to folds rather than whether outcome-blind variance filtering and scaling are fitted globally.

## Deployment landmark and independent-study transport

The deployment-landmark arm often fell below the repeated-specimen participant-grouped arm, especially in ulcerative colitis, asthma, melanoma, multiple sclerosis, and the two continuous tasks. This distinguishes split leakage from a second problem: using specimens that would not exist at the intended prediction time.

The prostate task provides the independent-study counterexample. Internal participant-grouped AUROC was 0.598 and internal row-wise optimism was only 0.024, but the locked study-held-out AUROC was 0.330, with calibration slope -0.458. Patient identity leakage and cross-study domain shift are therefore empirically distinct failure modes.

## Integrity and uncertainty QA

All 10 formal run-level checks passed: 12 locked tasks and arms were present; every CV arm had repetitions 1-20; metric keys were unique; participant-grouped, landmark, and study-held-out splits had zero participant overlap; only the independent prostate task used study holdout; paired row fold maps were identical; participant and landmark fold maps were aligned; and no runtime warnings were recorded.

All 10 uncertainty checks also passed: 2,000 participant/task bootstraps used the locked seed, all task points lay within their bootstrap intervals, probabilities were valid, and both locked random-effects estimators were present.

## Machine-readable outputs

- `results/formal_benchmark_20x/formal20_summary.md`
- `results/formal_benchmark_20x/formal20_split_qa.tsv`
- `results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv`
- `results/formal_benchmark_20x/participant_and_task_bootstrap_meta_summary.tsv`
- `results/formal_benchmark_20x/random_effects_meta_analysis.tsv`
- `results/formal_benchmark_20x/bootstrap_uncertainty_qa.tsv`
