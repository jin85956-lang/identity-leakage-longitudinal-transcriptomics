#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

format_number <- function(value, digits = 3L) {
  ifelse(is.finite(value), formatC(value, digits = digits, format = "f"), "NA")
}

read_gzip_table <- function(path, columns = NULL) {
  connection <- gzfile(path, open = "rt")
  on.exit(close(connection), add = TRUE)
  result <- as.data.table(read.delim(connection, check.names = FALSE, stringsAsFactors = FALSE))
  if (!is.null(columns)) result <- result[, ..columns]
  result
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) < 3L || length(arguments) > 4L) {
    stop("Usage: summarize_benchmark_run.R PROJECT_DIR RUN_ROOT LABEL [EXPECTED_REPETITIONS]")
  }
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  run_root <- normalizePath(arguments[2L], mustWork = TRUE)
  label <- arguments[3L]
  expected_repetitions <- if (length(arguments) == 4L) as.integer(arguments[4L]) else 20L
  if (!is.finite(expected_repetitions) || expected_repetitions < 1L) stop("EXPECTED_REPETITIONS must be a positive integer")
  task_ids <- sprintf("LB-TASK-%02d", 1:12)
  definitions <- fread(file.path(project_dir, "protocol", "LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv"))

  metrics_list <- list()
  deltas_list <- list()
  audits_list <- list()
  row_predictions_list <- list()
  warning_rows <- list()
  missing <- character()
  for (task_id in task_ids) {
    directory <- file.path(run_root, task_id)
    required <- c("metrics_by_repetition.tsv", "paired_arm_deltas.tsv", "split_integrity_audit.tsv", "row_predictions.tsv.gz")
    if (!all(file.exists(file.path(directory, required)))) {
      missing <- c(missing, task_id)
      next
    }
    metrics_list[[task_id]] <- fread(file.path(directory, "metrics_by_repetition.tsv"))
    deltas_list[[task_id]] <- fread(file.path(directory, "paired_arm_deltas.tsv"))
    audits_list[[task_id]] <- fread(file.path(directory, "split_integrity_audit.tsv"))
    prediction_path <- file.path(directory, "row_predictions.tsv.gz")
    row_predictions_list[[task_id]] <- read_gzip_table(
      prediction_path,
      c("task_id", "arm", "repetition", "outer_fold", "sample_id", "participant_id")
    )
    warning_path <- file.path(directory, "run_warnings.txt")
    warning_text <- if (file.exists(warning_path)) readLines(warning_path, warn = FALSE) else "MISSING run_warnings.txt"
    warning_text <- warning_text[warning_text != "" & warning_text != "No warnings recorded."]
    if (length(warning_text)) warning_rows[[task_id]] <- data.table(task_id = task_id, warning = warning_text)
  }
  if (length(missing)) stop("Incomplete tasks: ", paste(missing, collapse = ", "))

  metrics <- rbindlist(metrics_list, fill = TRUE)
  deltas <- rbindlist(deltas_list, fill = TRUE)
  audits <- rbindlist(audits_list, fill = TRUE)
  predictions <- rbindlist(row_predictions_list, fill = TRUE)
  warnings <- rbindlist(warning_rows, fill = TRUE)
  if (!ncol(warnings)) warnings <- data.table(task_id = character(), warning = character())
  deltas <- merge(deltas, definitions[, .(task_id, task_name, outcome_type)], by = "task_id", all.x = TRUE)

  guarded_arms <- c("PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT", "STUDY_HELD_OUT")
  guarded_overlap_rows <- audits[arm %chin% guarded_arms & participant_overlap != 0L]
  observed_held_out <- sort(unique(metrics[arm == "STUDY_HELD_OUT", task_id]))
  expected_held_out <- "LB-TASK-08"

  row_global <- predictions[arm == "ROW_GLOBAL", .(task_id, repetition, sample_id, fold_global = outer_fold)]
  row_nested <- predictions[arm == "ROW_NESTED", .(task_id, repetition, sample_id, fold_nested = outer_fold)]
  row_fold_comparison <- merge(row_global, row_nested, by = c("task_id", "repetition", "sample_id"), all = TRUE)
  row_fold_mismatch <- row_fold_comparison[is.na(fold_global) | is.na(fold_nested) | fold_global != fold_nested]

  participant_fold <- unique(predictions[arm == "PARTICIPANT_NESTED", .(task_id, repetition, participant_id, participant_fold = outer_fold)])
  if (participant_fold[, anyDuplicated(.SD), .SDcols = c("task_id", "repetition", "participant_id")]) stop("participant has multiple grouped folds")
  landmark_fold <- unique(predictions[arm == "LANDMARK_PARTICIPANT", .(task_id, repetition, participant_id, landmark_fold = outer_fold)])
  participant_fold_comparison <- merge(participant_fold, landmark_fold, by = c("task_id", "repetition", "participant_id"), all = TRUE)
  participant_fold_mismatch <- participant_fold_comparison[is.na(participant_fold) | is.na(landmark_fold) | participant_fold != landmark_fold]

  metric_duplicates <- metrics[, .N, by = .(task_id, arm, repetition)][N != 1L]
  repetition_failures <- metrics[, .(
    repetition_map_ok = identical(
      sort(unique(repetition)),
      if (arm[1L] == "STUDY_HELD_OUT") 1L else seq_len(expected_repetitions)
    )
  ), by = .(task_id, arm)][repetition_map_ok == FALSE]
  delta_repetition_failures <- deltas[, .(
    repetition_map_ok = identical(sort(unique(repetition)), seq_len(expected_repetitions))
  ), by = task_id][repetition_map_ok == FALSE]
  observed_arms <- metrics[, .(observed = paste(sort(unique(arm)), collapse = " | ")), by = task_id]
  observed_arms[, expected := ifelse(
    task_id == "LB-TASK-08",
    paste(sort(c("ROW_GLOBAL", "ROW_NESTED", "PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT", "STUDY_HELD_OUT")), collapse = " | "),
    paste(sort(c("ROW_GLOBAL", "ROW_NESTED", "PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT")), collapse = " | ")
  )]
  arm_failures <- observed_arms[observed != expected]

  qa <- data.table(
    check = c(
      "all_12_tasks_complete",
      "all_locked_evaluation_arms_present",
      "each_task_arm_has_complete_repetition_map",
      "each_task_has_complete_paired_delta_map",
      "metric_keys_are_unique",
      "guarded_arms_have_zero_participant_overlap",
      "study_held_out_only_for_locked_independent_task",
      "row_global_and_row_nested_fold_maps_identical",
      "participant_and_landmark_fold_maps_aligned",
      "no_runtime_warnings"
    ),
    observed = c(
      as.character(uniqueN(metrics$task_id)),
      as.character(nrow(arm_failures)),
      as.character(nrow(repetition_failures)),
      as.character(nrow(delta_repetition_failures)),
      as.character(nrow(metric_duplicates)),
      as.character(nrow(guarded_overlap_rows)),
      paste(observed_held_out, collapse = " | "),
      as.character(nrow(row_fold_mismatch)),
      as.character(nrow(participant_fold_mismatch)),
      as.character(nrow(warnings))
    ),
    expected = c("12", "0", "0", "0", "0", "0", expected_held_out, "0", "0", "0")
  )
  qa[, status := ifelse(observed == expected, "PASS", "FAIL")]

  binary <- deltas[outcome_type == "binary"]
  continuous <- deltas[outcome_type == "continuous"]
  binary_summary <- binary[, .(
    tasks = uniqueN(task_id),
    repetitions_per_task_minimum = min(table(task_id)),
    median_apparent_optimism = median(apparent_optimism),
    q25_apparent_optimism = quantile(apparent_optimism, 0.25),
    q75_apparent_optimism = quantile(apparent_optimism, 0.75),
    minimum_apparent_optimism = min(apparent_optimism),
    maximum_apparent_optimism = max(apparent_optimism),
    positive_task_repetitions = sum(apparent_optimism > 0),
    nonpositive_task_repetitions = sum(apparent_optimism <= 0)
  )]

  output_prefix <- file.path(run_root, paste0(label, "_"))
  fwrite(metrics, paste0(output_prefix, "metrics_all.tsv"), sep = "\t")
  fwrite(deltas, paste0(output_prefix, "paired_deltas_all.tsv"), sep = "\t")
  fwrite(qa, paste0(output_prefix, "split_qa.tsv"), sep = "\t")
  fwrite(binary_summary, paste0(output_prefix, "binary_summary.tsv"), sep = "\t")
  fwrite(warnings, paste0(output_prefix, "runtime_warnings.tsv"), sep = "\t")

  binary_by_task <- binary[, .(
    task_name = task_name[1L],
    row_global = median(ROW_GLOBAL, na.rm = TRUE),
    participant_nested = median(PARTICIPANT_NESTED, na.rm = TRUE),
    apparent_optimism = median(apparent_optimism, na.rm = TRUE),
    apparent_optimism_q25 = quantile(apparent_optimism, 0.25, na.rm = TRUE),
    apparent_optimism_q75 = quantile(apparent_optimism, 0.75, na.rm = TRUE),
    positive_repetitions = sum(apparent_optimism > 0, na.rm = TRUE)
  ), by = task_id]
  continuous_by_task <- continuous[, .(
    task_name = task_name[1L],
    row_global = median(ROW_GLOBAL, na.rm = TRUE),
    participant_nested = median(PARTICIPANT_NESTED, na.rm = TRUE),
    apparent_optimism = median(apparent_optimism, na.rm = TRUE),
    apparent_optimism_q25 = quantile(apparent_optimism, 0.25, na.rm = TRUE),
    apparent_optimism_q75 = quantile(apparent_optimism, 0.75, na.rm = TRUE),
    positive_repetitions = sum(apparent_optimism > 0, na.rm = TRUE)
  ), by = task_id]
  largest_binary <- binary_by_task[which.max(apparent_optimism)]
  binary_detail_lines <- vapply(seq_len(nrow(binary_by_task)), function(index) {
    row <- binary_by_task[index]
    paste0(
      "- ", row$task_id, " (", row$task_name, "): median row-wise AUROC ", format_number(row$row_global),
      ", participant-grouped AUROC ", format_number(row$participant_nested),
      ", apparent optimism ", format_number(row$apparent_optimism), " (IQR ",
      format_number(row$apparent_optimism_q25), " to ", format_number(row$apparent_optimism_q75), "); ",
      row$positive_repetitions, "/", expected_repetitions, " repetitions positive."
    )
  }, character(1L))
  continuous_detail_lines <- vapply(seq_len(nrow(continuous_by_task)), function(index) {
    row <- continuous_by_task[index]
    paste0(
      "- ", row$task_id, " (", row$task_name, "): median row-wise R2 ", format_number(row$row_global),
      ", participant-grouped R2 ", format_number(row$participant_nested),
      ", apparent optimism ", format_number(row$apparent_optimism), " (IQR ",
      format_number(row$apparent_optimism_q25), " to ", format_number(row$apparent_optimism_q75), "); ",
      row$positive_repetitions, "/", expected_repetitions, " repetitions positive."
    )
  }, character(1L))
  lines <- c(
    paste0("# ", label, " benchmark summary"),
    "",
    paste0("Run root: `", run_root, "`"),
    "",
    "## Integrity",
    "",
    paste0("All ", nrow(qa), " run-level QA checks: ", if (all(qa$status == "PASS")) "PASS" else "FAIL", "."),
    paste0("Expected repetitions per task/arm: ", expected_repetitions, "."),
    paste0("Guarded split rows with participant overlap: ", nrow(guarded_overlap_rows), "."),
    paste0("Study-held-out tasks observed: ", paste(observed_held_out, collapse = ", "), "."),
    "",
    "## Binary tasks",
    "",
    paste0(
      "Across ", nrow(binary_by_task), " binary tasks, the median of task-level median apparent AUROC optimism was ",
      format_number(median(binary_by_task$apparent_optimism)), " (task-level IQR ",
      format_number(quantile(binary_by_task$apparent_optimism, 0.25)), " to ",
      format_number(quantile(binary_by_task$apparent_optimism, 0.75)), "); ",
      sum(binary_by_task$apparent_optimism > 0), " tasks were positive and ",
      sum(binary_by_task$apparent_optimism <= 0), " were zero or negative."
    ),
    "",
    paste0(
      "Largest task-level median contrast: ", largest_binary$task_id,
      ", row-wise AUROC ", format_number(largest_binary$row_global),
      " versus participant-grouped AUROC ", format_number(largest_binary$participant_nested),
      ", apparent optimism ", format_number(largest_binary$apparent_optimism), "."
    ),
    "",
    binary_detail_lines,
    "",
    "## Continuous tasks",
    "",
    if (nrow(continuous_by_task)) continuous_detail_lines else "No continuous tasks.",
    "",
    "These are empirical outputs, not task-selection criteria; all locked tasks remain included."
  )
  writeLines(lines, paste0(output_prefix, "summary.md"))
  cat("wrote benchmark summary for", uniqueN(metrics$task_id), "tasks; QA", if (all(qa$status == "PASS")) "PASS" else "FAIL", "\n")
  if (!all(qa$status == "PASS")) quit(status = 1L)
}

main()
