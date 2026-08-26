# Manuscript storyboard (analysis-stage draft)

## Working title

**When rows are not patients: a result-blind multi-disease benchmark of identity leakage in longitudinal clinical transcriptomics**

Alternative: **Patient identity leakage inflates predictive performance across longitudinal clinical transcriptomes**

## Central claim

Row-wise cross-validation can convert patient-specific molecular fingerprints into apparently strong clinical prediction, while participant-grouped, deployment-landmark, and independent-study evaluation reveal substantially weaker and heterogeneous generalization. The magnitude is not universal: retaining null/reversed tasks and a low-leakage but severe cross-study failure separates identity leakage from domain shift.

## Design strengths to foreground

- Result-blind opening and task selection before expression analysis.
- Twelve public human clinical transcriptomic tasks across twelve disease/intervention families.
- Ten binary and two prespecified continuous outcomes; 30–617 participants per task.
- Same task, outcome, learner, raw feature universe, and repetition seed across paired evaluation arms.
- Fold-local missingness handling, variance filtering, scaling, and nested ridge tuning.
- Explicit row-global, row-nested, participant-nested, deployment-landmark, and eligible study-held-out arms.
- All locked null, reversed, borderline, and inconvenient tasks retained.
- Participant-level uncertainty, task-level bootstrap, and random-effects synthesis.
- Label-free expression-fingerprint audit, identity-sensitive one-nearest-neighbor diagnostic, and zero-overlap split QA.

## Results narrative

1. Row-wise evaluation can look nearly perfect while participant-aware evaluation is near chance in several independent disease settings.
2. The row-global versus row-nested contrast is generally much smaller than the row-nested versus participant-nested contrast, localizing the dominant problem to the split unit rather than normalization alone.
3. Leakage magnitude is heterogeneous; some paired-tissue/compartment tasks show little inflation.
4. A task with modest internal leakage can still fail dramatically under independent study holdout, demonstrating that identity leakage and domain shift are distinct threats.
5. A model-light nearest-neighbor diagnostic directly recovers outcomes from patient identity under row-wise splits (for example, Crohn AUROC 0.859 versus 0.486 with participant grouping; tuberculosis 0.939 versus 0.489), while natural low-fingerprint counterexamples show little or reversed inflation.
6. Under 100 participant-level label permutations, row-wise 1-NN continues to predict arbitrary participant labels (median AUROC: Crohn 0.846, asthma 1.000, tuberculosis 0.917), whereas participant-grouped performance is near chance; across binary tasks, the same-participant eligible-neighbor fraction tracks permutation optimism (Spearman rho 0.976).
7. Deployment-landmark performance is often lower still, separating validation leakage from temporal/clinical target mismatch.

## Main figures

1. Result-blind workflow, task inclusion gates, 12-task map, and evaluation-arm schematic.
2. Forest plot of task-level apparent AUROC optimism with participant-bootstrap confidence intervals; continuous R2 tasks shown separately.
3. Paired arm decomposition: global preprocessing component versus split-unit component.
4. Representative high-inflation tasks with row-wise, participant-grouped, and landmark performance distributions.
5. Mechanism figure: paired row-wise versus participant-grouped 1-NN performance under true and 100 participant-permuted outcomes, plus the relationship between same-patient eligible-neighbor fraction and arbitrary-label optimism with natural counterexamples labeled.
6. Independent prostate study holdout showing internal performance versus cross-study domain shift.

## Required robustness analyses before manuscript lock

- Complete all 20 repeated nested-CV runs and rerun both continuous tasks after randomized continuous-outcome stratification.
- Participant bootstrap and task bootstrap; random-effects synthesis for binary AUROC deltas.
- Participant-level label permutation, never row-level permutation: complete for all 12 tasks (100 permutations each).
- Participant-identifier perturbation was an early protocol item but was not implemented. Its intervention is ambiguous because row-wise predictions do not use identifiers, whereas scrambling identifiers changes the meaning of grouped folds. The completed participant-label permutation is the more direct mechanism test and will be reported as such; the non-implementation will be disclosed in the analysis-realization audit.
- Duplicate/near-duplicate audit: complete; no duplicate sample or biological-sample identifiers, exact fingerprint duplicates, or nearest correlations above 0.9999. Twenty-six >0.999 cross-patient tumor similarities in GSE70768 are transparently flagged but are not identity duplicates.
- Feature-cap specification curve; the prespecified identity-sensitive 1-NN secondary diagnostic is complete.
- Source-publication validation-unit audit: complete. Most source studies did not model the locked outcome; the two applicable/adjacent prognostic papers used participant baseline/tumor profiles or an independent validation cohort. The manuscript must frame the vulnerability as a risk of analytic reuse, not accuse original data generators.
- Exact computational environment, checksums, and rerun instructions.
- Fixed random-forest model-family sensitivity: specified after the primary results but before its own results; complete for all 12 tasks with all QA checks passing.

## Interpretation boundary

The study does not claim that every longitudinal transcriptomic model is invalid or that participant grouping alone guarantees transportability. It estimates how much common evaluation choices can inflate apparent performance in these locked public tasks and distinguishes that mechanism from deployment-time mismatch and study-level domain shift.
