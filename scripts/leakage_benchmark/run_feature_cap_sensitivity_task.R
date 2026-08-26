#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

script_argument <- grep("^--file=", commandArgs(), value = TRUE)
script_path <- sub("^--file=", "", script_argument[1L])
script_dir <- dirname(normalizePath(script_path))
source(file.path(script_dir, "run_leakage_benchmark.R"))

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) < 3L || length(arguments) > 4L) {
    stop("Usage: run_feature_cap_sensitivity_task.R PROJECT_DIR TASK_ID FEATURE_CAP [REPEATS]")
  }
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  task_id <- arguments[2L]
  feature_cap <- as.integer(arguments[3L])
  repeats <- if (length(arguments) == 4L) as.integer(arguments[4L]) else 5L
  if (!feature_cap %in% c(250L, 500L, 1000L, 2000L)) stop("Unsupported locked feature cap")
  MAX_FEATURES <<- feature_cap
  output_dir <- file.path(
    project_dir, "results", "feature_cap_sensitivity_5x",
    sprintf("cap_%04d", feature_cap), task_id
  )
  if (dir.exists(output_dir)) stop("Refusing existing feature-cap output: ", output_dir)

  task_path <- file.path(project_dir, "data", "task_objects", paste0(task_id, "_task.rds"))
  task <- readRDS(task_path)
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

  row_result <- run_cv_arm(
    x_row, manifest_row, task_id, "ROW_NESTED", task$outcome_type,
    repeats, 5L, 5L, DEFAULT_LAMBDAS, grouped = FALSE,
    global_preprocessing = FALSE, base_seed = 20260822L + 100000L
  )
  gc(verbose = FALSE)
  participant_result <- run_cv_arm(
    x_participant, manifest_participant, task_id, "PARTICIPANT_NESTED", task$outcome_type,
    repeats, 5L, 5L, DEFAULT_LAMBDAS, grouped = TRUE,
    global_preprocessing = FALSE, base_seed = 20260822L + 100000L
  )
  predictions <- rbindlist(list(row_result$predictions, participant_result$predictions), use.names = TRUE)
  audits <- rbindlist(list(row_result$audits, participant_result$audits), use.names = TRUE)
  tuning <- rbindlist(list(row_result$tuning, participant_result$tuning), use.names = TRUE)
  if (any(audits[arm == "PARTICIPANT_NESTED", participant_overlap] != 0L)) stop("Guarded feature-cap fold contains participant overlap")
  metric_bundle <- metrics_from_predictions(predictions, task$outcome_type)
  metrics <- metric_bundle$metrics
  primary_metric <- if (task$outcome_type == "binary") "auroc" else "r2"
  deltas <- dcast(metrics, task_id + repetition ~ arm, value.var = primary_metric)
  deltas[, split_unit_optimism := ROW_NESTED - PARTICIPANT_NESTED]
  metrics[, feature_cap := feature_cap]
  deltas[, feature_cap := feature_cap]
  audits[, feature_cap := feature_cap]
  tuning[, feature_cap := feature_cap]

  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  fwrite(predictions, file.path(output_dir, "row_predictions.tsv.gz"), sep = "\t")
  fwrite(metric_bundle$participant_predictions, file.path(output_dir, "participant_predictions.tsv.gz"), sep = "\t")
  fwrite(metrics, file.path(output_dir, "metrics_by_repetition.tsv"), sep = "\t")
  fwrite(deltas, file.path(output_dir, "paired_arm_deltas.tsv"), sep = "\t")
  fwrite(audits, file.path(output_dir, "split_integrity_audit.tsv"), sep = "\t")
  fwrite(tuning, file.path(output_dir, "nested_tuning.tsv.gz"), sep = "\t")
  write_json(
    list(
      task_id = task_id,
      outcome_type = task$outcome_type,
      feature_cap = feature_cap,
      repeats = repeats,
      outer_folds = 5L,
      inner_folds = 5L,
      base_seed = 20260822L,
      arms = c("ROW_NESTED", "PARTICIPANT_NESTED"),
      purpose = "locked feature-cap specification curve"
    ),
    file.path(output_dir, "run_config.json"), pretty = TRUE, auto_unbox = TRUE
  )
  recorded_warnings <- warnings()
  writeLines(
    if (is.null(recorded_warnings) || !length(recorded_warnings)) "No warnings recorded." else capture.output(print(recorded_warnings)),
    file.path(output_dir, "run_warnings.txt")
  )
  cat(task_id, "feature cap", feature_cap, "complete\n")
}

if (sys.nframe() == 0L) main()
