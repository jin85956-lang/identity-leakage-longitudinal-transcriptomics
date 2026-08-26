#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(data.table)
  library(jsonlite)
})

script_argument <- grep("^--file=", commandArgs(), value = TRUE)
script_path <- sub("^--file=", "", script_argument[1L])
source(file.path(dirname(normalizePath(script_path)), "run_leakage_benchmark.R"))

read_gzip_table <- function(path) {
  connection <- gzfile(path, open = "rt")
  on.exit(close(connection), add = TRUE)
  as.data.table(read.delim(connection, check.names = FALSE, stringsAsFactors = FALSE))
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 4L) stop("Usage: merge_checkpointed_task_run.R TASK_ID OUTCOME_TYPE CHECKPOINT_ROOT OUTPUT_DIR")
  task_id <- arguments[1L]
  outcome_type <- arguments[2L]
  checkpoint_root <- normalizePath(arguments[3L], mustWork = TRUE)
  output_dir <- arguments[4L]
  if (dir.exists(output_dir)) stop("Refusing existing output directory: ", output_dir)
  checkpoint_dirs <- sort(list.dirs(checkpoint_root, recursive = FALSE, full.names = TRUE))
  checkpoint_dirs <- checkpoint_dirs[grepl("^rep_[0-9]+$", basename(checkpoint_dirs))]
  if (!length(checkpoint_dirs)) stop("No checkpoint directories found")
  required <- c("row_predictions.tsv.gz", "split_integrity_audit.tsv", "nested_tuning.tsv.gz", "run_config.json")
  complete <- vapply(checkpoint_dirs, function(directory) all(file.exists(file.path(directory, required))), logical(1L))
  if (!all(complete)) stop("Incomplete checkpoints: ", paste(basename(checkpoint_dirs[!complete]), collapse = ", "))

  predictions <- rbindlist(lapply(checkpoint_dirs, function(directory) read_gzip_table(file.path(directory, "row_predictions.tsv.gz"))), fill = TRUE)
  audits <- rbindlist(lapply(checkpoint_dirs, function(directory) fread(file.path(directory, "split_integrity_audit.tsv"))), fill = TRUE)
  tuning <- rbindlist(lapply(checkpoint_dirs, function(directory) read_gzip_table(file.path(directory, "nested_tuning.tsv.gz"))), fill = TRUE)
  repetitions <- sort(unique(predictions$repetition))
  if (!identical(repetitions, seq_len(length(checkpoint_dirs)))) {
    stop("Checkpoint repetitions are not complete 1..N: ", paste(repetitions, collapse = ","))
  }
  guarded <- audits[arm %chin% c("PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT", "STUDY_HELD_OUT")]
  if (any(guarded$participant_overlap != 0L)) stop("Guarded checkpoint contains participant overlap")

  metric_bundle <- metrics_from_predictions(predictions, outcome_type)
  metrics <- metric_bundle$metrics
  metric_summary <- summarise_metrics(metrics)
  deltas <- paired_arm_deltas(metrics, outcome_type)
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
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
  first_config <- fromJSON(file.path(checkpoint_dirs[1L], "run_config.json"), simplifyVector = FALSE)
  first_config$repeats <- length(repetitions)
  first_config$repetition_start <- 1L
  first_config$checkpointed_execution <- TRUE
  first_config$checkpoint_directories <- basename(checkpoint_dirs)
  write_json(first_config, file.path(output_dir, "run_config.json"), pretty = TRUE, auto_unbox = TRUE)
  checkpoint_warnings <- unlist(lapply(checkpoint_dirs, function(directory) readLines(file.path(directory, "run_warnings.txt"), warn = FALSE)))
  checkpoint_warnings <- unique(checkpoint_warnings[checkpoint_warnings != "" & checkpoint_warnings != "No warnings recorded."])
  writeLines(if (length(checkpoint_warnings)) checkpoint_warnings else "No warnings recorded.", file.path(output_dir, "run_warnings.txt"))
  cat("merged", length(repetitions), "checkpoints for", task_id, "\n")
}

main()
