#!/usr/bin/env bash
set -u

project_dir="${1:?project directory is required}"
engine="$project_dir/scripts/leakage_benchmark/run_leakage_benchmark.R"
object_dir="$project_dir/data/task_objects"
output_root="$project_dir/results/pilot_runs_seed_aligned"
log_dir="$output_root/logs"
status_file="$output_root/pilot_status.tsv"

mkdir -p "$log_dir"
if [[ ! -e "$status_file" ]]; then
  printf 'task_id\tstatus\texit_code\tmetrics_path\n' > "$status_file"
fi

tasks=(
  LB-TASK-04 LB-TASK-10 LB-TASK-06 LB-TASK-07
  LB-TASK-05 LB-TASK-09 LB-TASK-02 LB-TASK-03
  LB-TASK-08 LB-TASK-11 LB-TASK-12 LB-TASK-01
)

failed=0
for task_id in "${tasks[@]}"; do
  task_object="$object_dir/${task_id}_task.rds"
  output_dir="$output_root/$task_id"
  metrics_path="$output_dir/metrics_by_repetition.tsv"
  log_path="$log_dir/${task_id}.log"
  if [[ -s "$metrics_path" ]]; then
    printf 'SKIP_COMPLETE\t%s\n' "$task_id"
    continue
  fi
  printf 'RUNNING\t%s\n' "$task_id"
  if Rscript "$engine" "$task_object" "$output_dir" 1 > "$log_path" 2>&1; then
    printf '%s\tPASS\t0\t%s\n' "$task_id" "$metrics_path" >> "$status_file"
    printf 'PASS\t%s\n' "$task_id"
  else
    code=$?
    printf '%s\tFAIL\t%s\t%s\n' "$task_id" "$code" "$metrics_path" >> "$status_file"
    printf 'FAIL\t%s\t%s\n' "$task_id" "$code"
    failed=$((failed + 1))
  fi
done

exit "$failed"
