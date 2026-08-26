# Identity leakage in longitudinal clinical transcriptomics

This release contains the code, locked protocols, task manifests, machine-readable summary results, quality-control outputs, final table data, and figure source data for:

> When rows are not patients: a result-blind multi-disease benchmark of identity leakage in longitudinal clinical transcriptomics

Author: Zhipeng Xin, Hubei University of Chinese Medicine

Release date: 2026-08-26  
Release version: 1.0.0

## Scope

The benchmark contains 12 public human clinical transcriptomic tasks selected from metadata before expression-based performance inspection. It compares row-wise, fold-local row-wise, participant-grouped, deployment-landmark, and eligible study-held-out validation. All locked tasks were retained.

## Included

- `scripts/`: metadata, task-construction, analysis, sensitivity, figure, and QA code.
- `protocol/`: frozen protocol, task definitions, and dated amendments.
- `provenance/`: public-source query and selected-file ledgers.
- `task_manifests/`: locked sample/participant/outcome/landmark manifests.
- `results/`: machine-readable primary, mechanism, uncertainty, and sensitivity summaries.
- `outputs/tables/`: final main and supplementary table source files.
- `outputs/figure_source_data/`: final main and supplementary figure source data.
- `outputs/figures_svg/`: editable vector versions of the 14 analytic figures.
- `qa/`: analysis, manuscript-consistency, figure, and JCE-submission checks.
- `environment/`: package versions, session information, and code/protocol checksum ledgers.

## Deliberately excluded

This public-release candidate excludes the manuscript text, title page, cover letter, private contact information, repository-downloaded expression matrices, raw sequencing archives, and large serialized task objects. It therefore does not constitute a preprint and does not redistribute repository expression matrices.

## Data acquisition

The public GEO accessions, task-specific row windows, participant keys, outcome definitions, and deployment landmarks are listed in `outputs/tables/TABLE_S1_LOCKED_TASK_DEFINITIONS.tsv`. Public-file provenance and integrity information are provided in `provenance/`. Large FASTQ, SRA, CEL, and other raw archives were not used.

## Reproduction boundary

The included code and manifests document the complete workflow, but a full rerun requires reacquiring the public processed matrices from their source repositories and reconstructing the task objects. The release contains the final machine-readable summary outputs needed to audit every reported estimate without downloading those large matrices.

The main execution sequence is represented by the scripts in `scripts/leakage_benchmark/`: task construction, formal benchmark, participant bootstrap, identity diagnostic, participant-label permutation, feature-cap sensitivity, random-forest sensitivity, figure generation, and QA.

## Integrity

`FILE_MANIFEST_SHA256.tsv` records the SHA-256 digest and byte size of every released file other than the manifest itself. The release ZIP is verified against this manifest after construction.

## Citation and DOI

The public repository is https://github.com/jin85956-lang/identity-leakage-longitudinal-transcriptomics. Use `CITATION.cff` for author and title metadata. The versioned archive DOI will be added after permanent deposition. `ZENODO_METADATA_TEMPLATE.json` records the metadata prepared for that step.

## License

Executable source code is licensed under the MIT License. Author-generated documentation, result summaries, tables, figure source data, and figures are licensed under the Creative Commons Attribution 4.0 International License (CC BY 4.0). See `LICENSE.md` and `LICENSE-CODE-MIT.txt` for the exact scope and terms. Repository-origin expression matrices are not included and are not relicensed by this release.
