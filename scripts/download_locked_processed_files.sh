#!/usr/bin/env bash
set -euo pipefail

project_dir="${1:?project directory is required}"
output_dir="$project_dir/data/processed_matrices"
mkdir -p "$output_dir"

download_one() {
  local filename="$1"
  local url="$2"
  local target="$output_dir/$filename"
  local partial="$target.part"
  if [[ -s "$target" ]]; then
    printf 'EXISTS\t%s\t%s\n' "$filename" "$(stat -c %s "$target")"
    return
  fi
  rm -f "$partial"
  if ! curl -sS -L --fail --retry 3 --retry-all-errors --retry-delay 3 --max-time 3600 "$url" -o "$partial"; then
    rm -f "$partial"
    return 1
  fi
  local bytes
  bytes="$(stat -c %s "$partial")"
  if (( bytes <= 0 || bytes > 2147483648 )); then
    rm -f "$partial"
    printf 'SIZE_GATE_FAIL\t%s\t%s\n' "$filename" "$bytes" >&2
    return 1
  fi
  mv "$partial" "$target"
  printf 'DOWNLOADED\t%s\t%s\n' "$filename" "$bytes"
}

download_one "GSE207465_series_matrix.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE207nnn/GSE207465/matrix/GSE207465_series_matrix.txt.gz"
download_one "GSE73661_series_matrix.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE73nnn/GSE73661/matrix/GSE73661_series_matrix.txt.gz"
download_one "GSE134544_series_matrix.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE134nnn/GSE134544/matrix/GSE134544_series_matrix.txt.gz"
download_one "GSE200306_normalized_Glom_expression_data.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE200nnn/GSE200306/suppl/GSE200306_normalized_Glom_expression_data.txt.gz"
download_one "GSE200306_normalized_TI_expression_Data.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE200nnn/GSE200306/suppl/GSE200306_normalized_TI_expression_Data.txt.gz"
download_one "GSE225930_normalized.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE225nnn/GSE225930/suppl/GSE225930_normalized.txt.gz"
download_one "GSE91061_BMS038109Sample.hg19KnownGene.raw.csv.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE91nnn/GSE91061/suppl/GSE91061_BMS038109Sample.hg19KnownGene.raw.csv.gz"
download_one "GSE113004_series_matrix.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE113nnn/GSE113004/matrix/GSE113004_series_matrix.txt.gz"
download_one "GSE113006_series_matrix.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE113nnn/GSE113006/matrix/GSE113006_series_matrix.txt.gz"
download_one "GSE316750_RawData_XLSX.xlsx" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE316nnn/GSE316750/suppl/GSE316750_RawData_XLSX.xlsx"
download_one "GSE70768_series_matrix.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE70nnn/GSE70768/matrix/GSE70768_series_matrix.txt.gz"
download_one "GSE89403_rawCounts_GeneNames_AllSamples.csv.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE89nnn/GSE89403/suppl/GSE89403_rawCounts_GeneNames_AllSamples.csv.gz"
download_one "GSE295312_series_matrix.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE295nnn/GSE295312/matrix/GSE295312_series_matrix.txt.gz"
download_one "GSE319500_Normalized_signal_intensities.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE319nnn/GSE319500/suppl/GSE319500_Normalized_signal_intensities.txt.gz"
download_one "GSE130588_series_matrix.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE130nnn/GSE130588/matrix/GSE130588_series_matrix.txt.gz"
download_one "GSE68310_series_matrix.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE68nnn/GSE68310/matrix/GSE68310_series_matrix.txt.gz"
download_one "GSE68310_SubjectPhenotypes1.txt.gz" "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE68nnn/GSE68310/suppl/GSE68310_SubjectPhenotypes1.txt.gz"
