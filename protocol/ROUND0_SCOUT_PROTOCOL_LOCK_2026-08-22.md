# Round-0 high-throughput public-omics scout protocol lock

Version: 1.0  
Locked: 2026-08-22 (Asia/Shanghai)  
Status: locked before repository-scale metadata harvesting

## Objective

Identify one or more scientifically defensible, experiment-free bioinformatics manuscript candidates by systematically colliding independent public studies. Broad search is allowed; selecting a claim because it has the smallest p-value, largest effect, or highest AUC is prohibited.

The preferred final contribution is either:

1. a clinically meaningful biological finding that survives a genuinely independent external validation; or
2. a prespecified, reusable benchmark/resource showing when and why a class of public-omics claims transports or fails.

Neither route is assumed to exist. All screened candidates and failures remain in the denominator.

## Search universe

Initial repositories are GEO, ImmPort, and CZ CELLxGENE Census. Expression Atlas, PRIDE, and MetaboLights may be added only by a dated amendment that preserves the same result-blind feasibility rules.

Initial scope:

- human participant data;
- studies released from 2014 through the search date, with older foundational validation cohorts allowed when paired with a newer study;
- bulk transcriptomics, single-cell or single-nucleus transcriptomics, spatial transcriptomics, methylation, proteomics, or metabolomics;
- treatment response, vaccination/challenge, longitudinal progression, relapse/remission, toxicity, or a defined pre/post intervention endpoint;
- public processed matrices or repository-side slices that avoid FASTQ/SRA and uncontrolled multi-gigabyte downloads.

Cell lines, organoids, xenografts, isolated in-vitro perturbations, animal-only studies, and case-control diagnostic-only studies are excluded from the primary biological-candidate track. They may be controls in a later benchmark amendment.

## Analysis unit

The participant or donor is the primary unit. Cells, spots, aliquots, technical replicates, visits, and tissue regions are not independent participants. Repository `n_samples` and cell counts are provisional only until sample-to-participant linkage is reconstructed.

## Result-blind feasibility gates

A candidate must pass all gates before any outcome-expression association is inspected:

1. **Independent evidence units:** at least two independent studies, or three independent study/arm units when no single study is large enough.
2. **Endpoint semantics:** a participant-level clinical or intervention endpoint with an exact definition, time window, and assay/measurement source.
3. **Deterministic linkage:** sample, participant, visit, intervention, and endpoint can be linked without expression values or outcome performance.
4. **Effective sample size:**
   - bulk/proteomic/metabolomic: at least 80 discovery and 40 external participants; alternatively at least three studies totaling 200 participants with no study below 30;
   - paired longitudinal: at least 40 discovery and 30 external paired participants;
   - single-cell/single-nucleus: at least 20 discovery and 15 external donors, with donor-level or pseudobulk inference;
   - rare-disease exceptions require a dated amendment before expression inspection and cannot support a general clinical prediction claim.
5. **Processed-data feasibility:** a processed representation is public, stable, and analyzable without FASTQ/SRA. A file over 2 GB requires repository-side slicing, HTTP range extraction, or an explicit storage amendment before download.
6. **No concealed validation:** the proposed validation study must not be a subset, duplicate deposit, technical reprocessing, or participant-overlapping extension of the discovery study.
7. **Reuse boundary:** data-use conditions and citation requirements permit the proposed secondary analysis. Any contact-preference or controlled-access field is recorded and respected.

## Metadata-only score

Candidates passing the hard gates receive a 100-point score. No component uses a p-value, effect size, model performance, pathway enrichment, or direction of association.

| domain | points | scoring basis |
| --- | ---: | --- |
| independent validation architecture | 25 | number and independence of cohorts/studies |
| endpoint precision and clinical leverage | 20 | exact, meaningful endpoint and compatible timing |
| participant/sample/visit linkage | 15 | deterministic identifiers and replicate rules |
| processed-data accessibility | 15 | stable processed files, manageable size, legal access |
| effective participant count | 10 | donor-level counts against modality-specific thresholds |
| recent-literature whitespace | 10 | exact collision search, not novelty inferred from titles |
| cost and reuse practicality | 5 | no experimental dependency, no mandatory paid data route |

Only the first five domains are used before literature screening. Literature whitespace is initially `NA`, not optimistically scored as 10.

## Collision definition

A data collision is a pair or triplet of independent studies sharing a compatible tuple:

`disease/context × intervention/exposure × endpoint family × biospecimen × modality × analysis timepoint`.

Text similarity alone is insufficient. Round-0 lexical matches are candidate-generating only. Every finalist requires manual verification of intervention, endpoint, participant unit, visit window, and cohort independence from source metadata and the associated paper.

## Discovery and holdout separation

- Metadata, sample counts, endpoint definitions, and file manifests may be inspected for all studies.
- For a designated holdout, no expression–outcome relationship, signature performance, differential expression, enrichment, or endpoint-specific feature ranking may be inspected before `HOLDOUT_PROTOCOL_LOCKED`.
- Scaling, feature selection, thresholding, imputation, calibration, and covariate handling are estimated in discovery studies only.
- Splits are by study and participant. Random cell- or sample-level validation is prohibited for participant-level claims.

## Broad specifications without winner picking

Hundreds or thousands of scientifically defensible specifications may be run for robustness, but the entire specification curve is retained. A single best specification cannot be elevated to the primary result.

Each candidate-specific protocol must define:

- the complete set of specifications before outcomes are analyzed;
- simple clinical or statistical baselines;
- negative controls and label permutations;
- the primary summary across specifications (median, range, sign consistency, and failure fraction);
- an untouched external test and a minimum clinically/statistically meaningful increment.

## Multiplicity

- All features tested within a candidate family are included in false-discovery-rate correction.
- All external-validation hypotheses opened during this project are logged in one global validation ledger.
- Exact unadjusted and adjusted results are retained, including null and adverse findings.
- A candidate is not promoted solely because one specification crosses 0.05.

## Stop rules

Stop a candidate immediately when any of the following is confirmed:

- no independent validation cohort;
- endpoint or participant linkage requires guessing or author-only information;
- the only route requires changing the endpoint after seeing omics results;
- apparent replication is driven by duplicated participants or deposits;
- performance disappears against a simple baseline or study-held-out split;
- a recent paper already answers the same question with equal or stronger data;
- primary evidence relies on cells as independent observations for a donor-level claim;
- data access, file size, or reuse terms violate the locked constraints.

No new LASSO model, alternative cutoff, selected subgroup, or post hoc pathway is permitted as a rescue.

## Required ledgers

1. `repository_study_registry.tsv`: every harvested study and provenance.
2. `collision_registry.tsv`: every generated study pair/triplet and its lexical/semantic keys.
3. `candidate_registry.tsv`: gate states, result-blind scores, and next decision.
4. `failure_ledger.tsv`: every rejection with one primary reason and evidence path.
5. `holdout_registry.tsv`: designated validation resources and sealing status.
6. `external_validation_ledger.tsv`: every opened validation hypothesis, including failures.

## Round-0 success criterion

Round 0 succeeds by producing a complete, auditable candidate landscape. It does not require a positive biological result. Progression to matrix retrieval requires at least one candidate that passes every result-blind feasibility gate and recent-literature collision screening.
