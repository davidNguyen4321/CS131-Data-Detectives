#!/usr/bin/env bash
# test_robustness.sh - Tests for robustness.sh using small hand-made inputs with known answers.
# Usage (from the project root): bash scripts/test_robustness.sh
set -euo pipefail

script="scripts/robustness.sh"
if [[ ! -r "$script" ]]; then
  echo "Error (Permission): $script not found. Run this from the project root." >&2
  exit 2
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
passed=0
failed=0

# check NAME EXPECTED ACTUAL
check() {
  if [[ "$2" == "$3" ]]; then
    printf 'PASS  %s\n' "$1"; passed=$((passed + 1))
  else
    printf 'FAIL  %s (expected [%s], got [%s])\n' "$1" "$2" "$3"; failed=$((failed + 1))
  fi
}

# status of: bash robustness.sh ARGS...
run_status() { local s=0; bash "$script" "$@" > /dev/null 2>&1 || s=$?; echo "$s"; }

hdr="City,Date,PM2.5,PM10,NO,NO2,NOx,NH3,CO,SO2,O3,Benzene,Toluene,Xylene,AQI,AQI_Bucket,Year,Month"
mk() { # mk CITY YEAR MONTH AQI COUNT -> rows with 12 pollutant values of 1
  local i; for ((i = 1; i <= $5; i++)); do
    printf '%s,%s-%s-%02d,1,1,1,1,1,1,1,1,1,1,1,1,%s,Poor,%s,%s\n' "$1" "$2" "$3" "$i" "$4" "$2" "$3"
  done
}

mkdir -p "$tmp/c/city_day"
{
  echo "$hdr"
  # CityA: 35 days in every period, 2015-2020
  for y in 2015 2016 2017 2018 2019 2020; do
    if [[ $y == 2020 ]]; then jf=180; am=100; else jf=200; am=200; fi
    mk CityA $y 01 $jf 35; mk CityA $y 04 $am 35
  done
  # CityB: 2019 and 2020 only (not in the constant panel)
  mk CityB 2019 01 100 35; mk CityB 2019 04 100 35; mk CityB 2020 01 100 35; mk CityB 2020 04 90 35
} > "$tmp/c/city_day/clean_aqi_good.csv"
{
  echo "Warning,$hdr"
  echo "outlier_field_3,CityA,2019-04-30,1,1,1,1,1,1,1,1,1,1,1,1,9999,Poor,2019,04"
  echo "aqi_bucket_conflict,CityA,2019-04-29,1,1,1,1,1,1,1,1,1,1,1,1,200,Poor,2019,04"
} > "$tmp/c/city_day/clean_aqi_caution.csv"

# Test 1: valid input
check "t1 exit status 0" "0" "$(run_status "$tmp/c" "$tmp/o1")"
q4="$tmp/o1/q4_constant_city_trend.csv"; q5="$tmp/o1/q5_lockdown_vs_baseline.csv"
check "t1 q4 header" "Year,PanelAvgAQI,PanelCities,PanelDays,AllCitiesAvgAQI" "$(head -n 1 "$q4")"
check "t1 q4 six years" "6" "$(tail -n +2 "$q4" | awk 'END { print NR }')"
check "t1 q4 panel is only CityA" "1" "$(sed -n 2p "$q4" | cut -d ',' -f 3)"
check "t1 q4 2019 uses bucket-conflict row, drops outlier row" "71" "$(grep '^2019,' "$q4" | cut -d ',' -f 4)"
check "t1 q4 2019 panel avg 200" "200.00" "$(grep '^2019,' "$q4" | cut -d ',' -f 2)"
check "t1 q4 2020 panel avg 140" "140.00" "$(grep '^2020,' "$q4" | cut -d ',' -f 2)"
check "t1 q5 header" "City,JanFeb2019,JanFeb2020,BaselineChangePct,AprMay2019,AprMay2020,LockdownChangePct,ExtraChangePts" "$(head -n 1 "$q5")"
check "t1 q5 CityA baseline -10" "-10.00" "$(grep '^CityA,' "$q5" | cut -d ',' -f 4)"
check "t1 q5 CityA lockdown -50" "-50.00" "$(grep '^CityA,' "$q5" | cut -d ',' -f 7)"
check "t1 q5 CityA extra -40" "-40.00" "$(grep '^CityA,' "$q5" | cut -d ',' -f 8)"
check "t1 q5 CityB extra -10" "-10.00" "$(grep '^CityB,' "$q5" | cut -d ',' -f 8)"
check "t1 q5 pooled row last" "ALL_MATCHED_CITIES(2)" "$(tail -n 1 "$q5" | cut -d ',' -f 1)"

# Test 2: city with too few days in one period is left out of Check 2
mkdir -p "$tmp/d/city_day"
{ echo "$hdr"; mk CityC 2019 01 100 35; mk CityC 2019 04 100 35; mk CityC 2020 01 100 35; mk CityC 2020 04 90 5; } > "$tmp/d/city_day/clean_aqi_good.csv"
echo "Warning,$hdr" > "$tmp/d/city_day/clean_aqi_caution.csv"
check "t2 exit status 0" "0" "$(run_status "$tmp/d" "$tmp/o2")"
check "t2 q5 has no city rows" "1" "$(awk 'END { print NR }' "$tmp/o2/q5_lockdown_vs_baseline.csv")"

# Test 3: appends to analysis.txt when it exists
printf 'existing\n' > "$tmp/o3.txt"; mkdir -p "$tmp/o3"; cp "$tmp/o3.txt" "$tmp/o3/analysis.txt"
check "t3 exit status 0" "0" "$(run_status "$tmp/c" "$tmp/o3")"
check "t3 analysis.txt keeps old line" "existing" "$(head -n 1 "$tmp/o3/analysis.txt")"
check "t3 analysis.txt gets q4 title" "1" "$(grep -c '== q4_constant_city_trend.csv ==' "$tmp/o3/analysis.txt")"

# Test 4: invalid input
check "t4 no arguments exits 2" "2" "$(run_status)"
check "t4 one argument exits 2" "2" "$(run_status "$tmp/c")"
check "t4 three arguments exits 2" "2" "$(run_status "$tmp/c" "$tmp/o4" extra)"
check "t4 missing input exits 2" "2" "$(run_status "$tmp/nope" "$tmp/o4")"
mkdir -p "$tmp/e/city_day"
echo "$hdr" > "$tmp/e/city_day/clean_aqi_good.csv"; echo "Warning,$hdr" > "$tmp/e/city_day/clean_aqi_caution.csv"
check "t4 no usable rows exits 1" "1" "$(run_status "$tmp/e" "$tmp/o5")"
check "t4 no leftover temp files" "0" "$(find "$tmp/o1" -name '.rob_*' | wc -l | tr -d ' ')"

printf '\n%d passed, %d failed\n' "$passed" "$failed"
[[ "$failed" -eq 0 ]]
