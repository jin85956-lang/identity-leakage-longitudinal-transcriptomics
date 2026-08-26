#!/usr/bin/env Rscript

suppressPackageStartupMessages({
  library(data.table)
  library(ggplot2)
  library(patchwork)
  library(ggrepel)
  library(scales)
})

COLORS <- c(
  row = "#D55E00",
  participant = "#0072B2",
  landmark = "#009E73",
  heldout = "#CC79A7",
  preprocessing = "#7F7F7F",
  split = "#E69F00",
  binary = "#0072B2",
  continuous = "#009E73"
)

TASK_LABELS <- c(
  "LB-TASK-01" = "Crohn disease",
  "LB-TASK-02" = "Ulcerative colitis",
  "LB-TASK-03" = "Asthma",
  "LB-TASK-04" = "Lupus nephritis",
  "LB-TASK-05" = "Typhoid challenge",
  "LB-TASK-06" = "Melanoma",
  "LB-TASK-07" = "Multiple sclerosis",
  "LB-TASK-08" = "Prostate cancer",
  "LB-TASK-09" = "Tuberculosis",
  "LB-TASK-10" = "Ovarian cancer",
  "LB-TASK-11" = "Atopic dermatitis",
  "LB-TASK-12" = "Influenza response"
)

theme_manuscript <- function(base_size = 9) {
  theme_classic(base_size = base_size, base_family = "sans") +
    theme(
      text = element_text(color = "black"),
      axis.text = element_text(color = "black"),
      strip.background = element_rect(fill = "white", color = "black", linewidth = 0.4),
      strip.text = element_text(face = "bold"),
      legend.title = element_text(face = "bold"),
      plot.title = element_text(face = "bold", size = base_size + 1),
      plot.subtitle = element_text(size = base_size),
      plot.tag = element_text(face = "bold", size = base_size + 2),
      plot.margin = margin(6, 8, 6, 8)
    )
}

save_figure <- function(plot, output_dir, stem, width, height) {
  svg_path <- file.path(output_dir, paste0(stem, ".svg"))
  png_path <- file.path(output_dir, paste0(stem, ".png"))
  grDevices::svg(svg_path, width = width, height = height, bg = "white", family = "sans", pointsize = 9)
  print(plot)
  grDevices::dev.off()
  ggsave(
    png_path, plot = plot, width = width, height = height, units = "in",
    dpi = 320, device = ragg::agg_png, background = "white"
  )
}

task_factor <- function(task_id, order_ids = names(TASK_LABELS)) {
  factor(unname(TASK_LABELS[task_id]), levels = rev(unname(TASK_LABELS[order_ids])))
}

main <- function() {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) stop("Usage: make_manuscript_figures.R PROJECT_DIR")
  project_dir <- normalizePath(arguments[1L], mustWork = TRUE)
  output_dir <- file.path(project_dir, "manuscript", "figures")
  source_dir <- file.path(output_dir, "source_data")
  dir.create(source_dir, recursive = TRUE, showWarnings = FALSE)

  facts <- fread(file.path(
    project_dir, "manuscript", "facts",
    "locked_task_characteristics_and_primary_effects.tsv"
  ))
  facts[, task := unname(TASK_LABELS[task_id])]
  facts[, metric := ifelse(outcome_type == "binary", "AUROC", "R2")]
  facts[, rows_per_participant := included_rows / participants]

  # Figure 1: result-blind workflow, task composition, and validation boundaries.
  workflow <- data.table(
    x = 1:5,
    label = c(
      "Repository\nsampling frame",
      "Metadata-only\neligibility",
      "12 locked\ntasks",
      "Expression\nanalysis",
      "All tasks\nretained"
    )
  )
  p1a <- ggplot(workflow, aes(x, 1)) +
    geom_tile(width = 0.78, height = 0.58, fill = "#E8F1F8", color = "#333333", linewidth = 0.5) +
    geom_segment(
      data = workflow[x < 5],
      aes(x = x + 0.41, xend = x + 0.59, y = 1, yend = 1),
      inherit.aes = FALSE,
      arrow = arrow(length = unit(0.10, "inches")), linewidth = 0.5
    ) +
    geom_text(aes(label = label), size = 3.0, lineheight = 0.95) +
    annotate(
      "text", x = 2.5, y = 0.56,
      label = "No expression-based performance used for task selection",
      size = 2.7, fontface = "italic"
    ) +
    coord_cartesian(xlim = c(0.5, 5.5), ylim = c(0.4, 1.35), clip = "off") +
    labs(title = "Result-blind benchmark construction") +
    theme_void(base_family = "sans", base_size = 9) +
    theme(plot.title = element_text(face = "bold", size = 10), plot.margin = margin(6, 8, 6, 8))

  p1b_data <- copy(facts)
  p1b_data[, task_axis := factor(task, levels = rev(task[order(participants)]))]
  p1b <- ggplot(p1b_data, aes(participants, task_axis)) +
    geom_point(aes(size = rows_per_participant, color = outcome_type), alpha = 0.9) +
    scale_x_log10(breaks = c(30, 50, 100, 200, 500), labels = label_number()) +
    scale_size_continuous(range = c(2.5, 7), name = "Rows per participant") +
    scale_color_manual(
      values = c(binary = COLORS[["binary"]], continuous = COLORS[["continuous"]]),
      labels = c(binary = "Binary", continuous = "Continuous"), name = "Outcome"
    ) +
    labs(title = "Twelve locked clinical tasks", x = "Participants (log scale)", y = NULL) +
    theme_manuscript() +
    theme(legend.position = "bottom")

  boundaries <- data.table(
    boundary = factor(
      c("Row-nested", "Participant-nested", "Deployment landmark", "Study held out"),
      levels = rev(c("Row-nested", "Participant-nested", "Deployment landmark", "Study held out"))
    ),
    description = c(
      "Rows split; preprocessing fitted in training folds",
      "All specimens from one participant kept together",
      "One prespecified deployment-time specimen",
      "Independent study receives no target labels"
    ),
    x = 1
  )
  boundary_colors <- c(
    "Row-nested" = COLORS[["row"]],
    "Participant-nested" = COLORS[["participant"]],
    "Deployment landmark" = COLORS[["landmark"]],
    "Study held out" = COLORS[["heldout"]]
  )
  p1c <- ggplot(boundaries, aes(x, boundary)) +
    geom_point(aes(color = boundary), size = 4) +
    geom_text(aes(x = 1.08, label = description), hjust = 0, size = 2.8) +
    scale_color_manual(values = boundary_colors, guide = "none") +
    coord_cartesian(xlim = c(0.96, 1.80), clip = "off") +
    labs(title = "Validation boundaries", x = NULL, y = NULL) +
    theme_manuscript() +
    theme(axis.text.x = element_blank(), axis.ticks.x = element_blank())

  fig1 <- p1a / (p1b | p1c) +
    plot_layout(heights = c(0.55, 1.45), widths = c(1.05, 1)) +
    plot_annotation(tag_levels = "A")
  save_figure(fig1, output_dir, "FIGURE_1_WORKFLOW_TASKS_VALIDATION", 10.5, 7.4)
  fwrite(facts[, .(
    task_id, task, outcome_type, participants, included_rows, rows_per_participant
  )], file.path(source_dir, "FIGURE_1_SOURCE_DATA.tsv"), sep = "\t")

  # Figure 2: task-level primary optimism with participant-bootstrap intervals.
  binary_order <- facts[outcome_type == "binary"][order(apparent_optimism)]$task_id
  continuous_order <- facts[outcome_type == "continuous"][order(apparent_optimism)]$task_id
  make_forest <- function(data, title, x_label, order_ids) {
    data <- copy(data)
    data[, task_axis := task_factor(task_id, order_ids)]
    ggplot(data, aes(apparent_optimism, task_axis)) +
      geom_vline(xintercept = 0, linetype = "dashed", color = "#555555", linewidth = 0.45) +
      geom_errorbar(
        aes(xmin = apparent_optimism_ci_low, xmax = apparent_optimism_ci_high),
        width = 0.15, orientation = "y", color = "#333333", linewidth = 0.55
      ) +
      geom_point(size = 2.7, color = COLORS[["row"]]) +
      geom_text(
        aes(label = sprintf("%.3f", apparent_optimism)),
        hjust = -0.18, size = 2.7
      ) +
      scale_x_continuous(expand = expansion(mult = c(0.05, 0.16))) +
      labs(title = title, x = x_label, y = NULL) +
      theme_manuscript()
  }
  p2a <- make_forest(
    facts[outcome_type == "binary"], "Binary outcomes",
    "Apparent AUROC optimism (row-global − participant-nested)", binary_order
  )
  p2b <- make_forest(
    facts[outcome_type == "continuous"], "Continuous outcomes",
    "Apparent R2 optimism (row-global − participant-nested)", continuous_order
  )
  fig2 <- p2a / p2b + plot_layout(heights = c(2.4, 1)) + plot_annotation(tag_levels = "A")
  save_figure(fig2, output_dir, "FIGURE_2_PRIMARY_EFFECT_FOREST", 8.2, 8.0)
  fwrite(facts[, .(
    task_id, task, outcome_type, metric, apparent_optimism,
    apparent_optimism_ci_low, apparent_optimism_ci_high
  )], file.path(source_dir, "FIGURE_2_SOURCE_DATA.tsv"), sep = "\t")

  # Figure 3: localization to preprocessing versus the split-generating unit.
  decomposition <- melt(
    facts,
    id.vars = c("task_id", "task", "outcome_type", "metric"),
    measure.vars = c("preprocessing_component", "split_unit_component"),
    variable.name = "component", value.name = "optimism"
  )
  decomposition[, component := factor(
    component,
    levels = c("preprocessing_component", "split_unit_component"),
    labels = c("Global preprocessing", "Split-generating unit")
  )]
  decomposition[, task_axis := task_factor(task_id)]
  p3 <- ggplot(decomposition, aes(optimism, task_axis, color = component)) +
    geom_vline(xintercept = 0, linetype = "dashed", color = "#555555", linewidth = 0.45) +
    geom_line(aes(group = task_id), color = "#B5B5B5", linewidth = 0.45) +
    geom_point(size = 2.6) +
    facet_grid(metric ~ ., scales = "free", space = "free_y") +
    scale_color_manual(values = c(
      "Global preprocessing" = COLORS[["preprocessing"]],
      "Split-generating unit" = COLORS[["split"]]
    )) +
    labs(x = "Component of apparent optimism", y = NULL, color = NULL) +
    theme_manuscript() +
    theme(legend.position = "top")
  save_figure(p3, output_dir, "FIGURE_3_FAILURE_LOCALIZATION", 8.5, 7.4)
  fwrite(decomposition[, .(
    task_id, task, outcome_type, metric, component, optimism
  )], file.path(source_dir, "FIGURE_3_SOURCE_DATA.tsv"), sep = "\t")

  # Figure 4: complete arm-level comparison.
  arm_data <- melt(
    facts,
    id.vars = c("task_id", "task", "outcome_type", "metric"),
    measure.vars = c("row_global", "participant_nested", "landmark_participant"),
    variable.name = "arm", value.name = "performance"
  )
  arm_data[, arm := factor(
    arm,
    levels = c("row_global", "participant_nested", "landmark_participant"),
    labels = c("Row-global", "Participant-nested", "Deployment landmark")
  )]
  arm_data[, task_axis := task_factor(task_id)]
  p4 <- ggplot(arm_data, aes(performance, task_axis, color = arm, shape = arm)) +
    geom_line(aes(group = task_id), color = "#C0C0C0", linewidth = 0.45) +
    geom_point(size = 2.5) +
    facet_grid(metric ~ ., scales = "free", space = "free_y") +
    scale_color_manual(values = c(
      "Row-global" = COLORS[["row"]],
      "Participant-nested" = COLORS[["participant"]],
      "Deployment landmark" = COLORS[["landmark"]]
    )) +
    scale_shape_manual(values = c(16, 17, 15)) +
    labs(x = "Participant-level performance", y = NULL, color = NULL, shape = NULL) +
    theme_manuscript() +
    theme(legend.position = "top")
  save_figure(p4, output_dir, "FIGURE_4_VALIDATION_ARM_PERFORMANCE", 8.5, 7.5)
  fwrite(arm_data[, .(
    task_id, task, outcome_type, metric, arm, performance
  )], file.path(source_dir, "FIGURE_4_SOURCE_DATA.tsv"), sep = "\t")

  # Figure 5: identity mechanism with true and arbitrary participant labels.
  true_knn <- fread(file.path(
    project_dir, "results", "identity_knn_diagnostic_20x",
    "identity_knn_diagnostic_summary.tsv"
  ))
  perm_knn <- fread(file.path(
    project_dir, "results", "identity_knn_participant_label_permutation_100x",
    "participant_label_permutation_summary.tsv"
  ))
  true_knn[, task := unname(TASK_LABELS[task_id])]
  perm_knn[, task := unname(TASK_LABELS[task_id])]
  binary_ids <- facts[outcome_type == "binary"][order(apparent_optimism)]$task_id

  slope_panel <- function(data, row_column, participant_column, title) {
    long <- melt(
      data[outcome_type == "binary"],
      id.vars = c("task_id", "task"),
      measure.vars = c(row_column, participant_column),
      variable.name = "arm", value.name = "auroc"
    )
    long[, arm := factor(
      arm, levels = c(row_column, participant_column),
      labels = c("Row-wise", "Participant-grouped")
    )]
    long[, task_axis := task_factor(task_id, binary_ids)]
    plot <- ggplot(long, aes(auroc, task_axis, color = arm)) +
      geom_line(aes(group = task_id), color = "#B5B5B5", linewidth = 0.45) +
      geom_point(size = 2.4) +
      geom_vline(xintercept = 0.5, linetype = "dotted", color = "#555555") +
      scale_color_manual(values = c(
        "Row-wise" = COLORS[["row"]], "Participant-grouped" = COLORS[["participant"]]
      )) +
      coord_cartesian(xlim = c(0.25, 1.02)) +
      labs(title = title, x = "AUROC", y = NULL, color = NULL) +
      theme_manuscript() +
      theme(legend.position = "bottom")
    list(plot = plot, data = long)
  }
  true_panel <- slope_panel(true_knn, "row_knn", "participant_knn", "True participant outcomes")
  perm_panel <- slope_panel(
    perm_knn, "row_knn_permuted", "participant_knn_permuted",
    "Arbitrary participant labels"
  )
  scatter <- perm_knn[outcome_type == "binary", .(
    task_id, task,
    same_participant_fraction = row_test_nearest_training_same_participant_fraction,
    arbitrary_label_optimism = apparent_optimism
  )]
  scatter[, plot_label := c(
    "Asthma", "Crohn", "Lupus", "Melanoma", "MS",
    "Ovarian", "Prostate", "TB", "Typhoid", "UC"
  )[match(task_id, c(
    "LB-TASK-03", "LB-TASK-01", "LB-TASK-04", "LB-TASK-06", "LB-TASK-07",
    "LB-TASK-10", "LB-TASK-08", "LB-TASK-09", "LB-TASK-05", "LB-TASK-02"
  ))]]
  p5c <- ggplot(scatter, aes(same_participant_fraction, arbitrary_label_optimism)) +
    geom_hline(yintercept = 0, linetype = "dashed", color = "#555555", linewidth = 0.45) +
    geom_point(size = 2.7, color = COLORS[["split"]]) +
    geom_text_repel(
      aes(label = plot_label), size = 2.5, seed = 20260824,
      max.overlaps = Inf, box.padding = 0.25, point.padding = 0.15,
      min.segment.length = 0.1
    ) +
    scale_x_continuous(
      labels = label_number(accuracy = 0.1),
      limits = c(-0.04, 1.05),
      expand = expansion(mult = c(0.01, 0.03))
    ) +
    labs(
      title = "Identity structure and arbitrary-label optimism",
      subtitle = "Spearman rho = 0.976; permutation p = 0.000040",
      x = "Same-participant eligible-neighbor fraction",
      y = "Row-wise − participant-grouped AUROC"
    ) +
    theme_manuscript()
  fig5 <- (true_panel$plot | perm_panel$plot | p5c) +
    plot_layout(widths = c(1, 1, 1.55)) +
    plot_annotation(tag_levels = "A")
  save_figure(fig5, output_dir, "FIGURE_5_IDENTITY_MECHANISM", 15.5, 6.2)
  fwrite(
    rbindlist(list(
      true_panel$data[, analysis := "true_outcome"],
      perm_panel$data[, analysis := "participant_label_permutation"]
    ), fill = TRUE),
    file.path(source_dir, "FIGURE_5_AB_SOURCE_DATA.tsv"), sep = "\t"
  )
  fwrite(scatter, file.path(source_dir, "FIGURE_5_C_SOURCE_DATA.tsv"), sep = "\t")

  # Figure 6: internal evaluation versus independent-study transport.
  prostate_metrics <- fread(file.path(
    project_dir, "results", "formal_benchmark_20x", "LB-TASK-08",
    "metrics_by_repetition.tsv"
  ))
  prostate_metrics <- prostate_metrics[arm %in% c(
    "ROW_GLOBAL", "ROW_NESTED", "PARTICIPANT_NESTED",
    "LANDMARK_PARTICIPANT", "STUDY_HELD_OUT"
  )]
  prostate_metrics[, arm_label := factor(
    arm,
    levels = c(
      "ROW_GLOBAL", "ROW_NESTED", "PARTICIPANT_NESTED",
      "LANDMARK_PARTICIPANT", "STUDY_HELD_OUT"
    ),
    labels = c(
      "Row-global", "Row-nested", "Participant-nested",
      "Deployment landmark", "Study held out"
    )
  )]
  prostate_colors <- c(
    "Row-global" = COLORS[["row"]],
    "Row-nested" = "#E69F00",
    "Participant-nested" = COLORS[["participant"]],
    "Deployment landmark" = COLORS[["landmark"]],
    "Study held out" = COLORS[["heldout"]]
  )
  p6 <- ggplot(prostate_metrics, aes(arm_label, auroc, color = arm_label)) +
    geom_boxplot(width = 0.55, outlier.shape = NA, linewidth = 0.5, alpha = 0.12) +
    geom_jitter(width = 0.09, height = 0, size = 1.8, alpha = 0.75) +
    geom_hline(yintercept = 0.5, linetype = "dotted", color = "#555555") +
    annotate(
      "text", x = 5, y = 0.43, label = "Held-out calibration slope = -0.458",
      hjust = 1, size = 2.8
    ) +
    scale_color_manual(values = prostate_colors, guide = "none") +
    coord_cartesian(ylim = c(0.28, 0.72)) +
    labs(
      x = NULL, y = "Participant-level AUROC",
      title = "Low internal identity leakage did not prevent cross-study failure",
      subtitle = "Prostate cancer task"
    ) +
    theme_manuscript() +
    theme(axis.text.x = element_text(angle = 24, hjust = 1))
  save_figure(p6, output_dir, "FIGURE_6_PROSTATE_STUDY_TRANSPORT", 7.6, 5.2)
  fwrite(prostate_metrics, file.path(source_dir, "FIGURE_6_SOURCE_DATA.tsv"), sep = "\t")

  # Supplementary Figure S1: task size and repeated-row structure.
  s1_data <- facts[, .(
    task_id, task, outcome_type, participants, included_rows,
    rows_per_participant, negative_participants, positive_participants
  )]
  s1_data[, short_label := c(
    "Crohn", "UC", "Asthma", "Lupus", "Typhoid", "Melanoma",
    "MS", "Prostate", "TB", "Ovarian", "Dermatitis", "Influenza"
  )[match(task_id, names(TASK_LABELS))]]
  p_s1a <- ggplot(s1_data, aes(participants, included_rows, color = outcome_type)) +
    geom_abline(slope = 1, intercept = 0, linetype = "dotted", color = "#777777") +
    geom_point(size = 2.7) +
    geom_text_repel(aes(label = short_label), size = 2.5, seed = 20260824, max.overlaps = Inf) +
    scale_x_log10(labels = label_number()) +
    scale_y_log10(labels = label_number()) +
    scale_color_manual(values = c(
      binary = COLORS[["binary"]], continuous = COLORS[["continuous"]]
    )) +
    labs(title = "Repository rows versus participants", x = "Participants", y = "Included rows", color = "Outcome") +
    theme_manuscript() +
    theme(legend.position = "bottom")
  s1_data[, task_axis := factor(task, levels = task[order(rows_per_participant)])]
  p_s1b <- ggplot(s1_data, aes(rows_per_participant, task_axis, color = outcome_type)) +
    geom_segment(aes(x = 1, xend = rows_per_participant, yend = task_axis), color = "#C4C4C4") +
    geom_point(size = 2.7) +
    geom_vline(xintercept = 1, linetype = "dotted", color = "#777777") +
    scale_color_manual(values = c(
      binary = COLORS[["binary"]], continuous = COLORS[["continuous"]]
    ), guide = "none") +
    labs(title = "Repeated-row density", x = "Mean rows per participant", y = NULL) +
    theme_manuscript()
  fig_s1 <- (p_s1a | p_s1b) + plot_annotation(tag_levels = "A")
  save_figure(fig_s1, output_dir, "FIGURE_S1_TASK_STRUCTURE", 9.5, 5.2)
  fwrite(s1_data, file.path(source_dir, "FIGURE_S1_SOURCE_DATA.tsv"), sep = "\t")

  # Supplementary Figure S2: repetition distributions across the three main validation arms.
  all_metrics <- fread(file.path(
    project_dir, "results", "formal_benchmark_20x", "formal20_metrics_all.tsv"
  ))
  all_metrics <- merge(
    all_metrics,
    facts[, .(task_id, task, outcome_type, metric)],
    by = "task_id", all.x = TRUE
  )
  all_metrics <- all_metrics[arm %in% c(
    "ROW_GLOBAL", "PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT"
  )]
  all_metrics[, performance := ifelse(outcome_type == "binary", auroc, r2)]
  all_metrics[, arm_label := factor(
    arm,
    levels = c("ROW_GLOBAL", "PARTICIPANT_NESTED", "LANDMARK_PARTICIPANT"),
    labels = c("Row-global", "Participant", "Landmark")
  )]
  p_s2 <- ggplot(all_metrics, aes(arm_label, performance, color = arm_label)) +
    geom_boxplot(width = 0.58, outlier.shape = NA, linewidth = 0.45) +
    geom_jitter(width = 0.08, size = 0.7, alpha = 0.5) +
    facet_wrap(~task, scales = "free_y", ncol = 4) +
    scale_color_manual(values = c(
      "Row-global" = COLORS[["row"]],
      "Participant" = COLORS[["participant"]],
      "Landmark" = COLORS[["landmark"]]
    ), guide = "none") +
    labs(x = NULL, y = "Participant-level AUROC or R2") +
    theme_manuscript(base_size = 8) +
    theme(axis.text.x = element_text(angle = 32, hjust = 1, size = 6.5))
  save_figure(p_s2, output_dir, "FIGURE_S2_REPETITION_DISTRIBUTIONS", 11.5, 8.0)
  fwrite(all_metrics[, .(
    task_id, task, outcome_type, metric, repetition, arm = arm_label, performance
  )], file.path(source_dir, "FIGURE_S2_SOURCE_DATA.tsv"), sep = "\t")

  # Supplementary Figure S3: secondary binary performance metrics.
  metric_definitions <- data.table(
    measure = c("AUPRC", "Brier score", "Balanced accuracy", "Calibration slope error"),
    column = c("auprc", "brier", "balanced_accuracy", "calibration_slope")
  )
  secondary_list <- lapply(seq_len(nrow(metric_definitions)), function(index) {
    definition <- metric_definitions[index]
    values <- all_metrics[outcome_type == "binary" & arm %in% c(
      "ROW_GLOBAL", "PARTICIPANT_NESTED"
    ), .(
      task_id, task, repetition, arm,
      value = get(definition$column)
    )]
    wide <- dcast(values, task_id + task + repetition ~ arm, value.var = "value")
    if (definition$measure == "Brier score") {
      wide[, optimism := PARTICIPANT_NESTED - ROW_GLOBAL]
    } else if (definition$measure == "Calibration slope error") {
      wide[, optimism := abs(PARTICIPANT_NESTED - 1) - abs(ROW_GLOBAL - 1)]
    } else {
      wide[, optimism := ROW_GLOBAL - PARTICIPANT_NESTED]
    }
    wide[, measure := definition$measure]
    wide
  })
  secondary <- rbindlist(secondary_list, fill = TRUE)
  secondary_summary <- secondary[, .(
    median = median(optimism, na.rm = TRUE),
    q25 = quantile(optimism, 0.25, na.rm = TRUE),
    q75 = quantile(optimism, 0.75, na.rm = TRUE)
  ), by = .(task_id, task, measure)]
  secondary_summary[, task_axis := factor(task, levels = rev(unname(TASK_LABELS[1:10])))]
  p_s3 <- ggplot(secondary_summary, aes(median, task_axis)) +
    geom_vline(xintercept = 0, linetype = "dashed", color = "#555555") +
    geom_errorbar(
      aes(xmin = q25, xmax = q75),
      orientation = "y", width = 0.16, linewidth = 0.45, color = "#555555"
    ) +
    geom_point(size = 2.2, color = COLORS[["row"]]) +
    facet_wrap(~measure, scales = "free_x", ncol = 2) +
    labs(
      x = "Apparent row-wise optimism",
      y = NULL,
      subtitle = "Positive values favor the row-wise estimate; bars show repetition IQR"
    ) +
    theme_manuscript(base_size = 8)
  save_figure(p_s3, output_dir, "FIGURE_S3_SECONDARY_METRICS", 10.0, 7.2)
  fwrite(secondary, file.path(source_dir, "FIGURE_S3_SOURCE_DATA.tsv"), sep = "\t")

  # Supplementary Figure S4: feature-cap specification curves.
  cap_data <- fread(file.path(
    project_dir, "results", "feature_cap_sensitivity_5x",
    "feature_cap_task_estimates.tsv"
  ))
  cap_data[, task := unname(TASK_LABELS[task_id])]
  cap_summary <- cap_data[, .(
    split_unit_optimism = median(split_unit_optimism)
  ), by = .(outcome_type, feature_cap)]
  p_s4 <- ggplot(cap_data, aes(feature_cap, split_unit_optimism, group = task_id)) +
    geom_hline(yintercept = 0, linetype = "dashed", color = "#555555") +
    geom_line(color = "#B8B8B8", linewidth = 0.45) +
    geom_point(color = "#8C8C8C", size = 1.4) +
    geom_line(
      data = cap_summary,
      aes(x = feature_cap, y = split_unit_optimism, group = outcome_type),
      inherit.aes = FALSE,
      color = COLORS[["split"]], linewidth = 1.1
    ) +
    geom_point(
      data = cap_summary,
      aes(x = feature_cap, y = split_unit_optimism),
      inherit.aes = FALSE,
      color = COLORS[["split"]], size = 2.4
    ) +
    scale_x_log10(breaks = c(250, 500, 1000, 2000, 5000), labels = label_number()) +
    facet_wrap(~outcome_type, scales = "free_y", labeller = as_labeller(c(
      binary = "Binary AUROC", continuous = "Continuous R2"
    ))) +
    labs(
      x = "Maximum fold-local feature count",
      y = "Row-nested − participant-nested performance",
      subtitle = "Gray lines: tasks; orange line: cross-task median"
    ) +
    theme_manuscript()
  save_figure(p_s4, output_dir, "FIGURE_S4_FEATURE_CAP_CURVES", 8.2, 4.5)
  fwrite(cap_data, file.path(source_dir, "FIGURE_S4_SOURCE_DATA.tsv"), sep = "\t")

  # Supplementary Figure S5: ridge versus random-forest model-family sensitivity.
  ridge500 <- cap_data[feature_cap == 500, .(
    task_id, task, outcome_type, ridge_optimism = split_unit_optimism
  )]
  forest <- fread(file.path(
    project_dir, "results", "random_forest_sensitivity_5x",
    "random_forest_task_estimates.tsv"
  ))
  model_data <- merge(ridge500, forest[, .(
    task_id, forest_optimism = split_unit_optimism
  )], by = "task_id")
  p_s5 <- ggplot(model_data, aes(ridge_optimism, forest_optimism, color = outcome_type)) +
    geom_hline(yintercept = 0, linetype = "dashed", color = "#777777") +
    geom_vline(xintercept = 0, linetype = "dashed", color = "#777777") +
    geom_abline(slope = 1, intercept = 0, linetype = "dotted", color = "#555555") +
    geom_point(size = 2.7) +
    geom_text_repel(aes(label = task), size = 2.5, seed = 20260824, max.overlaps = Inf) +
    scale_color_manual(values = c(binary = COLORS[["binary"]], continuous = COLORS[["continuous"]])) +
    labs(
      x = "Ridge split-unit optimism (500 features)",
      y = "Random-forest split-unit optimism (500 features)",
      color = "Outcome"
    ) +
    theme_manuscript() +
    theme(legend.position = "top")
  save_figure(p_s5, output_dir, "FIGURE_S5_MODEL_FAMILY_SENSITIVITY", 6.5, 5.6)
  fwrite(model_data, file.path(source_dir, "FIGURE_S5_SOURCE_DATA.tsv"), sep = "\t")

  # Supplementary Figure S6: true-label and arbitrary-label identity contrasts in all tasks.
  identity_all <- rbindlist(list(
    true_knn[, .(
      task_id, task, outcome_type,
      analysis = "True outcome",
      optimism = apparent_optimism,
      same_participant_fraction = row_test_nearest_training_same_participant_fraction
    )],
    perm_knn[, .(
      task_id, task, outcome_type,
      analysis = "Arbitrary participant labels",
      optimism = apparent_optimism,
      same_participant_fraction = row_test_nearest_training_same_participant_fraction
    )]
  ))
  identity_all[, metric := ifelse(outcome_type == "binary", "AUROC", "R2")]
  identity_all[, task_axis := task_factor(task_id)]
  p_s6 <- ggplot(identity_all, aes(optimism, task_axis, color = analysis, shape = analysis)) +
    geom_vline(xintercept = 0, linetype = "dashed", color = "#555555") +
    geom_line(aes(group = task_id), color = "#C0C0C0", linewidth = 0.45) +
    geom_point(size = 2.4) +
    facet_grid(metric ~ ., scales = "free", space = "free_y") +
    scale_color_manual(values = c(
      "True outcome" = COLORS[["participant"]],
      "Arbitrary participant labels" = COLORS[["split"]]
    )) +
    scale_shape_manual(values = c(16, 17)) +
    labs(
      x = "Row-wise − participant-grouped one-nearest-neighbor performance",
      y = NULL, color = NULL, shape = NULL
    ) +
    theme_manuscript() +
    theme(legend.position = "top")
  save_figure(p_s6, output_dir, "FIGURE_S6_IDENTITY_CONTRASTS_ALL_TASKS", 8.5, 7.3)
  fwrite(identity_all, file.path(source_dir, "FIGURE_S6_SOURCE_DATA.tsv"), sep = "\t")

  # Supplementary Figure S7: label-free expression-fingerprint audit.
  fingerprint <- fread(file.path(
    project_dir, "results", "identity_fingerprint_audit_summary_2026-08-23.tsv"
  ))
  fingerprint[, task := unname(TASK_LABELS[task_id])]
  correlation_long <- melt(
    fingerprint,
    id.vars = c("task_id", "task"),
    measure.vars = c(
      "median_nearest_correlation_same_participant",
      "median_nearest_correlation_different_participant"
    ),
    variable.name = "neighbor_type", value.name = "median_correlation"
  )
  correlation_long[, neighbor_type := factor(
    neighbor_type,
    levels = c(
      "median_nearest_correlation_same_participant",
      "median_nearest_correlation_different_participant"
    ),
    labels = c("Same participant", "Different participant")
  )]
  correlation_long[, task_axis := task_factor(task_id)]
  p_s7a <- ggplot(correlation_long, aes(median_correlation, task_axis, color = neighbor_type)) +
    geom_line(aes(group = task_id), color = "#C0C0C0", linewidth = 0.45, na.rm = TRUE) +
    geom_point(size = 2.4, na.rm = TRUE) +
    scale_color_manual(values = c(
      "Same participant" = COLORS[["row"]],
      "Different participant" = COLORS[["participant"]]
    )) +
    coord_cartesian(xlim = c(0, 1)) +
    labs(title = "Median nearest-profile correlation", x = "Pearson correlation", y = NULL, color = NULL) +
    theme_manuscript() +
    theme(legend.position = "bottom")
  fingerprint[, task_axis := task_factor(task_id)]
  p_s7b <- ggplot(
    fingerprint,
    aes(all_row_nearest_neighbor_same_participant_fraction, task_axis)
  ) +
    geom_segment(
      aes(x = 0, xend = all_row_nearest_neighbor_same_participant_fraction, yend = task_axis),
      color = "#C0C0C0"
    ) +
    geom_point(size = 2.5, color = COLORS[["split"]]) +
    coord_cartesian(xlim = c(0, 1)) +
    labs(
      title = "Nearest profile belonged to the same participant",
      x = "Fraction of all rows", y = NULL
    ) +
    theme_manuscript()
  fig_s7 <- (p_s7a | p_s7b) + plot_annotation(tag_levels = "A")
  save_figure(fig_s7, output_dir, "FIGURE_S7_FINGERPRINT_AUDIT", 10.5, 6.5)
  fwrite(fingerprint, file.path(source_dir, "FIGURE_S7_SOURCE_DATA.tsv"), sep = "\t")

  # Supplementary Figure S8: participant-grouped versus landmark evaluation.
  landmark_data <- facts[, .(
    task_id, task, outcome_type, metric,
    participant_nested, landmark_participant
  )]
  p_s8 <- ggplot(
    landmark_data,
    aes(participant_nested, landmark_participant, color = outcome_type)
  ) +
    geom_abline(slope = 1, intercept = 0, linetype = "dotted", color = "#555555") +
    geom_point(size = 2.7) +
    geom_text_repel(aes(label = task), size = 2.5, seed = 20260824, max.overlaps = Inf) +
    facet_wrap(~metric, scales = "free") +
    scale_color_manual(values = c(binary = COLORS[["binary"]], continuous = COLORS[["continuous"]])) +
    labs(
      x = "Participant-nested performance",
      y = "Deployment-landmark performance",
      color = "Outcome"
    ) +
    theme_manuscript() +
    theme(legend.position = "top")
  save_figure(p_s8, output_dir, "FIGURE_S8_LANDMARK_PERFORMANCE", 8.2, 4.6)
  fwrite(landmark_data, file.path(source_dir, "FIGURE_S8_SOURCE_DATA.tsv"), sep = "\t")

  cat("created 6 main and 8 supplementary figure pairs\n")
}

if (sys.nframe() == 0L) main()
