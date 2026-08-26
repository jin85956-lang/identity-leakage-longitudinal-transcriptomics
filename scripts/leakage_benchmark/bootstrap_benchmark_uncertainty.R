#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

binary_auc <- function(outcome, prediction) {
  keep <- is.finite(outcome) & is.finite(prediction)
  outcome <- outcome[keep]
  prediction <- prediction[keep]
  positives <- sum(outcome == 1)
  negatives <- sum(outcome == 0)
  if (!positives || !negatives) return(NA_real_)
  ranks <- rank(prediction, ties.method = "average")
  (sum(ranks[outcome == 1]) - positives * (positives + 1) / 2) / (positives * negatives)
}

continuous_r2 <- function(outcome, prediction) {
  keep <- is.finite(outcome) & is.finite(prediction)
  outcome <- outcome[keep]
  prediction <- prediction[keep]
  denominator <- sum((outcome - mean(outcome))^2)
  if (denominator <= 0) return(NA_real_)
  1 - sum((outcome - prediction)^2) / denominator
}

median_finite <- function(value) {
  value <- value[is.finite(value)]
  if (length(value)) median(value) else NA_real_
}

read_gzip_table <- function(path, columns = NULL) {
  connection <- gzfile(path, open = "rt")
  on.exit(close(connection), add = TRUE)
  result <- as.data.table(read.delim(connection, check.names = FALSE, stringsAsFactors = FALSE))
  if (!is.null(columns)) result <- result[, ..columns]
  result
}

task_bundle <- function(task_predictions, sampled_participants, outcome_type) {
  arms <- c("ROW_GLOBAL", "ROW_NESTED", "PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT")
  repetitions <- sort(unique(task_predictions$repetition))
  metric_function <- if (outcome_type == "binary") binary_auc else continuous_r2
  scores <- matrix(NA_real_, nrow = length(repetitions), ncol = length(arms), dimnames = list(repetitions, arms))
  for (repetition_index in seq_along(repetitions)) {
    current_repetition <- repetitions[repetition_index]
    for (current_arm in arms) {
      rows <- task_predictions[
        task_predictions$repetition == current_repetition & task_predictions$arm == current_arm
      ]
      index <- match(sampled_participants, rows$participant_id)
      if (anyNA(index)) stop("participant absent from an arm/repetition")
      scores[repetition_index, current_arm] <- metric_function(rows$outcome[index], rows$prediction[index])
    }
  }
  paired_delta <- scores[, "ROW_GLOBAL"] - scores[, "PARTICIPANT_NESTED"]
  c(
    row_global = median_finite(scores[, "ROW_GLOBAL"]),
    row_nested = median_finite(scores[, "ROW_NESTED"]),
    participant_nested = median_finite(scores[, "PARTICIPANT_NESTED"]),
    landmark_participant = median_finite(scores[, "LANDMARK_PARTICIPANT"]),
    apparent_optimism = median_finite(paired_delta),
    preprocessing_component = median_finite(scores[, "ROW_GLOBAL"] - scores[, "ROW_NESTED"]),
    split_unit_component = median_finite(scores[, "ROW_NESTED"] - scores[, "PARTICIPANT_NESTED"])
  )
}

dersimonian_laird <- function(effect, variance) {
  keep <- is.finite(effect) & is.finite(variance) & variance > 0
  effect <- effect[keep]
  variance <- variance[keep]
  k <- length(effect)
  if (k < 2L) return(data.table(tasks = k, pooled = NA_real_, standard_error = NA_real_, ci_low = NA_real_, ci_high = NA_real_, tau2 = NA_real_, i2 = NA_real_))
  fixed_weights <- 1 / variance
  fixed_effect <- sum(fixed_weights * effect) / sum(fixed_weights)
  q <- sum(fixed_weights * (effect - fixed_effect)^2)
  c_value <- sum(fixed_weights) - sum(fixed_weights^2) / sum(fixed_weights)
  tau2 <- max(0, (q - (k - 1)) / c_value)
  random_weights <- 1 / (variance + tau2)
  pooled <- sum(random_weights * effect) / sum(random_weights)
  standard_error <- sqrt(1 / sum(random_weights))
  i2 <- if (q > 0) max(0, (q - (k - 1)) / q) else 0
  data.table(
    tasks = k,
    pooled = pooled,
    standard_error = standard_error,
    ci_low = pooled - 1.96 * standard_error,
    ci_high = pooled + 1.96 * standard_error,
    tau2 = tau2,
    i2 = i2
  )
}

reml_hartung_knapp <- function(effect, variance) {
  keep <- is.finite(effect) & is.finite(variance) & variance > 0
  effect <- effect[keep]
  variance <- variance[keep]
  if (length(effect) < 2L) {
    return(data.table(
      tasks = length(effect), pooled = NA_real_, standard_error = NA_real_,
      ci_low = NA_real_, ci_high = NA_real_, tau2 = NA_real_, i2 = NA_real_,
      q = NA_real_, q_p_value = NA_real_
    ))
  }
  fit <- metafor::rma.uni(yi = effect, vi = variance, method = "REML", test = "knha")
  data.table(
    tasks = fit$k,
    pooled = as.numeric(fit$b),
    standard_error = fit$se,
    ci_low = fit$ci.lb,
    ci_high = fit$ci.ub,
    tau2 = fit$tau2,
    i2 = fit$I2 / 100,
    q = fit$QE,
    q_p_value = fit$QEp
  )
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) < 2L) stop("Usage: bootstrap_benchmark_uncertainty.R PROJECT_DIR RUN_ROOT [BOOTSTRAPS] [SEED]")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  run_root <- normalizePath(arguments[2L], mustWork = TRUE)
  bootstraps <- if (length(arguments) >= 3L) as.integer(arguments[3L]) else 2000L
  base_seed <- if (length(arguments) >= 4L) as.integer(arguments[4L]) else 20260823L
  definitions <- fread(file.path(project_dir, "protocol", "LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv"))
  task_ids <- sprintf("LB-TASK-%02d", 1:12)

  result_rows <- list()
  bootstrap_distributions <- list()
  for (task_index in seq_along(task_ids)) {
    task_id <- task_ids[task_index]
    prediction_path <- file.path(run_root, task_id, "participant_predictions.tsv.gz")
    if (!file.exists(prediction_path)) stop("missing participant predictions for ", task_id)
    predictions <- read_gzip_table(
      prediction_path,
      c("task_id", "arm", "repetition", "participant_id", "outcome", "prediction")
    )
    predictions <- predictions[arm %chin% c("ROW_GLOBAL", "ROW_NESTED", "PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT")]
    predictions[, participant_id := as.character(participant_id)]
    outcome_type <- definitions$outcome_type[match(task_id, definitions$task_id)]
    participants <- sort(unique(predictions$participant_id))
    point <- task_bundle(predictions, participants, outcome_type)
    set.seed(base_seed + task_index * 10000L)
    bootstrap_matrix <- matrix(NA_real_, nrow = bootstraps, ncol = length(point), dimnames = list(NULL, names(point)))
    for (bootstrap_index in seq_len(bootstraps)) {
      sampled <- sample(participants, length(participants), replace = TRUE)
      bootstrap_matrix[bootstrap_index, ] <- task_bundle(predictions, sampled, outcome_type)
    }
    optimism <- bootstrap_matrix[, "apparent_optimism"]
    result_rows[[task_id]] <- data.table(
      task_id = task_id,
      outcome_type = outcome_type,
      participants = length(participants),
      repetitions = uniqueN(predictions$repetition),
      row_global = point["row_global"],
      row_nested = point["row_nested"],
      participant_nested = point["participant_nested"],
      landmark_participant = point["landmark_participant"],
      apparent_optimism = point["apparent_optimism"],
      apparent_optimism_ci_low = quantile(optimism, 0.025, na.rm = TRUE),
      apparent_optimism_ci_high = quantile(optimism, 0.975, na.rm = TRUE),
      apparent_optimism_bootstrap_se = sd(optimism, na.rm = TRUE),
      probability_optimism_positive = mean(optimism > 0, na.rm = TRUE),
      preprocessing_component = point["preprocessing_component"],
      split_unit_component = point["split_unit_component"]
    )
    bootstrap_distributions[[task_id]] <- bootstrap_matrix
    message(task_id, ": bootstrap complete")
  }

  results <- rbindlist(result_rows)
  binary_results <- results[outcome_type == "binary"]
  set.seed(base_seed + 999999L)
  binary_ids <- binary_results$task_id
  meta_bootstrap <- numeric(bootstraps)
  for (bootstrap_index in seq_len(bootstraps)) {
    sampled_tasks <- sample(binary_ids, length(binary_ids), replace = TRUE)
    sampled_effects <- vapply(sampled_tasks, function(task_id) {
      distribution <- bootstrap_distributions[[task_id]][, "apparent_optimism"]
      sample(distribution[is.finite(distribution)], 1L)
    }, numeric(1L))
    meta_bootstrap[bootstrap_index] <- median(sampled_effects)
  }
  meta_summary <- data.table(
    estimand = "median binary-task apparent AUROC optimism",
    tasks = nrow(binary_results),
    point_estimate = median(binary_results$apparent_optimism),
    ci_low = quantile(meta_bootstrap, 0.025),
    ci_high = quantile(meta_bootstrap, 0.975),
    positive_tasks = sum(binary_results$apparent_optimism > 0),
    nonpositive_tasks = sum(binary_results$apparent_optimism <= 0)
  )
  random_effects_reml <- reml_hartung_knapp(
    binary_results$apparent_optimism,
    binary_results$apparent_optimism_bootstrap_se^2
  )
  random_effects_reml[, `:=`(
    estimator = "REML with Hartung-Knapp inference",
    estimand = "mean binary-task apparent AUROC optimism"
  )]
  random_effects_dl <- dersimonian_laird(
    binary_results$apparent_optimism,
    binary_results$apparent_optimism_bootstrap_se^2
  )
  random_effects_dl[, `:=`(
    estimator = "DerSimonian-Laird with normal-theory interval",
    estimand = "mean binary-task apparent AUROC optimism"
  )]
  random_effects <- rbindlist(list(random_effects_reml, random_effects_dl), fill = TRUE, use.names = TRUE)

  fwrite(results, file.path(run_root, "participant_bootstrap_task_estimates.tsv"), sep = "\t")
  fwrite(meta_summary, file.path(run_root, "participant_and_task_bootstrap_meta_summary.tsv"), sep = "\t")
  fwrite(random_effects, file.path(run_root, "random_effects_meta_analysis.tsv"), sep = "\t")
  saveRDS(
    list(task_bootstraps = bootstrap_distributions, binary_meta_bootstrap = meta_bootstrap, bootstraps = bootstraps, base_seed = base_seed),
    file.path(run_root, "bootstrap_distributions.rds"),
    compress = "xz"
  )
  cat("completed", bootstraps, "participant/task bootstraps for", length(task_ids), "tasks\n")
}

main()
