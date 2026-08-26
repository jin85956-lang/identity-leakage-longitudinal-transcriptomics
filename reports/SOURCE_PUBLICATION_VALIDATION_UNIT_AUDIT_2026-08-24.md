# Source-publication validation-unit audit

Date: 2026-08-24

## Result

The public datasets should not be presented as 12 examples of original authors committing row-wise leakage. Most source publications were pharmacodynamic, mechanistic, or longitudinal descriptive studies and did not claim a validated model for the outcome defined in this benchmark. The methodological risk arises when these repositories are subsequently treated as independent rows for predictive modeling.

Two source papers contained directly applicable or closely adjacent prognostic modeling:

- The GSE70768 prostate paper used a Cambridge discovery cohort and an independent Stockholm validation cohort, with one tumor profile per participant for its prognostic signature. It therefore provides an example of study-level validation, not a clear source-paper leakage violation.
- The GSE89403 tuberculosis paper developed a pretreatment treatment-failure signature using participant baseline profiles and leave-one-out cross-validation. Repeated longitudinal rows were not the validation unit for that baseline signature. Whether every feature-selection operation was fully nested was not sufficiently explicit and is coded `UNCLEAR` rather than inferred.

GSE113004/GSE113006 had no directly linked peer-reviewed prediction publication recovered and are coded `UNCLEAR`. GSE319500 contains a predominantly unpublished cohort plus a smaller published subset with a different estimand. All non-applicable fields remain `NOT_APPLICABLE`; ambiguity is not converted into noncompliance.

## Interpretation boundary

The manuscript should state that the benchmark demonstrates a vulnerability of common analytic reuse, not misconduct or error by the original data generators. Citation of each source paper is for cohort provenance and clinical context. Any discussion of validation-unit reporting in the wider field must come from the separately locked literature sample, not be inferred from these 12 source papers.

Machine-readable audit: `results/source_publication_validation_unit_audit_2026-08-24.tsv`.
