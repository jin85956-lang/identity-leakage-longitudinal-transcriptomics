#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(data.table)
})

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) {
    stop("Usage: qa_manuscript_figures.R PROJECT_DIR")
  }

  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  figure_dir <- file.path(project_dir, "manuscript", "figures")
  source_dir <- file.path(figure_dir, "source_data")
  output_dir <- file.path(project_dir, "results", "figure_qa")
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  plotting_script <- file.path(
    project_dir, "scripts", "leakage_benchmark", "make_manuscript_figures.R"
  )
  plotting_environment <- new.env(parent = globalenv())
  sys.source(plotting_script, envir = plotting_environment)

  plotting_warnings <- character()
  plotting_error <- NA_character_
  tryCatch(
    withCallingHandlers(
      plotting_environment$main(),
      warning = function(condition) {
        plotting_warnings <<- c(plotting_warnings, conditionMessage(condition))
        invokeRestart("muffleWarning")
      }
    ),
    error = function(condition) {
      plotting_error <<- conditionMessage(condition)
    }
  )

  figure_specification <- data.table(
    figure_id = c(
      paste0("Figure ", 1:6),
      paste0("Figure S", 1:8)
    ),
    stem = c(
      "FIGURE_1_WORKFLOW_TASKS_VALIDATION",
      "FIGURE_2_PRIMARY_EFFECT_FOREST",
      "FIGURE_3_FAILURE_LOCALIZATION",
      "FIGURE_4_VALIDATION_ARM_PERFORMANCE",
      "FIGURE_5_IDENTITY_MECHANISM",
      "FIGURE_6_PROSTATE_STUDY_TRANSPORT",
      "FIGURE_S1_TASK_STRUCTURE",
      "FIGURE_S2_REPETITION_DISTRIBUTIONS",
      "FIGURE_S3_SECONDARY_METRICS",
      "FIGURE_S4_FEATURE_CAP_CURVES",
      "FIGURE_S5_MODEL_FAMILY_SENSITIVITY",
      "FIGURE_S6_IDENTITY_CONTRASTS_ALL_TASKS",
      "FIGURE_S7_FINGERPRINT_AUDIT",
      "FIGURE_S8_LANDMARK_PERFORMANCE"
    ),
    source_stems = c(
      "FIGURE_1_SOURCE_DATA",
      "FIGURE_2_SOURCE_DATA",
      "FIGURE_3_SOURCE_DATA",
      "FIGURE_4_SOURCE_DATA",
      "FIGURE_5_AB_SOURCE_DATA|FIGURE_5_C_SOURCE_DATA",
      "FIGURE_6_SOURCE_DATA",
      "FIGURE_S1_SOURCE_DATA",
      "FIGURE_S2_SOURCE_DATA",
      "FIGURE_S3_SOURCE_DATA",
      "FIGURE_S4_SOURCE_DATA",
      "FIGURE_S5_SOURCE_DATA",
      "FIGURE_S6_SOURCE_DATA",
      "FIGURE_S7_SOURCE_DATA",
      "FIGURE_S8_SOURCE_DATA"
    )
  )

  inspect_figure <- function(figure_id, stem, source_stems) {
    png_path <- file.path(figure_dir, paste0(stem, ".png"))
    svg_path <- file.path(figure_dir, paste0(stem, ".svg"))
    source_paths <- file.path(
      source_dir,
      paste0(strsplit(source_stems, "\\|", fixed = FALSE)[[1L]], ".tsv")
    )

    png_exists <- file.exists(png_path)
    svg_exists <- file.exists(svg_path)
    source_exists <- all(file.exists(source_paths))
    png_bytes <- if (png_exists) file.info(png_path)$size else NA_real_
    svg_bytes <- if (svg_exists) file.info(svg_path)$size else NA_real_
    source_bytes <- if (source_exists) sum(file.info(source_paths)$size) else NA_real_

    png_info <- if (png_exists && png_bytes > 0) {
      attributes(png::readPNG(png_path, native = TRUE, info = TRUE))$info
    } else {
      NULL
    }
    source_rows <- if (source_exists) {
      sum(vapply(source_paths, function(path) nrow(fread(path)), integer(1L)))
    } else {
      NA_integer_
    }

    png_width <- if (!is.null(png_info)) png_info$dim[[1L]] else NA_integer_
    png_height <- if (!is.null(png_info)) png_info$dim[[2L]] else NA_integer_
    png_dpi_x <- if (!is.null(png_info) && !is.null(png_info$dpi)) png_info$dpi[[1L]] else NA_real_
    png_dpi_y <- if (!is.null(png_info) && !is.null(png_info$dpi)) png_info$dpi[[2L]] else NA_real_
    svg_has_root <- if (svg_exists && svg_bytes > 0) {
      any(grepl("<svg", readLines(svg_path, warn = FALSE, n = 20L), fixed = TRUE))
    } else {
      FALSE
    }

    checks <- c(
      png_exists,
      svg_exists,
      source_exists,
      !is.na(png_bytes) && png_bytes > 0,
      !is.na(svg_bytes) && svg_bytes > 0,
      !is.na(source_bytes) && source_bytes > 0,
      !is.na(source_rows) && source_rows > 0,
      !is.na(png_width) && png_width >= 1000,
      !is.na(png_height) && png_height >= 1000,
      !is.na(png_dpi_x) && png_dpi_x >= 300,
      !is.na(png_dpi_y) && png_dpi_y >= 300,
      svg_has_root
    )

    data.table(
      figure_id = figure_id,
      stem = stem,
      png_exists = png_exists,
      svg_exists = svg_exists,
      source_data_exists = source_exists,
      png_bytes = png_bytes,
      svg_bytes = svg_bytes,
      source_data_files = paste(basename(source_paths), collapse = "|"),
      source_data_bytes = source_bytes,
      source_data_rows = source_rows,
      png_width_px = png_width,
      png_height_px = png_height,
      png_dpi_x = png_dpi_x,
      png_dpi_y = png_dpi_y,
      svg_root_detected = svg_has_root,
      asset_status = if (all(checks)) "PASS" else "FAIL"
    )
  }

  asset_qa <- rbindlist(Map(
    inspect_figure,
    figure_specification$figure_id,
    figure_specification$stem,
    figure_specification$source_stems
  ))

  plotting_status <- data.table(
    check = c(
      "plotting_script_completed",
      "plotting_warning_count",
      "expected_figure_count",
      "asset_failures"
    ),
    observed = c(
      ifelse(is.na(plotting_error), "TRUE", "FALSE"),
      as.character(length(plotting_warnings)),
      as.character(nrow(asset_qa)),
      as.character(sum(asset_qa$asset_status != "PASS"))
    ),
    expected = c("TRUE", "0", "14", "0"),
    status = c(
      ifelse(is.na(plotting_error), "PASS", "FAIL"),
      ifelse(length(plotting_warnings) == 0L, "PASS", "FAIL"),
      ifelse(nrow(asset_qa) == 14L, "PASS", "FAIL"),
      ifelse(all(asset_qa$asset_status == "PASS"), "PASS", "FAIL")
    ),
    detail = c(
      ifelse(is.na(plotting_error), "", plotting_error),
      paste(unique(plotting_warnings), collapse = " | "),
      "Six main and eight supplementary figures",
      paste(asset_qa[asset_status != "PASS", figure_id], collapse = " | ")
    )
  )

  fwrite(
    asset_qa,
    file.path(output_dir, "manuscript_figure_asset_qa_2026-08-25.tsv"),
    sep = "\t", na = ""
  )
  fwrite(
    plotting_status,
    file.path(output_dir, "manuscript_figure_generation_qa_2026-08-25.tsv"),
    sep = "\t", na = ""
  )

  if (any(plotting_status$status != "PASS")) {
    stop("Manuscript figure QA failed; inspect results/figure_qa")
  }
  cat("figure QA passed: 14/14 figure assets; zero plotting warnings\n")
}

if (sys.nframe() == 0L) main()
