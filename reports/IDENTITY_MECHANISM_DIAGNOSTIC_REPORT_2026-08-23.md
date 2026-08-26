# Identity-mechanism diagnostic report

Date: 2026-08-23  
Status: complete for all 12 locked tasks; all run-level QA checks pass.

## Question

Can row-wise evaluation predict a participant-level outcome by recognizing the participant rather than learning a transportable outcome signal?

The diagnostic uses a label-free 500-feature expression fingerprint and one-nearest-neighbor prediction. For each test specimen, only training specimens can be neighbors. The same 20 five-fold seed schedule is evaluated with rows split independently and with all specimens from a participant kept together. Performance is always calculated after averaging predictions to one value per participant.

## True-outcome diagnostic

| Task | Outcome metric | Row-wise 1-NN | Participant-grouped 1-NN | Row minus participant | Same-participant eligible neighbor |
|---|---:|---:|---:|---:|---:|
| Crohn disease | AUROC | 0.859 | 0.486 | 0.369 | 0.596 |
| Ulcerative colitis | AUROC | 0.855 | 0.736 | 0.112 | 0.291 |
| Asthma | AUROC | 1.000 | 0.640 | 0.360 | 0.887 |
| Lupus nephritis | AUROC | 0.513 | 0.536 | -0.007 | 0.004 |
| Typhoid challenge | AUROC | 0.878 | 0.483 | 0.398 | 0.750 |
| Melanoma | AUROC | 0.808 | 0.489 | 0.319 | 0.632 |
| Multiple sclerosis | AUROC | 0.630 | 0.671 | -0.038 | 0.000 |
| Prostate cancer | AUROC | 0.565 | 0.554 | 0.006 | 0.011 |
| Tuberculosis | AUROC | 0.939 | 0.489 | 0.445 | 0.797 |
| Ovarian cancer | AUROC | 0.462 | 0.464 | 0.000 | 0.075 |
| Atopic dermatitis | R2 | 0.382 | -0.530 | 0.922 | 0.406 |
| Influenza-season response | R2 | 0.371 | -0.051 | 0.424 | 0.339 |

Natural counterexamples are retained. Lupus nephritis and multiple sclerosis have almost no same-participant eligible nearest neighbors and show no positive 1-NN inflation. Prostate and ovarian tasks likewise show little inflation. These results argue against a universal model artifact and link the effect to recoverable identity structure.

## Participant-label permutation negative control

For each of 100 permutations per task, outcomes were shuffled across participants and then propagated to every specimen from that participant. Thus, the permuted labels contain no biological outcome signal but remain consistent within participant. Row-level label permutation was not used.

| Task | Outcome metric | Row-wise, permuted | Participant-grouped, permuted | Row minus participant | Positive permutations |
|---|---:|---:|---:|---:|---:|
| Crohn disease | AUROC | 0.846 | 0.495 | 0.349 | 100/100 |
| Ulcerative colitis | AUROC | 0.729 | 0.502 | 0.224 | 99/100 |
| Asthma | AUROC | 1.000 | 0.459 | 0.541 | 100/100 |
| Lupus nephritis | AUROC | 0.475 | 0.507 | -0.017 | 40/100 |
| Typhoid challenge | AUROC | 0.870 | 0.485 | 0.367 | 100/100 |
| Melanoma | AUROC | 0.822 | 0.506 | 0.308 | 100/100 |
| Multiple sclerosis | AUROC | 0.502 | 0.500 | 0.000 | 45/100 |
| Prostate cancer | AUROC | 0.502 | 0.492 | 0.007 | 59/100 |
| Tuberculosis | AUROC | 0.917 | 0.512 | 0.404 | 100/100 |
| Ovarian cancer | AUROC | 0.539 | 0.520 | 0.039 | 64/100 |
| Atopic dermatitis | R2 | 0.060 | -0.659 | 0.640 | 100/100 |
| Influenza-season response | R2 | 0.357 | -0.213 | 0.557 | 100/100 |

Among the 10 binary tasks, the mean fraction of row-wise test specimens whose nearest eligible training specimen was the same participant was strongly associated with arbitrary-label optimism: Spearman rho 0.976, two-sided task-label permutation p=0.000040 (100,000 null permutations).

## Interpretation

The negative control gives the predictor arbitrary participant labels that cannot encode treatment response or prognosis. High row-wise performance therefore has only one available route: recognizing a participant whose other specimen is in training and retrieving that participant's arbitrary label. Participant grouping closes that route and returns performance to chance. The natural low-identity tasks provide internal falsification controls.

This diagnostic is mechanistic, not a proposed clinical learner. It does not imply that all row-wise optimism is identity leakage or that participant grouping solves study-level domain shift. Those claims remain separated in the primary ridge benchmark and the independent prostate study holdout.

## Machine-readable outputs

- `results/identity_knn_diagnostic_20x/identity_knn_diagnostic_summary.tsv`
- `results/identity_knn_diagnostic_20x/identity_knn_diagnostic_qa.tsv`
- `results/identity_knn_participant_label_permutation_100x/participant_label_permutation_summary.tsv`
- `results/identity_knn_participant_label_permutation_100x/participant_label_permutation_identity_association.tsv`
- `results/identity_knn_participant_label_permutation_100x/participant_label_permutation_qa.tsv`
