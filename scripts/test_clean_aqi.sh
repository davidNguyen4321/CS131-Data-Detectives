#!/usr/bin/env bash
# test_clean_aqi.sh - Tests for clean_aqi.sh using small hand-made inputs.
# Usage (from the project root): bash scripts/test_clean_aqi.sh

set -euo pipefail

scriptNormalize="scripts/normalize.sh"
if [[ ! -x "$scriptNormalize" ]]; then
    echo "Error (Permission): normalize.sh is not executable. Please verify that scripts/normalize.sh exists and is executable. (Run this from the project root)" >&2
    exit 2
fi

scriptCleanAqi="scripts/clean_aqi.sh"
if [[ ! -x "$scriptCleanAqi" ]]; then
    echo "Error (Permission): clean_aqi.sh is not executable. Please verify that scripts/clean_aqi.sh exists and is executable. (Run this from the project root)" >&2
    exit 2
fi

scriptCleanQuote="scripts/clean_quotes.sh"
if [[ ! -x "$scriptCleanQuote" ]] && [[ ! -w "$scriptCleanQuote" ]] && [[ ! -r "$scriptCleanQuote" ]]; then
    echo "Error (Permission): clean_quotes.sh is not executable, writable, or readable. Please verify that scripts/clean_quotes.sh exists and is executable, writable, and readable. (Run this from the project root)" >&2
    exit 2
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

headerUnnormalized="City,Date,PM2.5,PM10,NO,NO2,NOx,NH3,CO,SO2,O3,Benzene,Toluene,Xylene,AQI,AQI_Bucket"
headerNormalized="City,Date,PM2.5,PM10,NO,NO2,NOx,NH3,CO,SO2,O3,Benzene,Toluene,Xylene,AQI,AQI_Bucket,Year,Month"
headerDatetimeUnnormalized="City,Datetime,PM2.5,PM10,NO,NO2,NOx,NH3,CO,SO2,O3,Benzene,Toluene,Xylene,AQI,AQI_Bucket"
headerDatetimeNormalized="City,Datetime,PM2.5,PM10,NO,NO2,NOx,NH3,CO,SO2,O3,Benzene,Toluene,Xylene,AQI,AQI_Bucket,Year,Month,Hour"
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

# run_pipeline INPUT OUTDIR MODE: runs normalize then clean_aqi
run_pipeline() {
  local status=0
  local tmp="$1"
  local input="$2"
  local output="$3"
  local outdir="${tmp}/${output}"
  local mode="$4"
  bash "$scriptNormalize" "${tmp}/${input}.csv" "${outdir}" 2> "${outdir}_normalize.log"
  bash "$scriptCleanAqi" "${outdir}/${input}_normalized.csv" "${outdir}" "${mode}" 2> "${outdir}_clean_aqi.log" || status=$?
  echo "$status"
}

# run_direct INPUT OUTDIR MODE: runs clean_aqi
run_clean_aqi() {
  local status=0
  local tmp="$1"
  local input="$2"
  local output="$3"
  local outdir="${tmp}/${output}"
  local mode="$4"
  bash "$scriptCleanAqi" "${tmp}/${input}" "${outdir}" "${mode}" 2> "${outdir}_clean_aqi.log" || status=$?
  echo "$status"
}

# Test 1: Windows line endings, blank link, different aqi
printf '%s\r\n' "$headerUnnormalized" > "$tmp/t1.csv"
printf 'Delhi,1/2/15,35.81,51.71,22.9,27.43,52.33,22.9,0.71,1.14,15.75,,,,62,Satisfactory\r\n' >> "$tmp/t1.csv"
printf 'Agra,12/31/19,,,,,,,,,,,,,,\r\n' >> "$tmp/t1.csv"

good="$tmp/out1/clean_aqi_good.csv"
caution="$tmp/out1/clean_aqi_caution.csv"
rejected="$tmp/out1/clean_aqi_rejected.csv"

check "t1 pipeline exit status 0" "0" "$(run_pipeline "$tmp" "t1" "out1" "date")"
check "t1 one row good" "1" "$(tail -n +2 "$good" | awk 'END { print NR }')"
check "t1 no row caution" "0" "$(tail -n +2 "$caution" | awk 'END { print NR }')"
check "t1 one row rejected" "1" "$(tail -n +2 "$rejected" | awk 'END { print NR }')"
check "t1 no \\r left good" "0" "$(grep -c $'\r' "$good" || true)"
check "t1 no \\r left caution" "0" "$(grep -c $'\r' "$caution" || true)"
check "t1 no \\r left rejected" "0" "$(grep -c $'\r' "$rejected" || true)"
check "t1 calculation Delhi" "Delhi,2015-01-02,35.81,51.71,22.9,27.43,52.33,22.9,0.71,1.14,15.75,,,,65,Satisfactory,2015,01" "$(grep '^Delhi' "$good")"
check "t1 blanks stay blank" "no_data,Agra,2019-12-31,,,,,,,,,,,,,,,2019,12" "$(grep '^no_data' "$rejected")"
check "t1 places Delhi " "2015-01-02,2015-01-02,1" "$(awk -F',' '$1=="Delhi" {print $2","$3","$4}' "$tmp/out1/places.csv")"
check "t1 places Agra " "" "$(awk -F',' '$1=="Agra" {print $2","$3","$4}' "$tmp/out1/places.csv")"

# Test 2: argument validation, header error
printf '%s\n' "$headerNormalized" > "$tmp/t2.csv"
printf 'Delhi,2015-01-01,30,,,,,,,,,,,,,50,Good,2015,01\n' >> "$tmp/t2.csv"

no_mode_status=0
#Manually run because function requires a mode
bash "$scriptCleanAqi" "$tmp/t2_valid.csv" "$tmp/out2_args" 2>/dev/null || no_mode_status=$?
check "t2 missing mode arg status 2" "2" "$no_mode_status"
check "t2 unreadable input status 2" "2" "$(run_clean_aqi "$tmp" "does_not_exist.csv" "out2_missing" "date")"
check "t2 invalid mode status 2" "2" "$(run_clean_aqi "$tmp" "t2.csv" "out2_mode" "hourly")"
check "t2 wrong column count for date mode status 3" "3" "$(run_clean_aqi "$tmp" "t2.csv" "out2_header" "datetime")"

# Test 3: Breakpoints and outliers and caution and rejected okay theres a decent amount

printf '%s\n' "$headerNormalized" > "$tmp/t3.csv"
printf 'GoodCity,2016-01-01,30,50,,,40,200,1,40,50,,,,50,Good,2016,01\n' >> "$tmp/t3.csv"
#outlier because every other city has 30 pm2.5
printf 'SatCity,2016-01-02,60,50,,,40,,,,,,,,100,Satisfactory,2016,01\n' >> "$tmp/t3.csv"
printf 'ModCity,2016-01-03,30,250,,,40,,,,,,,,200,Moderate,2016,01\n' >> "$tmp/t3.csv"
printf 'PoorCity,2016-01-04,30,,,,40,,17,,,,,,300,Poor,2016,01\n' >> "$tmp/t3.csv"
printf 'VPoorCity,2016-01-05,30,,,,40,,,1600,,,,,400,Very Poor,2016,01\n' >> "$tmp/t3.csv"
printf 'SevCity,2016-01-06,30,,,,40,,,,1288,,,,500,Severe,2016,01\n' >> "$tmp/t3.csv"
printf 'NH3City,2016-01-07,30,,,,,1200,1,,,,,,300,Poor,2016,01\n' >> "$tmp/t3.csv"
#outlier because every other city has 40 NOx
printf 'NOxCity,2016-01-08,30,,,,400,,1,,,,,,400,Very Poor,2016,01\n' >> "$tmp/t3.csv"

#I should probably write a function to automate this
check "t3 breakpoints exit status 0" "0" "$(run_clean_aqi "$tmp" "t3.csv" "out3" "date")"

check "t3 6 rows in good" "6" "$(tail -n +2 "$tmp/out3/clean_aqi_good.csv" | awk 'END { print NR }')"
check "t3 Good boundary in good (50)" "50,Good" "$(awk -F',' '$1=="GoodCity" {print $15","$16}' "$tmp/out3/clean_aqi_good.csv")"
check "t3 Satisfactory boundary not in good (100)" "" "$(awk -F',' '$1=="SatCity" {print $15","$16}' "$tmp/out3/clean_aqi_good.csv")"
check "t3 Moderate boundary in good (200)" "200,Moderate" "$(awk -F',' '$1=="ModCity" {print $15","$16}' "$tmp/out3/clean_aqi_good.csv")"
check "t3 Poor boundary in good(300)" "300,Poor" "$(awk -F',' '$1=="PoorCity" {print $15","$16}' "$tmp/out3/clean_aqi_good.csv")"
check "t3 Very Poor boundary in good (400)" "400,Very Poor" "$(awk -F',' '$1=="VPoorCity" {print $15","$16}' "$tmp/out3/clean_aqi_good.csv")"
check "t3 Severe O3 formula in good (500)" "500,Severe" "$(awk -F',' '$1=="SevCity" {print $15","$16}' "$tmp/out3/clean_aqi_good.csv")"
check "t3 NH3 breakpoint in good (300)" "300,Poor" "$(awk -F',' '$1=="NH3City" {print $15","$16}' "$tmp/out3/clean_aqi_good.csv")"
check "t3 NOx breakpoint not in good (400)" "" "$(awk -F',' '$1=="NOxCity" {print $15","$16}' "$tmp/out3/clean_aqi_good.csv")"

check "t3 2 rows in caution" "2" "$(tail -n +2 "$tmp/out3/clean_aqi_caution.csv" | awk 'END { print NR }')"
check "t3 Good boundary not in caution (50)" "" "$(awk -F',' '$2=="GoodCity" {print $16","$17}' "$tmp/out3/clean_aqi_caution.csv")"
check "t3 Satisfactory boundary in caution (100)" "100,Satisfactory" "$(awk -F',' '$2=="SatCity" {print $16","$17}' "$tmp/out3/clean_aqi_caution.csv")"
check "t3 Moderate boundary not in caution (200)" "" "$(awk -F',' '$2=="ModCity" {print $16","$17}' "$tmp/out3/clean_aqi_caution.csv")"
check "t3 Poor boundary not in caution (300)" "" "$(awk -F',' '$2=="PoorCity" {print $16","$17}' "$tmp/out3/clean_aqi_caution.csv")"
check "t3 Very Poor boundary not in caution (400)" "" "$(awk -F',' '$2=="VPoorCity" {print $16","$17}' "$tmp/out3/clean_aqi_caution.csv")"
check "t3 Severe O3 formula not in caution (500)" "" "$(awk -F',' '$2=="SevCity" {print $16","$17}' "$tmp/out3/clean_aqi_caution.csv")"
check "t3 NH3 breakpoint not in caution (300)" "" "$(awk -F',' '$2=="NH3City" {print $16","$17}' "$tmp/out3/clean_aqi_caution.csv")"
check "t3 NOx breakpoint in caution (400)" "400,Very Poor" "$(awk -F',' '$2=="NOxCity" {print $16","$17}' "$tmp/out3/clean_aqi_caution.csv")"

check "t3 0 rows in rejectd" "0" "$(tail -n +2 "$tmp/out3/clean_aqi_rejected.csv" | awk 'END { print NR }')"
check "t3 Good boundary not in rejected (50)" "" "$(awk -F',' '$2=="GoodCity" {print $16","$17}' "$tmp/out3/clean_aqi_rejected.csv")"
check "t3 Satisfactory boundary not in rejected (100)" "" "$(awk -F',' '$2=="SatCity" {print $16","$17}' "$tmp/out3/clean_aqi_rejected.csv")"
check "t3 Moderate boundary not in rejected (200)" "" "$(awk -F',' '$2=="ModCity" {print $16","$17}' "$tmp/out3/clean_aqi_rejected.csv")"
check "t3 Poor boundary not in rejected (300)" "" "$(awk -F',' '$2=="PoorCity" {print $16","$17}' "$tmp/out3/clean_aqi_rejected.csv")"
check "t3 Very Poor boundary not in rejected (400)" "" "$(awk -F',' '$2=="VPoorCity" {print $16","$17}' "$tmp/out3/clean_aqi_rejected.csv")"
check "t3 Severe O3 formula not in rejected (500)" "" "$(awk -F',' '$2=="SevCity" {print $16","$17}' "$tmp/out3/clean_aqi_rejected.csv")"
check "t3 NH3 breakpoint not in rejected (300)" "" "$(awk -F',' '$2=="NH3City" {print $16","$17}' "$tmp/out3/clean_aqi_rejected.csv")"
check "t3 NOx breakpoint in rejected (400)" "" "$(awk -F',' '$2=="NOxCity" {print $16","$17}' "$tmp/out3/clean_aqi_rejected.csv")"

#Test 4: aqi cannot be verified
printf '%s\n' "$headerNormalized" > "$tmp/t4.csv"
printf 'LessThanThreePollutants,2017-01-01,90,,,,40,,,,,,,,75,Satisfactory,2017,01\n' >> "$tmp/t4.csv"
printf 'NoPM,2017-01-02,,,,,400,1200,17,1600,748,,,,60,Satisfactory,2017,01\n' >> "$tmp/t4.csv"
printf 'BlankAQI,2017-01-03,30,,,,40,,1,,,,,,,,2017,01\n' >> "$tmp/t4.csv"

check "t4 prerequisites exit status 0" "0" "$(run_clean_aqi "$tmp" "t4.csv" "out4" "date")"
check "t4 <3 pollutants and original aqi" "75,Satisfactory" "$(awk -F',' '$1=="LessThanThreePollutants" {print $15","$16}' "$tmp/out4/clean_aqi_good.csv")"
check "t4 missing PM and original aqi" "60,Satisfactory" "$(awk -F',' '$1=="NoPM" {print $15","$16}' "$tmp/out4/clean_aqi_good.csv")"
check "t4 blank AQI is updated" "50,Good" "$(awk -F',' '$1=="BlankAQI" {print $15","$16}' "$tmp/out4/clean_aqi_good.csv")"

#test 5: caution
printf '%s\n' "$headerNormalized" > "$tmp/t5.csv"
printf 'MinorCity,2018-01-01,30,50,,,40,,,,,,,,80,Good,2018,01\n' >> "$tmp/t5.csv"
printf 'MajorCity,2018-01-02,30,50,,,40,,,,,,,,120,Good,2018,01\n' >> "$tmp/t5.csv"
printf 'BucketCity,2018-01-03,30,50,,,40,,,,,,,,50,Severe,2018,01\n' >> "$tmp/t5.csv"
#Exissts purely so that doesn't exit from there being no valid rows
printf 'ValidCity,2018-01-04,30,50,,,40,,,,,,,,49,Good,2018,01\n' >> "$tmp/t5.csv"

check "t5 caution exit status 0" "0" "$(run_clean_aqi "$tmp" "t5.csv" "out5" "date")"
check "t5 minor_aqi_conflict " "minor_aqi_conflict,MinorCity,50,Good" "$(awk -F',' '$2=="MinorCity" {print $1","$2","$16","$17}' "$tmp/out5/clean_aqi_caution.csv")"
check "t5 major_aqi_conflict " "major_aqi_conflict,MajorCity,50,Good" "$(awk -F',' '$2=="MajorCity" {print $1","$2","$16","$17}' "$tmp/out5/clean_aqi_caution.csv")"
check "t5 aqi_bucket_conflict " "aqi_bucket_conflict,BucketCity,50,Good" "$(awk -F',' '$2=="BucketCity" {print $1","$2","$16","$17}' "$tmp/out5/clean_aqi_caution.csv")"
check "t5 no_caution " "50,Good" "$(awk -F',' '$1=="ValidCity" {print $15","$16}' "$tmp/out5/clean_aqi_good.csv")"
check "t5 places minor_aqi_conflict " "" "$(awk -F',' '$1=="MinorCity" {print $2","$3","$4}' "$tmp/out5/places.csv")"
check "t5 places major_aqi_conflict " "" "$(awk -F',' '$1=="MajorCity" {print $2","$3","$4}' "$tmp/out5/places.csv")"
check "t5 places aqi_bucket_conflict " "" "$(awk -F',' '$1=="MajorCity" {print $2","$3","$4}' "$tmp/out5/places.csv")"
check "t5 places no_caution " "2018-01-04,2018-01-04,1" "$(awk -F',' '$1=="ValidCity" {print $2","$3","$4}' "$tmp/out5/places.csv")"

#test 6: the original test 5 (I forgot to have at least one valid row)
printf '%s\n' "$headerNormalized" > "$tmp/t6.csv"
printf 'MinorCity,2018-01-01,30,50,,,40,,,,,,,,80,Good,2018,01\n' >> "$tmp/t6.csv"
printf 'MajorCity,2018-01-02,30,50,,,40,,,,,,,,120,Good,2018,01\n' >> "$tmp/t6.csv"
printf 'BucketCity,2018-01-03,30,50,,,40,,,,,,,,50,Severe,2018,01\n' >> "$tmp/t6.csv"

check "t6 caution exit status 1" "1" "$(run_clean_aqi "$tmp" "t6.csv" "out6" "date")"
[ ! -e "$tmp/out6/clean_aqi_good.csv" ] && status2=0 || status2=$?
check "t6 good does not exist" "0" "$status2"
[ ! -e "$tmp/out6/clean_aqi_caution.csv" ] && status2=0 || status2=$?
check "t6 caution does not exist" "0" "$status2"
[ ! -e "$tmp/out6/clean_aqi_rejected.csv" ] && status2=0 || status2=$?
check "t6 rejected does not exist" "0" "$status2"
[ ! -e "$tmp/out6/places.csv" ] && status2=0 || status2=$?
check "t6 places does not exist" "0" "$status2"

#7: reject, all of them.
printf '%s\n' "$headerNormalized" > "$tmp/t7.csv"
printf 'BadFields,2019-01-01,10,20\n' >> "$tmp/t7.csv"
printf ',2019-01-01,10,,,,,,,,,,,,50,Good,2019,01\n' >> "$tmp/t7.csv"
printf 'NoDate,,10,,,,,,,,,,,,50,Good,2019,01\n' >> "$tmp/t7.csv"
printf 'BadYear,2019-01-01,10,,,,,,,,,,,,50,Good,abc,01\n' >> "$tmp/t7.csv"
printf 'BadMonth,2019-01-01,10,,,,,,,,,,,,50,Good,2019,jan\n' >> "$tmp/t7.csv"
printf 'NonNum,2019-01-01,xyz,,,,,,,,,,,,50,Good,2019,01\n' >> "$tmp/t7.csv"
printf 'NegNum,2019-01-01,-5.2,,,,,,,,,,,,50,Good,2019,01\n' >> "$tmp/t7.csv"
printf 'BadBucket,2019-01-01,10,,,,,,,,,,,,,Hazardous,2019,01\n' >> "$tmp/t7.csv"

check "t7 zero good rows status 1" "1" "$(run_clean_aqi "$tmp" "t7.csv" "out7_empty" "date")"
[ ! -e "$tmp/out7/clean_aqi_good.csv" ] && status2=0 || status2=$?
check "t7 good does not exist" "0" "$status2"
[ ! -e "$tmp/out7/clean_aqi_caution.csv" ] && status2=0 || status2=$?
check "t7 caution does not exist" "0" "$status2"
[ ! -e "$tmp/out7/clean_aqi_rejected.csv" ] && status2=0 || status2=$?
check "t7 rejected does not exist" "0" "$status2"
[ ! -e "$tmp/out7/places.csv" ] && status2=0 || status2=$?
check "t7 places does not exist" "0" "$status2"

printf 'NotRejectedPlease,2018-01-04,30,50,,,40,,,,,,,,49,Good,2018,01\n' >> "$tmp/t7.csv"
check "t7 with one good status 0" "0" "$(run_clean_aqi "$tmp" "t7.csv" "out7" "date")"
check "t7 field_count_4" "1" "$(grep -c '^field_count_4,' "$tmp/out7/clean_aqi_rejected.csv" || true)"
check "t7 missing_key" "1" "$(grep -c '^missing_key,' "$tmp/out7/clean_aqi_rejected.csv" || true)"
check "t7 invalid_date" "1" "$(grep -c '^invalid_date,' "$tmp/out7/clean_aqi_rejected.csv" || true)"
check "t7 invalid_year" "1" "$(grep -c '^invalid_year,' "$tmp/out7/clean_aqi_rejected.csv" || true)"
check "t7 invalid_month" "1" "$(grep -c '^invalid_month,' "$tmp/out7/clean_aqi_rejected.csv" || true)"
check "t7 non_numeric_column_3" "1" "$(grep -c '^non_numeric_column_3,' "$tmp/out7/clean_aqi_rejected.csv" || true)"
check "t7 negative_number_column_3" "1" "$(grep -c '^negative_number_column_3,' "$tmp/out7/clean_aqi_rejected.csv" || true)"
check "t7 unknown_aqi_bucket" "1" "$(grep -c '^unknown_aqi_bucket,' "$tmp/out7/clean_aqi_rejected.csv" || true)"
check "t7 good " "1" "$(grep -c '^NotRejectedPlease,' "$tmp/out7/clean_aqi_good.csv" || true)"
check "t7 place good " "1" "$(grep -c '^NotRejectedPlease,' "$tmp/out7/places.csv" || true)"
check "t7 1 row in good" "1" "$(tail -n +2 "$tmp/out7/clean_aqi_good.csv" | awk 'END { print NR }')"
check "t7 0 row in caution" "0" "$(tail -n +2 "$tmp/out7/clean_aqi_caution.csv" | awk 'END { print NR }')"
check "t7 8 row in reject" "8" "$(tail -n +2 "$tmp/out7/clean_aqi_rejected.csv" | awk 'END { print NR }')"
check "t7 1 row in place" "1" "$(tail -n +2 "$tmp/out7/places.csv" | awk 'END { print NR }')"
[ ! -e "$tmp/out7/clean_aqi_good.csv" ] && status2=1 || status2=$?
check "t7 good exist" "1" "$status2"
[ ! -e "$tmp/out7/clean_aqi_caution.csv" ] && status2=1 || status2=$?
check "t7 caution exist" "1" "$status2"
[ ! -e "$tmp/out7/clean_aqi_rejected.csv" ] && status2=1 || status2=$?
check "t7 rejected exist" "1" "$status2"
[ ! -e "$tmp/out7/places.csv" ] && status2=1 || status2=$?
check "t7 places exist" "1" "$status2"

#8: outlier
printf '%s\n' "$headerNormalized" > "$tmp/t8.csv"
for d in 01 02 03 04 05 06 07 08 09; do
  printf 'Name,2020-01-%s,30,,,,,,,,,1.%s,,,50,Good,2020,01\n' "$d" "$d" >> "$tmp/t8.csv"
done
printf 'Name,2020-01-10,30,,,,,,,,,999.0,,,50,Good,2020,01\n' >> "$tmp/t8.csv"
printf 'DifferentName,2020-02-01,30,,,,,,,,,1.1,,,50,Good,2020,02\n' >> "$tmp/t8.csv"

check "t8 outlier exit status 0" "0" "$(run_clean_aqi "$tmp" "t8.csv" "out8" "date")"
check "t8 outlier in caution" "1" "$(grep -c '^outlier_field_12,Name,2020-01-10,' "$tmp/out8/clean_aqi_caution.csv" || true)"
check "t8 places.csv header" "Place,Firstdate,Lastdate,Rows" "$(head -n 1 "$tmp/out8/places.csv")"
check "t8 places.csv name summary" "Name,2020-01-01,2020-01-09,9" "$(grep '^Name,' "$tmp/out8/places.csv")"
check "t8 places.csv differentname summary" "DifferentName,2020-02-01,2020-02-01,1" "$(grep '^DifferentName,' "$tmp/out8/places.csv")"

#9: datetime
printf '%s\n' "$headerDatetimeNormalized" > "$tmp/t9.csv"
printf 'Mumbai,2020-05-01 14:00:00,30,50,,,40,,,,,,,,50,Good,2020,05,14\n' >> "$tmp/t9.csv"
printf 'Mumbai,2020-05-01 15:00:00,30,50,,,40,,,,,,,,50,Good,2020,05,bad\n' >> "$tmp/t9.csv"

#no normalize method for datetime to do this automatically
stdin_status=0
bash "$scriptCleanAqi" "$tmp/t9.csv" "$tmp/out9" "datetime" < "$tmp/t9.csv" 2> "$tmp/out9_clean_aqi.log" || stdin_status=$?
check "t9 datetime stdin exit status 0" "0" "$stdin_status"
check "t9 invalid_hour rejected" "1" "$(grep -c '^invalid_hour,Mumbai,2020-05-01 15:00:00,' "$tmp/out9/clean_aqi_rejected.csv" || true)"
check "t9 places.csv datetime header" "Place,Firstdatetime,Lastdatetime,Rows" "$(head -n 1 "$tmp/out9/places.csv")"
check "t9 places.csv Mumbai row" "Mumbai,2020-05-01 14:00:00,2020-05-01 14:00:00,1" "$(grep '^Mumbai,' "$tmp/out9/places.csv")"

#10 pipe
printf '%s\n' "$headerNormalized" > "$tmp/t10.csv"
printf 'Kolkata,2020-06-15,30,50,,,40,,,,,,,,50,Good,2020,06\n' >> "$tmp/t10.csv"
printf 'Chennai,2020-06-16,60,50,,,40,,,,,,,,100,Satisfactory,2020,06\n' >> "$tmp/t10.csv"

#normal
check "t10 normal exit status 0" "0" "$(run_clean_aqi "$tmp" "t10.csv" "out10_normal" "date")"
check "t10 normal produces 2 good rows" "2" "$(tail -n +2 "$tmp/out10_normal/clean_aqi_good.csv" | awk 'END { print NR }')"
check "t10 normal Kolkata output" "Kolkata,2020-06-15,30,50,,,40,,,,,,,,50,Good,2020,06" "$(grep '^Kolkata,' "$tmp/out10_normal/clean_aqi_good.csv")"

#normal2
check "t10 normal2 exit status 0" "0" "$(run_clean_aqi "$tmp" "t10.csv" "out10_normal2" "date")"
check "t10 normal2 produces 2 good rows" "2" "$(tail -n +2 "$tmp/out10_normal2/clean_aqi_good.csv" | awk 'END { print NR }')"
check "t10 normal2 Kolkata output" "Kolkata,2020-06-15,30,50,,,40,,,,,,,,50,Good,2020,06" "$(grep '^Kolkata,' "$tmp/out10_normal2/clean_aqi_good.csv")"

#normal3
check "t10 normal3 exit status 0" "0" "$(run_clean_aqi "$tmp" "out10_normal2/clean_aqi_good.csv" "out10_normal3" "date")"
check "t10 normal3 produces 2 good rows" "2" "$(tail -n +2 "$tmp/out10_normal3/clean_aqi_good.csv" | awk 'END { print NR }')"
check "t10 normal3 Kolkata output" "Kolkata,2020-06-15,30,50,,,40,,,,,,,,50,Good,2020,06" "$(grep '^Kolkata,' "$tmp/out10_normal3/clean_aqi_good.csv")"

# -
pipe_dash_status=0
cat "$tmp/t10.csv" | bash "$scriptCleanAqi" "-" "$tmp/out10_dash" "date" 2> "$tmp/out10_dash.log" || pipe_dash_status=$?
check "t10 pipe via '-' exit status 0" "0" "$pipe_dash_status"
check "t10 pipe via '-' logs stdin checksum" "1" "$(grep -c 'clean_aqi: input sha256 stdin' "$tmp/out10_dash.log" || true)"
check "t10 pipe via '-' produces 2 good rows" "2" "$(tail -n +2 "$tmp/out10_dash/clean_aqi_good.csv" | awk 'END { print NR }')"
check "t10 pipe via '-' Kolkata output" "Kolkata,2020-06-15,30,50,,,40,,,,,,,,50,Good,2020,06" "$(grep '^Kolkata,' "$tmp/out10_dash/clean_aqi_good.csv")"

# standard in
pipe_dev_status=0
cat "$tmp/t10.csv" | bash "$scriptCleanAqi" "/dev/stdin" "$tmp/out10_dev" "date" 2> "$tmp/out10_dev.log" || pipe_dev_status=$?
check "t10 pipe via '/dev/stdin' exit status 0" "0" "$pipe_dev_status"
check "t10 pipe via '/dev/stdin' logs stdin checksum" "1" "$(grep -c 'clean_aqi: input sha256 stdin' "$tmp/out10_dev.log" || true)"
check "t10 pipe via '/dev/stdin' produces 2 good rows" "2" "$(tail -n +2 "$tmp/out10_dev/clean_aqi_good.csv" | awk 'END { print NR }')"
check "t10 pipe via '/dev/stdin' Chennai output" "Chennai,2020-06-16,60,50,,,40,,,,,,,,100,Satisfactory,2020,06" "$(grep '^Chennai,' "$tmp/out10_dev/clean_aqi_good.csv")"

check "t10 normal normal2 good" "" "$(diff "$tmp/out10_normal/clean_aqi_good.csv" "$tmp/out10_normal2/clean_aqi_good.csv")"
check "t10 normal2 normal3 good" "" "$(diff "$tmp/out10_normal2/clean_aqi_good.csv" "$tmp/out10_normal3/clean_aqi_good.csv")"
check "t10 normal3 dash good" "" "$(diff "$tmp/out10_normal3/clean_aqi_good.csv" "$tmp/out10_dash/clean_aqi_good.csv")"
check "t10 dash dev good" "" "$(diff "$tmp/out10_dash/clean_aqi_good.csv" "$tmp/out10_dev/clean_aqi_good.csv")"

check "t10 normal normal2 caution" "" "$(diff "$tmp/out10_normal/clean_aqi_caution.csv" "$tmp/out10_normal2/clean_aqi_caution.csv")"
check "t10 normal2 normal3 caution" "" "$(diff "$tmp/out10_normal2/clean_aqi_caution.csv" "$tmp/out10_normal3/clean_aqi_caution.csv")"
check "t10 normal3 dash caution" "" "$(diff "$tmp/out10_normal3/clean_aqi_caution.csv" "$tmp/out10_dash/clean_aqi_caution.csv")"
check "t10 dash dev caution" "" "$(diff "$tmp/out10_dash/clean_aqi_caution.csv" "$tmp/out10_dev/clean_aqi_caution.csv")"

check "t10 normal normal2 rejected" "" "$(diff "$tmp/out10_normal/clean_aqi_rejected.csv" "$tmp/out10_normal2/clean_aqi_rejected.csv")"
check "t10 normal2 normal3 rejected" "" "$(diff "$tmp/out10_normal2/clean_aqi_rejected.csv" "$tmp/out10_normal3/clean_aqi_rejected.csv")"
check "t10 normal3 dash rejected" "" "$(diff "$tmp/out10_normal3/clean_aqi_rejected.csv" "$tmp/out10_dash/clean_aqi_rejected.csv")"
check "t10 dash dev rejected" "" "$(diff "$tmp/out10_dash/clean_aqi_rejected.csv" "$tmp/out10_dev/clean_aqi_rejected.csv")"

check "t10 normal normal2 places" "" "$(diff "$tmp/out10_normal/places.csv" "$tmp/out10_normal2/places.csv")"
check "t10 normal2 normal3 places" "" "$(diff "$tmp/out10_normal2/places.csv" "$tmp/out10_normal3/places.csv")"
check "t10 normal3 dash places" "" "$(diff "$tmp/out10_normal3/places.csv" "$tmp/out10_dash/places.csv")"
check "t10 dash dev places" "" "$(diff "$tmp/out10_dash/places.csv" "$tmp/out10_dev/places.csv")"

# 11 Normalize with datetime
printf '%s\r\n' "$headerDatetimeUnnormalized" > "$tmp/t11.csv"
printf 'Delhi,1/2/15 8:30:00,35.81,51.71,22.9,27.43,52.33,22.9,0.71,1.14,15.75,,,,62,Satisfactory\r\n' >> "$tmp/t11.csv"
printf 'Agra,12/31/19 10:20:00,,,,,,,,,,,,,,\r\n' >> "$tmp/t11.csv"

good="$tmp/out11/clean_aqi_good.csv"
caution="$tmp/out11/clean_aqi_caution.csv"
rejected="$tmp/out11/clean_aqi_rejected.csv"

check "t11 pipeline exit status 0" "0" "$(run_pipeline "$tmp" "t11" "out11" "datetime")"
check "t11 one row good" "1" "$(tail -n +2 "$good" | awk 'END { print NR }')"
check "t11 no row caution" "0" "$(tail -n +2 "$caution" | awk 'END { print NR }')"
check "t11 one row rejected" "1" "$(tail -n +2 "$rejected" | awk 'END { print NR }')"
check "t11 no \\r left good" "0" "$(grep -c $'\r' "$good" || true)"
check "t11 no \\r left caution" "0" "$(grep -c $'\r' "$caution" || true)"
check "t11 no \\r left rejected" "0" "$(grep -c $'\r' "$rejected" || true)"
check "t11 calculation Delhi" "Delhi,2015-01-02 08:30:00,35.81,51.71,22.9,27.43,52.33,22.9,0.71,1.14,15.75,,,,65,Satisfactory,2015,01,08" "$(grep '^Delhi' "$good")"
check "t11 blanks stay blank" "no_data,Agra,2019-12-31 10:20:00,,,,,,,,,,,,,,,2019,12,10" "$(grep '^no_data' "$rejected")"
check "t11 places Delhi " "2015-01-02 08:30:00,2015-01-02 08:30:00,1" "$(awk -F',' '$1=="Delhi" {print $2","$3","$4}' "$tmp/out11/places.csv")"
check "t11 places Agra " "" "$(awk -F',' '$1=="Agra" {print $2","$3","$4}' "$tmp/out11/places.csv")"

printf '\n%s passed, %s failed\n' "$passed" "$failed"
if [[ $failed -gt 0 ]]; then
  exit 1
fi