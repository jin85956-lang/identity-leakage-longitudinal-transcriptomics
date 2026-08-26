#!/usr/bin/env bash
set -u

project_dir="${1:?project directory is required}"
parallelism="${2:-2}"
runner="$project_dir/scripts/leakage_benchmark/run_feature_cap_sensitivity_task.R"
output_root="$project_dir/results/feature_cap_sensitivity_5x"
log_dir="$output_root/logs"
mkdir -p "$log_dir"

run_one() {
  local task_id="$1"
  local feature_cap="$2"
  local output_dir="$output_root/$(printf 'cap_%04d' "$feature_cap")/$task_id"
  local log_path="$log_dir/${task_id}_cap_${feature_cap}.log"
  if [[ -s "$output_dir/paired_arm_deltas.tsv" ]]; then
    printf 'SKIP\t%s\t%s\n' "$task_id" "$feature_cap"
    return 0
  fi
  if [[ -e "$output_dir" ]]; then
    printf 'REFUSE_PARTIAL\t%s\n' "$output_dir"
    return 2
  fi
  printf 'RUN\t%s\t%s\n' "$task_id" "$feature_cap"
  Rscript "$runner" "$project_dir" "$task_id" "$feature_cap" 5 > "$log_path" 2>&1
}

export -f run_one
export runner project_dir output_root log_dir
for feature_cap in 250 500 1000 2000; do
  for task_number in $(seq 1 12); do
    printf 'LB-TASK-%02d\t%s\n' "$task_number" "$feature_cap"
  done
done | xargs -P "$parallelism" -n 2 bash -c 'run_one "$1" "$2"' _
