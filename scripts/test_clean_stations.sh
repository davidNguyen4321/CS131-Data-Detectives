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

# Test 1: Windows line endings, byte mark, no final newline, inactive/active/empty, whitespace, quotations
printf '\xef\xbb\xbf%s\r\n' "$header" > "$tmp/t1.csv"
printf 'S1,N"am,e"    ,"Ci,ty1","State,1  "  ,"  "\r\n' >> "$tmp/t1.csv"
printf 'S2     ,Name,   City1,State1,Active\n' >> "$tmp/t1.csv"
printf 'S3,         Name,City1   ,   State1,inactive          ' >> "$tmp/t1.csv"
out="$tmp/out1/clean_stations_good.csv"

check "t1 exit status 0" "0" "$(run_clean_stations "$tmp/t1.csv" "$tmp/out1")"
check "t1 three rows" "3" "$(tail -n +2 "$out" | awk 'END { print NR }')"
check "t1 header" "$header" "$(head -n 1 "$out")"
check "t1 no \\r left" "0" "$(grep -c $'\r' "$out" || true)"
check "t1 no \xef\xbb\xbf left" "0" "$(grep -c $'\xef\xbb\xbf' "$out" || true)"
check "t1 blank status, quotations" "S1,Name,City1,State1," "$(grep '^S1' "$out")"
check "t1 active status" "S2,Name,City1,State1,Active" "$(grep '^S2' "$out")"
check "t1 inactive status" "S3,Name,City1,State1," "$(grep '^S3' "$out")"
check "t1 header rejected" "Reason,$header" "$(head -n 1 "$tmp/out1/clean_stations_rejected.csv")"
check "t1 no rows rejected" "0" "$(tail -n +2 "$tmp/out1/clean_stations_rejected.csv" | awk 'END { print NR }')"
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
printf 'S2,Camel,,State2,\n' >> "$tmp/t2.csv"
printf ',Namel,City2,State1,\n' >> "$tmp/t2.csv"
printf 'S3,Named,City2,State1,InaCtIve\n' >> "$tmp/t2.csv"
printf 'S4,Names,City2,State1,aCtIve\n' >> "$tmp/t2.csv"
printf 'S5,Namuel,City2,State3,active\n' >> "$tmp/t2.csv"
printf 'S6,,City3,State3,\n' >> "$tmp/t2.csv"
printf 'S7,Nam,City4,,active\n' >> "$tmp/t2.csv"
printf 'S8,Nammy,City5,State5,activ\n' >> "$tmp/t2.csv"
printf 'S9,Lame,City6,State6,active,\n' >> "$tmp/t2.csv"
out="$tmp/out2/clean_stations_good.csv"
outRejected="$tmp/out2/clean_stations_rejected.csv"

check "t2 exit status 0" "0" "$(run_clean_stations "$tmp/t2.csv" "$tmp/out2")"
check "t2 six rows" "6" "$(tail -n +2 "$out" | awk 'END { print NR }')"
check "t2 duplicateFirst" "S1,Name,City1,State1," "$(grep '^S1,' "$out")"
check "t2 capitalization inactive" "S3,Named,City2,State1," "$(grep '^S3,' "$out")"
check "t2 capitalization active" "S4,Names,City2,State1,Active" "$(grep '^S4,' "$out")"
check "t2 same city different state" "S5,Namuel,City2,State3,Active" "$(grep '^S5,' "$out")"
check "t2 no station name" "S6,,City3,State3," "$(grep '^S6,' "$out")"
check "t2 no state" "S7,Nam,City4,,Active" "$(grep '^S7,' "$out")"

check "t2 five rows rejected" "5" "$(tail -n +2 "$outRejected" | awk 'END { print NR }')"
check "t2 duplicate stations" "duplicate_station,S1,Namey,City1,State1,Active" "$(grep '^duplicate_station,' "$outRejected")"
check "t2 missing city" "missing_city,S2,Camel,,State2," "$(grep '^missing_city,' "$outRejected")"
check "t2 missing stationid" "missing_station_id,,Namel,City2,State1," "$(grep '^missing_station_id,' "$outRejected")"
check "t2 invalid status" "invalid_status,S8,Nammy,City5,State5,activ" "$(grep '^invalid_status,' "$outRejected")"
check "t2 too many fields" "field_count_6,S9,Lame,City6,State6,active," "$(grep '^field_count_6,' "$outRejected")"

check "t2 4 cities" "4" "$(tail -n +2 "$tmp/out2/cities.csv" | awk 'END { print NR }')"
check "t2 c1 (test if affected by duplicates)" "City1,1" "$(grep '^City1,' "$tmp/out2/cities.csv")"
check "t2 no empty city in cities" "" "$(grep '^,' "$tmp/out2/cities.csv")"
check "t2 capitalization does not affect cities" "City2,3" "$(grep '^City2,' "$tmp/out2/cities.csv")"
check "t2 null station names do not affect cities" "City3,1" "$(grep '^City3,' "$tmp/out2/cities.csv")"
check "t2 null state does not affect cities" "City4,1" "$(grep '^City4,' "$tmp/out2/cities.csv")"
check "t2 city 5 does not exist (there are no valid stations)" "" "$(grep '^City5,' "$tmp/out2/cities.csv")"
check "t2 city 6 does not exist (there are no valid stations)" "" "$(grep '^City6,' "$tmp/out2/cities.csv")"

check "t2 3 states" "3" "$(tail -n +2 "$tmp/out2/states.csv" | awk 'END { print NR }')"
check "t2 state1" "State1,2,3" "$(grep '^State1,' "$tmp/out2/states.csv")"
check "t2 state2 does not exist (no valid stations)" "" "$(grep '^State2,' "$tmp/out2/states.csv")"
check "t2 state3" "State3,2,2" "$(grep '^State3,' "$tmp/out2/states.csv")"
check "t2 null state" ",1,1" "$(grep '^,' "$tmp/out2/states.csv")"
check "t2 state5 does not exist (no valid stations)" "" "$(grep '^State5,' "$tmp/out2/states.csv")"
check "t2 state6 does not exist (no valid stations)" "" "$(grep '^State6,' "$tmp/out2/states.csv")"

# Test 3: argument validation, header error
printf '%s\n' "${header}" > "$tmp/t3.csv"
printf '1,2,3,4,5' >> "$tmp/t3.csv"

printf '%s\n' "${header}2" > "$tmp/t3_invalid.csv"
printf '1,2,3,4,5' >> "$tmp/t3_invalid.csv"

no_outdir_status=0
#Manually run because purposefully giving incorrect arguments
bash "$scriptCleanStations" "$tmp/t3_valid.csv" "$tmp/out3_args" 2>/dev/null || no_outdir_status=$?
check "t2 missing outdir arg status 2" "2" "$no_outdir_status"
check "t2 unreadable input status 2" "2" "$(run_clean_stations "$tmp/does_not_exist.csv" "$tmp/out3_missing")"
check "t2 invalid input header status 3" "3" "$(run_clean_stations "$tmp/t3_invalid.csv" "$tmp/out3_missing")"

# Test 4: running on the same file does not alter it
printf '\xef\xbb\xbf%s\r\n' "$header" > "$tmp/t4.csv"
printf 'S1,Name    ,City1,State1    ,\r\n' >> "$tmp/t4.csv"
printf 'S2     ,Name,   City1,State1,Active\n' >> "$tmp/t4.csv"
printf 'S3,         Name,City1   ,   State1,inactive          ' >> "$tmp/t4.csv"
out="$tmp/out4a/clean_stations_good.csv"

check "t4a exit status 0" "0" "$(run_clean_stations "$tmp/t4.csv" "$tmp/out4a")"
check "t4a three rows" "3" "$(tail -n +2 "$out" | awk 'END { print NR }')"
check "t4a header" "$header" "$(head -n 1 "$out")"
check "t4a no \\r left" "0" "$(grep -c $'\r' "$out" || true)"
check "t4a no \xef\xbb\xbf left" "0" "$(grep -c $'\xef\xbb\xbf' "$out" || true)"
check "t4a blank status" "S1,Name,City1,State1," "$(grep '^S1' "$out")"
check "t4a active status" "S2,Name,City1,State1,Active" "$(grep '^S2' "$out")"
check "t4a inactive status" "S3,Name,City1,State1," "$(grep '^S3' "$out")"
check "t4a header rejected" "Reason,$header" "$(head -n 1 "$tmp/out4a/clean_stations_rejected.csv")"
check "t4a no rows rejected" "0" "$(tail -n +2 "$tmp/out4a/clean_stations_rejected.csv" | awk 'END { print NR }')"
check "t4a header city" "City,Stations" "$(head -n 1 "$tmp/out4a/cities.csv")"
check "t4a 1 city" "1" "$(tail -n +2 "$tmp/out4a/cities.csv" | awk 'END { print NR }')"
check "t4a city matches" "City1,3" "$(tail -n +2 "$tmp/out4a/cities.csv")"
check "t4a header state" "State,Cities,Stations" "$(head -n 1 "$tmp/out4a/states.csv")"
check "t4a 1 state" "1" "$(tail -n +2 "$tmp/out4a/states.csv" | awk 'END { print NR }')"
check "t4a state matches" "State1,1,3" "$(tail -n +2 "$tmp/out4a/states.csv")"

outb="$tmp/out4b/clean_stations_good.csv"

check "t4b exit status 0" "0" "$(run_clean_stations "$tmp/t4.csv" "$tmp/out4b")"
check "t4b three rows" "3" "$(tail -n +2 "$outb" | awk 'END { print NR }')"
check "t4b header" "$header" "$(head -n 1 "$outb")"
check "t4b no \\r left" "0" "$(grep -c $'\r' "$outb" || true)"
check "t4b no \xef\xbb\xbf left" "0" "$(grep -c $'\xef\xbb\xbf' "$outb" || true)"
check "t4b blank status" "S1,Name,City1,State1," "$(grep '^S1' "$outb")"
check "t4b active status" "S2,Name,City1,State1,Active" "$(grep '^S2' "$outb")"
check "t4b inactive status" "S3,Name,City1,State1," "$(grep '^S3' "$outb")"
check "t4b header rejected" "Reason,$header" "$(head -n 1 "$tmp/out4b/clean_stations_rejected.csv")"
check "t4b no rows rejected" "0" "$(tail -n +2 "$tmp/out4b/clean_stations_rejected.csv" | awk 'END { print NR }')"
check "t4b header city" "City,Stations" "$(head -n 1 "$tmp/out4b/cities.csv")"
check "t4b 1 city" "1" "$(tail -n +2 "$tmp/out4b/cities.csv" | awk 'END { print NR }')"
check "t4b city matches" "City1,3" "$(tail -n +2 "$tmp/out4b/cities.csv")"
check "t4b header state" "State,Cities,Stations" "$(head -n 1 "$tmp/out4b/states.csv")"
check "t4b 1 state" "1" "$(tail -n +2 "$tmp/out4b/states.csv" | awk 'END { print NR }')"
check "t4b state matches" "State1,1,3" "$(tail -n +2 "$tmp/out4b/states.csv")"

outc="$tmp/out4c/clean_stations_good.csv"

check "t4 2nd run exit status 0" "0" "$(run_clean_stations "$tmp/out4a/clean_stations_good.csv" "$tmp/out4c")"
check "t4 2nd run three rows" "3" "$(tail -n +2 "$outc" | awk 'END { print NR }')"
check "t4 2nd run header" "$header" "$(head -n 1 "$outc")"
check "t4 2nd run no \\r left" "0" "$(grep -c $'\r' "$outc" || true)"
check "t4 2nd run no \xef\xbb\xbf left" "0" "$(grep -c $'\xef\xbb\xbf' "$outc" || true)"
check "t4 2nd run blank status" "S1,Name,City1,State1," "$(grep '^S1' "$outc")"
check "t4 2nd run active status" "S2,Name,City1,State1,Active" "$(grep '^S2' "$outc")"
check "t4 2nd run inactive status" "S3,Name,City1,State1," "$(grep '^S3' "$outc")"
check "t4 2nd run header rejected" "Reason,$header" "$(head -n 1 "$tmp/out4c/clean_stations_rejected.csv")"
check "t4 2nd run no rows rejected" "0" "$(tail -n +2 "$tmp/out4c/clean_stations_rejected.csv" | awk 'END { print NR }')"
check "t4 2nd run header city" "City,Stations" "$(head -n 1 "$tmp/out4c/cities.csv")"
check "t4 2nd run 1 city" "1" "$(tail -n +2 "$tmp/out4c/cities.csv" | awk 'END { print NR }')"
check "t4 2nd run city matches" "City1,3" "$(tail -n +2 "$tmp/out4c/cities.csv")"
check "t4 2nd run header state" "State,Cities,Stations" "$(head -n 1 "$tmp/out4c/states.csv")"
check "t4 2nd run 1 state" "1" "$(tail -n +2 "$tmp/out4c/states.csv" | awk 'END { print NR }')"
check "t4 2nd run state matches" "State1,1,3" "$(tail -n +2 "$tmp/out4c/states.csv")"

check "t4 a b good" "" "$(diff "$out" "$outb")"
check "t4 a c good" "" "$(diff "$out" "$outc")"
check "t4 a b rejected" "" "$(diff "$tmp/out4a/clean_stations_rejected.csv" "$tmp/out4b/clean_stations_rejected.csv")"
check "t4 a c rejected" "" "$(diff "$tmp/out4a/clean_stations_rejected.csv" "$tmp/out4c/clean_stations_rejected.csv")"
check "t4 a b cities" "" "$(diff "$tmp/out4a/cities.csv" "$tmp/out4b/cities.csv")"
check "t4 a c cities" "" "$(diff "$tmp/out4a/cities.csv" "$tmp/out4c/cities.csv")"
check "t4 a b states" "" "$(diff "$tmp/out4a/states.csv" "$tmp/out4b/states.csv")"
check "t4 a c states" "" "$(diff "$tmp/out4a/states.csv" "$tmp/out4c/states.csv")"

# 5 Pipe
printf '\xef\xbb\xbf%s\r\n' "$header" > "$tmp/t5.csv"
printf 'S1,N"am,e"    ,"Ci,ty1","State,1  "  ,"  "\r\n' >> "$tmp/t5.csv"
printf 'S2     ,Name,   City1,State1,Active\n' >> "$tmp/t5.csv"
printf 'S3,         Name,City1   ,   State1,inactive          ' >> "$tmp/t5.csv"
out="$tmp/out5_dash/clean_stations_good.csv"
# -
pipe_dash_status=0
cat "$tmp/t5.csv" | bash "$scriptCleanStations" "-" "$tmp/out5_dash" 2> "$tmp/out5_dash.log" || pipe_dash_status=$?
check "t5 pipe via '-' exit status 0" "0" "$pipe_dash_status"
check "t5 pipe via '-' logs stdin checksum" "1" "$(grep -c 'clean_stations: input sha256 stdin' "$tmp/out5_dash.log" || true)"
check "t5 pipe via '-' three rows" "3" "$(tail -n +2 "$out" | awk 'END { print NR }')"
check "t5 pipe via '-' header" "$header" "$(head -n 1 "$out")"
check "t5 pipe via '-' no \\r left" "0" "$(grep -c $'\r' "$out" || true)"
check "t5 pipe via '-' no \xef\xbb\xbf left" "0" "$(grep -c $'\xef\xbb\xbf' "$out" || true)"
check "t5 pipe via '-' blank status, quotations" "S1,Name,City1,State1," "$(grep '^S1' "$out")"
check "t5 pipe via '-' active status" "S2,Name,City1,State1,Active" "$(grep '^S2' "$out")"
check "t5 pipe via '-' inactive status" "S3,Name,City1,State1," "$(grep '^S3' "$out")"
check "t5 pipe via '-' header rejected" "Reason,$header" "$(head -n 1 "$tmp/out5_dash/clean_stations_rejected.csv")"
check "t5 pipe via '-' no rows rejected" "0" "$(tail -n +2 "$tmp/out5_dash/clean_stations_rejected.csv" | awk 'END { print NR }')"
check "t5 pipe via '-' header city" "City,Stations" "$(head -n 1 "$tmp/out5_dash/cities.csv")"
check "t5 pipe via '-' 1 city" "1" "$(tail -n +2 "$tmp/out5_dash/cities.csv" | awk 'END { print NR }')"
check "t5 pipe via '-' city matches" "City1,3" "$(tail -n +2 "$tmp/out5_dash/cities.csv")"
check "t5 pipe via '-' header state" "State,Cities,Stations" "$(head -n 1 "$tmp/out5_dash/states.csv")"
check "t5 pipe via '-' 1 state" "1" "$(tail -n +2 "$tmp/out5_dash/states.csv" | awk 'END { print NR }')"
check "t5 pipe via '-' state matches" "State1,1,3" "$(tail -n +2 "$tmp/out5_dash/states.csv")"

# standard in
outdev="$tmp/out5_dev/clean_stations_good.csv"
pipe_dev_status=0
cat "$tmp/t5.csv" | bash "$scriptCleanStations" "/dev/stdin" "$tmp/out5_dev" 2> "$tmp/out5_dev.log" || pipe_dev_status=$?
check "t5 pipe via '/dev/stdin' exit status 0" "0" "$pipe_dev_status"
check "t5 pipe via '/dev/stdin' logs stdin checksum" "1" "$(grep -c 'clean_stations: input sha256 stdin' "$tmp/out5_dev.log" || true)"
check "t5 pipe via '/dev/stdin' three rows" "3" "$(tail -n +2 "$outdev" | awk 'END { print NR }')"
check "t5 pipe via '/dev/stdin' header" "$header" "$(head -n 1 "$outdev")"
check "t5 pipe via '/dev/stdin' no \\r left" "0" "$(grep -c $'\r' "$outdev" || true)"
check "t5 pipe via '/dev/stdin' no \xef\xbb\xbf left" "0" "$(grep -c $'\xef\xbb\xbf' "$outdev" || true)"
check "t5 pipe via '/dev/stdin' blank status, quotations" "S1,Name,City1,State1," "$(grep '^S1' "$outdev")"
check "t5 pipe via '/dev/stdin' active status" "S2,Name,City1,State1,Active" "$(grep '^S2' "$outdev")"
check "t5 pipe via '/dev/stdin' inactive status" "S3,Name,City1,State1," "$(grep '^S3' "$outdev")"
check "t5 pipe via '/dev/stdin' header rejected" "Reason,$header" "$(head -n 1 "$tmp/out5_dev/clean_stations_rejected.csv")"
check "t5 pipe via '/dev/stdin' no rows rejected" "0" "$(tail -n +2 "$tmp/out5_dev/clean_stations_rejected.csv" | awk 'END { print NR }')"
check "t5 pipe via '/dev/stdin' header city" "City,Stations" "$(head -n 1 "$tmp/out5_dev/cities.csv")"
check "t5 pipe via '/dev/stdin' 1 city" "1" "$(tail -n +2 "$tmp/out5_dev/cities.csv" | awk 'END { print NR }')"
check "t5 pipe via '/dev/stdin' city matches" "City1,3" "$(tail -n +2 "$tmp/out5_dev/cities.csv")"
check "t5 pipe via '/dev/stdin' header state" "State,Cities,Stations" "$(head -n 1 "$tmp/out5_dev/states.csv")"
check "t5 pipe via '/dev/stdin' 1 state" "1" "$(tail -n +2 "$tmp/out5_dev/states.csv" | awk 'END { print NR }')"
check "t5 pipe via '/dev/stdin' state matches" "State1,1,3" "$(tail -n +2 "$tmp/out5_dev/states.csv")"

# Test 6: a missing city shifts the columns (like station UP013): the row is rejected, not guessed
printf '%s\n' "$header" > "$tmp/t6.csv"
printf 'S1,Name,City1,State1,Active\n' >> "$tmp/t6.csv"
printf 'S2,Name,State1,Active,\n' >> "$tmp/t6.csv"
printf 'S3,Name,State1,Inactive,\n' >> "$tmp/t6.csv"
printf 'S4,Name,City2,State2,\n' >> "$tmp/t6.csv"
out6="$tmp/out6/clean_stations_good.csv"
rej6="$tmp/out6/clean_stations_rejected.csv"
check "t6 exit status 0" "0" "$(run_clean_stations "$tmp/t6.csv" "$tmp/out6")"
check "t6 two rows accepted" "2" "$(tail -n +2 "$out6" | awk 'END { print NR }')"
check "t6 normal active row kept" "S1,Name,City1,State1,Active" "$(grep '^S1' "$out6")"
check "t6 normal blank-status row kept" "S4,Name,City2,State2," "$(grep '^S4' "$out6")"
check "t6 two rows rejected" "2" "$(tail -n +2 "$rej6" | awk 'END { print NR }')"
check "t6 shifted Active row rejected with reason" "shifted_columns_missing_city,S2,Name,State1,Active," "$(grep '^shifted' "$rej6" | grep ',S2,')"
check "t6 shifted Inactive row rejected with reason" "shifted_columns_missing_city,S3,Name,State1,Inactive," "$(grep '^shifted' "$rej6" | grep ',S3,')"
check "t6 shifted row not in good file" "0" "$(grep -c '^S2\|^S3' "$out6" || true)"
check "t6 no fake Active state" "0" "$(tail -n +2 "$tmp/out6/states.csv" | grep -c '^Active,' || true)"

printf '\n%s passed, %s failed\n' "$passed" "$failed"
if [[ $failed -gt 0 ]]; then
  exit 1
fi