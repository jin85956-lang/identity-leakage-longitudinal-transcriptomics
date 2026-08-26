#!/usr/bin/env Rscript

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: assemble_main_manuscript.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  draft_dir <- file.path(project_dir, "manuscript", "draft")
  inputs <- c(
    "TITLE_PAGE_DRAFT_2026-08-24.md",
    "KEYWORDS_HIGHLIGHTS_DRAFT_2026-08-24.md",
    "ABSTRACT_DRAFT_2026-08-24.md",
    "INTRODUCTION_DRAFT_2026-08-24.md",
    "METHODS_DRAFT_2026-08-24.md",
    "RESULTS_DRAFT_2026-08-24.md",
    "DISCUSSION_DRAFT_2026-08-24.md",
    "DECLARATIONS_DRAFT_2026-08-24.md"
  )
  paths <- file.path(draft_dir, inputs)
  if (!all(file.exists(paths))) stop("Missing draft section: ", paste(inputs[!file.exists(paths)], collapse = ", "))
  sections <- lapply(paths, readLines, warn = FALSE, encoding = "UTF-8")
  reference_path <- file.path(project_dir, "manuscript", "references", "REFERENCES_CORE_DRAFT.md")
  if (!file.exists(reference_path)) stop("Missing core reference draft")
  references <- readLines(reference_path, warn = FALSE, encoding = "UTF-8")
  references <- references[!grepl("^Citation keys ", references)]
  output <- unlist(c(
    lapply(sections, function(section) c(section, "")),
    list(references)
  ), use.names = FALSE)
  output_path <- file.path(draft_dir, "FULL_MAIN_MANUSCRIPT_DRAFT_2026-08-24.md")
  writeLines(output, output_path, useBytes = TRUE)
  cat("assembled", output_path, "\n")
}

if (sys.nframe() == 0L) main()
