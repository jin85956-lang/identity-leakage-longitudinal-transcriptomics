#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(data.table)
  library(glmnet)
  library(pROC)
  library(jsonlite)
})

LOCK_DATE <- "2026-08-22"
DEFAULT_REPEATS <- 20L
DEFAULT_OUTER_FOLDS <- 5L
DEFAULT_INNER_FOLDS <- 5L
DEFAULT_LAMBDAS <- exp(seq(log(1e-4), log(1e4), length.out = 31L))
MAX_FEATURES <- 5000L

assert_task_object <- function(task) {
  required <- c("task_id", "outcome_type", "x", "manifest")
  missing <- setdiff(required, names(task))
  if (length(missing)) stop("Task object lacks: ", paste(missing, collapse = ", "))
  if (!is.matrix(task$x) || !is.numeric(task$x)) stop("task$x must be a numeric matrix")
  manifest_required <- c(
    "sample_id", "participant_id", "biological_sample_id", "study_id",
    "outcome", "landmark", "include_primary"
  )
  missing_manifest <- setdiff(manifest_required, names(task$manifest))
  if (length(missing_manifest)) stop("Manifest lacks: ", paste(missing_manifest, collapse = ", "))
  if (nrow(task$x) != nrow(task$manifest)) stop("Expression and manifest row counts differ")
  if (anyDuplicated(task$manifest$sample_id)) stop("sample_id must be unique")
  if (is.null(rownames(task$x))) rownames(task$x) <- task$manifest$sample_id
  if (!identical(as.character(rownames(task$x)), as.character(task$manifest$sample_id))) {
    stop("Expression row names must match manifest sample_id in the same order")
  }
  if (!task$outcome_type %in% c("binary", "continuous")) stop("outcome_type must be binary or continuous")
  if (task$outcome_type == "binary" && !all(na.omit(unique(task$manifest$outcome)) %in% c(0, 1))) {
    stop("Binary outcomes must be numeric 0/1")
  }
  invisible(task)
}

aggregate_biological_samples <- function(x, manifest) {
  key <- as.character(manifest$biological_sample_id)
  missing_key <- is.na(key) | key == ""
  key[missing_key] <- as.character(manifest$sample_id[missing_key])
  groups <- split(seq_len(nrow(manifest)), key)
  general_branch_order <- unlist(groups, use.names = FALSE)
  # When there are no technical duplicates and split() would preserve the
  # existing row order, retain the matrix by reference instead of
  # materialising an identical full copy. Requiring the same order is needed
  # to preserve the already-locked fold maps exactly.
  if (!anyDuplicated(key) && identical(as.integer(general_branch_order), seq_len(nrow(manifest)))) {
    output_manifest <- as.data.table(manifest)
    output_manifest[, sample_id := key]
    output_manifest[, biological_sample_id := key]
    output_manifest[, n_technical_rows := 1L]
    return(list(x = x, manifest = output_manifest))
  }
  output_x <- matrix(NA_real_, nrow = length(groups), ncol = ncol(x))
  colnames(output_x) <- colnames(x)
  output_manifest <- vector("list", length(groups))
  index <- 0L
  invariant <- c("participant_id", "study_id", "outcome", "landmark", "include_primary")
  for (group_name in names(groups)) {
    index <- index + 1L
    rows <- groups[[group_name]]
    for (field in invariant) {
      values <- unique(manifest[[field]][rows])
      values <- values[!is.na(values)]
      if (length(values) > 1L) stop("Inconsistent ", field, " within biological sample ", group_name)
    }
    output_x[index, ] <- if (length(rows) == 1L) x[rows, ] else colMeans(x[rows, , drop = FALSE], na.rm = TRUE)
    item <- manifest[rows[1L], , drop = FALSE]
    item$sample_id <- group_name
    item$biological_sample_id <- group_name
    item$n_technical_rows <- length(rows)
    output_manifest[[index]] <- item
  }
  output_manifest <- rbindlist(output_manifest, fill = TRUE)
  rownames(output_x) <- output_manifest$sample_id
  list(x = output_x, manifest = output_manifest)
}

fit_preprocessor <- function(x, max_missing = 0.20, variance_floor = 1e-8, max_features = MAX_FEATURES) {
  # The locked processed matrices are generally fully finite. This branch
  # avoids allocating a second full-width matrix before selecting the 5,000
  # retained features; it is numerically equivalent to the general branch.
  finite_range <- suppressWarnings(range(x, na.rm = FALSE))
  if (!anyNA(x) && all(is.finite(finite_range))) {
    means <- colMeans(x)
    sds <- matrixStats::colSds(x)
    variable_indices <- which(is.finite(sds) & sds > variance_floor)
    if (!length(variable_indices)) stop("No features survive variance filtering")
    if (length(variable_indices) > max_features) {
      ranked <- order(sds[variable_indices], decreasing = TRUE, na.last = NA)
      variable_indices <- variable_indices[ranked[seq_len(max_features)]]
    }
    selected <- x[, variable_indices, drop = FALSE]
    medians <- matrixStats::colMedians(selected)
    return(list(
      feature_names = colnames(x)[variable_indices],
      medians = medians,
      means = means[variable_indices],
      sds = sds[variable_indices]
    ))
  }
  finite <- is.finite(x)
  keep <- colMeans(finite) >= (1 - max_missing)
  if (!any(keep)) stop("No features survive missingness filtering")
  work <- x[, keep, drop = FALSE]
  medians <- matrixStats::colMedians(work, na.rm = TRUE)
  medians[!is.finite(medians)] <- 0
  for (column in seq_len(ncol(work))) {
    bad <- !is.finite(work[, column])
    if (any(bad)) work[bad, column] <- medians[column]
  }
  means <- colMeans(work)
  sds <- matrixStats::colSds(work)
  variable <- is.finite(sds) & sds > variance_floor
  if (!any(variable)) stop("No features survive variance filtering")
  variable_indices <- which(variable)
  if (length(variable_indices) > max_features) {
    ranked <- order(sds[variable_indices], decreasing = TRUE, na.last = NA)
    variable_indices <- variable_indices[ranked[seq_len(max_features)]]
  }
  list(
    feature_names = colnames(work)[variable_indices],
    medians = medians[variable_indices],
    means = means[variable_indices],
    sds = sds[variable_indices]
  )
}

apply_preprocessor <- function(x, preprocessor) {
  missing <- setdiff(preprocessor$feature_names, colnames(x))
  if (length(missing)) stop("Missing expected features during transformation")
  work <- x[, preprocessor$feature_names, drop = FALSE]
  for (column in seq_len(ncol(work))) {
    bad <- !is.finite(work[, column])
    if (any(bad)) work[bad, column] <- preprocessor$medians[column]
  }
  work <- sweep(work, 2L, preprocessor$means, "-")
  sweep(work, 2L, preprocessor$sds, "/")
}

stratified_fold_vector <- function(y, k, seed) {
  set.seed(seed)
  n <- length(y)
  folds <- integer(n)
  if (all(y %in% c(0, 1))) {
    for (level in c(0, 1)) {
      indices <- sample(which(y == level))
      folds[indices] <- rep(seq_len(k), length.out = length(indices))
    }
  } else {
    indices <- order(y, runif(n))
    # Randomize fold labels inside adjacent outcome-ranked blocks. This
    # preserves outcome balance while allowing repeated CV to vary.
    for (start in seq.int(1L, n, by = k)) {
      block <- indices[start:min(start + k - 1L, n)]
      folds[block] <- sample(seq_len(k), length(block), replace = FALSE)
    }
  }
  folds
}

make_fold_vector <- function(manifest, outcome_type, k, seed, grouped) {
  if (!grouped) return(stratified_fold_vector(manifest$outcome, k, seed))
  participant <- as.character(manifest$participant_id)
  participant_rows <- split(seq_len(nrow(manifest)), participant)
  participant_outcome <- vapply(participant_rows, function(rows) {
    values <- unique(manifest$outcome[rows])
    values <- values[is.finite(values)]
    if (length(values) != 1L) stop("Outcome is inconsistent within participant")
    values
  }, numeric(1L))
  participant_fold <- stratified_fold_vector(participant_outcome, k, seed)
  mapping <- setNames(participant_fold, names(participant_rows))
  unname(mapping[participant])
}

safe_k <- function(manifest, outcome_type, requested, grouped) {
  if (grouped) {
    unit <- unique(manifest[, c("participant_id", "outcome"), drop = FALSE])
  } else {
    unit <- manifest[, c("sample_id", "outcome"), drop = FALSE]
  }
  if (outcome_type == "binary") {
    minimum <- min(table(unit$outcome))
    max(2L, min(as.integer(requested), as.integer(minimum)))
  } else {
    max(2L, min(as.integer(requested), nrow(unit)))
  }
}

fit_glmnet_grid <- function(x, y, outcome_type, lambdas) {
  family <- if (outcome_type == "binary") "binomial" else "gaussian"
  glmnet(
    x = x,
    y = y,
    family = family,
    alpha = 0,
    lambda = sort(unique(lambdas), decreasing = TRUE),
    standardize = FALSE,
    intercept = TRUE,
    thresh = 1e-8
  )
}

predict_grid <- function(fit, x, lambdas, outcome_type) {
  type <- if (outcome_type == "binary") "response" else "response"
  prediction <- as.matrix(predict(fit, newx = x, s = lambdas, type = type))
  if (nrow(prediction) != nrow(x)) prediction <- matrix(prediction, nrow = nrow(x))
  colnames(prediction) <- format(lambdas, scientific = TRUE, digits = 12L)
  prediction
}

loss_by_lambda <- function(y, prediction, outcome_type, participant = NULL) {
  if (!is.null(participant)) {
    dt <- data.table(participant = participant, outcome = y)
    for (column in seq_len(ncol(prediction))) dt[[paste0("p", column)]] <- prediction[, column]
    prediction_columns <- paste0("p", seq_len(ncol(prediction)))
    aggregated <- dt[, c(list(outcome = unique(outcome)), lapply(.SD, mean)), by = participant, .SDcols = prediction_columns]
    if (any(lengths(dt[, .(n_outcomes = uniqueN(outcome)), by = participant]$n_outcomes) != 1L)) {
      stop("Outcome inconsistency while aggregating inner validation predictions")
    }
    y <- aggregated$outcome
    prediction <- as.matrix(aggregated[, ..prediction_columns])
  }
  if (outcome_type == "binary") {
    prediction <- pmin(pmax(prediction, 1e-8), 1 - 1e-8)
    colMeans(-(y * log(prediction) + (1 - y) * log(1 - prediction)))
  } else {
    colMeans((prediction - y)^2)
  }
}

tune_lambda <- function(x, manifest, outcome_type, lambdas, inner_folds, seed, grouped, global_preprocessed = FALSE) {
  k <- safe_k(manifest, outcome_type, inner_folds, grouped)
  fold <- make_fold_vector(manifest, outcome_type, k, seed, grouped)
  fold_losses <- matrix(NA_real_, nrow = k, ncol = length(lambdas))
  colnames(fold_losses) <- format(lambdas, scientific = TRUE, digits = 12L)
  feature_counts <- integer(k)
  for (inner in seq_len(k)) {
    training <- which(fold != inner)
    validation <- which(fold == inner)
    if (global_preprocessed) {
      x_training <- x[training, , drop = FALSE]
      x_validation <- x[validation, , drop = FALSE]
    } else {
      preprocessor <- fit_preprocessor(x[training, , drop = FALSE])
      x_training <- apply_preprocessor(x[training, , drop = FALSE], preprocessor)
      x_validation <- apply_preprocessor(x[validation, , drop = FALSE], preprocessor)
    }
    feature_counts[inner] <- ncol(x_training)
    fit <- fit_glmnet_grid(x_training, manifest$outcome[training], outcome_type, lambdas)
    prediction <- predict_grid(fit, x_validation, lambdas, outcome_type)
    participant <- if (grouped) manifest$participant_id[validation] else NULL
    fold_losses[inner, ] <- loss_by_lambda(manifest$outcome[validation], prediction, outcome_type, participant)
    rm(x_training, x_validation, fit, prediction)
    if (exists("preprocessor", inherits = FALSE)) rm(preprocessor)
    gc(verbose = FALSE)
  }
  mean_loss <- colMeans(fold_losses)
  selected <- which.min(mean_loss)
  list(
    lambda = lambdas[selected],
    inner_loss = mean_loss[selected],
    inner_folds = k,
    feature_count_median = median(feature_counts)
  )
}

run_cv_arm <- function(x, manifest, task_id, arm, outcome_type, repeats, outer_folds, inner_folds, lambdas, grouped, global_preprocessing, base_seed, repetition_start = 1L) {
  predictions <- list()
  audits <- list()
  tuning <- list()
  global_processor <- NULL
  global_x <- NULL
  if (global_preprocessing) {
    global_processor <- fit_preprocessor(x)
    global_x <- apply_preprocessor(x, global_processor)
  }
  cursor <- 0L
  repetitions <- seq.int(from = repetition_start, length.out = repeats)
  for (repetition in repetitions) {
    seed <- base_seed + repetition * 1000L
    k <- safe_k(manifest, outcome_type, outer_folds, grouped)
    fold <- make_fold_vector(manifest, outcome_type, k, seed, grouped)
    for (outer in seq_len(k)) {
      message("PROGRESS ", task_id, " ", arm, " repetition=", repetition, " outer_fold=", outer, "/", k)
      cursor <- cursor + 1L
      training <- which(fold != outer)
      testing <- which(fold == outer)
      training_participants <- unique(manifest$participant_id[training])
      testing_participants <- unique(manifest$participant_id[testing])
      overlap <- intersect(training_participants, testing_participants)
      if (grouped && length(overlap)) stop("Grouped fold contains participant overlap")
      if (global_preprocessing) {
        x_training <- global_x[training, , drop = FALSE]
        x_testing <- global_x[testing, , drop = FALSE]
        tuning_result <- tune_lambda(
          x_training,
          manifest[training, , drop = FALSE],
          outcome_type,
          lambdas,
          inner_folds,
          seed + outer * 17L,
          grouped,
          global_preprocessed = TRUE
        )
        outer_feature_count <- ncol(x_training)
      } else {
        tuning_result <- tune_lambda(
          x[training, , drop = FALSE],
          manifest[training, , drop = FALSE],
          outcome_type,
          lambdas,
          inner_folds,
          seed + outer * 17L,
          grouped,
          global_preprocessed = FALSE
        )
        preprocessor <- fit_preprocessor(x[training, , drop = FALSE])
        x_training <- apply_preprocessor(x[training, , drop = FALSE], preprocessor)
        x_testing <- apply_preprocessor(x[testing, , drop = FALSE], preprocessor)
        outer_feature_count <- ncol(x_training)
      }
      fit <- fit_glmnet_grid(x_training, manifest$outcome[training], outcome_type, tuning_result$lambda)
      prediction <- as.numeric(predict(fit, newx = x_testing, s = tuning_result$lambda, type = "response"))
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
        study_overlap = length(intersect(unique(manifest$study_id[training]), unique(manifest$study_id[testing]))),
        outer_feature_count = outer_feature_count
      )
      tuning[[cursor]] <- data.table(
        task_id = task_id,
        arm = arm,
        repetition = repetition,
        outer_fold = outer,
        selected_lambda = tuning_result$lambda,
        inner_loss = tuning_result$inner_loss,
        inner_folds = tuning_result$inner_folds,
        inner_feature_count_median = tuning_result$feature_count_median
      )
      rm(x_training, x_testing, fit, prediction, tuning_result)
      if (exists("preprocessor", inherits = FALSE)) rm(preprocessor)
      gc(verbose = FALSE)
    }
  }
  list(predictions = rbindlist(predictions), audits = rbindlist(audits), tuning = rbindlist(tuning))
}

run_study_held_out <- function(x, manifest, task_id, outcome_type, inner_folds, lambdas, base_seed) {
  studies <- unique(as.character(manifest$study_id))
  if (length(studies) < 2L) return(NULL)
  predictions <- list()
  audits <- list()
  tuning <- list()
  cursor <- 0L
  for (target in studies) {
    training <- which(manifest$study_id != target)
    testing <- which(manifest$study_id == target)
    if (!length(training) || !length(testing)) next
    participant_overlap <- intersect(unique(manifest$participant_id[training]), unique(manifest$participant_id[testing]))
    if (length(participant_overlap)) stop("STUDY_HELD_OUT contains participant overlap for target study ", target)
    if (outcome_type == "binary" && (length(unique(manifest$outcome[training])) < 2L || length(unique(manifest$outcome[testing])) < 2L)) next
    cursor <- cursor + 1L
    tuning_result <- tune_lambda(
      x[training, , drop = FALSE],
      manifest[training, , drop = FALSE],
      outcome_type,
      lambdas,
      inner_folds,
      base_seed + cursor * 101L,
      grouped = TRUE,
      global_preprocessed = FALSE
    )
    preprocessor <- fit_preprocessor(x[training, , drop = FALSE])
    x_training <- apply_preprocessor(x[training, , drop = FALSE], preprocessor)
    x_testing <- apply_preprocessor(x[testing, , drop = FALSE], preprocessor)
    fit <- fit_glmnet_grid(x_training, manifest$outcome[training], outcome_type, tuning_result$lambda)
    prediction <- as.numeric(predict(fit, newx = x_testing, s = tuning_result$lambda, type = "response"))
    predictions[[cursor]] <- data.table(
      task_id = task_id,
      arm = "STUDY_HELD_OUT",
      repetition = 1L,
      outer_fold = cursor,
      sample_id = manifest$sample_id[testing],
      participant_id = manifest$participant_id[testing],
      biological_sample_id = manifest$biological_sample_id[testing],
      study_id = manifest$study_id[testing],
      outcome = manifest$outcome[testing],
      prediction = prediction
    )
    audits[[cursor]] <- data.table(
      task_id = task_id,
      arm = "STUDY_HELD_OUT",
      repetition = 1L,
      outer_fold = cursor,
      n_training_rows = length(training),
      n_testing_rows = length(testing),
      n_training_participants = uniqueN(manifest$participant_id[training]),
      n_testing_participants = uniqueN(manifest$participant_id[testing]),
      participant_overlap = 0L,
      study_overlap = 0L,
      outer_feature_count = ncol(x_training)
    )
    tuning[[cursor]] <- data.table(
      task_id = task_id,
      arm = "STUDY_HELD_OUT",
      repetition = 1L,
      outer_fold = cursor,
      selected_lambda = tuning_result$lambda,
      inner_loss = tuning_result$inner_loss,
      inner_folds = tuning_result$inner_folds,
      inner_feature_count_median = tuning_result$feature_count_median
    )
  }
  if (!cursor) return(NULL)
  list(predictions = rbindlist(predictions), audits = rbindlist(audits), tuning = rbindlist(tuning))
}

average_precision <- function(y, probability) {
  order_index <- order(probability, decreasing = TRUE)
  y <- y[order_index]
  positives <- sum(y == 1)
  if (!positives) return(NA_real_)
  precision <- cumsum(y == 1) / seq_along(y)
  recall_increment <- (y == 1) / positives
  sum(precision * recall_increment)
}

binary_metrics <- function(y, probability) {
  probability <- pmin(pmax(probability, 1e-6), 1 - 1e-6)
  auc <- as.numeric(pROC::auc(response = y, predictor = probability, quiet = TRUE, direction = "<"))
  predicted <- as.integer(probability >= 0.5)
  sensitivity <- if (sum(y == 1)) mean(predicted[y == 1] == 1) else NA_real_
  specificity <- if (sum(y == 0)) mean(predicted[y == 0] == 0) else NA_real_
  calibration <- tryCatch(suppressWarnings(glm(y ~ qlogis(probability), family = binomial())), error = function(e) NULL)
  calibration_intercept <- if (is.null(calibration)) NA_real_ else unname(coef(calibration)[1L])
  calibration_slope <- if (is.null(calibration)) NA_real_ else unname(coef(calibration)[2L])
  list(
    auroc = auc,
    auprc = average_precision(y, probability),
    brier = mean((probability - y)^2),
    balanced_accuracy = mean(c(sensitivity, specificity), na.rm = TRUE),
    calibration_intercept = calibration_intercept,
    calibration_slope = calibration_slope
  )
}

continuous_metrics <- function(y, prediction) {
  denominator <- sum((y - mean(y))^2)
  list(
    r2 = if (denominator > 0) 1 - sum((y - prediction)^2) / denominator else NA_real_,
    rmse = sqrt(mean((y - prediction)^2)),
    mae = mean(abs(y - prediction))
  )
}

metrics_from_predictions <- function(predictions, outcome_type) {
  outcome_check <- predictions[, .(n_outcomes = uniqueN(outcome)), by = .(task_id, arm, repetition, participant_id)]
  if (any(outcome_check$n_outcomes != 1L)) stop("Participant outcome inconsistency")
  participant_predictions <- predictions[, .(
    outcome = outcome[1L],
    prediction = mean(prediction),
    n_rows = .N
  ), by = .(task_id, arm, repetition, participant_id)]
  result <- participant_predictions[, {
    metric <- if (outcome_type == "binary") binary_metrics(outcome, prediction) else continuous_metrics(outcome, prediction)
    c(metric, list(n_participants = .N, n_positive = if (outcome_type == "binary") sum(outcome == 1) else NA_integer_))
  }, by = .(task_id, arm, repetition)]
  list(participant_predictions = participant_predictions, metrics = result)
}

summarise_metrics <- function(metrics) {
  id <- c("task_id", "arm")
  measure_columns <- setdiff(names(metrics), c(id, "repetition"))
  metrics[, c(
    lapply(.SD, function(z) median(as.numeric(z), na.rm = TRUE)),
    setNames(lapply(.SD, function(z) quantile(as.numeric(z), 0.25, na.rm = TRUE, names = FALSE)), paste0(measure_columns, "_q25")),
    setNames(lapply(.SD, function(z) quantile(as.numeric(z), 0.75, na.rm = TRUE, names = FALSE)), paste0(measure_columns, "_q75"))
  ), by = id, .SDcols = measure_columns]
}

paired_arm_deltas <- function(metrics, outcome_type) {
  primary_metric <- if (outcome_type == "binary") "auroc" else "r2"
  wide <- dcast(metrics, task_id + repetition ~ arm, value.var = primary_metric)
  if (!all(c("ROW_GLOBAL", "PARTICIPANT_NESTED") %in% names(wide))) return(data.table())
  wide[, guarded_minus_leaky := PARTICIPANT_NESTED - ROW_GLOBAL]
  wide[, apparent_optimism := ROW_GLOBAL - PARTICIPANT_NESTED]
  if ("LANDMARK_PARTICIPANT" %in% names(wide)) {
    wide[, landmark_minus_leaky := LANDMARK_PARTICIPANT - ROW_GLOBAL]
  }
  wide
}

run_task <- function(task, output_dir, repeats = DEFAULT_REPEATS, outer_folds = DEFAULT_OUTER_FOLDS, inner_folds = DEFAULT_INNER_FOLDS, lambdas = DEFAULT_LAMBDAS, base_seed = 20260822L, repetition_start = 1L) {
  assert_task_object(task)
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  include <- as.logical(task$manifest$include_primary)
  include[is.na(include)] <- FALSE
  if (all(include)) {
    x_row <- task$x
    manifest_row <- as.data.frame(task$manifest)
  } else {
    x_row <- task$x[include, , drop = FALSE]
    manifest_row <- as.data.frame(task$manifest[include, , drop = FALSE])
  }
  if (nrow(manifest_row) < 1L) stop("No rows in primary analysis universe")

  aggregate <- aggregate_biological_samples(x_row, manifest_row)
  x_participant <- aggregate$x
  manifest_participant <- as.data.frame(aggregate$manifest)
  landmark <- as.logical(manifest_participant$landmark)
  landmark[is.na(landmark)] <- FALSE
  x_landmark <- x_participant[landmark, , drop = FALSE]
  manifest_landmark <- manifest_participant[landmark, , drop = FALSE]
  if (anyDuplicated(manifest_landmark$participant_id)) stop("LANDMARK_PARTICIPANT must contain one biological sample per participant")

  arms <- list()
  message("START ", task$task_id, " ROW_GLOBAL")
  arms[[1L]] <- run_cv_arm(x_row, manifest_row, task$task_id, "ROW_GLOBAL", task$outcome_type, repeats, outer_folds, inner_folds, lambdas, grouped = FALSE, global_preprocessing = TRUE, base_seed = base_seed + 100000L, repetition_start = repetition_start)
  gc(verbose = FALSE)
  message("START ", task$task_id, " ROW_NESTED")
  arms[[2L]] <- run_cv_arm(x_row, manifest_row, task$task_id, "ROW_NESTED", task$outcome_type, repeats, outer_folds, inner_folds, lambdas, grouped = FALSE, global_preprocessing = FALSE, base_seed = base_seed + 100000L, repetition_start = repetition_start)
  gc(verbose = FALSE)
  message("START ", task$task_id, " PARTICIPANT_NESTED")
  arms[[3L]] <- run_cv_arm(x_participant, manifest_participant, task$task_id, "PARTICIPANT_NESTED", task$outcome_type, repeats, outer_folds, inner_folds, lambdas, grouped = TRUE, global_preprocessing = FALSE, base_seed = base_seed + 100000L, repetition_start = repetition_start)
  gc(verbose = FALSE)
  message("START ", task$task_id, " LANDMARK_PARTICIPANT")
  arms[[4L]] <- run_cv_arm(x_landmark, manifest_landmark, task$task_id, "LANDMARK_PARTICIPANT", task$outcome_type, repeats, outer_folds, inner_folds, lambdas, grouped = TRUE, global_preprocessing = FALSE, base_seed = base_seed + 100000L, repetition_start = repetition_start)
  gc(verbose = FALSE)
  if (isTRUE(task$study_held_out_allowed)) {
    held_out <- run_study_held_out(x_participant, manifest_participant, task$task_id, task$outcome_type, inner_folds, lambdas, base_seed + 500000L)
    if (!is.null(held_out)) arms[[length(arms) + 1L]] <- held_out
  }

  predictions <- rbindlist(lapply(arms, `[[`, "predictions"), fill = TRUE)
  audits <- rbindlist(lapply(arms, `[[`, "audits"), fill = TRUE)
  tuning <- rbindlist(lapply(arms, `[[`, "tuning"), fill = TRUE)
  metric_bundle <- metrics_from_predictions(predictions, task$outcome_type)
  metrics <- metric_bundle$metrics
  metric_summary <- summarise_metrics(metrics)
  deltas <- paired_arm_deltas(metrics, task$outcome_type)

  fwrite(predictions, file.path(output_dir, "row_predictions.tsv.gz"), sep = "\t")
  fwrite(metric_bundle$participant_predictions, file.path(output_dir, "participant_predictions.tsv.gz"), sep = "\t")
  fwrite(metrics, file.path(output_dir, "metrics_by_repetition.tsv"), sep = "\t")
  fwrite(metric_summary, file.path(output_dir, "metrics_summary.tsv"), sep = "\t")
  fwrite(deltas, file.path(output_dir, "paired_arm_deltas.tsv"), sep = "\t")
  fwrite(audits, file.path(output_dir, "split_integrity_audit.tsv"), sep = "\t")
  fwrite(tuning, file.path(output_dir, "nested_tuning.tsv.gz"), sep = "\t")
  saveRDS(
    list(predictions = predictions, participant_predictions = metric_bundle$participant_predictions, metrics = metrics, deltas = deltas, audits = audits, tuning = tuning),
    file.path(output_dir, "benchmark_result.rds"),
    compress = "xz"
  )
  write_json(
    list(
      task_id = task$task_id,
      outcome_type = task$outcome_type,
      lock_date = LOCK_DATE,
      repeats = repeats,
      repetition_start = repetition_start,
      outer_folds = outer_folds,
      inner_folds = inner_folds,
      maximum_features_after_variance_filter = MAX_FEATURES,
      lambda_grid = lambdas,
      base_seed = base_seed,
      primary_delta_direction = "PARTICIPANT_NESTED minus ROW_GLOBAL",
      apparent_optimism_direction = "ROW_GLOBAL minus PARTICIPANT_NESTED",
      split_seed_alignment = "same repetition seed across the four cross-validation arms",
      study_held_out_allowed = isTRUE(task$study_held_out_allowed),
      technical_replicates = "averaged before PARTICIPANT_NESTED, LANDMARK_PARTICIPANT, and STUDY_HELD_OUT",
      task_object_path = task$source_path %||% NA_character_
    ),
    file.path(output_dir, "run_config.json"),
    pretty = TRUE,
    auto_unbox = TRUE
  )
  invisible(list(metrics = metrics, summary = metric_summary, deltas = deltas, audits = audits))
}

`%||%` <- function(left, right) if (is.null(left)) right else left

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) < 2L) {
    stop("Usage: run_leakage_benchmark.R TASK_RDS OUTPUT_DIR [REPEATS] [REPETITION_START]")
  }
  task_path <- normalizePath(arguments[1L], mustWork = TRUE)
  output_dir <- arguments[2L]
  repeats <- if (length(arguments) >= 3L) as.integer(arguments[3L]) else DEFAULT_REPEATS
  repetition_start <- if (length(arguments) >= 4L) as.integer(arguments[4L]) else 1L
  task <- readRDS(task_path)
  task$source_path <- task_path
  run_task(task, output_dir, repeats = repeats, repetition_start = repetition_start)
  recorded_warnings <- warnings()
  warning_path <- file.path(output_dir, "run_warnings.txt")
  if (is.null(recorded_warnings) || length(recorded_warnings) == 0L) {
    writeLines("No warnings recorded.", warning_path)
  } else {
    capture.output(print(recorded_warnings), file = warning_path)
  }
}

if (sys.nframe() == 0L) main()
