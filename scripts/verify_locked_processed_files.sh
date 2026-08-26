#!/usr/bin/env bash
set -euo pipefail

project_dir="${1:?project directory is required}"
lock_file="$project_dir/protocol/LEAKAGE_BENCHMARK_PROCESSED_FILE_SELECTION_LOCKED_2026-08-22.tsv"
data_dir="$project_dir/data/processed_matrices"
output_file="$project_dir/results/locked_processed_file_integrity_2026-08-23.tsv"
temporary_file="$output_file.part"

mkdir -p "$(dirname "$output_file")"
printf 'task_id\tstudy_accession\tselected_filename\texpected_size_approx_bytes\tactual_bytes\tsha256\tcontainer_check\tstatus\n' > "$temporary_file"

tail -n +2 "$lock_file" | while IFS=$'\t' read -r task_id accession filename file_role expected_bytes url rationale; do
  path="$data_dir/$filename"
  if [[ ! -s "$path" ]]; then
    printf '%s\t%s\t%s\t%s\t\t\tNOT_RUN\tMISSING\n' \
      "$task_id" "$accession" "$filename" "$expected_bytes" >> "$temporary_file"
    continue
  fi

  actual_bytes="$(stat -c %s "$path")"
  digest="$(sha256sum "$path" | awk '{print $1}')"
  check="PASS"
  case "$filename" in
    *.gz)
      if ! gzip -t "$path"; then check="FAIL_GZIP"; fi
      ;;
    *.xlsx)
      if ! unzip -tqq "$path"; then check="FAIL_XLSX_ZIP"; fi
      ;;
    *)
      check="NOT_APPLICABLE"
      ;;
  esac

  status="PASS"
  if (( actual_bytes <= 0 || actual_bytes > 2147483648 )); then status="FAIL_SIZE_GATE"; fi
  if [[ "$check" == FAIL_* ]]; then status="FAIL_CONTAINER"; fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$task_id" "$accession" "$filename" "$expected_bytes" "$actual_bytes" "$digest" "$check" "$status" >> "$temporary_file"
done

mv "$temporary_file" "$output_file"

part_count="$(find "$data_dir" -maxdepth 1 -type f -name '*.part' -print | wc -l)"
failed_count="$(awk -F'\t' 'NR > 1 && $8 != "PASS" {n++} END {print n+0}' "$output_file")"
file_count="$(awk 'END {print NR-1}' "$output_file")"
printf 'VERIFIED\t%s\tFAILED\t%s\tPART_FILES\t%s\n' "$file_count" "$failed_count" "$part_count"

if (( failed_count > 0 || part_count > 0 )); then exit 1; fi
