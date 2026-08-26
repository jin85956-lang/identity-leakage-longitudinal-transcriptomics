# Result-blind implementation amendment

Document initiated: 2026-08-23  
Last amended: 2026-08-24  
Timing: the fixed primary preprocessing rules in the opening sections were recorded after file/container integrity checks and task-manifest reconstruction but before empirical model performance was computed. Later sections explicitly identify post-run computational QA corrections or sensitivity analyses; each was specified before its corresponding result was inspected, and none was used to add, remove, or redefine a locked task or outcome.

## Fixed high-dimensional filtering rule

The raw feature universe remains the repository-deposited feature universe after outcome-blind identifier mapping and duplicate-feature aggregation. After missingness and non-zero variance gates, each preprocessing fit retains at most the 5,000 features with the largest variance in its estimation data. For `ROW_GLOBAL`, that estimation data are deliberately global. For all nested or held-out arms, ranking is fitted only in the corresponding training data. The cap is fixed across tasks and arms and is not changed in response to AUC, R2, leakage magnitude, or runtime results.

This rule makes the nested benchmark computationally feasible while retaining the protocol's intended contrast between global and training-fold-only variance filtering.

## Fixed ovarian-array transform

`GSE319500_Normalized_signal_intensities.txt.gz` contains repository-normalized values on a linear intensity scale. Before cross-validation, all values receive the label-free, sample-independent transform `log2(x + 1)`. No outcome information, fold membership, or performance result is used by this transform.

## Identifier harmonization

The GPL10558 public annotation dated 2016-08-09 is used only to map Illumina probe identifiers to gene symbols for the prespecified two-study prostate task. Multi-symbol annotations use the first repository-listed symbol, and duplicate symbols are averaged without reading outcomes. The downloaded annotation file has SHA-256 `c914fdbe1130906ce3b9c97f5a75280591c89c617c168fb687c641f683e76b45`.

These implementation rules are now frozen for the primary benchmark.

## Paired random-split specification

All four cross-validation arms use the same repetition seed. Consequently, `ROW_GLOBAL` and `ROW_NESTED` have identical row folds, while `PARTICIPANT_NESTED` and `LANDMARK_PARTICIPANT` have aligned participant-fold assignments whenever their participant universes match. The fold-generating unit still differs between row-wise and participant-wise arms, as required by the estimand. This alignment removes avoidable Monte Carlo noise from paired arm contrasts. It was fixed after pipeline-only single-repeat trials and before any formal repeated benchmark.

## Study-held-out eligibility

`STUDY_HELD_OUT` is enabled only for tasks whose included task object contains independent study cohorts. It is enabled for the two-cohort prostate task. It is not enabled for the multiple-sclerosis task because GSE113004 and GSE113006 are paired pre/post-injection assays from the same participants, not independent cohorts. The engine additionally stops if any participant identifier overlaps between a held-out study and its training studies.

## Computational equivalence optimization

Column standard deviations are computed with `matrixStats::colSds` instead of base-R column-wise `apply(sd)`. This changes only the implementation speed of the already locked variance calculation, not its input data, ranking rule, folds, or estimand.

## Continuous-outcome repeated-fold randomization correction

A pipeline audit after the first formal continuous task showed that the initial continuous-outcome fold function sorted outcomes and assigned a fixed balanced fold pattern. Random noise broke exact outcome ties but did not vary assignments when outcomes were unique; consequently, repeated participant-grouped CV could reuse the same folds. No binary task is affected because binary folds already randomize within class.

The continuous rule is corrected before any continuous result is admitted to the formal synthesis: participants/rows are ordered by outcome, divided into adjacent blocks of up to `k`, and the `k` fold labels are randomly permuted within each block using the repetition seed. This preserves local outcome balance and makes repeated CV genuinely repeated. The earlier atopic-dermatitis output and the partial influenza run are quarantined and excluded. Both continuous tasks are rerun from repetition 1.

## Checkpointed execution

The 617-participant Crohn task caused the local WSL computation environment to restart after roughly one hour because all 20 repetitions' intermediate objects accumulated in one R process. It produced no formal output. To reduce peak memory without changing any analysis decision, selected large tasks are executed as one process per repetition using the exact original repetition seeds and then deterministically merged. A unit test confirms that a checkpoint started at repetition 2 exactly matches repetition 2 of a two-repetition run. Checkpoint completeness, repetition numbering, guarded-split overlap, and output merging are programmatically audited.

## Result-invariant memory optimization for the Crohn checkpoints

The local WSL environment subsequently restarted during Crohn repetition 3 even under one-process-per-repetition execution. The engine was therefore given a result-invariant memory optimization before that incomplete repetition was admitted to the formal run. When all rows are included, it now retains the input matrix by reference rather than making an identical subset copy. When biological-sample identifiers are unique and the legacy `split()` operation would preserve row order, it likewise retains the matrix by reference rather than copying it. Fully finite matrices now compute the locked variance statistics before materializing only the already-prespecified top-5,000 feature subset. Large fold-local objects are explicitly released between fits. Fold generation, seeds, preprocessing estimation sets, feature-ranking rule, lambda grid, model, outcomes, and estimands are unchanged.

The optimized engine was rerun against the pre-optimization seed-aligned `LB-TASK-04` checkpoint. All identifiers, outcomes, arms, folds, and row order were identical, and the maximum absolute prediction difference was `9.99e-16` (floating-point roundoff). The full unit-test suite also passed. Crohn has unique biological-sample identifiers in the same order produced by the legacy aggregation branch, so its fold maps are preserved. Engine SHA-256 after this optimization: `b1b8a564cb0603ac93df282cc1d37dea201d331e7f5c221020a9d61aa7c590ca`.

## Cross-task uncertainty estimator

The locked primary cross-task descriptions remain the median, interquartile range, full range, and sign consistency across all tasks, with a task-resampling bootstrap interval for the median. For the prespecified secondary random-effects mean among binary tasks, restricted maximum likelihood with Hartung-Knapp inference is used because the number of tasks is small and between-task heterogeneity is expected. The DerSimonian-Laird estimate with a normal-theory interval is retained as a named sensitivity analysis. Within-task uncertainty is estimated by resampling participants, never rows or repeated specimens.

## Identity-sensitive nearest-neighbor diagnostic

Before inspecting any nearest-neighbor prediction result, a model-light mechanism diagnostic is added for all 12 locked tasks. Within each task and evaluation universe, the 500 highest-variance finite features are selected without outcome labels, median-imputed, standardized, and row-normalized. A one-nearest-neighbor predictor then receives the same 20 repetition seeds and five-fold row-wise or participant-grouped split rules as the primary benchmark. For a held-out row, only training rows are eligible neighbors; the neighbor's outcome is the prediction. Binary and continuous performance is evaluated after averaging predictions to the participant level, exactly as in the primary engine. The diagnostic reports the row-wise minus participant-grouped performance contrast and the fraction of row-wise test predictions whose nearest eligible training row belongs to the same participant. It is a mechanistic sensitivity analysis, not a tuned clinical model, and no task may be removed because its result is small, null, or reversed.

## Participant-label permutation negative control

Before inspecting any permutation result, the identity-sensitive nearest-neighbor diagnostic is repeated under 100 participant-level label permutations in every locked task. Each permutation shuffles the participant outcomes across participants and propagates the shuffled value to every specimen from that participant, preserving the task's outcome distribution and within-participant label consistency. Row-level label permutation is prohibited. For each permutation, fresh outcome-balanced row-wise and participant-grouped five-fold splits are generated from a fixed seed schedule; the same permuted participant mapping is used for both arms. The expression features and cosine similarities remain label-free. Persistent row-wise performance coupled with participant-grouped chance performance under arbitrary participant labels is interpreted as direct evidence that the row-wise design can learn identity rather than biological outcome signal.

## Feature-cap specification curve

Before inspecting any feature-cap sensitivity result, the split-unit contrast is repeated for every locked task at maximum fold-local feature counts of 250, 500, 1,000, and 2,000, using five repetitions, the original repetition seeds, ridge model, lambda grid, and nested tuning. These runs compare `ROW_NESTED` with `PARTICIPANT_NESTED`, so both arms estimate all preprocessing only within their training data. The corresponding first five repetitions of the locked 5,000-feature formal analysis provide the fifth specification point without refitting. The analysis reports every task at every cap and tests whether the direction and broad magnitude of the row-wise minus participant-grouped contrast depend on the computational feature cap.

## Random-forest model-family sensitivity

This section was registered after the primary ridge, nearest-neighbor, label-permutation, and feature-cap results were available, but before any random-forest result was computed or inspected. It is therefore a transparent post-primary sensitivity analysis, not part of the result-blind primary estimand.

To determine whether the split-unit contrast is specific to a linear ridge learner, every locked task will be re-evaluated with a fixed random forest using `ranger`. The sensitivity analysis compares `ROW_NESTED` with `PARTICIPANT_NESTED` over the first five locked repetition seeds and the same outer fold maps as the primary analysis. All missingness handling, variance ranking, median imputation, centering, and scaling are fitted within each outer training fold. The maximum feature count is fixed at 500, the number of trees at 500, `mtry=floor(sqrt(p))`, and minimum node size at 5. Classification uses probability forests; regression uses standard regression forests. No outcome-dependent hyperparameter search is performed. Performance remains participant-level AUROC for binary outcomes and participant-level R2 for continuous outcomes. All tasks, including null or reversed tasks, will be retained.
