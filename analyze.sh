#!/usr/bin/env bash
# analyze.sh - Runs the whole Data Detectives workflow from the raw data.
#
# Usage (from the project root):
#   bash analyze.sh            uses data/raw/AirQualityDirty/AirQuality
#   bash analyze.sh RAWDIR     uses another folder with the same 5 CSV files
#
# Steps:
#   1. check that the scripts and raw files exist
#   2. normalize the 4 AQI files         -> data/normalized/
#   3. clean the 4 AQI files              -> data/cleaned/<file>/
#   4. clean stations.csv                 -> data/cleaned/stations/
#   5. run the analysis                   -> output/
# Every message from every step goes to logs/errors.log.
#
# Exit status: 0 ok, 1 a step failed, 2 bad usage or missing files

set -euo pipefail

log="logs/errors.log"
aqi_files="city_day station_day city_hour station_hour"

# ---------------------------------------------------------------- usage
if [[ $# -gt 2 ]]; then
  echo "Usage: $0 [RAWDIR] STAGE" >&2
  exit 2
fi

if [[ $# -gt 0 ]]; then
  raw_dir="$1"
  if [[ $# -gt 1 ]]; then
    stage="$2"
    if [[ ! "$stage" =~ ^(normalize|clean|analyze|visualize)$ ]]; then
      echo "Error (Usage): $stage is not a valid stage (normalize, clean, analyze, visualize)." >&2
      exit 2
    fi
  else
    stage="normalize"
  fi
else
  raw_dir="data/raw/AirQualityDirty/AirQuality"
  stage="normalize"
fi

# ---------------------------------------------------------------- helpers

# say MESSAGE -> prints to the screen and adds it to the log
say() {
  printf 'analyze: %s\n' "$1" | tee -a "$log" >&2
}

# run_step NAME COMMAND... -> runs one step; its messages go to the log.
# If the step fails, stop the whole workflow with exit status 1.
run_step() {
  local name="$1"
  shift
  say "step: $name"
  if ! "$@" 2>> "$log"; then
    say "FAILED: $name (see $log for details)"
    exit 1
  fi
}

# ---------------------------------------------------------------- step 1: checks
if [[ ! -r scripts/normalize.sh && "$stage" == "normalize" ]]; then
  echo "analyze: run this from the project root (cannot find scripts/normalize.sh)" >&2
  exit 2
fi

mkdir -p logs output data/normalized data/cleaned
printf '' > "$log"
say "started $(date '+%Y-%m-%d %H:%M:%S')"
say "raw data folder: $raw_dir"

if [[ "$stage" =~ ^(normalize|clean)$ ]]; then
  for script in normalize.sh clean_aqi.sh clean_stations.sh clean_quotes.sh; do
    if [[ ! -r "scripts/$script" ]]; then
      say "missing script: scripts/$script"
      exit 2
    fi
  done

# David's cleaning scripts call clean_quotes.sh directly, so it must be executable.
if [[ ! -x scripts/clean_quotes.sh ]]; then
  say "scripts/clean_quotes.sh is not executable. Run: chmod +x scripts/clean_quotes.sh"
  exit 2
fi

  for name in $aqi_files stations; do
    if [[ ! -r "$raw_dir/$name.csv" ]]; then
      say "missing raw file: $raw_dir/$name.csv"
      exit 2
    fi
    if [[ "$(head -n 1 "$raw_dir/$name.csv")" == version* ]]; then
      say "$raw_dir/$name.csv is a Git LFS pointer, not the data. Run: git lfs pull"
      exit 2
    fi
  done
fi

say "all scripts and raw files found"

# ---------------------------------------------------------------- step 2: normalize
if [[ "$stage" == "normalize" ]]; then
  for name in $aqi_files; do
    run_step "normalize $name" bash scripts/normalize.sh "$raw_dir/$name.csv" data/normalized
  done
  stage="clean"
fi

# ---------------------------------------------------------------- step 3: clean AQI files
# Daily files use "date" mode, hourly files use "datetime" mode.
# clean_aqi.sh always writes the same file names, so each file gets its own folder.
if [[ "$stage" == "clean" ]]; then
  for name in $aqi_files; do
    if [[ "$name" == *_hour ]]; then
      mode="datetime"
    else
      mode="date"
    fi
    run_step "clean $name ($mode)" bash scripts/clean_aqi.sh "data/normalized/${name}_normalized.csv" "data/cleaned/$name" "$mode"
  done

# ---------------------------------------------------------------- step 4: clean stations
  run_step "clean stations" bash scripts/clean_stations.sh "$raw_dir/stations.csv" data/cleaned/stations
  stage="analyze"
fi
# ---------------------------------------------------------------- step 5: analysis
if [[ "$stage" == "analyze" ]]; then
  if [[ -r scripts/analysis.sh ]]; then
    run_step "analysis" bash scripts/analysis.sh data/cleaned output
    run_step "robustness checks" bash scripts/robustness.sh data/cleaned output
  else
    say "WARNING: scripts/analysis.sh does not exist yet, so no analysis was run"
  fi
  stage="visualize" # For formalities, but we don't really have to check
fi

# ---------------------------------------------------------------- summary
say "row counts (not counting the header):"
for name in $aqi_files; do
  good=$(awk 'END { print NR - 1 }' "data/cleaned/$name/clean_aqi_good.csv")
  caution=$(awk 'END { print NR - 1 }' "data/cleaned/$name/clean_aqi_caution.csv")
  rejected=$(awk 'END { print NR - 1 }' "data/cleaned/$name/clean_aqi_rejected.csv")
  say "  $name: good $good, caution $caution, rejected $rejected"
done

if [[ -r scripts/visualize.py ]]; then
  if [[ -x .venv/bin/python ]]; then
    run_step "visualize" .venv/bin/python scripts/visualize.py output figures
  else
    say "FAILED: virtual environment not found at .venv/bin/python"
    exit 1
  fi
else
  say "WARNING: scripts/visualize.py does not exist yet, so no visualization was run"
fi

say "finished $(date '+%Y-%m-%d %H:%M:%S')"