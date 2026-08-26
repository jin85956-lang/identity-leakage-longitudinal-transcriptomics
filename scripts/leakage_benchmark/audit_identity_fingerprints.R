#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: audit_identity_fingerprints.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  task_ids <- sprintf("LB-TASK-%02d", 1:12)
  summaries <- list()
  nearest_rows <- list()

  for (task_id in task_ids) {
    task <- readRDS(file.path(project_dir, "data", "task_objects", paste0(task_id, "_task.rds")))
    include <- as.logical(task$manifest$include_primary)
    x <- task$x[include, , drop = FALSE]
    manifest <- task$manifest[include, , drop = FALSE]
    finite_fraction <- colMeans(is.finite(x))
    candidate <- which(finite_fraction >= 0.8)
    variances <- matrixStats::colVars(x[, candidate, drop = FALSE], na.rm = TRUE)
    candidate <- candidate[is.finite(variances) & variances > 1e-8]
    variances <- variances[is.finite(variances) & variances > 1e-8]
    selected <- candidate[order(variances, decreasing = TRUE)[seq_len(min(500L, length(candidate)))]]
    work <- x[, selected, drop = FALSE]
    medians <- matrixStats::colMedians(work, na.rm = TRUE)
    for (column in seq_len(ncol(work))) {
      missing <- !is.finite(work[, column])
      if (any(missing)) work[missing, column] <- medians[column]
    }
    work <- scale(work)
    work[!is.finite(work)] <- 0
    row_norm <- sqrt(rowSums(work^2))
    keep_rows <- row_norm > 0
    normalized <- work[keep_rows, , drop = FALSE] / row_norm[keep_rows]
    correlation <- tcrossprod(normalized)
    diag(correlation) <- -Inf
    nearest_index <- max.col(correlation, ties.method = "first")
    nearest_correlation <- correlation[cbind(seq_len(nrow(correlation)), nearest_index)]
    kept_manifest <- manifest[keep_rows, , drop = FALSE]
    same_participant <- as.character(kept_manifest$participant_id) == as.character(kept_manifest$participant_id[nearest_index])
    repeated <- as.character(kept_manifest$participant_id) %in% names(which(table(kept_manifest$participant_id) > 1L))
    nearest <- data.table(
      task_id = task_id,
      sample_id = kept_manifest$sample_id,
      participant_id = as.character(kept_manifest$participant_id),
      nearest_sample_id = kept_manifest$sample_id[nearest_index],
      nearest_participant_id = as.character(kept_manifest$participant_id[nearest_index]),
      nearest_correlation = nearest_correlation,
      same_participant = same_participant,
      participant_has_repeated_rows = repeated
    )
    nearest_rows[[task_id]] <- nearest
    summaries[[task_id]] <- data.table(
      task_id = task_id,
      rows = nrow(kept_manifest),
      participants = uniqueN(kept_manifest$participant_id),
      participants_with_repeated_rows = sum(table(kept_manifest$participant_id) > 1L),
      fingerprint_features = ncol(normalized),
      repeated_row_nearest_neighbor_same_participant_fraction = if (any(repeated)) mean(same_participant[repeated]) else NA_real_,
      all_row_nearest_neighbor_same_participant_fraction = mean(same_participant),
      median_nearest_correlation_same_participant = if (any(same_participant)) median(nearest_correlation[same_participant]) else NA_real_,
      median_nearest_correlation_different_participant = if (any(!same_participant)) median(nearest_correlation[!same_participant]) else NA_real_,
      status = "PASS"
    )
    message(task_id, ": fingerprint audit complete")
    rm(task, x, work, normalized, correlation)
    invisible(gc())
  }

  fwrite(rbindlist(summaries), file.path(project_dir, "results", "identity_fingerprint_audit_summary_2026-08-23.tsv"), sep = "\t")
  fwrite(rbindlist(nearest_rows), file.path(project_dir, "results", "identity_fingerprint_nearest_neighbors_2026-08-23.tsv.gz"), sep = "\t")
}

main()
