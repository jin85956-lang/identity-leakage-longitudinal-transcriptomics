#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

script_argument <- grep("^--file=", commandArgs(), value = TRUE)
script_path <- sub("^--file=", "", script_argument[1L])
script_dir <- if (length(script_path) && script_path != "-" && file.exists(script_path)) {
  dirname(normalizePath(script_path))
} else {
  normalizePath(getwd())
}
source(file.path(script_dir, "run_leakage_benchmark.R"))

DIAGNOSTIC_FEATURES <- 500L

prepare_cosine_matrix <- function(x, maximum_features = DIAGNOSTIC_FEATURES) {
  finite_fraction <- colMeans(is.finite(x))
  candidate <- which(finite_fraction >= 0.80)
  if (!length(candidate)) stop("No diagnostic features survive missingness filtering")
  variances <- matrixStats::colVars(x, cols = candidate, na.rm = TRUE)
  variable <- is.finite(variances) & variances > 1e-8
  candidate <- candidate[variable]
  variances <- variances[variable]
  if (!length(candidate)) stop("No diagnostic features survive variance filtering")
  selected <- candidate[order(variances, decreasing = TRUE, na.last = NA)[seq_len(min(maximum_features, length(candidate)))]]
  work <- x[, selected, drop = FALSE]
  medians <- matrixStats::colMedians(work, na.rm = TRUE)
  for (column in seq_len(ncol(work))) {
    bad <- !is.finite(work[, column])
    if (any(bad)) work[bad, column] <- medians[column]
  }
  work <- scale(work)
  work[!is.finite(work)] <- 0
  row_norm <- sqrt(rowSums(work^2))
  if (any(row_norm <= 0)) stop("Zero-norm row in identity diagnostic")
  normalized <- work / row_norm
  correlation <- tcrossprod(normalized)
  diag(correlation) <- -Inf
  list(correlation = correlation, feature_count = length(selected))
}

run_knn_arm <- function(correlation, manifest, task_id, arm, outcome_type, repeats, grouped, base_seed) {
  predictions <- vector("list", repeats * 5L)
  audits <- vector("list", repeats * 5L)
  cursor <- 0L
  for (repetition in seq_len(repeats)) {
    seed <- base_seed + repetition * 1000L
    k <- safe_k(manifest, outcome_type, 5L, grouped)
    fold <- make_fold_vector(manifest, outcome_type, k, seed, grouped)
    for (outer in seq_len(k)) {
      cursor <- cursor + 1L
      training <- which(fold != outer)
      testing <- which(fold == outer)
      training_participants <- unique(as.character(manifest$participant_id[training]))
      testing_participants <- unique(as.character(manifest$participant_id[testing]))
      overlap <- intersect(training_participants, testing_participants)
      if (grouped && length(overlap)) stop("Grouped KNN fold contains participant overlap")
      candidate_correlation <- correlation[testing, training, drop = FALSE]
      nearest_position <- max.col(candidate_correlation, ties.method = "first")
      nearest <- training[nearest_position]
      predictions[[cursor]] <- data.table(
        task_id = task_id,
        arm = arm,
        repetition = repetition,
        outer_fold = outer,
        sample_id = as.character(manifest$sample_id[testing]),
        participant_id = as.character(manifest$participant_id[testing]),
        biological_sample_id = as.character(manifest$biological_sample_id[testing]),
        study_id = as.character(manifest$study_id[testing]),
        outcome = manifest$outcome[testing],
        prediction = manifest$outcome[nearest],
        nearest_training_sample_id = as.character(manifest$sample_id[nearest]),
        nearest_training_participant_id = as.character(manifest$participant_id[nearest]),
        nearest_training_correlation = candidate_correlation[cbind(seq_along(testing), nearest_position)],
        nearest_training_same_participant = as.character(manifest$participant_id[testing]) == as.character(manifest$participant_id[nearest])
      )
      audits[[cursor]] <- data.table(
        task_id = task_id,
        arm = arm,
        repetition = repetition,
        outer_fold = outer,
        n_training_rows = length(training),
        n_testing_rows = length(testing),
        n_training_participants = length(training_participants),
        n_testing_participants = length(testing_participants),
        participant_overlap = length(overlap)
      )
    }
  }
  list(
    predictions = rbindlist(predictions[seq_len(cursor)]),
    audits = rbindlist(audits[seq_len(cursor)])
  )
}

run_task_diagnostic <- function(task, repeats, base_seed) {
  assert_task_object(task)
  include <- as.logical(task$manifest$include_primary)
  include[is.na(include)] <- FALSE
  if (all(include)) {
    x_row <- task$x
    manifest_row <- as.data.frame(task$manifest)
  } else {
    x_row <- task$x[include, , drop = FALSE]
    manifest_row <- as.data.frame(task$manifest[include, , drop = FALSE])
  }
  aggregate <- aggregate_biological_samples(x_row, manifest_row)
  x_participant <- aggregate$x
  manifest_participant <- as.data.frame(aggregate$manifest)

  row_cosine <- prepare_cosine_matrix(x_row)
  row_result <- run_knn_arm(
    row_cosine$correlation, manifest_row, task$task_id, "ROW_KNN", task$outcome_type,
    repeats, grouped = FALSE, base_seed = base_seed + 100000L
  )
  row_feature_count <- row_cosine$feature_count
  rm(row_cosine)
  gc(verbose = FALSE)

  participant_cosine <- prepare_cosine_matrix(x_participant)
  participant_result <- run_knn_arm(
    participant_cosine$correlation, manifest_participant, task$task_id, "PARTICIPANT_KNN", task$outcome_type,
    repeats, grouped = TRUE, base_seed = base_seed + 100000L
  )
  feature_counts <- data.table(
    task_id = task$task_id,
    arm = c("ROW_KNN", "PARTICIPANT_KNN"),
    feature_count = c(row_feature_count, participant_cosine$feature_count)
  )

  predictions <- rbindlist(list(row_result$predictions, participant_result$predictions), use.names = TRUE)
  audits <- rbindlist(list(row_result$audits, participant_result$audits), use.names = TRUE)
  if (any(audits[arm == "PARTICIPANT_KNN", participant_overlap] != 0L)) stop("Guarded KNN audit contains participant overlap")
  metric_bundle <- metrics_from_predictions(predictions, task$outcome_type)
  primary_metric <- if (task$outcome_type == "binary") "auroc" else "r2"
  metrics <- metric_bundle$metrics
  wide <- dcast(metrics, task_id + repetition ~ arm, value.var = primary_metric)
  wide[, apparent_optimism := ROW_KNN - PARTICIPANT_KNN]
  identity_fraction <- predictions[arm == "ROW_KNN", .(
    row_test_nearest_training_same_participant_fraction = mean(nearest_training_same_participant)
  ), by = .(task_id, repetition)]
  deltas <- merge(wide, identity_fraction, by = c("task_id", "repetition"), all.x = TRUE)
  summary <- deltas[, .(
    outcome_type = task$outcome_type,
    repetitions = .N,
    row_knn = median(ROW_KNN, na.rm = TRUE),
    participant_knn = median(PARTICIPANT_KNN, na.rm = TRUE),
    apparent_optimism = median(apparent_optimism, na.rm = TRUE),
    apparent_optimism_q25 = quantile(apparent_optimism, 0.25, na.rm = TRUE),
    apparent_optimism_q75 = quantile(apparent_optimism, 0.75, na.rm = TRUE),
    positive_repetitions = sum(apparent_optimism > 0, na.rm = TRUE),
    row_test_nearest_training_same_participant_fraction = mean(row_test_nearest_training_same_participant_fraction)
  ), by = task_id]
  list(
    predictions = predictions,
    participant_predictions = metric_bundle$participant_predictions,
    metrics = metrics,
    deltas = deltas,
    summary = summary,
    audits = audits,
    feature_counts = feature_counts
  )
}

validate_diagnostic_outputs <- function(output_root, repeats) {
  task_ids <- sprintf("LB-TASK-%02d", 1:12)
  metrics <- rbindlist(lapply(task_ids, function(task_id) {
    fread(file.path(output_root, task_id, "metrics_by_repetition.tsv"))
  }), fill = TRUE)
  deltas <- rbindlist(lapply(task_ids, function(task_id) {
    fread(file.path(output_root, task_id, "paired_arm_deltas.tsv"))
  }), fill = TRUE)
  audits <- rbindlist(lapply(task_ids, function(task_id) {
    fread(file.path(output_root, task_id, "split_integrity_audit.tsv"))
  }), fill = TRUE)
  expected_map <- seq_len(repeats)
  metric_map_failures <- metrics[, .(
    map_ok = identical(sort(unique(repetition)), expected_map),
    key_rows = .N
  ), by = .(task_id, arm)][map_ok == FALSE | key_rows != repeats]
  delta_map_failures <- deltas[, .(
    map_ok = identical(sort(unique(repetition)), expected_map),
    key_rows = .N
  ), by = task_id][map_ok == FALSE | key_rows != repeats]
  arm_failures <- metrics[, .(arms = paste(sort(unique(arm)), collapse = " | ")), by = task_id][
    arms != paste(sort(c("ROW_KNN", "PARTICIPANT_KNN")), collapse = " | ")
  ]
  guarded_overlap <- audits[arm == "PARTICIPANT_KNN" & participant_overlap != 0L]
  qa <- data.table(
    check = c(
      "all_12_tasks_complete",
      "both_locked_knn_arms_present",
      "each_task_arm_has_complete_repetition_map",
      "each_task_has_complete_delta_map",
      "participant_knn_has_zero_participant_overlap"
    ),
    observed = c(
      as.character(uniqueN(metrics$task_id)),
      as.character(nrow(arm_failures)),
      as.character(nrow(metric_map_failures)),
      as.character(nrow(delta_map_failures)),
      as.character(nrow(guarded_overlap))
    ),
    expected = c("12", "0", "0", "0", "0")
  )
  qa[, status := ifelse(observed == expected, "PASS", "FAIL")]
  fwrite(qa, file.path(output_root, "identity_knn_diagnostic_qa.tsv"), sep = "\t")
  if (!all(qa$status == "PASS")) stop("Identity KNN diagnostic QA failed")
  qa
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) < 1L || length(arguments) > 3L) {
    stop("Usage: run_identity_knn_diagnostic.R PROJECT_DIR [REPEATS] [BASE_SEED]")
  }
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  repeats <- if (length(arguments) >= 2L) as.integer(arguments[2L]) else 20L
  base_seed <- if (length(arguments) >= 3L) as.integer(arguments[3L]) else 20260822L
  output_root <- file.path(project_dir, "results", "identity_knn_diagnostic_20x")
  dir.create(output_root, recursive = TRUE, showWarnings = FALSE)
  all_summaries <- list()
  for (task_id in sprintf("LB-TASK-%02d", 1:12)) {
    output_dir <- file.path(output_root, task_id)
    summary_path <- file.path(output_dir, "summary.tsv")
    if (file.exists(summary_path)) {
      all_summaries[[task_id]] <- fread(summary_path)
      message("SKIP ", task_id, ": complete KNN diagnostic checkpoint")
      next
    }
    if (dir.exists(output_dir)) stop("Refusing partial KNN diagnostic output: ", output_dir)
    task <- readRDS(file.path(project_dir, "data", "task_objects", paste0(task_id, "_task.rds")))
    result <- run_task_diagnostic(task, repeats, base_seed)
    dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
    fwrite(result$predictions, file.path(output_dir, "row_predictions.tsv.gz"), sep = "\t")
    fwrite(result$participant_predictions, file.path(output_dir, "participant_predictions.tsv.gz"), sep = "\t")
    fwrite(result$metrics, file.path(output_dir, "metrics_by_repetition.tsv"), sep = "\t")
    fwrite(result$deltas, file.path(output_dir, "paired_arm_deltas.tsv"), sep = "\t")
    fwrite(result$summary, file.path(output_dir, "summary.tsv"), sep = "\t")
    fwrite(result$audits, file.path(output_dir, "split_integrity_audit.tsv"), sep = "\t")
    fwrite(result$feature_counts, file.path(output_dir, "feature_counts.tsv"), sep = "\t")
    all_summaries[[task_id]] <- result$summary
    message(task_id, ": identity-sensitive KNN diagnostic complete")
    rm(task, result)
    gc(verbose = FALSE)
  }
  summary <- rbindlist(all_summaries)
  fwrite(summary, file.path(output_root, "identity_knn_diagnostic_summary.tsv"), sep = "\t")
  validate_diagnostic_outputs(output_root, repeats)
  cat("completed identity-sensitive KNN diagnostic for", nrow(summary), "tasks\n")
}

if (sys.nframe() == 0L) main()
