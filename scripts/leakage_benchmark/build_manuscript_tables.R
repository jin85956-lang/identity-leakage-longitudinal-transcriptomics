#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(data.table)
  library(jsonlite)
})

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: build_manuscript_tables.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  table_dir <- file.path(project_dir, "manuscript", "tables")
  dir.create(table_dir, recursive = TRUE, showWarnings = FALSE)

  facts <- fread(file.path(
    project_dir, "manuscript", "facts",
    "locked_task_characteristics_and_primary_effects.tsv"
  ))
  task_labels <- c(
    "LB-TASK-01" = "Crohn disease",
    "LB-TASK-02" = "Ulcerative colitis",
    "LB-TASK-03" = "Asthma",
    "LB-TASK-04" = "Lupus nephritis",
    "LB-TASK-05" = "Typhoid challenge",
    "LB-TASK-06" = "Melanoma",
    "LB-TASK-07" = "Multiple sclerosis",
    "LB-TASK-08" = "Prostate cancer",
    "LB-TASK-09" = "Tuberculosis",
    "LB-TASK-10" = "Ovarian cancer",
    "LB-TASK-11" = "Atopic dermatitis",
    "LB-TASK-12" = "Influenza-season response"
  )
  facts[, task_label := unname(task_labels[task_id])]
  task_definitions <- fread(file.path(
    project_dir, "protocol", "LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv"
  ))
  task_definitions[, task := unname(task_labels[task_id])]
  setcolorder(task_definitions, c("task_id", "task", setdiff(names(task_definitions), c("task_id", "task"))))
  fwrite(task_definitions, file.path(table_dir, "TABLE_S1_LOCKED_TASK_DEFINITIONS.tsv"), sep = "\t")

  table1 <- facts[, .(
    task_id,
    task = task_label,
    accessions = study_accessions,
    outcome_type,
    outcome = outcome_definition,
    participants,
    included_rows,
    median_rows_per_participant,
    row_range_per_participant = paste0(minimum_rows_per_participant, "-", maximum_rows_per_participant),
    landmark = landmark_definition
  )]
  fwrite(table1, file.path(table_dir, "TABLE_1_TASK_CHARACTERISTICS.tsv"), sep = "\t")

  table2 <- facts[, .(
    task_id,
    task = task_label,
    metric = ifelse(outcome_type == "binary", "AUROC", "R2"),
    participants,
    row_global,
    participant_nested,
    apparent_optimism,
    ci_low = apparent_optimism_ci_low,
    ci_high = apparent_optimism_ci_high,
    positive_probability = probability_optimism_positive
  )]
  fwrite(table2, file.path(table_dir, "TABLE_2_PRIMARY_EFFECTS.tsv"), sep = "\t")

  arm_files <- file.path(
    project_dir, "results", "formal_benchmark_20x",
    sprintf("LB-TASK-%02d", 1:12), "metrics_summary.tsv"
  )
  all_arm_metrics <- rbindlist(lapply(arm_files, fread), fill = TRUE)
  all_arm_metrics[, task := unname(task_labels[task_id])]
  setcolorder(all_arm_metrics, c("task_id", "task", setdiff(names(all_arm_metrics), c("task_id", "task"))))
  fwrite(all_arm_metrics, file.path(table_dir, "TABLE_S2_ALL_ARM_METRICS.tsv"), sep = "\t")

  mechanism <- fread(file.path(
    project_dir, "manuscript", "facts",
    "mechanism_and_model_sensitivity_effects.tsv"
  ))
  mechanism[, task := unname(task_labels[task_id])]
  setcolorder(mechanism, c("task_id", "task", setdiff(names(mechanism), c("task_id", "task"))))
  fwrite(mechanism, file.path(table_dir, "TABLE_S3_IDENTITY_AND_MODEL_SENSITIVITY.tsv"), sep = "\t")

  feature_cap <- fread(file.path(
    project_dir, "results", "feature_cap_sensitivity_5x",
    "feature_cap_task_estimates.tsv"
  ))
  feature_cap[, task := unname(task_labels[task_id])]
  setcolorder(feature_cap, c("task_id", "task", setdiff(names(feature_cap), c("task_id", "task"))))
  fwrite(feature_cap, file.path(table_dir, "TABLE_S4_FEATURE_CAP_SPECIFICATION_CURVE.tsv"), sep = "\t")

  source_audit <- fread(file.path(
    project_dir, "results", "source_publication_validation_unit_audit_2026-08-24.tsv"
  ))
  source_audit[, task := unname(task_labels[task_id])]
  setcolorder(source_audit, c("task_id", "task", setdiff(names(source_audit), c("task_id", "task"))))
  fwrite(source_audit, file.path(table_dir, "TABLE_S5_SOURCE_PUBLICATION_AUDIT.tsv"), sep = "\t")

  duplicate_audit <- fread(file.path(
    project_dir, "results", "duplicate_near_duplicate_audit_2026-08-24.tsv"
  ))
  duplicate_audit[, task := unname(task_labels[task_id])]
  setcolorder(duplicate_audit, c("task_id", "task", setdiff(names(duplicate_audit), c("task_id", "task"))))
  fwrite(duplicate_audit, file.path(table_dir, "TABLE_S6_DUPLICATE_AUDIT.tsv"), sep = "\t")

  qa_sources <- c(
    formal_split = file.path(project_dir, "results", "formal_benchmark_20x", "formal20_split_qa.tsv"),
    bootstrap = file.path(project_dir, "results", "formal_benchmark_20x", "bootstrap_uncertainty_qa.tsv"),
    identity = file.path(project_dir, "results", "identity_knn_diagnostic_20x", "identity_knn_diagnostic_qa.tsv"),
    permutation = file.path(project_dir, "results", "identity_knn_participant_label_permutation_100x", "participant_label_permutation_qa.tsv"),
    feature_cap = file.path(project_dir, "results", "feature_cap_sensitivity_5x", "feature_cap_qa.tsv"),
    random_forest = file.path(project_dir, "results", "random_forest_sensitivity_5x", "random_forest_qa.tsv")
  )
  qa <- rbindlist(lapply(names(qa_sources), function(source) {
    value <- fread(qa_sources[[source]])
    value[, analysis := source]
    value
  }), fill = TRUE)
  setcolorder(qa, c("analysis", setdiff(names(qa), "analysis")))
  fwrite(qa, file.path(table_dir, "TABLE_S7_ANALYSIS_QA.tsv"), sep = "\t")

  literature <- fread(file.path(
    project_dir, "results", "leakage_benchmark_close_neighbor_screen_2026-08-22.tsv"
  ))
  fwrite(literature, file.path(table_dir, "TABLE_S8_CLOSE_NEIGHBOR_LITERATURE.tsv"), sep = "\t")

  package_versions <- fread(file.path(
    project_dir, "results", "reproducibility", "analysis_package_versions_2026-08-25.tsv"
  ))
  checksums <- fread(file.path(
    project_dir, "results", "reproducibility", "analysis_code_protocol_sha256_2026-08-25.tsv"
  ))
  environment <- fromJSON(file.path(
    project_dir, "results", "reproducibility", "analysis_environment_2026-08-25.json"
  ))
  environment_value <- function(name) {
    value <- environment[[name]]
    if (is.null(value) || !length(value)) NA_character_ else as.character(value[1L])
  }
  reproducibility <- rbindlist(list(
    package_versions[, .(
      record_type = "package_version",
      item = package,
      value = version,
      detail = ""
    )],
    checksums[, .(
      record_type = "code_or_protocol_sha256",
      item = path,
      value = sha256,
      detail = ""
    )],
    data.table(
      record_type = "environment",
      item = c("captured_at", "r_version", "r_platform", "blas", "lapack", "locale"),
      value = vapply(
        c("captured_at", "r_version", "r_platform", "blas", "lapack", "locale"),
        environment_value, character(1L)
      ),
      detail = ""
    )
  ), fill = TRUE)
  fwrite(reproducibility, file.path(table_dir, "TABLE_S9_REPRODUCIBILITY_ENVIRONMENT.tsv"), sep = "\t")
  cat("manuscript main and supplementary tables created\n")
}

if (sys.nframe() == 0L) main()
