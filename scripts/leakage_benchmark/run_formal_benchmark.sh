#!/usr/bin/env bash
set -u

project_dir="${1:?project directory is required}"
repeats="${2:-20}"
engine="$project_dir/scripts/leakage_benchmark/run_leakage_benchmark.R"
object_dir="$project_dir/data/task_objects"
output_root="$project_dir/results/formal_benchmark_${repeats}x"
log_dir="$output_root/logs"
status_file="$output_root/formal_status.tsv"

mkdir -p "$log_dir"
if [[ ! -e "$status_file" ]]; then
  printf 'task_id\tstatus\texit_code\trepeats\tmetrics_path\n' > "$status_file"
fi

run_one() {
  local task_id="$1"
  local task_object="$object_dir/${task_id}_task.rds"
  local output_dir="$output_root/$task_id"
  local metrics_path="$output_dir/metrics_by_repetition.tsv"
  local log_path="$log_dir/${task_id}.log"
  if [[ -s "$metrics_path" ]]; then
    printf 'SKIP_COMPLETE\t%s\n' "$task_id"
    return 0
  fi
  if [[ -e "$output_dir" ]]; then
    printf 'REFUSE_PARTIAL_DIRECTORY\t%s\t%s\n' "$task_id" "$output_dir"
    return 2
  fi
  printf 'RUNNING\t%s\n' "$task_id"
  if Rscript "$engine" "$task_object" "$output_dir" "$repeats" > "$log_path" 2>&1; then
    printf '%s\tPASS\t0\t%s\t%s\n' "$task_id" "$repeats" "$metrics_path" >> "$status_file"
    printf 'PASS\t%s\n' "$task_id"
    return 0
  fi
  local code=$?
  printf '%s\tFAIL\t%s\t%s\t%s\n' "$task_id" "$code" "$repeats" "$metrics_path" >> "$status_file"
  printf 'FAIL\t%s\t%s\n' "$task_id" "$code"
  return "$code"
}

export -f run_one
export engine object_dir output_root log_dir status_file repeats

# Moderate-memory tasks run two at a time. The 617-participant Crohn task runs
# alone because its in-memory expression object is substantially larger.
parallel_tasks=(
  LB-TASK-04 LB-TASK-10 LB-TASK-06 LB-TASK-07 LB-TASK-05 LB-TASK-09
  LB-TASK-02 LB-TASK-03 LB-TASK-08 LB-TASK-11 LB-TASK-12
)

parallel_failed=0
printf '%s\n' "${parallel_tasks[@]}" | xargs -P 2 -n 1 bash -c 'run_one "$1"' _ || parallel_failed=$?
run_one LB-TASK-01 || large_failed=$?
large_failed="${large_failed:-0}"

if (( parallel_failed != 0 || large_failed != 0 )); then exit 1; fi
