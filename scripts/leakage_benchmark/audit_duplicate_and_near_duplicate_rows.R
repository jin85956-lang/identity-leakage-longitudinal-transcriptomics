#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

read_gzip_table <- function(path) {
  connection <- gzfile(path, open = "rt")
  on.exit(close(connection), add = TRUE)
  as.data.table(read.delim(connection, check.names = FALSE, stringsAsFactors = FALSE))
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: audit_duplicate_and_near_duplicate_rows.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  nearest <- read_gzip_table(file.path(
    project_dir, "results", "identity_fingerprint_nearest_neighbors_2026-08-23.tsv.gz"
  ))
  rows <- list()
  for (current_task_id in sprintf("LB-TASK-%02d", 1:12)) {
    manifest_path <- file.path(
      project_dir, "results", "task_manifests_locked",
      paste0(current_task_id, "_manifest_locked_2026-08-22.tsv")
    )
    manifest <- fread(manifest_path)[include_primary == TRUE]
    current <- nearest[task_id == current_task_id]
    rows[[current_task_id]] <- data.table(
      task_id = current_task_id,
      included_rows = nrow(manifest),
      duplicate_sample_ids = sum(duplicated(manifest$sample_id)),
      duplicate_biological_sample_ids = sum(duplicated(manifest$biological_sample_id)),
      nearest_correlation_at_least_one_minus_1e_12 = sum(current$nearest_correlation >= 1 - 1e-12, na.rm = TRUE),
      nearest_correlation_above_0_9999 = sum(current$nearest_correlation > 0.9999, na.rm = TRUE),
      nearest_correlation_above_0_999 = sum(current$nearest_correlation > 0.999, na.rm = TRUE),
      same_participant_nearest_correlation_above_0_999 = sum(
        current$nearest_correlation > 0.999 & current$same_participant, na.rm = TRUE
      ),
      different_participant_nearest_correlation_above_0_999 = sum(
        current$nearest_correlation > 0.999 & !current$same_participant, na.rm = TRUE
      )
    )
  }
  audit <- rbindlist(rows)
  audit[, status := ifelse(
    duplicate_sample_ids == 0L &
      duplicate_biological_sample_ids == 0L &
      nearest_correlation_at_least_one_minus_1e_12 == 0L &
      nearest_correlation_above_0_9999 == 0L,
    "PASS", "REVIEW"
  )]
  fwrite(audit, file.path(project_dir, "results", "duplicate_near_duplicate_audit_2026-08-24.tsv"), sep = "\t")
  cat("duplicate/near-duplicate audit complete;", sum(audit$status == "PASS"), "of", nrow(audit), "tasks PASS\n")
  if (any(audit$status != "PASS")) quit(status = 1L)
}

if (sys.nframe() == 0L) main()
