# High-risk claim audit

Date: 2026-08-25

## Deterministic scanner flag

The scanner returned one evidence-gap flag for the phrase “no study” in the Introduction. The complete proposition was retained for review:

> In a prespecified search through 2026-08-22, we screened 2137 DOI/title-deduplicated records and found no study meeting our predefined direct-collision criterion: paired row-level and participant-aware performance estimation in at least eight public human clinical transcriptomic tasks.

Disposition: **PASS AS BOUNDED CLAIM**.

The sentence gives the search cutoff, screened denominator, deduplication basis, and operational direct-collision criterion. The immediately following sentence states that this is a bounded empirical gap and does not claim that repeated-measures leakage or leakage-safe software was previously unrecognized. The supporting audit records 2,496 database records, 2,137 DOI/title-deduplicated records, and no qualifying direct collision under the locked criterion (`reports/LEAKAGE_BENCHMARK_COLLISION_AUDIT_2026-08-22.md`).

## Independent semantic inventory

- “What remained uncertain was the empirical distribution ...” is a proposition-level evidence-gap claim. It is bounded by the same dated search, denominator, direct-collision definition, and explicit non-priority disclaimer. **PASS AS BOUNDED CLAIM**.
- Statements beginning “No task ...”, “No formal run warning ...”, and “No outcome-driven ...” describe observed benchmark outputs or fixed implementation choices, not literature-wide absence claims. Their provenance is the relevant QA output or analysis code. **PASS**.
- Statements that only one task had an eligible independent-study holdout describe the locked benchmark, not the entire literature. **PASS**.
- The manuscript contains no first, only, unprecedented, universally applicable, efficacy, or actionable clinical novelty claim.

No wording change was required after semantic review.
