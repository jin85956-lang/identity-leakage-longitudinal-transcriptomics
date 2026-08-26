#!/usr/bin/env bash
set -u

project_dir="${1:?project directory is required}"
parallelism="${2:-2}"
runner="$project_dir/scripts/leakage_benchmark/run_random_forest_sensitivity_task.R"
output_root="$project_dir/results/random_forest_sensitivity_5x"
log_dir="$output_root/logs"
mkdir -p "$log_dir"

run_one() {
  local task_id="$1"
  local output_dir="$output_root/$task_id"
  local log_path="$log_dir/${task_id}.log"
  if [[ -s "$output_dir/paired_arm_deltas.tsv" ]]; then
    printf 'SKIP\t%s\n' "$task_id"
    return 0
  fi
  if [[ -e "$output_dir" ]]; then
    printf 'REFUSE_PARTIAL\t%s\n' "$output_dir"
    return 2
  fi
  printf 'RUN\t%s\n' "$task_id"
  Rscript "$runner" "$project_dir" "$task_id" > "$log_path" 2>&1
}

export -f run_one
export runner project_dir output_root log_dir
for task_number in $(seq 1 12); do
  printf 'LB-TASK-%02d\n' "$task_number"
done | xargs -P "$parallelism" -n 1 bash -c 'run_one "$1"' _
