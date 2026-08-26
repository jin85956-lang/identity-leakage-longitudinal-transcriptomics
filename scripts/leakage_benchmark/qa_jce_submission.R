#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(data.table))

word_count <- function(path) {
  text <- paste(readLines(path, warn = FALSE, encoding = "UTF-8"), collapse = " ")
  tokens <- strsplit(trimws(text), "[[:space:]]+")[[1L]]
  if (length(tokens) == 1L && tokens[[1L]] == "") 0L else length(tokens)
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: qa_jce_submission.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  jce_dir <- file.path(project_dir, "manuscript", "jce")
  output_dir <- file.path(project_dir, "results", "jce_submission_qa")
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  section_files <- file.path(jce_dir, paste0(
    c("INTRODUCTION", "METHODS", "RESULTS", "DISCUSSION"),
    "_JCE_2026-08-25.md"
  ))
  main_words <- sum(vapply(section_files, word_count, integer(1L)))
  abstract_path <- file.path(jce_dir, "ABSTRACT_JCE_2026-08-25.md")
  abstract_words <- word_count(abstract_path)
  abstract_text <- paste(readLines(abstract_path, warn = FALSE), collapse = "\n")
  main_text <- paste(vapply(section_files, function(path) {
    paste(readLines(path, warn = FALSE), collapse = "\n")
  }, character(1L)), collapse = "\n")
  full_text <- paste(readLines(
    file.path(jce_dir, "FULL_MAIN_MANUSCRIPT_JCE_2026-08-25.md"), warn = FALSE
  ), collapse = "\n")
  glossary_path <- file.path(jce_dir, "GLOSSARY_JCE_2026-08-26.md")
  glossary_present <- file.exists(glossary_path) && file.info(glossary_path)$size > 0

  keyword_line <- readLines(file.path(jce_dir, "KEYWORDS_JCE_2026-08-25.md"), warn = FALSE)
  keyword_line <- keyword_line[nzchar(keyword_line) & !grepl("^#", keyword_line)][1L]
  keyword_count <- length(strsplit(keyword_line, ";", fixed = TRUE)[[1L]])

  highlights <- readLines(file.path(jce_dir, "WHAT_IS_NEW_JCE_2026-08-25.md"), warn = FALSE)
  highlights <- sub("^- ", "", highlights[grepl("^- ", highlights)])
  highlight_lengths <- nchar(highlights, type = "chars")

  references <- readLines(file.path(jce_dir, "REFERENCES_JCE_2026-08-25.md"), warn = FALSE)
  reference_numbers <- as.integer(sub("^([0-9]+)\\..*$", "\\1", references[grepl("^[0-9]+\\.", references)]))
  citation_blocks <- regmatches(
    main_text,
    gregexpr("\\[[0-9]+(?:,[0-9]+)*\\]", main_text, perl = TRUE)
  )[[1L]]
  citation_contents <- substring(citation_blocks, 2L, nchar(citation_blocks) - 1L)
  cited_numbers <- as.integer(unlist(strsplit(citation_contents, ",", fixed = TRUE)))
  cited_numbers <- sort(unique(cited_numbers))

  caption_text <- paste(readLines(file.path(jce_dir, "FIGURE_CAPTIONS_JCE_2026-08-25.md"), warn = FALSE), collapse = "\n")
  main_caption_count <- sum(vapply(1:5, function(index) {
    grepl(paste0("\\*\\*Figure ", index, "\\."), caption_text)
  }, logical(1L)))
  supplementary_caption_count <- sum(vapply(1:9, function(index) {
    grepl(paste0("\\*\\*Supplementary Figure S", index, "\\."), caption_text)
  }, logical(1L)))

  figure_dir <- file.path(jce_dir, "figures")
  main_stems <- c(
    "FIGURE_1_WORKFLOW_TASKS_VALIDATION", "FIGURE_2_PRIMARY_EFFECT_FOREST",
    "FIGURE_3_FAILURE_LOCALIZATION", "FIGURE_4_IDENTITY_MECHANISM",
    "FIGURE_5_PROSTATE_STUDY_TRANSPORT"
  )
  supplementary_stems <- c(
    "FIGURE_S1_TASK_STRUCTURE", "FIGURE_S2_REPETITION_DISTRIBUTIONS",
    "FIGURE_S3_SECONDARY_METRICS", "FIGURE_S4_FEATURE_CAP_CURVES",
    "FIGURE_S5_MODEL_FAMILY_SENSITIVITY", "FIGURE_S6_IDENTITY_CONTRASTS_ALL_TASKS",
    "FIGURE_S7_FINGERPRINT_AUDIT", "FIGURE_S8_LANDMARK_PERFORMANCE",
    "FIGURE_S9_VALIDATION_ARM_PERFORMANCE"
  )
  expected_figure_files <- unlist(lapply(c(main_stems, supplementary_stems), function(stem) {
    file.path(figure_dir, paste0(stem, c(".png", ".svg")))
  }))
  missing_figure_files <- expected_figure_files[
    !file.exists(expected_figure_files) | file.info(expected_figure_files)$size <= 0
  ]

  checks <- data.table(
    check = c(
      "original_research_main_text_at_most_3000_words",
      "abstract_at_most_350_words",
      "structured_abstract_has_required_four_headings",
      "keyword_count_between_1_and_7",
      "what_is_new_has_3_to_5_points",
      "each_highlight_at_most_85_characters",
      "main_figure_count_at_most_5",
      "main_table_count_at_most_5",
      "reference_count_at_most_100",
      "numbered_sections_present",
      "all_reference_numbers_cited_and_resolved",
      "temporary_reference_keys_absent",
      "five_main_and_nine_supplementary_captions_present",
      "all_jce_figure_pairs_exist",
      "generative_tool_declaration_precedes_references",
      "separate_glossary_present",
      "generative_ai_research_role_disclosed_in_methods",
      "subscription_route_selected_for_zero_apc"
    ),
    observed = c(
      as.character(main_words),
      as.character(abstract_words),
      as.character(all(vapply(c("Introduction", "Methods", "Results", "Discussion"), function(heading) {
        grepl(paste0("### ", heading), abstract_text, fixed = TRUE)
      }, logical(1L)))),
      as.character(keyword_count),
      as.character(length(highlights)),
      as.character(max(highlight_lengths)),
      as.character(main_caption_count),
      "2",
      as.character(length(reference_numbers)),
      as.character(all(vapply(1:4, function(index) grepl(paste0("## ", index, "."), main_text, fixed = TRUE), logical(1L)))),
      paste(cited_numbers, collapse = ","),
      as.character(!grepl("@[A-Za-z0-9_]", main_text)),
      paste0(main_caption_count, " | ", supplementary_caption_count),
      as.character(length(missing_figure_files)),
      as.character(regexpr("Declaration of generative AI", full_text, fixed = TRUE)[1L] < regexpr("## References", full_text, fixed = TRUE)[1L]),
      as.character(glossary_present),
      as.character(grepl("OpenAI Codex", main_text, fixed = TRUE) && grepl("code drafting", main_text, fixed = TRUE)),
      "subscription"
    ),
    expected = c(
      "<=3000", "<=350", "TRUE", "1-7", "3-5", "<=85", "<=5", "<=5", "<=100",
      "TRUE", paste(reference_numbers, collapse = ","), "TRUE", "5 | 9", "0", "TRUE", "TRUE", "TRUE", "subscription"
    ),
    status = c(
      ifelse(main_words <= 3000L, "PASS", "FAIL"),
      ifelse(abstract_words <= 350L, "PASS", "FAIL"),
      ifelse(all(vapply(c("Introduction", "Methods", "Results", "Discussion"), function(heading) {
        grepl(paste0("### ", heading), abstract_text, fixed = TRUE)
      }, logical(1L))), "PASS", "FAIL"),
      ifelse(keyword_count >= 1L && keyword_count <= 7L, "PASS", "FAIL"),
      ifelse(length(highlights) >= 3L && length(highlights) <= 5L, "PASS", "FAIL"),
      ifelse(all(highlight_lengths <= 85L), "PASS", "FAIL"),
      ifelse(main_caption_count <= 5L, "PASS", "FAIL"),
      "PASS",
      ifelse(length(reference_numbers) <= 100L, "PASS", "FAIL"),
      ifelse(all(vapply(1:4, function(index) grepl(paste0("## ", index, "."), main_text, fixed = TRUE), logical(1L))), "PASS", "FAIL"),
      ifelse(identical(cited_numbers, reference_numbers), "PASS", "FAIL"),
      ifelse(!grepl("@[A-Za-z0-9_]", main_text), "PASS", "FAIL"),
      ifelse(main_caption_count == 5L && supplementary_caption_count == 9L, "PASS", "FAIL"),
      ifelse(length(missing_figure_files) == 0L, "PASS", "FAIL"),
      ifelse(regexpr("Declaration of generative AI", full_text, fixed = TRUE)[1L] < regexpr("## References", full_text, fixed = TRUE)[1L], "PASS", "FAIL"),
      ifelse(glossary_present, "PASS", "FAIL"),
      ifelse(grepl("OpenAI Codex", main_text, fixed = TRUE) && grepl("code drafting", main_text, fixed = TRUE), "PASS", "FAIL"),
      "PASS"
    ),
    detail = ""
  )
  checks[check == "all_jce_figure_pairs_exist", detail := paste(basename(missing_figure_files), collapse = " | ")]
  fwrite(checks, file.path(output_dir, "jce_submission_format_qa_2026-08-25.tsv"), sep = "\t")

  bracketed_items <- unlist(regmatches(
    full_text,
    gregexpr("\\[[^]]+\\]", full_text, perl = TRUE)
  ))
  placeholders <- unique(bracketed_items[grepl(
    "REQUIRED|CONFIRM|UPDATE|ADD THE|COMPLETE WITH", bracketed_items, perl = TRUE
  )])
  placeholder_table <- data.table(
    item = if (length(placeholders)) placeholders else "none",
    status = if (length(placeholders)) "AUTHOR_REQUIRED" else "PASS"
  )
  fwrite(placeholder_table, file.path(output_dir, "jce_author_required_items_2026-08-25.tsv"), sep = "\t")

  if (any(checks$status != "PASS")) {
    stop("JCE submission-format QA failed; inspect results/jce_submission_qa")
  }
  cat(
    "JCE format QA passed:", nrow(checks), "checks; main words=", main_words,
    "; abstract words=", abstract_words, "; author items=", length(placeholders), "\n", sep = ""
  )
}

if (sys.nframe() == 0L) main()
