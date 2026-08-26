#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))
suppressPackageStartupMessages(library(openssl))
suppressPackageStartupMessages(library(zip))

sha256_file <- function(path) {
  connection <- file(path, open = "rb")
  on.exit(close(connection), add = TRUE)
  as.character(openssl::sha256(connection))
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: build_public_release_archive.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  release_dir <- file.path(project_dir, "release")
  dir.create(release_dir, recursive = TRUE, showWarnings = FALSE)
  staging_dir <- tempfile("identity_leakage_release_", tmpdir = tempdir())
  dir.create(staging_dir, recursive = TRUE)
  on.exit(unlink(staging_dir, recursive = TRUE, force = TRUE), add = TRUE)

  append_directory <- function(source_dir, relative_dir, pattern = NULL) {
    files <- list.files(source_dir, recursive = TRUE, full.names = TRUE, pattern = pattern)
    files <- files[!file.info(files)$isdir]
    normalized_files <- gsub("\\\\", "/", files)
    files <- files[
      !grepl("/(?:__pycache__|\\.pytest_cache|\\.mypy_cache)/", normalized_files, perl = TRUE) &
      !grepl("\\.(?:pyc|pyo)$", normalized_files, ignore.case = TRUE, perl = TRUE)
    ]
    data.table(
      source = files,
      relative = file.path(relative_dir, substring(files, nchar(source_dir) + 2L))
    )
  }

  fixed_sources <- c(
    "release/README.md",
    "release/CITATION.cff",
    "release/ZENODO_METADATA_TEMPLATE.json",
    "release/LICENSE.md",
    "release/LICENSE-CODE-MIT.txt",
    "results/formal_benchmark_20x/bootstrap_distributions.rds",
    "results/formal_benchmark_20x/bootstrap_uncertainty_qa.tsv",
    "results/formal_benchmark_20x/formal20_binary_summary.tsv",
    "results/formal_benchmark_20x/formal20_metrics_all.tsv",
    "results/formal_benchmark_20x/formal20_paired_deltas_all.tsv",
    "results/formal_benchmark_20x/formal20_runtime_warnings.tsv",
    "results/formal_benchmark_20x/formal20_split_qa.tsv",
    "results/formal_benchmark_20x/formal20_summary.md",
    "results/formal_benchmark_20x/participant_and_task_bootstrap_meta_summary.tsv",
    "results/formal_benchmark_20x/participant_bootstrap_task_estimates.tsv",
    "results/formal_benchmark_20x/random_effects_meta_analysis.tsv",
    "results/identity_knn_diagnostic_20x/identity_knn_diagnostic_qa.tsv",
    "results/identity_knn_diagnostic_20x/identity_knn_diagnostic_summary.tsv",
    "results/identity_knn_participant_label_permutation_100x/participant_label_permutation_identity_association.tsv",
    "results/identity_knn_participant_label_permutation_100x/participant_label_permutation_qa.tsv",
    "results/identity_knn_participant_label_permutation_100x/participant_label_permutation_summary.tsv",
    "results/feature_cap_sensitivity_5x/feature_cap_cross_task_summary.tsv",
    "results/feature_cap_sensitivity_5x/feature_cap_direction_stability.tsv",
    "results/feature_cap_sensitivity_5x/feature_cap_fold_map_mismatches.tsv",
    "results/feature_cap_sensitivity_5x/feature_cap_qa.tsv",
    "results/feature_cap_sensitivity_5x/feature_cap_runtime_warnings.tsv",
    "results/feature_cap_sensitivity_5x/feature_cap_task_estimates.tsv",
    "results/random_forest_sensitivity_5x/random_forest_cross_task_summary.tsv",
    "results/random_forest_sensitivity_5x/random_forest_deltas_all.tsv",
    "results/random_forest_sensitivity_5x/random_forest_qa.tsv",
    "results/random_forest_sensitivity_5x/random_forest_task_estimates.tsv",
    "results/duplicate_near_duplicate_audit_2026-08-24.tsv",
    "results/source_publication_validation_unit_audit_2026-08-24.tsv"
  )
  fixed_relative <- c(
    "README.md",
    "CITATION.cff",
    "ZENODO_METADATA_TEMPLATE.json",
    "LICENSE.md",
    "LICENSE-CODE-MIT.txt",
    file.path("results", basename(fixed_sources[6:length(fixed_sources)]))
  )
  file_map <- data.table(
    source = file.path(project_dir, fixed_sources),
    relative = fixed_relative
  )

  file_map <- rbindlist(list(
    file_map,
    append_directory(file.path(project_dir, "scripts"), "scripts"),
    append_directory(file.path(project_dir, "protocol"), "protocol"),
    append_directory(file.path(project_dir, "reports"), "reports"),
    append_directory(file.path(project_dir, "data", "provenance"), "provenance"),
    append_directory(file.path(project_dir, "results", "task_manifests_locked"), "task_manifests"),
    append_directory(file.path(project_dir, "results", "reproducibility"), "environment"),
    append_directory(file.path(project_dir, "results", "figure_qa"), file.path("qa", "figure")),
    append_directory(file.path(project_dir, "results", "manuscript_qa"), file.path("qa", "manuscript")),
    append_directory(file.path(project_dir, "results", "jce_submission_qa"), file.path("qa", "jce")),
    append_directory(file.path(project_dir, "manuscript", "jce", "tables"), file.path("outputs", "tables")),
    append_directory(file.path(project_dir, "manuscript", "jce", "figures", "source_data"), file.path("outputs", "figure_source_data")),
    append_directory(file.path(project_dir, "manuscript", "jce", "figures"), file.path("outputs", "figures_svg"), pattern = "\\.svg$")
  ), use.names = TRUE)
  file_map <- unique(file_map, by = "relative")
  missing <- file_map[!file.exists(source)]
  if (nrow(missing)) stop("Missing release source: ", paste(missing$source, collapse = " | "))

  for (index in seq_len(nrow(file_map))) {
    destination <- file.path(staging_dir, file_map$relative[index])
    dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
    if (!file.copy(file_map$source[index], destination, overwrite = TRUE, copy.date = TRUE)) {
      stop("Failed to copy release source: ", file_map$source[index])
    }
  }

  drive <- tolower(sub(":.*$", "", project_dir))
  drive_relative <- gsub("\\\\", "/", sub("^[A-Za-z]:", "", project_dir))
  private_prefixes <- unique(c(
    gsub("\\\\", "/", project_dir),
    paste0("/mnt/", drive, drive_relative)
  ))
  text_files <- list.files(
    staging_dir,
    recursive = TRUE,
    full.names = TRUE,
    pattern = "\\.(R|py|sh|ps1|md|txt|tsv|csv|json|cff|yml|yaml|svg)$",
    ignore.case = TRUE
  )
  for (path in text_files) {
    text <- readLines(path, warn = FALSE, encoding = "UTF-8")
    for (prefix in private_prefixes) {
      text <- gsub(prefix, "PROJECT_ROOT", text, ignore.case = TRUE)
    }
    text <- gsub('(\"nodename\"[[:space:]]*:[[:space:]]*\")[^\"]*(\")', '\\1REDACTED_LOCAL_MACHINE\\2', text, perl = TRUE)
    text <- gsub('(\"login\"[[:space:]]*:[[:space:]]*\")[^\"]*(\")', '\\1REDACTED_LOCAL_USER\\2', text, perl = TRUE)
    text <- gsub('(\"user\"[[:space:]]*:[[:space:]]*\")[^\"]*(\")', '\\1REDACTED_LOCAL_USER\\2', text, perl = TRUE)
    text <- gsub('(\"effective_user\"[[:space:]]*:[[:space:]]*\")[^\"]*(\")', '\\1REDACTED_LOCAL_USER\\2', text, perl = TRUE)
    writeLines(text, path, useBytes = TRUE)
  }

  released_files <- sort(list.files(staging_dir, recursive = TRUE, full.names = TRUE))
  manifest <- data.table(
    sha256 = vapply(released_files, sha256_file, character(1L)),
    bytes = file.info(released_files)$size,
    path = substring(released_files, nchar(staging_dir) + 2L)
  )
  manifest_path <- file.path(staging_dir, "FILE_MANIFEST_SHA256.tsv")
  fwrite(manifest, manifest_path, sep = "\t")

  output_path <- file.path(release_dir, "IDENTITY_LEAKAGE_BENCHMARK_PUBLIC_RELEASE_2026-08-26.zip")
  if (file.exists(output_path)) unlink(output_path)
  zip::zipr(
    output_path,
    list.files(staging_dir, recursive = TRUE, all.files = TRUE, no.. = TRUE),
    root = staging_dir,
    mode = "mirror"
  )
  if (!file.exists(output_path) || file.info(output_path)$size <= 0) stop("Release ZIP creation failed")

  fwrite(manifest, file.path(release_dir, "PUBLIC_RELEASE_FILE_MANIFEST_SHA256_2026-08-26.tsv"), sep = "\t")
  cat("created", output_path, "with", nrow(manifest), "manifested files\n")
}

if (sys.nframe() == 0L) main()
