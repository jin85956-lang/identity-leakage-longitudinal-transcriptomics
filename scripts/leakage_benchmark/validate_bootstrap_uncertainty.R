#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: validate_bootstrap_uncertainty.R RUN_ROOT")
  run_root <- normalizePath(arguments[1L], mustWork = TRUE)
  task <- fread(file.path(run_root, "participant_bootstrap_task_estimates.tsv"))
  meta <- fread(file.path(run_root, "participant_and_task_bootstrap_meta_summary.tsv"))
  random <- fread(file.path(run_root, "random_effects_meta_analysis.tsv"))
  distributions <- readRDS(file.path(run_root, "bootstrap_distributions.rds"))
  expected_ids <- sprintf("LB-TASK-%02d", 1:12)
  ci_failures <- task[
    !is.finite(apparent_optimism) |
      !is.finite(apparent_optimism_ci_low) |
      !is.finite(apparent_optimism_ci_high) |
      apparent_optimism < apparent_optimism_ci_low |
      apparent_optimism > apparent_optimism_ci_high
  ]
  probability_failures <- task[
    !is.finite(probability_optimism_positive) |
      probability_optimism_positive < 0 |
      probability_optimism_positive > 1
  ]
  qa <- data.table(
    check = c(
      "all_12_locked_tasks_present",
      "ten_binary_and_two_continuous_tasks",
      "all_tasks_have_20_repetitions",
      "all_task_point_estimates_inside_bootstrap_intervals",
      "all_positive_probabilities_are_valid",
      "meta_bootstrap_has_ten_binary_tasks",
      "meta_point_estimate_inside_interval",
      "both_locked_random_effects_estimators_present",
      "bootstrap_count_is_2000",
      "bootstrap_seed_matches_lock"
    ),
    observed = c(
      as.character(setequal(task$task_id, expected_ids)),
      paste0(sum(task$outcome_type == "binary"), " | ", sum(task$outcome_type == "continuous")),
      as.character(sum(task$repetitions != 20L)),
      as.character(nrow(ci_failures)),
      as.character(nrow(probability_failures)),
      as.character(meta$tasks[1L]),
      as.character(meta$point_estimate[1L] >= meta$ci_low[1L] && meta$point_estimate[1L] <= meta$ci_high[1L]),
      as.character(setequal(
        random$estimator,
        c("REML with Hartung-Knapp inference", "DerSimonian-Laird with normal-theory interval")
      )),
      as.character(distributions$bootstraps),
      as.character(distributions$base_seed)
    ),
    expected = c("TRUE", "10 | 2", "0", "0", "0", "10", "TRUE", "TRUE", "2000", "20260823")
  )
  qa[, status := ifelse(observed == expected, "PASS", "FAIL")]
  fwrite(qa, file.path(run_root, "bootstrap_uncertainty_qa.tsv"), sep = "\t")
  cat("bootstrap uncertainty QA", if (all(qa$status == "PASS")) "PASS" else "FAIL", "\n")
  if (!all(qa$status == "PASS")) quit(status = 1L)
}

if (sys.nframe() == 0L) main()
