#!/usr/bin/env bash
set -u

project_dir="${1:?project directory is required}"
task_id="${2:?task id is required}"
outcome_type="${3:?outcome type is required}"
repeats="${4:-20}"
parallelism="${5:-2}"
engine="$project_dir/scripts/leakage_benchmark/run_leakage_benchmark.R"
merger="$project_dir/scripts/leakage_benchmark/merge_checkpointed_task_run.R"
task_object="$project_dir/data/task_objects/${task_id}_task.rds"
formal_root="$project_dir/results/formal_benchmark_20x"
checkpoint_root="$formal_root/checkpoints/$task_id"
final_output="$formal_root/$task_id"
log_dir="$checkpoint_root/logs"

mkdir -p "$log_dir"
if [[ -e "$final_output" ]]; then
  printf 'REFUSE_EXISTING_FINAL\t%s\n' "$final_output"
  exit 2
fi

run_checkpoint() {
  local repetition="$1"
  local label
  label="$(printf 'rep_%02d' "$repetition")"
  local output_dir="$checkpoint_root/$label"
  local log_path="$log_dir/$label.log"
  if [[ -s "$output_dir/metrics_by_repetition.tsv" ]]; then
    printf 'SKIP\t%s\n' "$label"
    return 0
  fi
  if [[ -e "$output_dir" ]]; then
    printf 'REFUSE_PARTIAL\t%s\n' "$output_dir"
    return 2
  fi
  printf 'RUN\t%s\n' "$label"
  Rscript "$engine" "$task_object" "$output_dir" 1 "$repetition" > "$log_path" 2>&1
}

export -f run_checkpoint
export engine task_object checkpoint_root log_dir
seq 1 "$repeats" | xargs -P "$parallelism" -n 1 bash -c 'run_checkpoint "$1"' _
Rscript "$merger" "$task_id" "$outcome_type" "$checkpoint_root" "$final_output"
