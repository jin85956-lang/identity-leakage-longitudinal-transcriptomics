# Phase-0 stop report: blood transcriptomics of tuberculosis treatment response

Candidate: `CAND-ALL-6237394FD579`  
Decision date: 2026-08-22  
Decision: **STOP — do not retrieve expression matrices**

## Decision

GSE89403 and GSE295312 are genuinely compatible longitudinal human TB-treatment cohorts. Unlike many lexical collisions in the registry, both expose deterministic participant, visit, microbiological-response, and final-outcome fields. Nevertheless, this candidate fails the recent-literature whitespace gate for the intended high-value manuscript.

The available contribution would be an additional two-cohort validation of blood RNA treatment-response signatures. By 2026, stronger studies have already performed systematic validation across 57 transcriptomic studies, external validation of time-to-culture-conversion models, external baseline/week-2 prediction of poor outcomes, and a five-site Brazilian WHO-target-product-profile benchmark of 22 published signatures in 296 recurrence-free cures and 66 unfavorable outcomes. The latter directly addresses the distinction between tracking treatment and predicting recurrence, failure, or death at a scale these two public cohorts cannot match.

This stop is about incremental novelty and competitive strength, not data quality. A smaller replication article may still be possible, but it is not the best use of the project under the stated goal.

## Participant and endpoint reconstruction

| dataset | participant structure | usable endpoint |
| --- | --- | --- |
| GSE89403 | 914 repository samples; 142 total people; 100 TB patients; 373 TB participant-visits, each with two technical RNA-seq replicates | 91 baseline and 92 day-7 participants; time to culture negativity Week04=18, Week08=39, Week12=22, Week24=9, missing=12; final outcome includes 8 Not Cured and 2 Unevaluable |
| GSE295312 | 296 samples; 70 metadata participant IDs, but the paper and baseline cohort contain 69 people; 38 have week-2 samples | 59 Cure, 7 Failure, 3 recurrent TB; among cured participants, 30 fast and 29 slow responders defined by month-2 culture conversion |

The culture-conversion endpoint can be harmonized without seeing expression: fast is negative by month 2 (GSE89403 Week04/Week08) and slow is negative after month 2 (Week12/Week24). This produces 57 fast versus 31 slow participants in GSE89403 and 30 fast versus 29 slow cured participants in GSE295312. The final unfavorable-outcome endpoint is much less stable: only 8 Not Cured events in GSE89403 and 10 Failure/Recurrence events in GSE295312, with non-identical ascertainment.

One metadata discrepancy was retained. GSE295312 contains 70 distinct participant labels, but Participant14 has only a month-6 sample and the paper reports 69 analyzed participants. Participant11 contains an `NA` outcome/response on one visit but Cure/Slow on other visits. The audit therefore uses the 69-person baseline cohort rather than silently treating all 70 IDs as model-ready.

## Data feasibility

Processed data are small and public. GSE89403 provides a 56M normalized log2 file and a 13M raw-count file; GSE295312 provides a 1.2M series matrix with 773 NanoString host-response transcripts. These files were not downloaded because novelty failed first. No FASTQ, SRA, RCC archive, or matrix was retrieved.

## Literature audit

The locked PubMed searches returned 47 records for the broad treatment-response query, 20 for the external-validation query, 2 for exact accessions, and 0 for the exact unpublished-style GEO title; their deduplicated union was 55 records. OpenAlex returned 872, 22, 0, and 219 records, with the first 50 retained where necessary. Crossref returned ranked raw responses for all four searches. Semantic Scholar returned HTTP 429 for all four queries on the initial call and the single allowed retry; the failure is preserved in the provenance directory.

Decisive near-neighbors include:

1. *Blood transcriptomic signatures predict poor outcomes in drug-susceptible pulmonary TB in Brazil.* American Journal of Respiratory and Critical Care Medicine, 2026. DOI `10.1093/ajrccm/aamag156`; PMID `42085241`. Five Brazilian sites; 22 signatures; 296 recurrence-free cures and 66 unfavorable outcomes; WHO TPP benchmarking at baseline, month 2, and end of treatment.
2. *Host response biomarkers of tuberculosis recurrence and treatment failure.* Communications Medicine, 2026. DOI `10.1038/s43856-026-01424-w`; PMID `41691044`. Longitudinal Pan-African TB Sequel recurrence/failure study.
3. *Gene signature discovery and systematic validation across diverse clinical cohorts for TB prognosis and response to treatment.* PLOS Computational Biology, 2023. DOI `10.1371/journal.pcbi.1010770`; PMID `37471455`. Uses 57 studies for discovery and validation.
4. *The TB27 Transcriptomic Model for Predicting Mycobacterium tuberculosis Culture Conversion.* DOI `10.20411/pai.v10i1.770`; PMID `39911144`. Independent validation of predicted time to culture conversion.
5. *Transcriptional profiles predict treatment outcome in patients with tuberculosis and diabetes at diagnosis and at two weeks after initiation of anti-tuberculosis treatment.* eBioMedicine, 2022. DOI `10.1016/j.ebiom.2022.104173`; PMID `35841871`. External validation at baseline and week 2.
6. *Targeted transcriptomic analyses of tuberculosis treatment response and outcomes in The Gambia.* DOI `10.3389/ftubr.2025.1540194`. This is the GSE295312 source paper and already develops six- and seven-gene random-forest signatures.

## Gate disposition

- Participant/visit linkage: pass.
- Common month-2 culture-conversion endpoint: pass.
- Effective participant count for the balanced response endpoint: pass.
- Final poor-outcome event count: weak and imprecise.
- Processed-data access and storage: pass.
- Independent cohorts: pass.
- High-value literature whitespace: **fail**.

The candidate is therefore stopped before matrix retrieval. Machine-learning variants, alternative thresholds, or selected gene panels are not permitted rescue routes.
