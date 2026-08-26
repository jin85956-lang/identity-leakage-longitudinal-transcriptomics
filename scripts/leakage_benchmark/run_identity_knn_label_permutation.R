#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

script_argument <- grep("^--file=", commandArgs(), value = TRUE)
script_path <- sub("^--file=", "", script_argument[1L])
script_dir <- if (length(script_path) && script_path != "-" && file.exists(script_path)) {
  dirname(normalizePath(script_path))
} else {
  normalizePath(getwd())
}
source(file.path(script_dir, "run_identity_knn_diagnostic.R"))

read_gzip_table <- function(path) {
  connection <- gzfile(path, open = "rt")
  on.exit(close(connection), add = TRUE)
  as.data.table(read.delim(connection, check.names = FALSE, stringsAsFactors = FALSE))
}

participant_outcome_mapping <- function(manifest, seed) {
  participant <- as.character(manifest$participant_id)
  outcome_check <- data.table(participant = participant, outcome = manifest$outcome)[, .(
    n_outcomes = uniqueN(outcome),
    outcome = outcome[1L]
  ), by = participant]
  if (any(outcome_check$n_outcomes != 1L)) stop("Outcome inconsistency before participant-level permutation")
  setorder(outcome_check, participant)
  set.seed(seed)
  setNames(sample(outcome_check$outcome, nrow(outcome_check), replace = FALSE), outcome_check$participant)
}

run_task_permutations <- function(task, permutations, base_seed) {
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
  if (!setequal(as.character(manifest_row$participant_id), as.character(manifest_participant$participant_id))) {
    stop("Participant universes differ between permutation arms")
  }

  row_cosine <- prepare_cosine_matrix(x_row)
  participant_cosine <- prepare_cosine_matrix(x_participant)
  metric_rows <- vector("list", permutations)
  audit_rows <- vector("list", permutations)

  for (permutation in seq_len(permutations)) {
    permutation_seed <- base_seed + permutation * 10000L
    mapping <- participant_outcome_mapping(manifest_row, permutation_seed)
    row_manifest_permuted <- manifest_row
    participant_manifest_permuted <- manifest_participant
    row_manifest_permuted$outcome <- unname(mapping[as.character(row_manifest_permuted$participant_id)])
    participant_manifest_permuted$outcome <- unname(mapping[as.character(participant_manifest_permuted$participant_id)])
    if (anyNA(row_manifest_permuted$outcome) || anyNA(participant_manifest_permuted$outcome)) {
      stop("Missing permuted outcome mapping")
    }

    row_result <- run_knn_arm(
      row_cosine$correlation, row_manifest_permuted, task$task_id, "ROW_KNN_PERMUTED",
      task$outcome_type, repeats = 1L, grouped = FALSE, base_seed = permutation_seed + 100000L
    )
    participant_result <- run_knn_arm(
      participant_cosine$correlation, participant_manifest_permuted, task$task_id, "PARTICIPANT_KNN_PERMUTED",
      task$outcome_type, repeats = 1L, grouped = TRUE, base_seed = permutation_seed + 100000L
    )
    predictions <- rbindlist(list(row_result$predictions, participant_result$predictions), use.names = TRUE)
    metrics <- metrics_from_predictions(predictions, task$outcome_type)$metrics
    primary_metric <- if (task$outcome_type == "binary") "auroc" else "r2"
    wide <- dcast(metrics, task_id ~ arm, value.var = primary_metric)
    wide[, `:=`(
      permutation = permutation,
      permutation_seed = permutation_seed,
      outcome_type = task$outcome_type,
      apparent_optimism = ROW_KNN_PERMUTED - PARTICIPANT_KNN_PERMUTED,
      row_test_nearest_training_same_participant_fraction = mean(
        row_result$predictions$nearest_training_same_participant
      )
    )]
    metric_rows[[permutation]] <- wide
    current_audit <- rbindlist(list(row_result$audits, participant_result$audits), use.names = TRUE)
    current_audit[, `:=`(permutation = permutation, permutation_seed = permutation_seed)]
    if (any(current_audit[arm == "PARTICIPANT_KNN_PERMUTED", participant_overlap] != 0L)) {
      stop("Guarded permutation fold contains participant overlap")
    }
    audit_rows[[permutation]] <- current_audit
  }

  metrics <- rbindlist(metric_rows)
  audits <- rbindlist(audit_rows)
  summary <- metrics[, .(
    outcome_type = outcome_type[1L],
    permutations = .N,
    row_knn_permuted = median(ROW_KNN_PERMUTED, na.rm = TRUE),
    participant_knn_permuted = median(PARTICIPANT_KNN_PERMUTED, na.rm = TRUE),
    apparent_optimism = median(apparent_optimism, na.rm = TRUE),
    apparent_optimism_q25 = quantile(apparent_optimism, 0.25, na.rm = TRUE),
    apparent_optimism_q75 = quantile(apparent_optimism, 0.75, na.rm = TRUE),
    positive_permutations = sum(apparent_optimism > 0, na.rm = TRUE),
    row_test_nearest_training_same_participant_fraction = mean(row_test_nearest_training_same_participant_fraction)
  ), by = task_id]
  list(metrics = metrics, audits = audits, summary = summary)
}

validate_outputs <- function(output_root, permutations) {
  task_ids <- sprintf("LB-TASK-%02d", 1:12)
  summaries <- rbindlist(lapply(task_ids, function(task_id) fread(file.path(output_root, task_id, "summary.tsv"))))
  metrics <- rbindlist(lapply(task_ids, function(task_id) read_gzip_table(file.path(output_root, task_id, "permutation_metrics.tsv.gz"))))
  audits <- rbindlist(lapply(task_ids, function(task_id) read_gzip_table(file.path(output_root, task_id, "split_integrity_audit.tsv.gz"))))
  map_failures <- metrics[, .(
    map_ok = identical(sort(unique(permutation)), seq_len(permutations)),
    rows = .N
  ), by = task_id][map_ok == FALSE | rows != permutations]
  guarded_overlap <- audits[arm == "PARTICIPANT_KNN_PERMUTED" & participant_overlap != 0L]
  qa <- data.table(
    check = c("all_12_tasks_complete", "each_task_has_complete_permutation_map", "guarded_folds_have_zero_participant_overlap"),
    observed = c(as.character(nrow(summaries)), as.character(nrow(map_failures)), as.character(nrow(guarded_overlap))),
    expected = c("12", "0", "0")
  )
  qa[, status := ifelse(observed == expected, "PASS", "FAIL")]
  binary <- summaries[outcome_type == "binary"]
  observed_spearman <- cor(
    binary$row_test_nearest_training_same_participant_fraction,
    binary$apparent_optimism,
    method = "spearman"
  )
  rank_x <- rank(binary$row_test_nearest_training_same_participant_fraction)
  rank_y <- rank(binary$apparent_optimism)
  centered_x <- rank_x - mean(rank_x)
  centered_y <- rank_y - mean(rank_y)
  denominator <- sqrt(sum(centered_x^2) * sum(centered_y^2))
  association_permutations <- 100000L
  set.seed(20260823L + 909090L)
  null_spearman <- numeric(association_permutations)
  for (index in seq_len(association_permutations)) {
    null_spearman[index] <- sum(centered_x * sample(centered_y, replace = FALSE)) / denominator
  }
  association <- data.table(
    tasks = nrow(binary),
    estimand = "Spearman correlation: same-participant eligible-neighbor fraction versus arbitrary-label apparent optimism",
    estimate = observed_spearman,
    permutation_p_value_two_sided = (1 + sum(abs(null_spearman) >= abs(observed_spearman))) / (association_permutations + 1),
    null_permutations = association_permutations,
    seed = 20260823L + 909090L
  )
  fwrite(summaries, file.path(output_root, "participant_label_permutation_summary.tsv"), sep = "\t")
  fwrite(qa, file.path(output_root, "participant_label_permutation_qa.tsv"), sep = "\t")
  fwrite(association, file.path(output_root, "participant_label_permutation_identity_association.tsv"), sep = "\t")
  if (!all(qa$status == "PASS")) stop("Participant-label permutation QA failed")
  invisible(qa)
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) < 1L || length(arguments) > 3L) {
    stop("Usage: run_identity_knn_label_permutation.R PROJECT_DIR [PERMUTATIONS] [BASE_SEED]")
  }
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  permutations <- if (length(arguments) >= 2L) as.integer(arguments[2L]) else 100L
  base_seed <- if (length(arguments) >= 3L) as.integer(arguments[3L]) else 20260823L
  output_root <- file.path(project_dir, "results", "identity_knn_participant_label_permutation_100x")
  dir.create(output_root, recursive = TRUE, showWarnings = FALSE)
  for (task_id in sprintf("LB-TASK-%02d", 1:12)) {
    output_dir <- file.path(output_root, task_id)
    summary_path <- file.path(output_dir, "summary.tsv")
    if (file.exists(summary_path)) {
      message("SKIP ", task_id, ": complete participant-label permutation checkpoint")
      next
    }
    if (dir.exists(output_dir)) stop("Refusing partial participant-label permutation output: ", output_dir)
    task <- readRDS(file.path(project_dir, "data", "task_objects", paste0(task_id, "_task.rds")))
    result <- run_task_permutations(task, permutations, base_seed)
    dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
    fwrite(result$metrics, file.path(output_dir, "permutation_metrics.tsv.gz"), sep = "\t")
    fwrite(result$audits, file.path(output_dir, "split_integrity_audit.tsv.gz"), sep = "\t")
    fwrite(result$summary, summary_path, sep = "\t")
    message(task_id, ": participant-label permutation negative control complete")
    rm(task, result)
    gc(verbose = FALSE)
  }
  validate_outputs(output_root, permutations)
  cat("completed", permutations, "participant-label permutations for 12 tasks\n")
}

if (sys.nframe() == 0L) main()
