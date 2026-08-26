# Direct-collision audit for the clinical transcriptomic leakage benchmark

Search date: 2026-08-22  
Direct-collision definition locked before search: a study that evaluates at least eight public human transcriptomic clinical tasks and estimates paired predictive-performance inflation from row-level validation versus participant- or study-aware validation.

## Search execution

Eight preregistered concept queries were executed against PubMed, OpenAlex, Crossref, Semantic Scholar, arXiv, and the official bioRxiv/medRxiv search pages. PubMed's initial literal queries were sparse, so five Boolean sensitivity queries were registered and run against PubMed and Europe PMC's preprint index. The sensitivity expansion was triggered by retrieval counts, before any task expression values or leakage estimates were opened.

The combined machine-readable masters contain 2,496 database records and 2,137 DOI/title-deduplicated records. Of these, 163 had a preliminary relevance score of at least 5 and 78 scored at least 7. These high-sensitivity records were title/abstract screened against the direct-collision definition. The 18 closest methodological or empirical neighbors are retained in `results/leakage_benchmark_close_neighbor_screen_2026-08-22.tsv`.

Semantic Scholar returned HTTP 429 for seven of eight queries after an initial call and one retry; one query returned 100 records. The official Highwire keyword-search pages for bioRxiv and medRxiv returned HTTP 403 for all eight queries. Both failure bodies and endpoints are retained. Europe PMC's preprint index then returned 725 records across the five sensitivity queries and recovered the relevant bioRxiv/medRxiv papers. A Crossref preprint sensitivity request returned HTTP 400 because two requested `select` fields were unsupported. The failed responses were retained; the attempted automated retry was not authorized and was not bypassed. Crossref's eight original unrestricted searches had already returned 800 records, and Europe PMC supplied the preprint sensitivity coverage.

## Result

No direct collision was identified through 2026-08-22.

The strongest conceptual collisions are real and must be treated seriously:

- Hagan directly quantifies observation-level versus subject-level optimism, but primarily through simulation plus one non-public neonatal dataset.
- Karbalaie and colleagues compare participant-aware validation strategies, but in one 72-person biomechanics task.
- The NIPT reproducibility study compares record-level and participant-grouped validation in one repeated-measures assay dataset.
- Rosenblatt and colleagues provide the strongest multi-dataset design precedent, but in connectome imaging rather than transcriptomics.
- `bioLeak` and `pipeML` cover leakage-aware software and omics workflows, but not a result-blind sample of at least eight repeated-participant clinical transcriptomic tasks.
- The cancer drug-response audit is large and compelling, but uses cell lines and focuses on feature-screening/model-selection leakage.
- The GEO reprocessability audit is repository scale and directly shows donor-count inflation, but does not estimate predictive-performance inflation.

The remaining whitespace is therefore narrow but defensible: a repository-derived, multi-disease empirical benchmark that reconstructs participant–visit–outcome lineage and applies the same paired row-wise, participant-grouped, temporal-landmark and study-held-out estimands to real public clinical transcriptomic tasks. The manuscript must describe itself as an empirical resource/audit, not as the first recognition of repeated-measures leakage or the first leakage-safe software.

## Reproducibility files

- Search strings: `protocol/LEAKAGE_BENCHMARK_LITERATURE_SEARCH_STRINGS_2026-08-22.tsv`
- Sensitivity strings: `protocol/LEAKAGE_BENCHMARK_LITERATURE_SENSITIVITY_SEARCH_STRINGS_2026-08-22.tsv`
- Primary master: `results/leakage_benchmark_literature_master_2026-08-22.tsv`
- Sensitivity master: `results/leakage_benchmark_literature_sensitivity_master_2026-08-22.tsv`
- Primary manifest: `data/provenance/LEAKAGE_BENCHMARK_LITERATURE_SEARCH_MANIFEST_2026-08-22.tsv`
- Sensitivity manifest: `data/provenance/LEAKAGE_BENCHMARK_LITERATURE_SENSITIVITY_MANIFEST_2026-08-22.tsv`
- Raw responses: `data/raw_metadata/literature_leakage_benchmark/` and `data/raw_metadata/literature_leakage_benchmark_sensitivity/`
