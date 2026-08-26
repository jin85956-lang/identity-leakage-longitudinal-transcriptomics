#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

read_gzip_table <- function(path, columns = NULL) {
  connection <- gzfile(path, open = "rt")
  on.exit(close(connection), add = TRUE)
  result <- as.data.table(read.delim(connection, check.names = FALSE, stringsAsFactors = FALSE))
  if (!is.null(columns)) result <- result[, ..columns]
  result
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: summarize_feature_cap_sensitivity.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  sensitivity_root <- file.path(project_dir, "results", "feature_cap_sensitivity_5x")
  formal_root <- file.path(project_dir, "results", "formal_benchmark_20x")
  task_ids <- sprintf("LB-TASK-%02d", 1:12)
  sensitivity_caps <- c(250L, 500L, 1000L, 2000L)
  all_caps <- c(sensitivity_caps, 5000L)
  metrics_rows <- list()
  delta_rows <- list()
  audit_rows <- list()
  fold_rows <- list()
  warning_rows <- list()

  for (task_id in task_ids) {
    for (feature_cap in sensitivity_caps) {
      directory <- file.path(sensitivity_root, sprintf("cap_%04d", feature_cap), task_id)
      required <- c("metrics_by_repetition.tsv", "paired_arm_deltas.tsv", "split_integrity_audit.tsv", "row_predictions.tsv.gz", "run_warnings.txt")
      if (!all(file.exists(file.path(directory, required)))) stop("Incomplete feature-cap run: ", task_id, " cap ", feature_cap)
      metrics_rows[[length(metrics_rows) + 1L]] <- fread(file.path(directory, "metrics_by_repetition.tsv"))
      delta_rows[[length(delta_rows) + 1L]] <- fread(file.path(directory, "paired_arm_deltas.tsv"))
      audit_rows[[length(audit_rows) + 1L]] <- fread(file.path(directory, "split_integrity_audit.tsv"))
      fold <- read_gzip_table(
        file.path(directory, "row_predictions.tsv.gz"),
        c("task_id", "arm", "repetition", "sample_id", "outer_fold")
      )
      fold[, feature_cap := feature_cap]
      fold_rows[[length(fold_rows) + 1L]] <- fold
      warning_text <- readLines(file.path(directory, "run_warnings.txt"), warn = FALSE)
      warning_text <- warning_text[warning_text != "" & warning_text != "No warnings recorded."]
      if (length(warning_text)) warning_rows[[length(warning_rows) + 1L]] <- data.table(task_id, feature_cap, warning = warning_text)
    }

    formal_directory <- file.path(formal_root, task_id)
    formal_metrics <- fread(file.path(formal_directory, "metrics_by_repetition.tsv"))[
      repetition <= 5L & arm %chin% c("ROW_NESTED", "PARTICIPANT_NESTED")
    ]
    formal_metrics[, feature_cap := 5000L]
    metrics_rows[[length(metrics_rows) + 1L]] <- formal_metrics
    primary_metric <- if ("auroc" %in% names(formal_metrics)) "auroc" else "r2"
    formal_delta <- dcast(formal_metrics, task_id + repetition ~ arm, value.var = primary_metric)
    formal_delta[, `:=`(
      split_unit_optimism = ROW_NESTED - PARTICIPANT_NESTED,
      feature_cap = 5000L
    )]
    delta_rows[[length(delta_rows) + 1L]] <- formal_delta
    formal_audit <- fread(file.path(formal_directory, "split_integrity_audit.tsv"))[
      repetition <= 5L & arm %chin% c("ROW_NESTED", "PARTICIPANT_NESTED")
    ]
    formal_audit[, feature_cap := 5000L]
    audit_rows[[length(audit_rows) + 1L]] <- formal_audit
    formal_fold <- read_gzip_table(
      file.path(formal_directory, "row_predictions.tsv.gz"),
      c("task_id", "arm", "repetition", "sample_id", "outer_fold")
    )[repetition <= 5L & arm %chin% c("ROW_NESTED", "PARTICIPANT_NESTED")]
    formal_fold[, feature_cap := 5000L]
    fold_rows[[length(fold_rows) + 1L]] <- formal_fold
  }

  metrics <- rbindlist(metrics_rows, fill = TRUE)
  deltas <- rbindlist(delta_rows, fill = TRUE)
  audits <- rbindlist(audit_rows, fill = TRUE)
  folds <- rbindlist(fold_rows, fill = TRUE)
  warnings <- rbindlist(warning_rows, fill = TRUE)
  if (!ncol(warnings)) warnings <- data.table(task_id = character(), feature_cap = integer(), warning = character())
  definitions <- fread(file.path(project_dir, "protocol", "LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv"))
  deltas <- merge(deltas, definitions[, .(task_id, task_name, outcome_type)], by = "task_id", all.x = TRUE)

  repetition_failures <- deltas[, .(
    map_ok = identical(sort(unique(repetition)), 1:5),
    rows = .N
  ), by = .(task_id, feature_cap)][map_ok == FALSE | rows != 5L]
  cap_failures <- deltas[, .(caps = paste(sort(unique(feature_cap)), collapse = " | ")), by = task_id][
    caps != paste(all_caps, collapse = " | ")
  ]
  guarded_overlap <- audits[arm == "PARTICIPANT_NESTED" & participant_overlap != 0L]
  reference_fold <- folds[feature_cap == 5000L, .(
    task_id, arm, repetition, sample_id, reference_outer_fold = outer_fold
  )]
  fold_comparison <- merge(
    folds[feature_cap != 5000L], reference_fold,
    by = c("task_id", "arm", "repetition", "sample_id"), all = TRUE
  )
  fold_mismatch <- fold_comparison[
    is.na(outer_fold) | is.na(reference_outer_fold) | outer_fold != reference_outer_fold
  ]

  qa <- data.table(
    check = c(
      "all_12_tasks_complete",
      "all_five_locked_caps_present",
      "each_task_cap_has_five_repetitions",
      "participant_nested_has_zero_participant_overlap",
      "fold_maps_identical_to_5000_feature_reference",
      "no_runtime_warnings"
    ),
    observed = c(
      as.character(uniqueN(deltas$task_id)),
      as.character(nrow(cap_failures)),
      as.character(nrow(repetition_failures)),
      as.character(nrow(guarded_overlap)),
      as.character(nrow(fold_mismatch)),
      as.character(nrow(warnings))
    ),
    expected = c("12", "0", "0", "0", "0", "0")
  )
  qa[, status := ifelse(observed == expected, "PASS", "FAIL")]

  task_estimates <- deltas[, .(
    task_name = task_name[1L],
    outcome_type = outcome_type[1L],
    repetitions = .N,
    row_nested = median(ROW_NESTED, na.rm = TRUE),
    participant_nested = median(PARTICIPANT_NESTED, na.rm = TRUE),
    split_unit_optimism = median(split_unit_optimism, na.rm = TRUE),
    split_unit_optimism_q25 = quantile(split_unit_optimism, 0.25, na.rm = TRUE),
    split_unit_optimism_q75 = quantile(split_unit_optimism, 0.75, na.rm = TRUE),
    positive_repetitions = sum(split_unit_optimism > 0, na.rm = TRUE)
  ), by = .(task_id, feature_cap)]
  cross_task <- task_estimates[, .(
    tasks = .N,
    median_task_optimism = median(split_unit_optimism, na.rm = TRUE),
    q25_task_optimism = quantile(split_unit_optimism, 0.25, na.rm = TRUE),
    q75_task_optimism = quantile(split_unit_optimism, 0.75, na.rm = TRUE),
    positive_tasks = sum(split_unit_optimism > 0, na.rm = TRUE),
    nonpositive_tasks = sum(split_unit_optimism <= 0, na.rm = TRUE)
  ), by = .(outcome_type, feature_cap)]
  direction_stability <- task_estimates[, .(
    outcome_type = outcome_type[1L],
    caps_positive = sum(split_unit_optimism > 0, na.rm = TRUE),
    caps_nonpositive = sum(split_unit_optimism <= 0, na.rm = TRUE),
    minimum_optimism = min(split_unit_optimism, na.rm = TRUE),
    maximum_optimism = max(split_unit_optimism, na.rm = TRUE)
  ), by = .(task_id, task_name)]

  fwrite(task_estimates, file.path(sensitivity_root, "feature_cap_task_estimates.tsv"), sep = "\t")
  fwrite(cross_task, file.path(sensitivity_root, "feature_cap_cross_task_summary.tsv"), sep = "\t")
  fwrite(direction_stability, file.path(sensitivity_root, "feature_cap_direction_stability.tsv"), sep = "\t")
  fwrite(qa, file.path(sensitivity_root, "feature_cap_qa.tsv"), sep = "\t")
  fwrite(fold_mismatch, file.path(sensitivity_root, "feature_cap_fold_map_mismatches.tsv"), sep = "\t")
  fwrite(warnings, file.path(sensitivity_root, "feature_cap_runtime_warnings.tsv"), sep = "\t")
  cat("summarized feature-cap specification curve; QA", if (all(qa$status == "PASS")) "PASS" else "FAIL", "\n")
  if (!all(qa$status == "PASS")) quit(status = 1L)
}

if (sys.nframe() == 0L) main()
