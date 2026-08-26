# Semantic mapping amendment 01

Date: 2026-08-22 (Asia/Shanghai)  
Trigger: result-blind inspection of the GEO screening ledger  
Applies to: Crohn disease context normalization

## Observed metadata issue

GSE344060 describes postoperative ileal recurrence in “CD patients” but does not spell out Crohn disease in its title or summary. The initial dictionary therefore assigned `NO_STANDARDIZED_DISEASE_CONTEXT` despite explicit postoperative ileum and recurrence metadata.

## Locked correction

Add the exact phrase `CD patients` to the `crohn_ibd` mapping. Do not map the abbreviation `CD` alone because it is ambiguous. No expression value, endpoint association, p-value, effect size, or model performance was inspected when making this amendment.

All GEO and cross-repository candidate ledgers must be regenerated so the denominator and hashes remain internally consistent.
