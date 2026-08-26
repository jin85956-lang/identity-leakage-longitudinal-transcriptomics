# Phase-0 feasibility lock: postoperative Crohn endoscopic recurrence

Version: 1.0  
Locked: 2026-08-22 (Asia/Shanghai), before candidate-specific matrix retrieval or expression–outcome inspection  
Candidate: `CAND-ALL-F7957FF4CEAC`

## Question at this stage

Can independent public human ileal/intestinal-mucosal transcriptomic cohorts support a prespecified, participant-level study of postoperative Crohn endoscopic recurrence with a genuinely untouched external cohort?

This is a feasibility and novelty audit, not an association analysis. Passing this phase does not imply that a predictive signal exists.

## Study dispositions fixed before detailed audit

| GEO accession | provisional role | rationale |
| --- | --- | --- |
| GSE186582 | discovery/development candidate | postoperative recurrence cohort with repeated labels in sample titles; older array study |
| GSE102133 | secondary discovery or biological-replication candidate | independent ileal array study containing explicit Rutgeerts strata; effective postoperative sample size unverified |
| GSE344060 | preferred sealed external-validation candidate | newest RNA-seq study; metadata and file manifests may be inspected, but expression–outcome relations must remain unopened |
| GSE221161 | exclude from this collision | diagnostic biopsies with later complications/surgery, not postoperative endoscopic recurrence |

GSE221161 must be retained in the failure ledger as a semantic collision failure. It cannot be reintroduced by broadening the endpoint after results are seen.

## Permitted Phase-0 inspection

- GEO series and sample metadata, associated-paper metadata/abstracts/full text, and repository file manifests.
- Participant IDs, sample IDs, visit labels, surgery-to-biopsy intervals, tissue site, assay platform, sex, treatment, batch, Rutgeerts score, and author-defined recurrence fields.
- File names, checksums, compressed sizes, matrix dimensions, and whether processed values are public.
- Literature-search results needed to assess cohort identity, reuse, endpoint definitions, and novelty.

## Prohibited before later locks

- Differential expression, feature ranking, pathway enrichment, signature scores, model performance, p values, effect sizes, or direction of association in GSE344060.
- Selecting recurrence thresholds, time windows, covariates, subgroups, or transformations because they improve an omics result.
- Treating samples, visits, array probes, or RNA-seq libraries as independent participants.
- Downloading FASTQ/SRA or an uncontrolled file over 2 GB.

## Metadata extraction table

For every accession, reconstruct and record:

1. study, cohort, site, and participant identifiers;
2. one row per repository sample, with deterministic participant and visit linkage;
3. biospecimen site and whether tissue is postoperative neo-terminal ileum/anastomosis, uninvolved ileum, colon, or another compartment;
4. surgery-to-endoscopy/biopsy interval and whether sampling was baseline, index operation, or follow-up;
5. raw Rutgeerts category (`i0`, `i1`, `i2a`, `i2b`, `i3`, `i4`) when supplied, plus the exact source field;
6. author-defined recurrence threshold and timing, without harmonizing it yet;
7. sex, age, smoking, disease behavior, prophylactic treatment, and technical batch where public;
8. platform, preprocessing description, processed-file availability, size, and checksum;
9. participant overlap or derivative-deposit clues across studies and publications;
10. missing, ambiguous, inferred, and unavailable fields explicitly distinguished.

No participant or endpoint value may be inferred from expression values.

## Hard feasibility gates

All must pass before expression matrices are opened:

1. **Deterministic linkage:** samples can be assigned to participants and visits without guesswork.
2. **Postoperative endpoint:** at least two independent studies measure endoscopic recurrence after ileocolonic/ileal resection; later need for surgery is not equivalent.
3. **Time compatibility:** the primary comparison can be restricted to a common postoperative assessment window. A window is compatible only if it can be defined from public metadata without selecting on results.
4. **Rutgeerts compatibility:** raw categories or an author-defined dichotomy are available. The prospective primary harmonization is recurrence `>=i2b` versus no recurrence `i0–i1`; `i2a` is excluded from the primary analysis unless all contributing studies unambiguously classify it. Sensitivity specifications, fixed now, are `>=i2` versus `<i2`, ordinal Rutgeerts where categories are public, and removal of `i1`.
5. **Effective participant count:** at least 80 discovery and 40 external participants, or at least three independent studies totaling 200 participants with none below 30. Counts refer to unique eligible postoperative participants at the selected visit, not repository samples.
6. **Independence:** no duplicated participants, nested cohort, or reprocessed duplicate is used as external validation.
7. **Processed data:** normalized expression/count data and required annotation are public and manageable; raw sequencing is not required.
8. **Reuse:** public reuse terms and contact preferences permit the analysis.
9. **Novelty:** no work published or publicly posted through 2026-08-22 already performs an equal-or-stronger cross-study validation of the same postoperative transcriptomic question.

Failure of any non-repairable gate gives state `STOP`; thresholds or outcomes cannot be changed to rescue the candidate.

## Prespecified literature collision search

Search PubMed, OpenAlex, Semantic Scholar, and Crossref. Preserve raw responses, query date, query string, endpoint, and response hash. Search families are:

1. `Crohn AND (postoperative OR post-operative) AND (endoscopic recurrence OR Rutgeerts) AND (transcriptom* OR gene expression OR RNA-seq OR microarray)`;
2. the same concepts plus `(external validation OR validation OR multicohort OR multi-cohort OR cross-cohort OR reproducib*)`;
3. exact GEO accessions and exact PMIDs (`GSE186582`, `GSE102133`, `GSE344060`, `35143619`, `30657881`, `41251630`);
4. titles and citing/related works for each associated paper;
5. preprints dated through 2026-08-22 where indexed by the selected databases.

A direct collision means a publication uses at least two independent postoperative Crohn tissue-transcriptomic cohorts to test transportability, externally validate a signature, or establish the same sex-conditioned recurrence claim with equal or stronger evidence. Single-cohort prediction papers are prior art but do not automatically close the cross-cohort transportability question.

## Decision outputs

Phase 0 must produce:

- a sample-level metadata audit table and participant-level count table;
- an endpoint crosswalk with verbatim source evidence and ambiguity flags;
- a processed-file manifest with sizes and hashes;
- an independence/provenance assessment;
- raw multi-database literature responses plus a deduplicated screening table;
- a pass/stop report and updated candidate, failure, and provisional holdout ledgers.

If all gates pass, a discovery-analysis protocol must be locked before any outcome-linked expression analysis. GSE344060 remains untouched until a separate holdout protocol is locked.
