#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(testthat)
  library(data.table)
})

script_argument <- grep("^--file=", commandArgs(), value = TRUE)
script_path <- if (length(script_argument)) sub("^--file=", "", script_argument[1L]) else "test_leakage_engine.R"
source(file.path(dirname(normalizePath(script_path)), "run_leakage_benchmark.R"))

make_fixture <- function(seed = 41L) {
  set.seed(seed)
  n_participants <- 60L
  rows_per_participant <- 4L
  n_features <- 120L
  participant <- sprintf("P%03d", seq_len(n_participants))
  outcome <- sample(rep(c(0, 1), each = n_participants / 2L))
  fingerprint <- matrix(rnorm(n_participants * n_features), nrow = n_participants)
  x <- fingerprint[rep(seq_len(n_participants), each = rows_per_participant), , drop = FALSE] +
    matrix(rnorm(n_participants * rows_per_participant * n_features, sd = 0.08), ncol = n_features)
  colnames(x) <- sprintf("F%03d", seq_len(n_features))
  sample_id <- sprintf("S%04d", seq_len(nrow(x)))
  rownames(x) <- sample_id
  manifest <- data.frame(
    sample_id = sample_id,
    participant_id = rep(participant, each = rows_per_participant),
    biological_sample_id = rep(sprintf("B%04d", seq_len(n_participants * 2L)), each = 2L),
    study_id = rep(rep(c("STUDY_A", "STUDY_B"), each = n_participants / 2L), each = rows_per_participant),
    outcome = rep(outcome, each = rows_per_participant),
    landmark = rep(c(TRUE, TRUE, FALSE, FALSE), n_participants),
    include_primary = TRUE,
    stringsAsFactors = FALSE
  )
  # Two technical rows share the landmark biological sample; after aggregation
  # there is exactly one landmark biological sample per participant.
  list(task_id = "SYNTHETIC", outcome_type = "binary", x = x, manifest = manifest)
}

test_that("grouped folds never cross participants", {
  task <- make_fixture()
  fold <- make_fold_vector(task$manifest, "binary", 5L, 123L, grouped = TRUE)
  for (index in seq_len(5L)) {
    expect_length(intersect(
      unique(task$manifest$participant_id[fold == index]),
      unique(task$manifest$participant_id[fold != index])
    ), 0L)
  }
})

test_that("technical rows aggregate deterministically", {
  task <- make_fixture()
  aggregated <- aggregate_biological_samples(task$x, task$manifest)
  expect_equal(nrow(aggregated$x), 120L)
  expect_true(all(aggregated$manifest$n_technical_rows == 2L))
  expect_equal(sum(aggregated$manifest$landmark), 60L)
})

test_that("nested engine is deterministic and detects synthetic identity leakage", {
  task <- make_fixture()
  directory_one <- tempfile("leakage_engine_one_")
  directory_two <- tempfile("leakage_engine_two_")
  on.exit(unlink(c(directory_one, directory_two), recursive = TRUE, force = TRUE), add = TRUE)
  result_one <- run_task(
    task,
    directory_one,
    repeats = 2L,
    outer_folds = 3L,
    inner_folds = 3L,
    lambdas = exp(seq(log(1e-3), log(1e2), length.out = 13L)),
    base_seed = 998L
  )
  result_two <- run_task(
    task,
    directory_two,
    repeats = 2L,
    outer_folds = 3L,
    inner_folds = 3L,
    lambdas = exp(seq(log(1e-3), log(1e2), length.out = 13L)),
    base_seed = 998L
  )
  expect_equal(result_one$metrics, result_two$metrics, tolerance = 1e-10)
  row_auc <- median(result_one$metrics[arm == "ROW_GLOBAL"]$auroc)
  grouped_auc <- median(result_one$metrics[arm == "PARTICIPANT_NESTED"]$auroc)
  expect_gt(row_auc, grouped_auc + 0.15)
  expect_true(all(result_one$audits[arm %chin% c("PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT", "STUDY_HELD_OUT")]$participant_overlap == 0L))
})

test_that("fold-local preprocessing excludes test-only features", {
  task <- make_fixture()
  training <- seq_len(nrow(task$x) - 4L)
  test_only_feature <- rep(NA_real_, nrow(task$x))
  test_only_feature[(nrow(task$x) - 3L):nrow(task$x)] <- 1:4
  augmented <- cbind(task$x, TEST_ONLY = test_only_feature)
  preprocessor <- fit_preprocessor(augmented[training, , drop = FALSE])
  expect_false("TEST_ONLY" %in% preprocessor$feature_names)
})

test_that("study-held-out evaluation rejects participant overlap", {
  task <- make_fixture()
  task$manifest$study_id <- rep(c("PAIRED_A", "PAIRED_B"), length.out = nrow(task$manifest))
  expect_error(
    run_study_held_out(
      task$x,
      task$manifest,
      task$task_id,
      task$outcome_type,
      inner_folds = 3L,
      lambdas = c(0.1, 1),
      base_seed = 123L
    ),
    "participant overlap"
  )
})

test_that("continuous grouped folds vary across repetitions and stay balanced", {
  manifest <- data.frame(
    sample_id = sprintf("S%03d", 1:50),
    participant_id = sprintf("P%03d", 1:50),
    outcome = seq(-2, 2, length.out = 50),
    stringsAsFactors = FALSE
  )
  fold_one <- make_fold_vector(manifest, "continuous", 5L, 100L, grouped = TRUE)
  fold_two <- make_fold_vector(manifest, "continuous", 5L, 101L, grouped = TRUE)
  expect_false(identical(fold_one, fold_two))
  expect_equal(as.integer(table(fold_one)), rep(10L, 5L))
  expect_equal(as.integer(table(fold_two)), rep(10L, 5L))
})

test_that("checkpointed repetition matches the corresponding multi-repeat seed", {
  task <- make_fixture()
  full_directory <- tempfile("leakage_engine_full_")
  checkpoint_directory <- tempfile("leakage_engine_checkpoint_")
  on.exit(unlink(c(full_directory, checkpoint_directory), recursive = TRUE, force = TRUE), add = TRUE)
  full <- run_task(task, full_directory, repeats = 2L, outer_folds = 3L, inner_folds = 3L, lambdas = c(0.1, 1), base_seed = 456L)
  checkpoint <- run_task(task, checkpoint_directory, repeats = 1L, outer_folds = 3L, inner_folds = 3L, lambdas = c(0.1, 1), base_seed = 456L, repetition_start = 2L)
  expect_equal(full$metrics[repetition == 2L], checkpoint$metrics)
})

cat("Leakage benchmark engine tests completed.\n")
