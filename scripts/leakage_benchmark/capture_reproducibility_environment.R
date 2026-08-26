#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(data.table)
  library(jsonlite)
})

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: capture_reproducibility_environment.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  output_dir <- file.path(project_dir, "results", "reproducibility")
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  capture_date <- format(Sys.Date(), "%Y-%m-%d")
  packages <- c(
    "data.table", "glmnet", "pROC", "jsonlite", "matrixStats", "metafor",
    "ranger", "testthat", "readxl", "ggplot2", "patchwork", "ggrepel",
    "scales", "ragg", "png"
  )
  package_table <- data.table(
    package = packages,
    version = vapply(packages, function(package) {
      if (requireNamespace(package, quietly = TRUE)) as.character(packageVersion(package)) else NA_character_
    }, character(1L))
  )
  fwrite(
    package_table,
    file.path(output_dir, paste0("analysis_package_versions_", capture_date, ".tsv")),
    sep = "\t"
  )

  external_software <- extSoftVersion()
  external_version <- function(name) {
    if (name %in% names(external_software)) unname(external_software[[name]]) else NA_character_
  }
  environment <- list(
    captured_at = format(Sys.time(), tz = "Asia/Shanghai", usetz = TRUE),
    r_version = R.version.string,
    r_platform = R.version$platform,
    os = as.list(Sys.info()),
    blas = external_version("BLAS"),
    lapack = external_version("LAPACK"),
    locale = Sys.getlocale(),
    project_dir = project_dir
  )
  write_json(
    environment,
    file.path(output_dir, paste0("analysis_environment_", capture_date, ".json")),
    pretty = TRUE, auto_unbox = TRUE
  )
  capture.output(
    sessionInfo(),
    file = file.path(output_dir, paste0("r_session_info_", capture_date, ".txt"))
  )

  script_files <- sort(list.files(
    file.path(project_dir, "scripts"),
    pattern = "\\.(R|sh|py)$", full.names = TRUE, recursive = TRUE
  ))
  protocol_files <- sort(list.files(
    file.path(project_dir, "protocol"),
    pattern = "^LEAKAGE_BENCHMARK_.*\\.(md|tsv)$", full.names = TRUE
  ))
  files <- c(script_files, protocol_files)
  checksum_lines <- system2("sha256sum", files, stdout = TRUE, stderr = TRUE)
  checksum <- tstrsplit(checksum_lines, "  ", fixed = TRUE)
  checksum_table <- data.table(
    sha256 = checksum[[1L]],
    path = sub(paste0("^", project_dir, "/"), "", checksum[[2L]])
  )
  fwrite(
    checksum_table,
    file.path(output_dir, paste0("analysis_code_protocol_sha256_", capture_date, ".tsv")),
    sep = "\t"
  )
  cat("captured reproducibility environment and", nrow(checksum_table), "code/protocol checksums\n")
}

if (sys.nframe() == 0L) main()
