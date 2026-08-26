#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(jsonlite))

claim <- function(id, role, proposition, certainty, exact_tokens = character(), provenance) {
  list(
    claim_id = id,
    role = role,
    proposition = proposition,
    certainty = certainty,
    required_exact_tokens = as.list(exact_tokens),
    provenance = as.list(provenance)
  )
}

write_packet <- function(packet, path) {
  write_json(packet, path, pretty = TRUE, auto_unbox = TRUE)
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: build_remaining_manuscript_fact_packets.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  fact_dir <- file.path(project_dir, "manuscript", "facts")
  dir.create(fact_dir, recursive = TRUE, showWarnings = FALSE)
  packet_id <- "LEAKAGE-BENCHMARK-MANUSCRIPT-2026-08-24"

  introduction <- list(
    packet_id = packet_id,
    section = "INTRODUCTION",
    target_words = list(minimum = 650L, maximum = 900L),
    rhetorical_priority = "Move from general biological machine-learning leakage to the unresolved empirical question of participant identity leakage across real longitudinal clinical transcriptomic tasks, then state the bounded contribution and objective.",
    context = list(
      design = "Background and objective for a result-blind empirical benchmark",
      population_or_system = "Public longitudinal human clinical transcriptomic prediction tasks",
      setting = "Biomedical machine learning and clinical prediction"
    ),
    claims = list(
      claim("I01", "RATIONALE", "Data leakage can make validation observations informative about model development or insufficiently independent from training observations, producing optimistic performance that may not generalize.", "ASSOCIATION", c("[@kapoor]", "[@bernett]"), c("manuscript/references/CORE_REFERENCE_LEDGER.tsv")),
      claim("I02", "RATIONALE", "High-dimensional omics creates leakage opportunities when preprocessing, feature filtering, feature construction, or hyperparameter tuning uses information outside training folds; nestedcv and pipeML address fold-local model development.", "OBSERVED", c("nestedcv", "pipeML", "[@lewis]", "[@hurtado]"), c("manuscript/references/CORE_REFERENCE_LEDGER.tsv")),
      claim("I03", "RATIONALE", "With repeated measurements and participant-level outcomes, row-wise cross-validation can place specimens from one participant in both training and testing, changing the target from generalization to unseen participants toward prediction of additional rows from participants already represented in training.", "SUGGESTS", c("row-wise cross-validation", "participant-level", "[@hagan]"), c("manuscript/references/CORE_REFERENCE_LEDGER.tsv")),
      claim("I04", "RATIONALE", "Empirical connectome studies and similarity-aware molecular splitting work show that dependence or entity similarity across partitions can inflate performance in other biomedical modalities.", "OBSERVED", c("[@rosenblatt]", "DataSAIL", "[@joeres]"), c("manuscript/references/CORE_REFERENCE_LEDGER.tsv")),
      claim("I05", "RATIONALE", "bioLeak provides leakage-aware resampling software, simulations, audits, and a multi-study transcriptomic case study, but it is not a result-blind multi-disease empirical benchmark of repeated-participant clinical transcriptomic tasks.", "OBSERVED", c("bioLeak", "[@korkmaz]"), c("manuscript/references/CORE_REFERENCE_LEDGER.tsv", "results/leakage_benchmark_close_neighbor_screen_2026-08-22.tsv")),
      claim("I06", "RATIONALE", "A prespecified search through 2026-08-22 screened 2137 DOI/title-deduplicated records and found no study meeting the predefined direct-collision criterion of paired row-level versus participant-aware performance estimation in at least eight public human clinical transcriptomic tasks.", "OBSERVED", c("2026-08-22", "2137", "eight"), c("reports/LEAKAGE_BENCHMARK_COLLISION_AUDIT_2026-08-22.md")),
      claim("I07", "METHOD", "The study assembled 12 tasks from metadata before expression-based performance inspection and compared row-global, row-nested, participant-nested, deployment-landmark, and eligible study-held-out evaluation while retaining all locked tasks.", "OBSERVED", c("12", "row-global", "row-nested", "participant-nested", "deployment-landmark", "study-held-out"), c("protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md", "protocol/LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv")),
      claim("I08", "METHOD", "The study additionally tested whether expression fingerprints could retrieve true or arbitrary participant labels under row-wise but not participant-grouped evaluation.", "OBSERVED", c("arbitrary participant labels"), c("protocol/LEAKAGE_BENCHMARK_RESULT_BLIND_IMPLEMENTATION_AMENDMENT_2026-08-23.md")),
      claim("I09", "RATIONALE", "The objective was to estimate the magnitude and heterogeneity of apparent optimism, localize it to preprocessing versus split unit, test an identity-retrieval mechanism, and distinguish participant leakage from deployment-time mismatch and cross-study domain shift.", "OBSERVED", c("cross-study domain shift"), c("protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md"))
    ),
    global_exact_tokens = as.list(c("clinical transcriptomics", "participant", "validation")),
    allowed_interpretations = as.list(c(
      "The contribution is a bounded empirical resource and audit",
      "Existing software and conceptual work are complementary rather than displaced"
    )),
    forbidden_inferences = as.list(c(
      "This is the first study to recognize repeated-measures leakage",
      "No prior leakage study exists",
      "All row-wise validation is invalid in every scientific setting",
      "The original data-generating studies committed leakage"
    )),
    source_provenance = list(
      source_type = "verified core-reference ledger plus locked study protocol",
      cluster_exclusion_id = packet_id
    )
  )

  discussion <- list(
    packet_id = packet_id,
    section = "DISCUSSION",
    target_words = list(minimum = 1400L, maximum = 1900L),
    rhetorical_priority = "Interpret the primary distribution and mechanism without universalizing, position the work against complementary leakage literature, separate validation layers, provide practical reporting implications, and state limitations transparently.",
    context = list(
      design = "Interpretation of a result-blind multi-task empirical benchmark",
      population_or_system = "Ten binary and two continuous public clinical transcriptomic tasks",
      setting = "Longitudinal molecular prediction"
    ),
    claims = list(
      claim("D01", "INTERPRETATION", "Across 10 binary tasks, median apparent AUROC optimism was 0.091 with 95% CI 0.036 to 0.359; all 10 point estimates were positive, but I2 was 97.7%, so the effect is heterogeneous rather than universal.", "OBSERVED", c("10", "0.091", "95% CI", "0.036", "0.359", "10", "97.7%"), c("results/formal_benchmark_20x/participant_and_task_bootstrap_meta_summary.tsv", "results/formal_benchmark_20x/random_effects_meta_analysis.tsv")),
      claim("D02", "INTERPRETATION", "The two continuous R2 optimism estimates were 0.532 and 0.859, showing that the validation failure extends beyond binary classification in these tasks.", "OBSERVED", c("0.532", "0.859"), c("results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv")),
      claim("D03", "INTERPRETATION", "Near-zero row-global versus row-nested contrasts and much larger row-nested versus participant-nested contrasts localized the dominant failure to the split-generating unit rather than global variance filtering and scaling.", "OBSERVED", c("row-global", "row-nested", "participant-nested"), c("results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv")),
      claim("D04", "INTERPRETATION", "Under arbitrary participant labels, row-wise one-nearest-neighbor AUROC remained 0.846 in Crohn disease, 1.000 in asthma, and 0.917 in tuberculosis, whereas participant-grouped values were 0.495, 0.459, and 0.512.", "OBSERVED", c("0.846", "1.000", "0.917", "0.495", "0.459", "0.512"), c("results/identity_knn_participant_label_permutation_100x/participant_label_permutation_summary.tsv")),
      claim("D05", "INTERPRETATION", "Across binary tasks, arbitrary-label optimism was associated with the same-participant eligible-neighbor fraction at Spearman rho 0.976 with permutation p=0.000040, supporting participant identity retrieval as a mechanism in identity-rich tasks.", "SUGGESTS", c("0.976", "p=0.000040", "participant identity"), c("results/identity_knn_participant_label_permutation_100x/participant_label_permutation_identity_association.tsv")),
      claim("D06", "INTERPRETATION", "The participant-label permutation isolates the capability of row-wise evaluation to retrieve arbitrary labels; it does not prove that every component of true-label optimism in every task is identity leakage.", "OBSERVED", c("participant-label permutation"), c("reports/IDENTITY_MECHANISM_DIAGNOSTIC_REPORT_2026-08-23.md")),
      claim("D07", "INTERPRETATION", "A repeated-measures simulation study reported observation-level AUROC optimism across 162 conditions and supported subject-level splitting; the present study complements it with result-blind real-world transcriptomic tasks and direct molecular-identity diagnostics.", "OBSERVED", c("162", "subject-level", "[@hagan]"), c("manuscript/references/CORE_REFERENCE_LEDGER.tsv", "results/leakage_benchmark_literature_master_2026-08-22.tsv")),
      claim("D08", "INTERPRETATION", "The findings are consistent with multi-dataset connectome evidence that dependence across partitions can inflate performance and with DataSAIL's emphasis on splitting related biological entities.", "ASSOCIATION", c("[@rosenblatt]", "DataSAIL", "[@joeres]"), c("manuscript/references/CORE_REFERENCE_LEDGER.tsv")),
      claim("D09", "INTERPRETATION", "nestedcv and pipeML address fold-local preprocessing or feature construction, while bioLeak supplies general leakage-aware workflows; the current study adds a result-blind multi-disease empirical distribution and arbitrary-label identity mechanism.", "OBSERVED", c("nestedcv", "pipeML", "bioLeak", "[@lewis]", "[@hurtado]", "[@korkmaz]"), c("manuscript/references/CORE_REFERENCE_LEDGER.tsv", "reports/LEAKAGE_BENCHMARK_COLLISION_AUDIT_2026-08-22.md")),
      claim("D10", "INTERPRETATION", "Feature-cap sensitivity preserved the binary direction, and a post-primary random-forest analysis yielded positive point estimates in all 12 tasks with median binary optimism 0.148, indicating that the direction was not a ridge-only artifact while magnitude varied by model family.", "OBSERVED", c("post-primary", "12", "0.148"), c("results/feature_cap_sensitivity_5x/feature_cap_cross_task_summary.tsv", "results/random_forest_sensitivity_5x/random_forest_cross_task_summary.tsv")),
      claim("D11", "INTERPRETATION", "Lupus nephritis, prostate cancer, and ovarian cancer had small primary effects, while lupus nephritis and multiple sclerosis lacked positive nearest-neighbor inflation; these retained counterexamples constrain universal claims.", "OBSERVED", c("counterexamples"), c("results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv", "results/identity_knn_diagnostic_20x/identity_knn_diagnostic_summary.tsv")),
      claim("D12", "INTERPRETATION", "In prostate cancer, participant-grouped AUROC was 0.598 but study-held-out AUROC was 0.330 with calibration slope -0.458, showing that participant isolation does not guarantee cross-study transportability.", "OBSERVED", c("0.598", "0.330", "-0.458"), c("results/formal_benchmark_20x/LB-TASK-08/metrics_summary.tsv")),
      claim("D13", "INTERPRETATION", "Landmark evaluation and the prostate study holdout support a validation hierarchy that separately addresses participant isolation, feature availability at the prediction origin, and transport across studies.", "SUGGESTS", c("validation hierarchy"), c("results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv")),
      claim("D14", "INTERPRETATION", "Transparent reporting of split-generating units, participant and biological-sample lineage, fold-local operations, overlap audits, deployment landmarks, and study independence is consistent with updated TRIPOD reporting guidance and the PROBAST risk-of-bias tool.", "SUGGESTS", c("TRIPOD", "PROBAST", "[@collins]", "[@moons]"), c("manuscript/references/CORE_REFERENCE_LEDGER.tsv", "manuscript/tables/TABLE_S10_MINIMUM_REPORTING_CHECKLIST.tsv")),
      claim("D15", "LIMITATION", "The benchmark contains 12 selected public tasks, mostly from GEO; it uses processed matrices and reconstructed public endpoints rather than raw-read reprocessing, and it does not estimate how frequently row-wise leakage occurs in the published literature.", "OBSERVED", c("12", "GEO"), c("protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md", "reports/ANALYSIS_REALIZATION_AUDIT_2026-08-24.md")),
      claim("D16", "LIMITATION", "The binary cross-task synthesis contains 10 tasks with high heterogeneity; only prostate cancer provided an eligible independent-study holdout, and the random-forest analysis was post-primary.", "OBSERVED", c("10", "post-primary"), c("reports/ANALYSIS_REALIZATION_AUDIT_2026-08-24.md")),
      claim("D17", "LIMITATION", "Some Phase-0 secondary ideas were not implemented or were replaced by more direct controls, and these dispositions are reported in the analysis-realization audit.", "OBSERVED", c("analysis-realization audit"), c("reports/ANALYSIS_REALIZATION_AUDIT_2026-08-24.md")),
      claim("D18", "INTERPRETATION", "Most source publications did not model the locked benchmark outcome; the prostate source used an independent validation cohort and the tuberculosis source used participant baseline profiles, so the vulnerability should be attributed to analytic reuse rather than generalized to the original data generators.", "OBSERVED", c("[@rossadams]", "[@thompson]"), c("results/source_publication_validation_unit_audit_2026-08-24.tsv", "manuscript/references/CORE_REFERENCE_LEDGER.tsv")),
      claim("D19", "CONCLUSION", "For participant-level clinical prediction from longitudinal transcriptomes, rows should not be treated as independent patients; validation should preserve participant boundaries and separately evaluate temporal eligibility and study transport.", "SUGGESTS", c("rows should not be treated as independent patients"), c("reports/FORMAL_BENCHMARK_RESULTS_REPORT_2026-08-24.md"))
    ),
    global_exact_tokens = as.list(c("row-wise", "participant-grouped", "clinical prediction")),
    allowed_interpretations = as.list(c(
      "Participant grouping is necessary for the benchmark's target of new-participant prediction",
      "Participant grouping is insufficient for temporal or cross-study transportability",
      "The identity mechanism is supported in tasks with recoverable participant structure",
      "The empirical contribution complements rather than replaces existing software and simulations"
    )),
    forbidden_inferences = as.list(c(
      "Every observed performance difference is caused exclusively by identity leakage",
      "Participant grouping guarantees valid clinical deployment",
      "The 12 tasks estimate prevalence of leakage in the literature",
      "The original source publications generally used invalid validation",
      "The random-forest analysis was result-blind or prespecified before ridge results",
      "All longitudinal transcriptomic prediction is invalid"
    )),
    source_provenance = list(
      source_type = "audited study results, analysis-realization audit, and verified core references",
      cluster_exclusion_id = packet_id
    )
  )

  abstract <- list(
    packet_id = packet_id,
    section = "ABSTRACT",
    target_words = list(minimum = 250L, maximum = 300L),
    rhetorical_priority = "State the empirical question, result-blind paired design, primary distribution, direct identity mechanism, heterogeneity, and calibrated validation implication.",
    context = list(
      design = "Result-blind multi-disease empirical benchmark",
      population_or_system = "Twelve public longitudinal clinical transcriptomic tasks",
      setting = "Participant-level clinical prediction"
    ),
    claims = list(
      claim("A01", "RATIONALE", "Row-wise validation of longitudinal molecular data may allow specimens from one participant to appear in training and testing.", "MAY", c("Row-wise"), c("protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md")),
      claim("A02", "METHOD", "Twelve tasks comprising 10 binary and two continuous outcomes with 30 to 617 participants were locked from public metadata before expression-based performance inspection.", "OBSERVED", c("Twelve", "10", "two", "30", "617"), c("manuscript/facts/locked_task_characteristics_and_primary_effects.tsv")),
      claim("A03", "METHOD", "Ridge models were evaluated with 20 repeated five-fold row-global, row-nested, participant-nested, and deployment-landmark validation, with eligible study holdout and participant-level performance.", "OBSERVED", c("20", "five-fold", "row-global", "row-nested", "participant-nested", "deployment-landmark", "participant-level"), c("scripts/leakage_benchmark/run_leakage_benchmark.R")),
      claim("A04", "RESULT", "Across the 10 binary tasks, median apparent AUROC optimism was 0.091 with task IQR 0.034 to 0.308 and bootstrap 95% CI 0.036 to 0.359; all 10 point estimates were positive and I2 was 97.7%.", "OBSERVED", c("10", "0.091", "0.034", "0.308", "95% CI", "0.036", "0.359", "10", "97.7%"), c("results/formal_benchmark_20x/participant_and_task_bootstrap_meta_summary.tsv", "results/formal_benchmark_20x/random_effects_meta_analysis.tsv")),
      claim("A05", "RESULT", "The two continuous R2 optimism estimates were 0.532 and 0.859.", "OBSERVED", c("0.532", "0.859"), c("results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv")),
      claim("A06", "RESULT", "With arbitrary participant labels, row-wise versus participant-grouped one-nearest-neighbor AUROC was 0.846 versus 0.495 in Crohn disease, 1.000 versus 0.459 in asthma, and 0.917 versus 0.512 in tuberculosis.", "OBSERVED", c("0.846", "0.495", "1.000", "0.459", "0.917", "0.512"), c("results/identity_knn_participant_label_permutation_100x/participant_label_permutation_summary.tsv")),
      claim("A07", "RESULT", "The same-participant eligible-neighbor fraction correlated with arbitrary-label optimism at Spearman rho 0.976 with permutation p=0.000040.", "OBSERVED", c("0.976", "p=0.000040"), c("results/identity_knn_participant_label_permutation_100x/participant_label_permutation_identity_association.tsv")),
      claim("A08", "RESULT", "In prostate cancer, participant-grouped AUROC was 0.598 and study-held-out AUROC was 0.330.", "OBSERVED", c("0.598", "0.330"), c("results/formal_benchmark_20x/LB-TASK-08/metrics_summary.tsv")),
      claim("A09", "CONCLUSION", "Row-wise evaluation can exploit participant identity and materially overstate new-participant performance, but magnitude is heterogeneous and participant grouping does not ensure temporal or cross-study transportability.", "SUGGESTS", c("participant identity", "heterogeneous"), c("reports/IDENTITY_MECHANISM_DIAGNOSTIC_REPORT_2026-08-23.md", "reports/FORMAL_BENCHMARK_RESULTS_REPORT_2026-08-24.md")),
      claim("A10", "METHOD", "All locked tasks were retained regardless of their subsequent effect magnitude or direction.", "OBSERVED", c("All locked tasks were retained"), c("protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md"))
    ),
    global_exact_tokens = as.list(c("AUROC", "R2", "participant-grouped")),
    allowed_interpretations = as.list(c(
      "Row-wise evaluation can retrieve identity in identity-rich tasks",
      "Participant boundaries and deployment context require separate evaluation"
    )),
    forbidden_inferences = as.list(c(
      "Every task has statistically significant optimism",
      "Every longitudinal transcriptomic model is invalid",
      "Participant grouping guarantees transportability",
      "The original publications committed leakage"
    )),
    source_provenance = list(
      source_type = "audited manuscript fact tables and formal benchmark outputs",
      cluster_exclusion_id = packet_id
    )
  )

  write_packet(introduction, file.path(fact_dir, "INTRODUCTION_FACT_PACKET_2026-08-24.json"))
  write_packet(discussion, file.path(fact_dir, "DISCUSSION_FACT_PACKET_2026-08-24.json"))
  write_packet(abstract, file.path(fact_dir, "ABSTRACT_FACT_PACKET_2026-08-24.json"))
  cat("remaining manuscript fact packets created\n")
}

if (sys.nframe() == 0L) main()
