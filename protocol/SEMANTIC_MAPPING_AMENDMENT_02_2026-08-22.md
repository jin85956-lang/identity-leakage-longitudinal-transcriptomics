# Semantic mapping amendment 02

Date: 2026-08-22 (Asia/Shanghai)  
Trigger: result-blind keyword audit for postoperative Crohn recurrence  
Applies to: intervention/longitudinal and intestinal biospecimen normalization

## Observed metadata issue

Three independent GEO records describe postoperative Crohn recurrence using different metadata wording:

- GSE344060: `post-operative ileum` and `ileal resection`;
- GSE186582: `intestinal mucosa` and `postoperative recurrence`;
- GSE102133: `post-operative recurrent CD` and `ileum`.

The initial dictionary did not map `postoperative`/`post-operative` to the surgery/longitudinal context and did not map the phrase `intestinal mucosa` to intestinal tissue. This prevented an otherwise exact metadata collision.

## Locked correction

1. Map `postoperative` and `post-operative` to the surgery intervention context and intervention/longitudinal signal.
2. Map `intestinal mucosa` to the intestinal-tissue biospecimen.
3. Regenerate every downstream ledger and hash.

No expression values, response association, effect size, model performance, or enrichment result was inspected. Compatibility of participant units, recurrence definitions, timing, and cohort independence remains unverified and requires source-level audit.
