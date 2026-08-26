#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))
suppressPackageStartupMessages(library(openssl))
suppressPackageStartupMessages(library(zip))

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: build_jce_external_qc_package.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  staging_dir <- tempfile("jce_external_qc_", tmpdir = tempdir())
  dir.create(staging_dir, recursive = TRUE)
  on.exit(unlink(staging_dir, recursive = TRUE, force = TRUE), add = TRUE)

  file_map <- data.table(
    source = file.path(project_dir, c(
      "manuscript/submission/00_README_CN.md",
      "manuscript/submission/PROMPT_FOR_EXTERNAL_JCE_QC_CN_2026-08-25.md",
      "manuscript/submission/JCE_SUBMISSION_CHECKLIST_2026-08-25.md",
      "manuscript/submission/COVER_LETTER_DRAFT_JCE_2026-08-25.md",
      "reports/FORMAL_BENCHMARK_RESULTS_REPORT_2026-08-24.md",
      "reports/IDENTITY_MECHANISM_DIAGNOSTIC_REPORT_2026-08-23.md",
      "reports/FEATURE_CAP_SPECIFICATION_CURVE_REPORT_2026-08-24.md",
      "reports/RANDOM_FOREST_MODEL_FAMILY_SENSITIVITY_REPORT_2026-08-24.md",
      "reports/SOURCE_PUBLICATION_VALIDATION_UNIT_AUDIT_2026-08-24.md",
      "reports/ANALYSIS_REALIZATION_AUDIT_2026-08-24.md",
      "reports/LEAKAGE_BENCHMARK_COLLISION_AUDIT_2026-08-22.md",
      "protocol/LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md",
      "protocol/LEAKAGE_BENCHMARK_AMENDMENT_01_SAMPLING_FRAME_2026-08-22.md",
      "protocol/LEAKAGE_BENCHMARK_RESULT_BLIND_IMPLEMENTATION_AMENDMENT_2026-08-23.md",
      "protocol/LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv",
      "results/formal_benchmark_20x/participant_and_task_bootstrap_meta_summary.tsv",
      "results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv",
      "results/formal_benchmark_20x/random_effects_meta_analysis.tsv",
      "results/formal_benchmark_20x/formal20_split_qa.tsv",
      "results/formal_benchmark_20x/bootstrap_uncertainty_qa.tsv",
      "results/identity_knn_diagnostic_20x/identity_knn_diagnostic_summary.tsv",
      "results/identity_knn_diagnostic_20x/identity_knn_diagnostic_qa.tsv",
      "results/identity_knn_participant_label_permutation_100x/participant_label_permutation_summary.tsv",
      "results/identity_knn_participant_label_permutation_100x/participant_label_permutation_identity_association.tsv",
      "results/identity_knn_participant_label_permutation_100x/participant_label_permutation_qa.tsv",
      "results/feature_cap_sensitivity_5x/feature_cap_cross_task_summary.tsv",
      "results/feature_cap_sensitivity_5x/feature_cap_task_estimates.tsv",
      "results/feature_cap_sensitivity_5x/feature_cap_qa.tsv",
      "results/random_forest_sensitivity_5x/random_forest_cross_task_summary.tsv",
      "results/random_forest_sensitivity_5x/random_forest_task_estimates.tsv",
      "results/random_forest_sensitivity_5x/random_forest_qa.tsv",
      "results/duplicate_near_duplicate_audit_2026-08-24.tsv",
      "results/source_publication_validation_unit_audit_2026-08-24.tsv"
    )),
    relative = c(
      "00_README_CN.md",
      "PROMPT_FOR_EXTERNAL_JCE_QC_CN_2026-08-25.md",
      "submission/JCE_SUBMISSION_CHECKLIST_2026-08-25.md",
      "submission/COVER_LETTER_DRAFT_JCE_2026-08-25.md",
      paste0("reports/", c(
        "FORMAL_BENCHMARK_RESULTS_REPORT_2026-08-24.md",
        "IDENTITY_MECHANISM_DIAGNOSTIC_REPORT_2026-08-23.md",
        "FEATURE_CAP_SPECIFICATION_CURVE_REPORT_2026-08-24.md",
        "RANDOM_FOREST_MODEL_FAMILY_SENSITIVITY_REPORT_2026-08-24.md",
        "SOURCE_PUBLICATION_VALIDATION_UNIT_AUDIT_2026-08-24.md",
        "ANALYSIS_REALIZATION_AUDIT_2026-08-24.md",
        "LEAKAGE_BENCHMARK_COLLISION_AUDIT_2026-08-22.md"
      )),
      paste0("protocol/", c(
        "LEAKAGE_BENCHMARK_PHASE0_LOCK_2026-08-22.md",
        "LEAKAGE_BENCHMARK_AMENDMENT_01_SAMPLING_FRAME_2026-08-22.md",
        "LEAKAGE_BENCHMARK_RESULT_BLIND_IMPLEMENTATION_AMENDMENT_2026-08-23.md",
        "LEAKAGE_BENCHMARK_TASK_DEFINITIONS_LOCKED_2026-08-22.tsv"
      )),
      paste0("evidence/", c(
        "participant_and_task_bootstrap_meta_summary.tsv",
        "participant_bootstrap_task_estimates.tsv",
        "random_effects_meta_analysis.tsv",
        "formal20_split_qa.tsv",
        "bootstrap_uncertainty_qa.tsv",
        "identity_knn_diagnostic_summary.tsv",
        "identity_knn_diagnostic_qa.tsv",
        "participant_label_permutation_summary.tsv",
        "participant_label_permutation_identity_association.tsv",
        "participant_label_permutation_qa.tsv",
        "feature_cap_cross_task_summary.tsv",
        "feature_cap_task_estimates.tsv",
        "feature_cap_qa.tsv",
        "random_forest_cross_task_summary.tsv",
        "random_forest_task_estimates.tsv",
        "random_forest_qa.tsv",
        "duplicate_near_duplicate_audit_2026-08-24.tsv",
        "source_publication_validation_unit_audit_2026-08-24.tsv"
      ))
    )
  )

  append_directory <- function(source_dir, relative_dir) {
    files <- list.files(source_dir, recursive = TRUE, full.names = TRUE)
    files <- files[!file.info(files)$isdir]
    data.table(
      source = files,
      relative = file.path(relative_dir, substring(files, nchar(source_dir) + 2L))
    )
  }
  file_map <- rbindlist(list(
    file_map,
    append_directory(file.path(project_dir, "manuscript", "jce"), "jce"),
    append_directory(file.path(project_dir, "results", "figure_qa"), "qa/figure_qa"),
    append_directory(file.path(project_dir, "results", "manuscript_qa"), "qa/manuscript_qa"),
    append_directory(file.path(project_dir, "results", "jce_submission_qa"), "qa/jce_submission_qa")
  ))
  file_map <- unique(file_map, by = "relative")
  if (any(!file.exists(file_map$source))) {
    stop("Missing package source: ", paste(file_map[!file.exists(source), source], collapse = " | "))
  }

  for (index in seq_len(nrow(file_map))) {
    destination <- file.path(staging_dir, file_map$relative[index])
    dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
    if (!file.copy(file_map$source[index], destination, overwrite = TRUE, copy.date = TRUE)) {
      stop("Failed to copy package source: ", file_map$source[index])
    }
  }

  staged_files <- sort(list.files(staging_dir, recursive = TRUE, full.names = TRUE))
  manifest <- data.table(
    sha256 = vapply(staged_files, function(path) {
      connection <- file(path, open = "rb")
      on.exit(close(connection), add = TRUE)
      as.character(openssl::sha256(connection))
    }, character(1L)),
    bytes = file.info(staged_files)$size,
    path = substring(staged_files, nchar(staging_dir) + 2L)
  )
  fwrite(manifest, file.path(staging_dir, "PACKAGE_MANIFEST_SHA256.tsv"), sep = "\t")

  output_path <- file.path(
    project_dir, "manuscript", "submission", "JCE_EXTERNAL_QC_PACKAGE_2026-08-26.zip"
  )
  if (file.exists(output_path)) unlink(output_path)
  zip::zipr(
    output_path,
    list.files(staging_dir, recursive = TRUE, all.files = TRUE, no.. = TRUE),
    root = staging_dir,
    mode = "mirror"
  )
  if (!file.exists(output_path) || file.info(output_path)$size <= 0) {
    stop("Failed to create JCE external-QC package")
  }
  cat("created", output_path, "with", nrow(manifest), "files\n")
}

if (sys.nframe() == 0L) main()
