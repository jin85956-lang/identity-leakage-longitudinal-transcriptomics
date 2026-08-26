#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(data.table)
  library(ranger)
  library(jsonlite)
})

script_argument <- grep("^--file=", commandArgs(), value = TRUE)
script_path <- sub("^--file=", "", script_argument[1L])
script_dir <- dirname(normalizePath(script_path))
source(file.path(script_dir, "run_leakage_benchmark.R"))

RF_FEATURE_CAP <- 500L
RF_TREES <- 500L
RF_MIN_NODE_SIZE <- 5L
RF_REPEATS <- 5L
RF_BASE_SEED <- 20260822L + 100000L

fit_predict_forest <- function(x_training, y_training, x_testing, outcome_type, seed) {
  feature_count <- ncol(x_training)
  mtry <- max(1L, floor(sqrt(feature_count)))
  if (outcome_type == "binary") {
    fit <- ranger(
      x = data.frame(x_training, check.names = FALSE),
      y = factor(y_training, levels = c(0, 1)),
      probability = TRUE,
      num.trees = RF_TREES,
      mtry = mtry,
      min.node.size = RF_MIN_NODE_SIZE,
      seed = seed,
      num.threads = 1L,
      write.forest = TRUE
    )
    prediction <- predict(fit, data = data.frame(x_testing, check.names = FALSE), num.threads = 1L)$predictions
    if (!"1" %in% colnames(prediction)) stop("Probability forest lacks positive-class predictions")
    return(as.numeric(prediction[, "1"]))
  }
  fit <- ranger(
    x = data.frame(x_training, check.names = FALSE),
    y = as.numeric(y_training),
    probability = FALSE,
    num.trees = RF_TREES,
    mtry = mtry,
    min.node.size = RF_MIN_NODE_SIZE,
    seed = seed,
    num.threads = 1L,
    write.forest = TRUE
  )
  as.numeric(predict(fit, data = data.frame(x_testing, check.names = FALSE), num.threads = 1L)$predictions)
}

run_forest_arm <- function(x, manifest, task_id, arm, outcome_type, grouped) {
  predictions <- list()
  audits <- list()
  cursor <- 0L
  for (repetition in seq_len(RF_REPEATS)) {
    seed <- RF_BASE_SEED + repetition * 1000L
    k <- safe_k(manifest, outcome_type, 5L, grouped)
    fold <- make_fold_vector(manifest, outcome_type, k, seed, grouped)
    for (outer in seq_len(k)) {
      message("PROGRESS ", task_id, " ", arm, " repetition=", repetition, " outer_fold=", outer, "/", k)
      cursor <- cursor + 1L
      training <- which(fold != outer)
      testing <- which(fold == outer)
      training_participants <- unique(as.character(manifest$participant_id[training]))
      testing_participants <- unique(as.character(manifest$participant_id[testing]))
      overlap <- intersect(training_participants, testing_participants)
      if (grouped && length(overlap)) stop("Grouped random-forest fold contains participant overlap")

      preprocessor <- fit_preprocessor(x[training, , drop = FALSE], max_features = RF_FEATURE_CAP)
      x_training <- apply_preprocessor(x[training, , drop = FALSE], preprocessor)
      x_testing <- apply_preprocessor(x[testing, , drop = FALSE], preprocessor)
      forest_seed <- seed + outer * 7919L
      prediction <- fit_predict_forest(
        x_training, manifest$outcome[training], x_testing, outcome_type, forest_seed
      )
      predictions[[cursor]] <- data.table(
        task_id = task_id,
        arm = arm,
        repetition = repetition,
        outer_fold = outer,
        sample_id = manifest$sample_id[testing],
        participant_id = manifest$participant_id[testing],
        biological_sample_id = manifest$biological_sample_id[testing],
        study_id = manifest$study_id[testing],
        outcome = manifest$outcome[testing],
        prediction = prediction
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
        participant_overlap = length(overlap),
        outer_feature_count = ncol(x_training),
        forest_seed = forest_seed
      )
      rm(preprocessor, x_training, x_testing, prediction)
      gc(verbose = FALSE)
    }
  }
  list(predictions = rbindlist(predictions), audits = rbindlist(audits))
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 2L) {
    stop("Usage: run_random_forest_sensitivity_task.R PROJECT_DIR TASK_ID")
  }
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  task_id <- arguments[2L]
  output_dir <- file.path(project_dir, "results", "random_forest_sensitivity_5x", task_id)
  if (dir.exists(output_dir)) stop("Refusing existing random-forest output: ", output_dir)

  task_path <- file.path(project_dir, "data", "task_objects", paste0(task_id, "_task.rds"))
  task <- readRDS(task_path)
  assert_task_object(task)
  include <- as.logical(task$manifest$include_primary)
  include[is.na(include)] <- FALSE
  x_row <- task$x[include, , drop = FALSE]
  manifest_row <- as.data.frame(task$manifest[include, , drop = FALSE])
  aggregated <- aggregate_biological_samples(x_row, manifest_row)
  x_participant <- aggregated$x
  manifest_participant <- as.data.frame(aggregated$manifest)

  row_result <- run_forest_arm(
    x_row, manifest_row, task_id, "ROW_NESTED", task$outcome_type, grouped = FALSE
  )
  gc(verbose = FALSE)
  participant_result <- run_forest_arm(
    x_participant, manifest_participant, task_id, "PARTICIPANT_NESTED",
    task$outcome_type, grouped = TRUE
  )
  predictions <- rbindlist(list(row_result$predictions, participant_result$predictions))
  audits <- rbindlist(list(row_result$audits, participant_result$audits))
  metric_bundle <- metrics_from_predictions(predictions, task$outcome_type)
  metrics <- metric_bundle$metrics
  primary_metric <- if (task$outcome_type == "binary") "auroc" else "r2"
  deltas <- dcast(metrics, task_id + repetition ~ arm, value.var = primary_metric)
  deltas[, split_unit_optimism := ROW_NESTED - PARTICIPANT_NESTED]

  if (any(audits[arm == "PARTICIPANT_NESTED", participant_overlap] != 0L)) {
    stop("Random-forest guarded fold contains participant overlap")
  }
  if (uniqueN(metrics$repetition) != RF_REPEATS) stop("Random-forest repetitions are incomplete")

  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  fwrite(predictions, file.path(output_dir, "row_predictions.tsv.gz"), sep = "\t")
  fwrite(metric_bundle$participant_predictions, file.path(output_dir, "participant_predictions.tsv.gz"), sep = "\t")
  fwrite(metrics, file.path(output_dir, "metrics_by_repetition.tsv"), sep = "\t")
  fwrite(summarise_metrics(metrics), file.path(output_dir, "metrics_summary.tsv"), sep = "\t")
  fwrite(deltas, file.path(output_dir, "paired_arm_deltas.tsv"), sep = "\t")
  fwrite(audits, file.path(output_dir, "split_integrity_audit.tsv"), sep = "\t")
  write_json(
    list(
      task_id = task_id,
      outcome_type = task$outcome_type,
      analysis_status = "post-primary sensitivity specified before random-forest results",
      repeats = RF_REPEATS,
      outer_folds = 5L,
      maximum_features = RF_FEATURE_CAP,
      num_trees = RF_TREES,
      mtry = "floor(sqrt(p))",
      minimum_node_size = RF_MIN_NODE_SIZE,
      base_split_seed = RF_BASE_SEED,
      arms = c("ROW_NESTED", "PARTICIPANT_NESTED"),
      package = "ranger",
      package_version = as.character(packageVersion("ranger"))
    ),
    file.path(output_dir, "run_config.json"), pretty = TRUE, auto_unbox = TRUE
  )
  recorded_warnings <- warnings()
  writeLines(
    if (is.null(recorded_warnings) || !length(recorded_warnings)) {
      "No warnings recorded."
    } else {
      capture.output(print(recorded_warnings))
    },
    file.path(output_dir, "run_warnings.txt")
  )
  cat(task_id, "random-forest sensitivity complete\n")
}

if (sys.nframe() == 0L) main()
