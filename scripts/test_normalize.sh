#!/usr/bin/env bash
# test_normalize.sh - Tests for normalize.sh using small hand-made inputs.
# Usage (from the project root): bash scripts/test_normalize.sh

set -euo pipefail

script="scripts/normalize.sh"
if [[ ! -r "$script" ]]; then
  echo "Run this from the project root" >&2
  exit 2
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

header="City,Date,PM2.5,PM10,NO,NO2,NOx,NH3,CO,SO2,O3,Benzene,Toluene,Xylene,AQI,AQI_Bucket"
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

# run_normalize INPUT OUTDIR -> prints the exit status
run_normalize() {
  local status=0
  bash "$script" "$1" "$2" 2> "$2.log" || status=$?
  echo "$status"
}

# Test 1: Windows line endings, M/D/YY dates, blanks, no final newline
printf '%s\r\n' "$header" > "$tmp/t1.csv"
printf 'Delhi,1/2/15,10.5,20,1,2,3,4,0.0,5,6,0,0,0,184,Moderate\r\n' >> "$tmp/t1.csv"
printf 'Agra,12/31/19,,,,,,,,,,,,,,' >> "$tmp/t1.csv"
out="$tmp/out1/t1_normalized.csv"

check "t1 exit status 0" "0" "$(run_normalize "$tmp/t1.csv" "$tmp/out1")"
check "t1 two rows" "2" "$(tail -n +2 "$out" | awk 'END { print NR }')"
check "t1 no \\r left" "0" "$(grep -c $'\r' "$out" || true)"
check "t1 date and 0.0" "Delhi,2015-01-02,10.5,20,1,2,3,4,0,5,6,0,0,0,184,Moderate,2015,01" "$(grep '^Delhi' "$out")"
check "t1 blanks stay blank" "Agra,2019-12-31,,,,,,,,,,,,,,,2019,12" "$(grep '^Agra' "$out")"

# Test 2: bad rows go to rejects with a reason
printf '%s\n' "$header" > "$tmp/t2.csv"
printf 'Delhi,1/1/18,1,2,3,4,5,6,7,8,9,10,11,12,50,Good\n' >> "$tmp/t2.csv"
printf 'Delhi,10/1/17,1,2,3,4,5,6,"1,46",8,9,10,11,12,50,Good\n' >> "$tmp/t2.csv"
printf 'Delhi,13/45/19,1,2,3,4,5,6,7,8,9,10,11,12,50,Good\n' >> "$tmp/t2.csv"
printf 'Delhi,1/1/14,1,2,3,4,5,6,7,8,9,10,11,12,50,Good\n' >> "$tmp/t2.csv"
printf 'Delhi,1/2/18,abc,2,3,4,5,6,7,8,9,10,11,12,50,Good\n' >> "$tmp/t2.csv"
printf 'Delhi,1/1/18,9,9,9,9,9,9,9,9,9,9,9,9,99,Good\n' >> "$tmp/t2.csv"
rej="$tmp/out2/t2_rejects.csv"

check "t2 exit status 0" "0" "$(run_normalize "$tmp/t2.csv" "$tmp/out2")"
check "t2 one good row" "1" "$(tail -n +2 "$tmp/out2/t2_normalized.csv" | awk 'END { print NR }')"
check "t2 quoted comma" "1" "$(grep -c '^field_count_17,' "$rej" || true)"
check "t2 impossible date" "1" "$(grep -c '^impossible_date,' "$rej" || true)"
check "t2 out of range" "1" "$(grep -c '^date_out_of_range,' "$rej" || true)"
check "t2 text in number" "1" "$(grep -c '^not_a_number_in_field_3,' "$rej" || true)"
check "t2 duplicate key" "1" "$(grep -c '^duplicate_date,' "$rej" || true)"

# Test 3: input problems stop the run with the right exit status
check "t3 missing file -> 2" "2" "$(run_normalize "$tmp/nope.csv" "$tmp/out3")"
printf 'city,date\nDelhi,1/1/18\n' > "$tmp/t3.csv"
check "t3 wrong header -> 3" "3" "$(run_normalize "$tmp/t3.csv" "$tmp/out3")"
printf '%s\n' "$header" > "$tmp/t3b.csv"
check "t3 no data rows -> 1" "1" "$(run_normalize "$tmp/t3b.csv" "$tmp/out3b")"

# Test 4: safe to run twice
cp "$out" "$tmp/first.csv"
run_normalize "$tmp/t1.csv" "$tmp/out1" > /dev/null
check "t4 rerun identical" "same" "$(diff -q "$tmp/first.csv" "$out" > /dev/null && echo same || echo different)"

# Test 5: hourly file (Datetime) and station file (StationId)
hheader="City,Datetime,PM2.5,PM10,NO,NO2,NOx,NH3,CO,SO2,O3,Benzene,Toluene,Xylene,AQI,AQI_Bucket"
printf '%s\r\n' "$hheader" > "$tmp/t5.csv"
printf 'Delhi,1/1/15 1:00,1,2,3,4,5,6,7,8,9,10,11,12,50,Good\r\n' >> "$tmp/t5.csv"
printf 'Delhi,1/1/15 13:00,1,2,3,4,5,6,7,8,9,10,11,12,50,Good\r\n' >> "$tmp/t5.csv"
printf 'Delhi,1/1/15 1:30,1,2,3,4,5,6,7,8,9,10,11,12,50,Good\r\n' >> "$tmp/t5.csv"
printf 'Delhi,1/1/15 25:00,1,2,3,4,5,6,7,8,9,10,11,12,50,Good\r\n' >> "$tmp/t5.csv"
out5="$tmp/out5/t5_normalized.csv"

check "t5 exit status 0" "0" "$(run_normalize "$tmp/t5.csv" "$tmp/out5")"
check "t5 datetime and Hour column" "Delhi,2015-01-01 01:00:00,1,2,3,4,5,6,7,8,9,10,11,12,50,Good,2015,01,01" "$(sed -n '2p' "$out5")"
check "t5 two-digit hour" "1" "$(grep -c ',2015-01-01 13:00:00,' "$out5" || true)"
check "t5 1:30 is same hour block as 1:00" "1" "$(grep -c '^duplicate_hour,' "$tmp/out5/t5_rejects.csv" || true)"
check "t5 25:00 -> impossible_time" "1" "$(grep -c '^impossible_time,' "$tmp/out5/t5_rejects.csv" || true)"

printf 'StationId,Datetime,PM2.5,PM10,NO,NO2,NOx,NH3,CO,SO2,O3,Benzene,Toluene,Xylene,AQI,AQI_Bucket\n' > "$tmp/t5s.csv"
printf 'AP001,2017-11-24 17:00:00,60.5,98.0,2.35,30.8,18.25,8.5,0.1,11.85,126.4,0.1,6.1,0.1,,\n' >> "$tmp/t5s.csv"
check "t5 station exit status 0" "0" "$(run_normalize "$tmp/t5s.csv" "$tmp/out5s")"
check "t5 station ISO datetime kept" "AP001,2017-11-24 17:00:00,60.5,98,2.35,30.8,18.25,8.5,0.1,11.85,126.4,0.1,6.1,0.1,,,2017,11,17" "$(sed -n '2p' "$tmp/out5s/t5s_normalized.csv")"

printf '\n%s passed, %s failed\n' "$passed" "$failed"
if [[ $failed -gt 0 ]]; then
  exit 1
fi