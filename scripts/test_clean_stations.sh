#!/usr/bin/env bash
# test_clean_stations.sh - Tests for clean_stations.sh using small hand-made inputs.
# Usage (from the project root): bash scripts/test_clean_stations.sh

set -euo pipefail

scriptCleanStations="scripts/clean_stations.sh"
if [[ ! -x "$scriptCleanStations" ]]; then
    echo "Error (Permission): clean_stations.sh is not executable. Please verify that scripts/clean_stations.sh exists and is executable. (Run this from the project root)" >&2
    exit 2
fi
scriptCleanQuote="scripts/clean_quotes.sh"
if [[ ! -x "$scriptCleanQuote" ]] && [[ ! -w "$scriptCleanQuote" ]] && [[ ! -r "$scriptCleanQuote" ]]; then
    echo "Error (Permission): clean_quotes.sh is not executable, writable, or readable. Please verify that scripts/clean_quotes.sh exists and is executable, writable, and readable. (Run this from the project root)" >&2
    exit 2
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

header="StationId,StationName,City,State,Status"
headerStates="State,Cities,Stations"
headerCities="City,Stations"
passed=0
failed=0

# check NAME EXPECTED ACTUAL
check() {
  if [[ "$2" == "$3" ]]; then
    printf 'PASS  %s\n' "$1"
    passed=$((passed + 1))
  else
    printf 'FAIL  %s (expected [%s], got [%s])\n' "$1" "$2" "$3"
    failed=$((failed + 1))
  fi
}

# run_clean_stations INPUT OUTDIR -> prints the exit status
run_clean_stations() {
  local status=0
  bash "$scriptCleanStations" "$1" "$2" 2> "$2.log" || status=$?
  echo "$status"
}

# Test 1: Windows line endings, byte mark, no final newline, inactive/active/empty, whitespace
printf '\xef\xbb\xbf%s\r\n' "$header" > "$tmp/t1.csv"
printf 'S1,Name    ,City1,State1    ,\r\n' >> "$tmp/t1.csv"
printf 'S2     ,Name,   City1,State1,Active\n' >> "$tmp/t1.csv"
printf 'S3,         Name,City1   ,   State1,inactive          ' >> "$tmp/t1.csv"
out="$tmp/out1/clean_stations_good.csv"

check "t1 exit status 0" "0" "$(run_clean_stations "$tmp/t1.csv" "$tmp/out1")"
check "t1 three rows" "3" "$(tail -n +2 "$out" | awk 'END { print NR }')"
check "t1 header" "$header" "$(head -n 1 "$out")"
check "t1 no \\r left" "0" "$(grep -c $'\r' "$out" || true)"
check "t1 no \xef\xbb\xbf left" "0" "$(grep -c $'\xef\xbb\xbf' "$out" || true)"
check "t1 blank status" "S1,Name,City1,State1," "$(grep '^S1' "$out")"
check "t1 active status" "S2,Name,City1,State1,Active" "$(grep '^S2' "$out")"
check "t1 inactive status" "S3,Name,City1,State1," "$(grep '^S3' "$out")"
check "t1 header city" "City,Stations" "$(head -n 1 "$tmp/out1/cities.csv")"
check "t1 1 city" "1" "$(tail -n +2 "$tmp/out1/cities.csv" | awk 'END { print NR }')"
check "t1 city matches" "City1,3" "$(tail -n +2 "$tmp/out1/cities.csv")"
check "t1 header state" "State,Cities,Stations" "$(head -n 1 "$tmp/out1/states.csv")"
check "t1 1 state" "1" "$(tail -n +2 "$tmp/out1/states.csv" | awk 'END { print NR }')"
check "t1 state matches" "State1,1,3" "$(tail -n +2 "$tmp/out1/states.csv")"

# Test 2: Rejection
printf '\xef\xbb\xbf%s\r\n' "$header" > "$tmp/t2.csv"
printf 'S1,Name,City1,State1,\n' >> "$tmp/t2.csv"
printf 'S1,Namey,City1,State1,Active\n' >> "$tmp/t2.csv"
printf 'S2,Camel,,State2,\n' >> "$tmp/t1.csv"
printf ',Namel,City2,State1,\n' >> "$tmp/t2.csv"
printf 'S3,Named,City2,State1,InaCtIve\n' >> "$tmp/t2.csv"
printf 'S4,Names,City2,State1,aCtIve\n' >> "$tmp/t2.csv"
printf 'S5,Namuel,City2,State3,active\n' >> "$tmp/t2.csv"
printf 'S6,,City3,State3,\n' >> "$tmp/t2.csv"
printf 'S7,Nam,City4,,active\n' >> "$tmp/t2.csv"
printf 'S8,Nammy,City5,State5,activ\n' >> "$tmp/t2.csv"
out="$tmp/out2/clean_stations_good.csv"

check "t2 exit status 0" "0" "$(run_clean_stations "$tmp/t2.csv" "$tmp/out2")"
check "t2 three rows" "3" "$(tail -n +2 "$out" | awk 'END { print NR }')"
check "t2 header" "$header" "$(head -n 1 "$out")"
check "t1 blank status" "S1,Name,City1,State1," "$(grep '^S1' "$out")"
check "t1 active status" "S2,Name,City1,State1,Active" "$(grep '^S2' "$out")"
check "t1 inactive status" "S3,Name,City1,State1," "$(grep '^S3' "$out")"
check "t1 header city" "City,Stations" "$(head -n 1 "$tmp/out1/cities.csv")"
check "t1 1 city" "1" "$(tail -n +2 "$tmp/out1/cities.csv" | awk 'END { print NR }')"
check "t1 city matches" "City1,3" "$(tail -n +2 "$tmp/out1/cities.csv")"
check "t1 header state" "State,Cities,Stations" "$(head -n 1 "$tmp/out1/states.csv")"
check "t1 1 state" "1" "$(tail -n +2 "$tmp/out1/states.csv" | awk 'END { print NR }')"
check "t1 state matches" "State1,1,3" "$(tail -n +2 "$tmp/out1/states.csv")"

printf '\n%s passed, %s failed\n' "$passed" "$failed"
if [[ $failed -gt 0 ]]; then
  exit 1
fi