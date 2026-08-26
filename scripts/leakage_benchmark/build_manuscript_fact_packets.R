#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(data.table)
  library(jsonlite)
})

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

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: build_manuscript_fact_packets.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  fact_dir <- file.path(project_dir, "manuscript", "facts")
  dir.create(fact_dir, recursive = TRUE, showWarnings = FALSE)

  definitions_path <- file.path(project_dir, "protocol", "LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv")
  definitions <- fread(definitions_path)
  manifest_files <- list.files(
    file.path(project_dir, "results", "task_manifests_locked"),
    pattern = "_manifest_locked_2026-08-22\\.tsv$", full.names = TRUE
  )
  manifests <- rbindlist(lapply(manifest_files, fread), fill = TRUE)
  characteristics <- manifests[, {
    participant_counts <- table(as.character(participant_id))
    participant_outcomes <- unique(
      data.table(participant_id = as.character(participant_id), outcome = outcome),
      by = "participant_id"
    )
    binary <- all(participant_outcomes$outcome %in% c(0, 1))
    class_counts <- if (binary) table(participant_outcomes$outcome) else numeric()
    .(
      included_rows = .N,
      participants = length(participant_counts),
      landmark_rows = sum(as.logical(landmark)),
      studies = uniqueN(study_id),
      median_rows_per_participant = as.numeric(median(as.numeric(participant_counts))),
      minimum_rows_per_participant = as.numeric(min(participant_counts)),
      maximum_rows_per_participant = as.numeric(max(participant_counts)),
      technical_row_fraction = mean(technical_source_rows > 1),
      negative_participants = if (binary) as.integer(class_counts["0"]) else NA_integer_,
      positive_participants = if (binary) as.integer(class_counts["1"]) else NA_integer_
    )
  }, by = task_id]

  primary_path <- file.path(project_dir, "results", "formal_benchmark_20x", "participant_bootstrap_task_estimates.tsv")
  primary <- fread(primary_path)
  task_table <- merge(
    definitions[, .(
      task_id, task_name, disease_or_intervention_family, study_accessions,
      outcome_type, outcome_definition, analysis_row_window, landmark_definition
    )],
    characteristics, by = "task_id", all.x = TRUE
  )
  task_table <- merge(task_table, primary, by = c("task_id", "outcome_type"), all.x = TRUE)
  if (all(c("participants.x", "participants.y") %in% names(task_table))) {
    if (!all(task_table$participants.x == task_table$participants.y)) {
      stop("Participant counts disagree between locked manifests and primary results")
    }
    task_table[, participants.y := NULL]
    setnames(task_table, "participants.x", "participants")
  }
  setorder(task_table, task_id)
  fwrite(task_table, file.path(fact_dir, "locked_task_characteristics_and_primary_effects.tsv"), sep = "\t")

  knn_path <- file.path(project_dir, "results", "identity_knn_diagnostic_20x", "identity_knn_diagnostic_summary.tsv")
  permutation_path <- file.path(
    project_dir, "results", "identity_knn_participant_label_permutation_100x",
    "participant_label_permutation_summary.tsv"
  )
  rf_path <- file.path(
    project_dir, "results", "random_forest_sensitivity_5x",
    "random_forest_task_estimates.tsv"
  )
  knn <- fread(knn_path)
  permutation <- fread(permutation_path)
  forest <- fread(rf_path)
  mechanism <- merge(
    knn,
    permutation,
    by = c("task_id", "outcome_type"),
    suffixes = c("_true_knn", "_permuted_knn")
  )
  mechanism <- merge(
    mechanism,
    forest[, .(
      task_id,
      random_forest_row_nested = row_nested,
      random_forest_participant_nested = participant_nested,
      random_forest_split_unit_optimism = split_unit_optimism
    )],
    by = "task_id"
  )
  mechanism <- merge(
    definitions[, .(task_id, task_name)],
    mechanism,
    by = "task_id", all.y = TRUE
  )
  setorder(mechanism, task_id)
  fwrite(mechanism, file.path(fact_dir, "mechanism_and_model_sensitivity_effects.tsv"), sep = "\t")

  methods_packet <- list(
    packet_id = "LEAKAGE-BENCHMARK-MANUSCRIPT-2026-08-24",
    section = "METHODS",
    target_words = list(minimum = 1400L, maximum = 2200L),
    rhetorical_priority = "Reconstruct the result-blind sampling frame, validation estimands, leakage guards, uncertainty analyses, and transparent analysis-status distinctions.",
    context = list(
      design = "Result-blind multi-disease empirical benchmark of validation-unit leakage",
      population_or_system = "Twelve public human clinical bulk or targeted transcriptomic prediction tasks with repeated specimens",
      setting = "Public GEO processed matrices and metadata"
    ),
    claims = list(
      claim("M01", "METHOD", "The result-blind sampling frame began with 12,913 GEO studies, 833,217 sample titles, 1,811 standardized study-modality rows, and 308 collision clusters.", "OBSERVED", c("12,913", "833,217", "1,811", "308"), c("protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md")),
      claim("M02", "METHOD", "Eligibility required public human clinical transcriptomic processed data, public participant-level outcomes, at least 30 participants, deterministic participant and visit linkage, repeated rows or compatible independent studies, and a plausible deployment landmark.", "OBSERVED", c("30"), c("protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md")),
      claim("M03", "METHOD", "Twelve tasks were locked from metadata before task-specific expression performance was inspected; all locked tasks were retained regardless of their later result.", "OBSERVED", c("12"), c("protocol/LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv", "results/task_manifests_locked")),
      claim("M04", "METHOD", "The benchmark contained 10 binary and two continuous outcomes, 30 to 617 participants per task, and 3142 included expression rows.", "OBSERVED", c("10", "two", "30", "617", "3142"), c("manuscript/facts/locked_task_characteristics_and_primary_effects.tsv")),
      claim("M05", "METHOD", "The primary learner was ridge logistic regression for binary outcomes and ridge linear regression for continuous outcomes, with a fixed 31-value lambda grid from 1e-4 to 1e4 and nested tuning.", "OBSERVED", c("31-value", "1e-4", "1e4"), c("scripts/leakage_benchmark/run_leakage_benchmark.R")),
      claim("M06", "METHOD", "The four cross-validation arms were ROW_GLOBAL, ROW_NESTED, PARTICIPANT_NESTED, and LANDMARK_PARTICIPANT; an eligible two-study prostate task also used STUDY_HELD_OUT.", "OBSERVED", c("ROW_GLOBAL", "ROW_NESTED", "PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT", "STUDY_HELD_OUT"), c("protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md", "results/formal_benchmark_20x/formal20_split_qa.tsv")),
      claim("M07", "METHOD", "Cross-validation arms used 20 repetitions of five-fold outer cross-validation and five-fold inner tuning, with paired seed schedules across comparable arms.", "OBSERVED", c("20", "five-fold"), c("scripts/leakage_benchmark/run_leakage_benchmark.R", "results/formal_benchmark_20x/formal20_split_qa.tsv")),
      claim("M08", "METHOD", "Nested arms estimated the 20% maximum missingness filter, variance floor 1e-8, median imputation, centering, scaling, and the maximum 5,000-feature variance ranking exclusively in training data.", "OBSERVED", c("20%", "1e-8", "5,000"), c("protocol/LEAKAGE_BENCHMARK_RESULT_BLIND_IMPLEMENTATION_AMENDMENT_2026-08-23.md", "scripts/leakage_benchmark/run_leakage_benchmark.R")),
      claim("M09", "METHOD", "Predictions were aggregated to one value per participant before performance estimation; the primary metrics were AUROC for binary tasks and R2 for continuous tasks.", "OBSERVED", c("AUROC", "R2"), c("scripts/leakage_benchmark/run_leakage_benchmark.R")),
      claim("M10", "METHOD", "Within-task uncertainty used 2,000 participant-level bootstrap resamples, and the cross-task median used participant-within-task plus task resampling; binary-task random effects used REML with Hartung-Knapp inference and a DerSimonian-Laird sensitivity analysis.", "OBSERVED", c("2,000", "REML", "Hartung-Knapp", "DerSimonian-Laird"), c("scripts/leakage_benchmark/bootstrap_benchmark_uncertainty.R", "results/formal_benchmark_20x/bootstrap_uncertainty_qa.tsv")),
      claim("M11", "METHOD", "A label-free 500-feature one-nearest-neighbor diagnostic compared row-wise with participant-grouped folds over 20 repetitions and recorded whether the nearest eligible training specimen belonged to the same participant.", "OBSERVED", c("500-feature", "one-nearest-neighbor", "20"), c("scripts/leakage_benchmark/run_identity_knn_diagnostic.R")),
      claim("M12", "METHOD", "The mechanism negative control used 100 participant-level label permutations per task; each shuffled outcome was propagated to all specimens from that participant, and row-level permutation was prohibited.", "OBSERVED", c("100"), c("scripts/leakage_benchmark/run_identity_knn_label_permutation.R", "protocol/LEAKAGE_BENCHMARK_RESULT_BLIND_IMPLEMENTATION_AMENDMENT_2026-08-23.md")),
      claim("M13", "METHOD", "Feature-cap sensitivity evaluated 250, 500, 1,000, 2,000, and 5,000 features using identical fold maps.", "OBSERVED", c("250", "500", "1,000", "2,000", "5,000"), c("results/feature_cap_sensitivity_5x/feature_cap_qa.tsv")),
      claim("M14", "METHOD", "A post-primary random-forest sensitivity was specified before its own results and used five repetitions, at most 500 features, 500 trees, mtry equal to floor of the square root of p, and minimum node size 5.", "OBSERVED", c("five", "500", "500 trees"), c("protocol/LEAKAGE_BENCHMARK_RESULT_BLIND_IMPLEMENTATION_AMENDMENT_2026-08-23.md", "results/random_forest_sensitivity_5x/random_forest_qa.tsv")),
      claim("M15", "METHOD", "Exact and near-duplicate expression rows were audited before interpretation, and the computational environment, package versions, and code/protocol checksums were captured.", "OBSERVED", character(), c("results/duplicate_near_duplicate_audit_2026-08-24.tsv", "results/reproducibility")),
      claim("M16", "METHOD", "Repository-supplied processed values were retained; the ovarian array used the label-free transform log2(x+1), and the prostate arrays used public GPL10558 annotation for gene-symbol harmonization before outcome inspection.", "OBSERVED", c("log2(x+1)", "GPL10558"), c("protocol/LEAKAGE_BENCHMARK_RESULT_BLIND_IMPLEMENTATION_AMENDMENT_2026-08-23.md")),
      claim("M17", "METHOD", "Technical rows belonging to one biological sample were averaged before participant-grouped, landmark, and study-held-out analyses; distinct tissues or visits were not averaged across time boundaries.", "OBSERVED", character(), c("protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md", "scripts/leakage_benchmark/run_leakage_benchmark.R")),
      claim("M18", "METHOD", "Secondary binary metrics were AUPRC, Brier score, balanced accuracy at probability threshold 0.5, calibration intercept, and calibration slope; continuous secondary metrics were RMSE and MAE.", "OBSERVED", c("AUPRC", "Brier", "0.5", "RMSE", "MAE"), c("scripts/leakage_benchmark/run_leakage_benchmark.R", "results/formal_benchmark_20x/formal20_metrics_all.tsv")),
      claim("M19", "METHOD", "A source-publication audit determined whether each original study addressed the locked prediction outcome and, where applicable, extracted validation unit, repeated-row separation, feature-selection nesting, and external-validation independence.", "OBSERVED", character(), c("results/source_publication_validation_unit_audit_2026-08-24.tsv"))
    ),
    global_exact_tokens = as.list(c("participant", "row-wise", "participant-grouped")),
    allowed_interpretations = as.list(character()),
    forbidden_inferences = as.list(c(
      "The source-data authors generally used invalid validation",
      "Participant grouping guarantees transportability",
      "All longitudinal transcriptomic models are invalid",
      "The post-primary random-forest analysis was result-blind"
    )),
    source_provenance = list(
      source_type = "structured study facts and machine-readable benchmark outputs",
      cluster_exclusion_id = "LEAKAGE-BENCHMARK-MANUSCRIPT-2026-08-24"
    )
  )

  results_packet <- list(
    packet_id = "LEAKAGE-BENCHMARK-MANUSCRIPT-2026-08-24",
    section = "RESULTS",
    target_words = list(minimum = 1200L, maximum = 2000L),
    rhetorical_priority = "Report the primary distribution and heterogeneity first, then localize the failure, demonstrate the identity mechanism, and preserve counterexamples and post-primary status labels.",
    context = list(
      design = "Paired empirical benchmark across locked clinical transcriptomic tasks",
      population_or_system = "Ten binary and two continuous tasks",
      setting = "Participant-level performance from public longitudinal transcriptomic data"
    ),
    claims = list(
      claim("R01", "RESULT", "All 12 formal tasks, comprising 10 binary and two continuous outcomes, 30 to 617 participants per task, and 3142 expression rows, were complete for 20 repetitions; all guarded splits had zero participant overlap, and all 10 formal-run and all 10 uncertainty QA checks passed.", "OBSERVED", c("12", "10", "10", "10", "two", "30", "617", "3142", "20", "zero"), c("results/formal_benchmark_20x/formal20_split_qa.tsv", "results/formal_benchmark_20x/bootstrap_uncertainty_qa.tsv", "manuscript/facts/locked_task_characteristics_and_primary_effects.tsv")),
      claim("R02", "RESULT", "Across 10 binary tasks, the median task-level apparent AUROC optimism was 0.091, with task IQR 0.034 to 0.308 and participant-plus-task bootstrap 95% CI 0.036 to 0.359; all 10 point estimates were positive.", "OBSERVED", c("0.091", "0.034", "0.308", "95% CI", "0.036", "0.359", "10", "10"), c("results/formal_benchmark_20x/participant_and_task_bootstrap_meta_summary.tsv", "reports/FORMAL_BENCHMARK_RESULTS_REPORT_2026-08-24.md")),
      claim("R03", "RESULT", "The REML Hartung-Knapp random-effects mean was 0.164 with 95% CI 0.034 to 0.295, I2 97.7%, and tau2 0.0290; the DerSimonian-Laird sensitivity was 0.145 with 95% CI 0.085 to 0.205.", "OBSERVED", c("0.164", "95% CI", "0.034", "0.295", "97.7%", "0.0290", "0.145", "0.085", "0.205"), c("results/formal_benchmark_20x/random_effects_meta_analysis.tsv")),
      claim("R04", "RESULT", "Binary apparent optimism was 0.065 for Crohn disease, 0.088 for ulcerative colitis, 0.520 for asthma, 0.002 for lupus nephritis, 0.436 for typhoid challenge, 0.094 for melanoma, 0.156 for multiple sclerosis, 0.024 for prostate cancer, 0.359 for tuberculosis, and 0.018 for ovarian cancer; Crohn row-wise and participant-grouped AUROC values were 0.605 and 0.543, and its contrast was positive in all 20 repetitions.", "OBSERVED", c("0.065", "0.088", "0.520", "0.002", "0.436", "0.094", "0.156", "0.024", "0.359", "0.018", "0.605", "0.543", "20"), c("results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv")),
      claim("R05", "RESULT", "The two continuous-task apparent R2 optimism estimates were 0.532 for atopic dermatitis and 0.859 for influenza-season antibody response; their row-wise and participant-grouped values were 0.451 and -0.083 for atopic dermatitis and 0.910 and 0.051 for influenza, with both contrasts positive in all 20 repetitions.", "OBSERVED", c("0.532", "0.859", "0.451", "-0.083", "0.910", "0.051", "20"), c("results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv")),
      claim("R06", "RESULT", "The row-global minus row-nested preprocessing component was near zero in every task, approximately -0.006 to 0.003, whereas the row-nested minus participant-nested split-unit component reached 0.520 in asthma, 0.443 in typhoid challenge, 0.360 in tuberculosis, 0.574 R2 in atopic dermatitis, and 0.855 R2 in influenza.", "OBSERVED", c("-0.006", "0.003", "0.520", "0.443", "0.360", "0.574", "0.855"), c("results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv", "reports/FORMAL_BENCHMARK_RESULTS_REPORT_2026-08-24.md")),
      claim("R07", "RESULT", "In the prostate task, internal participant-grouped AUROC was 0.598, study-held-out AUROC was 0.330, and the held-out calibration slope was -0.458.", "OBSERVED", c("0.598", "0.330", "-0.458"), c("results/formal_benchmark_20x/LB-TASK-08/metrics_summary.tsv")),
      claim("R08", "RESULT", "In the true-label one-nearest-neighbor diagnostic, Crohn row-wise versus participant-grouped AUROC was 0.859 versus 0.486, tuberculosis was 0.939 versus 0.489, and typhoid challenge was 0.878 versus 0.483; their same-participant eligible-neighbor fractions were 0.596, 0.797, and 0.750.", "OBSERVED", c("0.859", "0.486", "0.939", "0.489", "0.878", "0.483", "0.596", "0.797", "0.750"), c("results/identity_knn_diagnostic_20x/identity_knn_diagnostic_summary.tsv")),
      claim("R09", "RESULT", "Low-identity natural counterexamples included lupus nephritis and multiple sclerosis, whose same-participant eligible-neighbor fractions were approximately 0.004 and 0 and whose true-label one-nearest-neighbor row-minus-participant contrasts were -0.007 and -0.038.", "OBSERVED", c("0.004", "0", "-0.007", "-0.038"), c("results/identity_knn_diagnostic_20x/identity_knn_diagnostic_summary.tsv")),
      claim("R10", "RESULT", "Under participant-level label permutation, Crohn row-wise versus participant-grouped AUROC was 0.846 versus 0.495, asthma was 1.000 versus 0.459, and tuberculosis was 0.917 versus 0.512.", "OBSERVED", c("0.846", "0.495", "1.000", "0.459", "0.917", "0.512"), c("results/identity_knn_participant_label_permutation_100x/participant_label_permutation_summary.tsv")),
      claim("R11", "RESULT", "Across the 10 binary tasks, the same-participant eligible-neighbor fraction correlated with arbitrary-label optimism at Spearman rho 0.976, with two-sided permutation p=0.000040 from 100,000 null permutations.", "OBSERVED", c("10", "0.976", "p=0.000040", "100,000"), c("results/identity_knn_participant_label_permutation_100x/participant_label_permutation_identity_association.tsv")),
      claim("R12", "RESULT", "Across 10 binary tasks and feature caps 250, 500, 1,000, 2,000, and 5,000, median binary split-unit optimism was 0.126, 0.113, 0.128, 0.110, and 0.083, respectively.", "OBSERVED", c("10", "250", "500", "1,000", "2,000", "5,000", "0.126", "0.113", "0.128", "0.110", "0.083"), c("results/feature_cap_sensitivity_5x/feature_cap_cross_task_summary.tsv")),
      claim("R13", "RESULT", "In the post-primary random-forest sensitivity, all 12 task point estimates were positive; median binary split-unit optimism was 0.148 with task IQR 0.054 to 0.307, and the two continuous contrasts were 0.157 and 0.158.", "OBSERVED", c("12", "0.148", "0.054", "0.307", "0.157", "0.158"), c("results/random_forest_sensitivity_5x/random_forest_cross_task_summary.tsv", "results/random_forest_sensitivity_5x/random_forest_task_estimates.tsv")),
      claim("R14", "RESULT", "No task contained duplicate sample IDs, duplicate biological-sample IDs, exact expression-fingerprint duplicates, or nearest correlations above 0.9999; GSE70768 had 26 cross-patient tumor pairs above 0.999 but none above 0.9999.", "OBSERVED", c("0.9999", "26", "0.999"), c("results/duplicate_near_duplicate_audit_2026-08-24.tsv")),
      claim("R15", "INTERPRETATION", "The pattern supports patient identity retrieval as a mechanism of row-wise optimism in tasks with recoverable molecular identity, while the prostate holdout separates identity leakage from cross-study domain shift.", "SUGGESTS", c("patient identity", "cross-study domain shift"), c("reports/IDENTITY_MECHANISM_DIAGNOSTIC_REPORT_2026-08-23.md", "reports/FORMAL_BENCHMARK_RESULTS_REPORT_2026-08-24.md"))
    ),
    global_exact_tokens = as.list(c("AUROC", "R2", "participant-level", "row-wise", "participant-grouped")),
    allowed_interpretations = as.list(c(
      "Row-wise folds can exploit recoverable participant identity in some longitudinal transcriptomic tasks",
      "Identity leakage and cross-study domain shift are empirically distinct",
      "Leakage magnitude is heterogeneous across tasks and model families"
    )),
    forbidden_inferences = as.list(c(
      "Every task has statistically significant optimism",
      "Every longitudinal transcriptomic model is invalid",
      "Participant grouping guarantees external validity",
      "The original source publications generally committed row-wise leakage",
      "The random-forest sensitivity was result-blind"
    )),
    source_provenance = list(
      source_type = "machine-readable benchmark results",
      cluster_exclusion_id = "LEAKAGE-BENCHMARK-MANUSCRIPT-2026-08-24"
    )
  )

  write_json(methods_packet, file.path(fact_dir, "METHODS_FACT_PACKET_2026-08-24.json"), pretty = TRUE, auto_unbox = TRUE)
  write_json(results_packet, file.path(fact_dir, "RESULTS_FACT_PACKET_2026-08-24.json"), pretty = TRUE, auto_unbox = TRUE)
  cat("manuscript fact packets and tables created\n")
}

if (sys.nframe() == 0L) main()
