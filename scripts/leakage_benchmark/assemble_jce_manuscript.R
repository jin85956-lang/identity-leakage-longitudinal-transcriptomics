#!/usr/bin/env Rscript

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: assemble_jce_manuscript.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  jce_dir <- file.path(project_dir, "manuscript", "jce")
  inputs <- c(
    "TITLE_PAGE_JCE_2026-08-25.md",
    "ABSTRACT_JCE_2026-08-25.md",
    "WHAT_IS_NEW_JCE_2026-08-25.md",
    "KEYWORDS_JCE_2026-08-25.md",
    "INTRODUCTION_JCE_2026-08-25.md",
    "METHODS_JCE_2026-08-25.md",
    "RESULTS_JCE_2026-08-25.md",
    "DISCUSSION_JCE_2026-08-25.md",
    "DECLARATIONS_JCE_2026-08-25.md",
    "REFERENCES_JCE_2026-08-25.md"
  )
  paths <- file.path(jce_dir, inputs)
  if (!all(file.exists(paths))) stop("Missing JCE source: ", paste(inputs[!file.exists(paths)], collapse = ", "))
  sections <- lapply(paths, readLines, warn = FALSE, encoding = "UTF-8")
  output <- unlist(lapply(sections, function(section) c(section, "")), use.names = FALSE)
  output_path <- file.path(jce_dir, "FULL_MAIN_MANUSCRIPT_JCE_2026-08-25.md")
  writeLines(output, output_path, useBytes = TRUE)
  cat("assembled", output_path, "\n")
}

if (sys.nframe() == 0L) main()
