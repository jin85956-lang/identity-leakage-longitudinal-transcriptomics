#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: summarize_random_forest_sensitivity.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  root <- file.path(project_dir, "results", "random_forest_sensitivity_5x")
  task_dirs <- file.path(root, sprintf("LB-TASK-%02d", 1:12))
  expected <- file.path(task_dirs, "paired_arm_deltas.tsv")
  if (!all(file.exists(expected))) stop("Missing task outputs: ", paste(basename(task_dirs[!file.exists(expected)]), collapse = ", "))

  deltas <- rbindlist(lapply(expected, fread), fill = TRUE)
  metrics <- rbindlist(lapply(file.path(task_dirs, "metrics_by_repetition.tsv"), fread), fill = TRUE)
  audits <- rbindlist(lapply(file.path(task_dirs, "split_integrity_audit.tsv"), fread), fill = TRUE)
  warning_lines <- unlist(lapply(file.path(task_dirs, "run_warnings.txt"), readLines, warn = FALSE))

  task_types <- unique(metrics[, .(task_id, outcome_type = if ("auroc" %in% names(metrics) & any(is.finite(auroc))) "mixed" else "unknown")])
  binary_tasks <- unique(metrics[is.finite(auroc), task_id])
  continuous_tasks <- setdiff(unique(metrics$task_id), binary_tasks)
  task_estimates <- deltas[, .(
    outcome_type = if (task_id[1L] %in% binary_tasks) "binary" else "continuous",
    repetitions = .N,
    row_nested = median(ROW_NESTED),
    participant_nested = median(PARTICIPANT_NESTED),
    split_unit_optimism = median(split_unit_optimism),
    q25 = quantile(split_unit_optimism, 0.25),
    q75 = quantile(split_unit_optimism, 0.75),
    positive_repetitions = sum(split_unit_optimism > 0)
  ), by = task_id]
  cross_task <- task_estimates[, .(
    tasks = .N,
    median_task_optimism = median(split_unit_optimism),
    q25 = quantile(split_unit_optimism, 0.25),
    q75 = quantile(split_unit_optimism, 0.75),
    positive_tasks = sum(split_unit_optimism > 0),
    nonpositive_tasks = sum(split_unit_optimism <= 0)
  ), by = outcome_type]

  qa <- data.table(
    check = c(
      "twelve_tasks_present",
      "five_repetitions_per_task",
      "both_arms_present",
      "guarded_participant_overlap_zero",
      "feature_count_not_above_500",
      "no_runtime_warnings"
    ),
    pass = c(
      uniqueN(deltas$task_id) == 12L,
      all(deltas[, .N, by = task_id]$N == 5L),
      all(metrics[, uniqueN(arm), by = task_id]$V1 == 2L),
      all(audits[arm == "PARTICIPANT_NESTED", participant_overlap] == 0L),
      all(audits$outer_feature_count <= 500L),
      all(warning_lines == "No warnings recorded.")
    )
  )
  qa[, status := ifelse(pass, "PASS", "FAIL")]
  if (!all(qa$pass)) stop("Random-forest QA failure")

  fwrite(deltas, file.path(root, "random_forest_deltas_all.tsv"), sep = "\t")
  fwrite(task_estimates, file.path(root, "random_forest_task_estimates.tsv"), sep = "\t")
  fwrite(cross_task, file.path(root, "random_forest_cross_task_summary.tsv"), sep = "\t")
  fwrite(qa, file.path(root, "random_forest_qa.tsv"), sep = "\t")
  cat("random-forest sensitivity summary complete\n")
}

if (sys.nframe() == 0L) main()
