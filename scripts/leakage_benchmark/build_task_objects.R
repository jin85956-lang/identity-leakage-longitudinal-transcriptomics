#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(data.table)
  library(readxl)
})

normalize_key <- function(value) {
  tolower(gsub("[^[:alnum:]]", "", trimws(as.character(value))))
}

resolve_columns <- function(available, requested, context) {
  available <- trimws(as.character(available))
  requested <- trimws(as.character(requested))
  exact <- match(requested, available)
  unresolved <- which(is.na(exact))
  if (length(unresolved)) {
    available_key <- normalize_key(available)
    requested_key <- normalize_key(requested[unresolved])
    for (index in seq_along(unresolved)) {
      hits <- which(available_key == requested_key[index])
      if (length(hits) == 1L) exact[unresolved[index]] <- hits
    }
  }
  unresolved <- which(is.na(exact))
  if (length(unresolved) && grepl("GSE200306_normalized_Glom", context, fixed = TRUE)) {
    # The deposited glomerular matrix omits the compartment G in a subset of
    # title-derived codes (for example X02AG_5 -> X02A_5).
    compartment_key <- function(value) sub("([ab])g", "\\1", normalize_key(value), perl = TRUE)
    available_key <- compartment_key(available)
    requested_key <- compartment_key(requested[unresolved])
    for (index in seq_along(unresolved)) {
      hits <- which(available_key == requested_key[index])
      if (length(hits) == 1L) exact[unresolved[index]] <- hits
    }
  }
  unresolved <- which(is.na(exact))
  if (length(unresolved) && grepl("GSE200306_normalized_TI", context, fixed = TRUE)) {
    # The tubulointerstitial file similarly omits T after the A/B aliquot
    # marker for a subset of batches.
    compartment_key <- function(value) sub("([ab])t", "\\1", normalize_key(value), perl = TRUE)
    available_key <- compartment_key(available)
    requested_key <- compartment_key(requested[unresolved])
    for (index in seq_along(unresolved)) {
      hits <- which(available_key == requested_key[index])
      if (length(hits) == 1L) exact[unresolved[index]] <- hits
    }
  }
  if (anyNA(exact)) {
    stop(context, ": unresolved matrix columns: ", paste(requested[is.na(exact)], collapse = " | "))
  }
  if (anyDuplicated(exact)) stop(context, ": multiple manifest rows resolve to one matrix column")
  exact
}

parse_delimited_header <- function(path, separator = "\t", series_matrix = FALSE) {
  connection <- gzfile(path, open = "rt")
  on.exit(close(connection), add = TRUE)
  if (series_matrix) {
    repeat {
      line <- readLines(connection, n = 1L, warn = FALSE)
      if (!length(line)) stop("series matrix marker not found: ", path)
      if (identical(line, "!series_matrix_table_begin")) break
    }
  }
  line <- readLines(connection, n = 1L, warn = FALSE)
  if (!length(line)) stop("matrix header not found: ", path)
  values <- strsplit(line, separator, fixed = TRUE)[[1L]]
  gsub('^"|"$', "", values)
}

collapse_features <- function(feature_by_sample, feature_id) {
  feature_id <- trimws(as.character(feature_id))
  keep <- !is.na(feature_id) & feature_id != "" & feature_id != "---"
  feature_by_sample <- feature_by_sample[keep, , drop = FALSE]
  feature_id <- feature_id[keep]
  if (anyDuplicated(feature_id)) {
    work <- as.data.table(feature_by_sample)
    work[, feature_id__ := feature_id]
    sample_columns <- setdiff(names(work), "feature_id__")
    work <- work[, lapply(.SD, function(value) mean(as.numeric(value), na.rm = TRUE)), by = feature_id__, .SDcols = sample_columns]
    feature_id <- work$feature_id__
    feature_by_sample <- as.matrix(work[, ..sample_columns])
  }
  storage.mode(feature_by_sample) <- "double"
  rownames(feature_by_sample) <- make.unique(feature_id)
  feature_by_sample
}

to_sample_by_feature <- function(feature_by_sample, sample_ids) {
  output <- t(feature_by_sample)
  rownames(output) <- sample_ids
  storage.mode(output) <- "double"
  output
}

read_geo_series <- function(path, manifest, feature_map = NULL) {
  header <- parse_delimited_header(path, "\t", series_matrix = TRUE)
  sample_positions <- resolve_columns(header, manifest$matrix_column, basename(path))
  selected <- c(1L, sample_positions)
  # Present only the tabular body to fread. Using fread(skip = marker) would
  # treat the marker itself as a one-column header.
  command <- paste(
    "gzip -dc", shQuote(path),
    "| awk 'f && !/^!series_matrix_table_end/{print} /^!series_matrix_table_begin/{f=1}'"
  )
  table <- fread(
    cmd = command,
    sep = "\t",
    header = TRUE,
    select = selected,
    quote = "",
    fill = TRUE,
    check.names = FALSE,
    showProgress = FALSE
  )
  feature_id <- gsub('^"|"$', "", as.character(table[[1L]]))
  keep <- feature_id != "!series_matrix_table_end" & !is.na(feature_id)
  feature_id <- feature_id[keep]
  values <- as.matrix(table[keep, -1L, with = FALSE])
  storage.mode(values) <- "double"
  if (!is.null(feature_map)) {
    mapped <- unname(feature_map[feature_id])
    feature_id <- sub("\\s*///.*$", "", mapped)
  }
  values <- collapse_features(values, feature_id)
  to_sample_by_feature(values, manifest$sample_id)
}

read_supplement <- function(path, manifest, feature_column, separator = "\t") {
  header <- parse_delimited_header(path, separator, series_matrix = FALSE)
  feature_position <- if (is.numeric(feature_column)) as.integer(feature_column) else resolve_columns(header, feature_column, basename(path))
  sample_positions <- resolve_columns(header, manifest$matrix_column, basename(path))
  selected <- c(feature_position, sample_positions)
  command <- paste("gzip -dc", shQuote(path))
  table <- fread(
    cmd = command,
    sep = separator,
    header = TRUE,
    select = selected,
    quote = "\"",
    check.names = FALSE,
    showProgress = FALSE
  )
  feature_id <- as.character(table[[1L]])
  values <- as.matrix(table[, -1L, with = FALSE])
  storage.mode(values) <- "double"
  values <- collapse_features(values, feature_id)
  to_sample_by_feature(values, manifest$sample_id)
}

read_prostate_xlsx <- function(path, manifest) {
  header <- names(read_excel(path, sheet = "RawData_withAnnotations", n_max = 0L, .name_repair = "minimal"))
  symbol_position <- resolve_columns(header, "Symbol", basename(path))
  sample_positions <- resolve_columns(header, manifest$matrix_column, basename(path))
  column_types <- rep("skip", length(header))
  column_types[symbol_position] <- "text"
  column_types[sample_positions] <- "numeric"
  raw <- read_excel(
    path,
    sheet = "RawData_withAnnotations",
    col_types = column_types,
    na = c("", "NA"),
    .name_repair = "minimal"
  )
  feature_id <- as.character(raw[[1L]])
  values <- as.matrix(raw[, -1L, drop = FALSE])
  storage.mode(values) <- "double"
  values <- collapse_features(values, feature_id)
  to_sample_by_feature(values, manifest$sample_id)
}

log2_cpm <- function(x) {
  library_size <- rowSums(x, na.rm = TRUE)
  if (any(library_size <= 0)) stop("non-positive library size in count matrix")
  log2(sweep(x + 0.5, 1L, library_size + 1, "/") * 1e6)
}

log2_intensity <- function(x) {
  if (any(x < 0, na.rm = TRUE)) stop("negative value in linear-intensity matrix")
  log2(x + 1)
}

load_gpl10558_map <- function(path) {
  annotation <- fread(
    cmd = paste("gzip -dc", shQuote(path)),
    sep = "\t",
    skip = "ID\t",
    header = TRUE,
    quote = "\"",
    fill = TRUE,
    check.names = FALSE,
    showProgress = FALSE
  )
  id_column <- if ("ID" %in% names(annotation)) "ID" else names(annotation)[1L]
  symbol_column <- if ("Gene symbol" %in% names(annotation)) "Gene symbol" else stop("Gene symbol column absent from GPL10558 annotation")
  mapping <- as.character(annotation[[symbol_column]])
  names(mapping) <- as.character(annotation[[id_column]])
  mapping[!duplicated(names(mapping))]
}

combine_feature_intersection <- function(objects) {
  common <- Reduce(intersect, lapply(objects, colnames))
  if (length(common) < 2L) stop("fewer than two harmonized features remain")
  common <- sort(common)
  do.call(rbind, lapply(objects, function(object) object[, common, drop = FALSE]))
}

build_one_task <- function(task_id, project_dir) {
  manifest_path <- file.path(project_dir, "results", "task_manifests_locked", paste0(task_id, "_manifest_locked_2026-08-22.tsv"))
  manifest <- fread(manifest_path, colClasses = list(character = c("sample_id", "sample_accession", "participant_id", "biological_sample_id", "matrix_column")))
  manifest[, outcome := as.numeric(outcome)]
  manifest[, landmark := as.logical(landmark)]
  manifest[, include_primary := as.logical(include_primary)]
  data_dir <- file.path(project_dir, "data", "processed_matrices")

  read_series_groups <- function(feature_map = NULL) {
    groups <- split(manifest, manifest$matrix_file)
    objects <- lapply(names(groups), function(filename) read_geo_series(file.path(data_dir, filename), groups[[filename]], feature_map))
    names(objects) <- names(groups)
    if (length(objects) == 1L) objects[[1L]] else combine_feature_intersection(objects)
  }

  x <- switch(
    task_id,
    "LB-TASK-01" = read_series_groups(),
    "LB-TASK-02" = read_series_groups(),
    "LB-TASK-03" = read_series_groups(),
    "LB-TASK-04" = {
      groups <- split(manifest, manifest$matrix_file)
      objects <- lapply(names(groups), function(filename) read_supplement(file.path(data_dir, filename), groups[[filename]], "Name"))
      combine_feature_intersection(objects)
    },
    "LB-TASK-05" = read_supplement(file.path(data_dir, unique(manifest$matrix_file)), manifest, "ID_REF"),
    "LB-TASK-06" = log2_cpm(read_supplement(file.path(data_dir, unique(manifest$matrix_file)), manifest, 1L, separator = ",")),
    "LB-TASK-07" = read_series_groups(),
    "LB-TASK-08" = {
      mapping <- load_gpl10558_map(file.path(data_dir, "GPL10558.annot.gz"))
      cohort_a <- manifest[study_id == "GSE316750"]
      cohort_b <- manifest[study_id == "GSE70768"]
      x_a <- log2_cpm(read_prostate_xlsx(file.path(data_dir, unique(cohort_a$matrix_file)), cohort_a))
      x_b <- read_geo_series(file.path(data_dir, unique(cohort_b$matrix_file)), cohort_b, mapping)
      combine_feature_intersection(list(x_a, x_b))
    },
    "LB-TASK-09" = log2_cpm(read_supplement(file.path(data_dir, unique(manifest$matrix_file)), manifest, "symbol", separator = ",")),
    "LB-TASK-10" = log2_intensity(read_supplement(file.path(data_dir, unique(manifest$matrix_file)), manifest, "ID_REF")),
    "LB-TASK-11" = read_series_groups(),
    "LB-TASK-12" = read_series_groups(),
    stop("unsupported task: ", task_id)
  )

  manifest_order <- match(rownames(x), manifest$sample_id)
  if (anyNA(manifest_order)) stop(task_id, ": expression sample absent from manifest")
  manifest <- manifest[manifest_order]
  if (!identical(rownames(x), manifest$sample_id)) stop(task_id, ": expression/manifest order mismatch")
  if (any(!is.finite(manifest$outcome))) stop(task_id, ": non-finite outcomes")
  if (anyDuplicated(colnames(x))) stop(task_id, ": duplicated final feature IDs")

  list(
    task_id = task_id,
    outcome_type = if (task_id %in% c("LB-TASK-11", "LB-TASK-12")) "continuous" else "binary",
    x = x,
    manifest = as.data.frame(manifest),
    study_held_out_allowed = identical(task_id, "LB-TASK-08"),
    build_lock_date = "2026-08-22",
    build_date = "2026-08-23",
    transformation = if (task_id %in% c("LB-TASK-06", "LB-TASK-08", "LB-TASK-09")) {
      "repository matrix; count components transformed by sample-wise log2 CPM"
    } else if (task_id == "LB-TASK-10") {
      "repository-supplied normalized linear intensities transformed by log2(x+1)"
    } else {
      "repository-supplied normalized values retained"
    }
  )
}

write_qc <- function(task, path) {
  manifest <- as.data.table(task$manifest)
  outcome_by_participant <- unique(manifest[, .(participant_id, outcome)])
  qc <- data.table(
    task_id = task$task_id,
    analysis_rows = nrow(task$x),
    participants = uniqueN(manifest$participant_id),
    landmark_rows = sum(manifest$landmark),
    features = ncol(task$x),
    finite_fraction = mean(is.finite(task$x)),
    minimum = min(task$x, na.rm = TRUE),
    median = median(task$x, na.rm = TRUE),
    maximum = max(task$x, na.rm = TRUE),
    outcome_minimum = min(outcome_by_participant$outcome),
    outcome_maximum = max(outcome_by_participant$outcome),
    status = "PASS"
  )
  fwrite(qc, path, sep = "\t")
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) < 1L) stop("Usage: build_task_objects.R PROJECT_DIR [TASK_ID ...]")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  task_ids <- if (length(arguments) > 1L) arguments[-1L] else sprintf("LB-TASK-%02d", 1:12)
  output_dir <- file.path(project_dir, "data", "task_objects")
  qc_dir <- file.path(project_dir, "results", "task_object_qc")
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(qc_dir, recursive = TRUE, showWarnings = FALSE)
  for (task_id in task_ids) {
    message("Building ", task_id)
    task <- build_one_task(task_id, project_dir)
    output_path <- file.path(output_dir, paste0(task_id, "_task.rds"))
    saveRDS(task, output_path, compress = "xz")
    write_qc(task, file.path(qc_dir, paste0(task_id, "_task_object_qc.tsv")))
    message(task_id, ": rows=", nrow(task$x), "; participants=", length(unique(task$manifest$participant_id)), "; features=", ncol(task$x))
    rm(task)
    invisible(gc())
  }
}

if (sys.nframe() == 0L) main()
