# Cross-repository result-blind collision report

Standardized study-modality rows: 1,811; all strict collisions: 308; cross-repository collisions: 22.

Repository sample counts, ImmPort enrollment, and CELLxGENE dataset counts retain different meanings. Only ImmPort `actual_enrollment` is treated as an exact enrollment field; no CELLxGENE cell or dataset count is treated as a donor count.

## Highest result-blind cross-repository collisions

- `CAND-ALL-58C7F1F01F86` score 82: influenza::vaccination::vaccine_immunogenicity::pbmc::bulk_transcriptomics; repositories GEO | ImmPort; studies 39; provisional independent groups 37.
- `CAND-ALL-A3E660491187` score 82: influenza::vaccination::vaccine_immunogenicity::whole_blood::bulk_transcriptomics; repositories GEO | ImmPort; studies 25; provisional independent groups 25.
- `CAND-ALL-3ED030E695F5` score 82: covid19::vaccination::vaccine_immunogenicity::pbmc::bulk_transcriptomics; repositories GEO | ImmPort; studies 7; provisional independent groups 7.
- `CAND-ALL-5A81318CE534` score 82: viral_hepatitis::vaccination::vaccine_immunogenicity::whole_blood::bulk_transcriptomics; repositories GEO | ImmPort; studies 6; provisional independent groups 6.
- `CAND-ALL-90498D23FA92` score 82: influenza::vaccination::vaccine_immunogenicity::pbmc::methylation; repositories GEO | ImmPort; studies 5; provisional independent groups 5.
- `CAND-ALL-75B8CDC65061` score 78: malaria::vaccination::vaccine_immunogenicity::pbmc::bulk_transcriptomics; repositories GEO | ImmPort; studies 4; provisional independent groups 4.
- `CAND-ALL-32F03E29685D` score 75: covid19::vaccination::vaccine_immunogenicity::pbmc::single_cell_transcriptomics; repositories CELLxGENE | GEO | ImmPort; studies 8; provisional independent groups 8.
- `CAND-ALL-58A0C25EEA3A` score 75: leukemia::vaccination::vaccine_immunogenicity::whole_blood::bulk_transcriptomics; repositories GEO | ImmPort; studies 6; provisional independent groups 5.
- `CAND-ALL-598505A57F7E` score 72: influenza::vaccination::vaccine_immunogenicity::plasma_serum::bulk_transcriptomics; repositories GEO | ImmPort; studies 15; provisional independent groups 8.
- `CAND-ALL-E1B7B3F27FD9` score 72: leukemia::vaccination::vaccine_immunogenicity::pbmc::bulk_transcriptomics; repositories GEO | ImmPort; studies 6; provisional independent groups 6.
- `CAND-ALL-6FE642612455` score 67: hiv::vaccination::vaccine_immunogenicity::pbmc::bulk_transcriptomics; repositories GEO | ImmPort; studies 3; provisional independent groups 3.
- `CAND-ALL-7A92630BD959` score 65: influenza::vaccination::vaccine_immunogenicity::plasma_serum::single_cell_transcriptomics; repositories GEO | ImmPort; studies 4; provisional independent groups 3.
- `CAND-ALL-452F4C897502` score 63: multiple_myeloma::other_therapy::progression_survival::plasma_serum::single_cell_transcriptomics; repositories CELLxGENE | GEO; studies 4; provisional independent groups 4.
- `CAND-ALL-D3F496903CC6` score 62: viral_hepatitis::vaccination::vaccine_immunogenicity::pbmc::methylation; repositories GEO | ImmPort; studies 2; provisional independent groups 2.
- `CAND-ALL-DF2E6291C0EE` score 61: covid19::unspecified::progression_survival::airway_lung::single_cell_transcriptomics; repositories CELLxGENE | GEO; studies 4; provisional independent groups 4.
- `CAND-ALL-D48F668893EA` score 59: rheumatoid_arthritis::vaccination::vaccine_immunogenicity::pbmc::bulk_transcriptomics; repositories GEO | ImmPort; studies 3; provisional independent groups 2.
- `CAND-ALL-3C3ED10171A5` score 58: leukemia::unspecified::progression_survival::bone_marrow::single_cell_transcriptomics; repositories CELLxGENE | GEO; studies 3; provisional independent groups 3.
- `CAND-ALL-6410BA234438` score 57: glioblastoma::unspecified::progression_survival::tumor::bulk_transcriptomics; repositories GEO | ImmPort; studies 2; provisional independent groups 2.
- `CAND-ALL-ADB6163B1C24` score 57: type1_diabetes::other_therapy::progression_survival::pbmc::single_cell_transcriptomics; repositories GEO | ImmPort; studies 2; provisional independent groups 2.
- `CAND-ALL-EA32D9AC1376` score 57: other_cancer::chemotherapy::progression_survival::tumor::bulk_transcriptomics; repositories GEO | ImmPort; studies 2; provisional independent groups 2.
- `CAND-ALL-536ECE161360` score 53: influenza::vaccination::vaccine_immunogenicity::pbmc::single_cell_transcriptomics; repositories CELLxGENE | GEO; studies 2; provisional independent groups 2.
- `CAND-ALL-E17752FA7C1B` score 48: leukemia::unspecified::progression_survival::pbmc::single_cell_transcriptomics; repositories CELLxGENE | GEO; studies 2; provisional independent groups 2.

All entries remain provisional. Shared DOI/PubMed identifiers and high title similarity are treated as possible duplicate deposits, not external validation.

## New structured-repository exclusions

- `IMMPORT_NO_SUPPORTED_OMICS_MODALITY`: 665
- `IMMPORT_NO_HUMAN_PARTICIPANT_SIGNAL`: 586
- `CELLXGENE_NO_ENDPOINT_OR_LONGITUDINAL_SIGNAL`: 137
- `CELLXGENE_NO_STANDARDIZED_DISEASE_CONTEXT`: 134
- `IMMPORT_NO_ENDPOINT_OR_LONGITUDINAL_SIGNAL`: 79
- `CELLXGENE_NO_HUMAN_DATASET`: 56
- `IMMPORT_NO_STANDARDIZED_DISEASE_CONTEXT`: 54
- `CELLXGENE_NO_PARTICIPANT_SIGNAL`: 19
- `IMMPORT_NO_STANDARDIZED_BIOSPECIMEN`: 14
- `IMMPORT_NO_STANDARDIZED_INTERVENTION`: 8
- `CELLXGENE_NO_STANDARDIZED_BIOSPECIMEN`: 8
- `CELLXGENE_NO_STANDARDIZED_INTERVENTION`: 6
