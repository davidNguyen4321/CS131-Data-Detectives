#!/usr/bin/env bash
# analysis.sh - Analysis stage for the Data Detectives project.
# Answers the 3 questions the professor approved:
#   Q1. Which cities were the most polluted each year?
#   Q2. How does each city's average AQI compare with the national average?
#   Q3. How did pollution change during the 2020 lockdown (Apr-May 2020 vs Apr-May 2019)?
# Station data is joined with stations.csv on StationId to add City and State.
#
# Usage: bash scripts/analysis.sh CLEANDIR OUTDIR
#   CLEANDIR: folder made by the cleaning stage (data/cleaned)
#   OUTDIR:   folder for the results (output)
# Exit status: 0 ok, 1 processing failed, 2 bad usage or missing input

set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 CLEANDIR OUTDIR" >&2
  exit 2
fi

clean_dir="$1"
out_dir="$2"
min_days=30

city_good="$clean_dir/city_day/clean_aqi_good.csv"
city_caution="$clean_dir/city_day/clean_aqi_caution.csv"
station_good="$clean_dir/station_day/clean_aqi_good.csv"
station_caution="$clean_dir/station_day/clean_aqi_caution.csv"
stations="$clean_dir/stations/clean_stations_good.csv"

for f in "$city_good" "$city_caution" "$station_good" "$station_caution" "$stations"; do
  if [[ ! -r "$f" ]]; then
    printf 'analysis: cannot read %s (run the cleaning stage first)\n' "$f" >&2
    exit 2
  fi
done

mkdir -p "$out_dir"
printf 'analysis: started %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2

tmp_city=$(mktemp "$out_dir/.city.XXXXXX")
tmp_station=$(mktemp "$out_dir/.station.XXXXXX")
tmp_joined=$(mktemp "$out_dir/.joined.XXXXXX")
trap 'rm -f "$tmp_city" "$tmp_station" "$tmp_joined"' EXIT

# ---------------------------------------------------------------- step 1: usable rows
# Use good rows plus caution rows, but leave out the outliers (David made those opt-in).
# Caution rows have an extra Warning column first, so cut -f 2- removes it.
# Rows with a blank AQI are skipped, since every question uses AQI.
# Columns after this step: 1 City/StationId, 2 Date, 3-14 pollutants, 15 AQI, 16 AQI_Bucket, 17 Year, 18 Month
tail -n +2 "$city_good" | awk -F ',' '$15 != ""' > "$tmp_city"
tail -n +2 "$city_caution" | awk -F ',' '$1 !~ /^outlier/ && $16 != ""' | cut -d ',' -f 2- >> "$tmp_city"

tail -n +2 "$station_good" | awk -F ',' '$15 != ""' > "$tmp_station"
tail -n +2 "$station_caution" | awk -F ',' '$1 !~ /^outlier/ && $16 != ""' | cut -d ',' -f 2- >> "$tmp_station"

printf 'analysis: usable city rows    %s\n' "$(awk 'END { print NR }' "$tmp_city")" >&2
printf 'analysis: usable station rows %s\n' "$(awk 'END { print NR }' "$tmp_station")" >&2

# ---------------------------------------------------------------- step 2: join stations
# Lookup join (Class 12): read stations.csv first, then add City and State to each station row.
# Columns after the join: 1-18 as above, 19 City, 20 State
awk -F ',' -v OFS=',' '
  FNR == NR { if (FNR > 1) { city[$1] = $3; state[$1] = $4 }; next }
  ($1 in city) { print $0, city[$1], state[$1]; next }
  { missing++ }
  END { if (missing > 0) printf "analysis: %d station rows had no match in stations.csv\n", missing > "/dev/stderr" }
' "$stations" "$tmp_station" > "$tmp_joined"

# ---------------------------------------------------------------- Q1: most polluted cities per year
# Average AQI for each city and year (only cities with at least min_days days that year),
# sorted by year, then highest AQI first. The last awk keeps the top 5 per year and prints the rank.
q1="$out_dir/q1_most_polluted_cities.csv"
printf 'Year,City,AvgAQI,Days,Rank\n' > "$q1"
awk -F ',' -v OFS=',' -v min="$min_days" '
  { key = $17 "," $1; sum[key] += $15; n[key]++ }
  END { for (k in n) if (n[k] >= min) printf "%s,%.2f,%d\n", k, sum[k] / n[k], n[k] }
' "$tmp_city" | sort -t ',' -k1,1 -k3,3nr | \
awk -F ',' -v OFS=',' '++count[$1] <= 5 { print $0, count[$1] }' >> "$q1"

q1s="$out_dir/q1_most_polluted_stations.csv"
printf 'Year,StationId,City,State,AvgAQI,Days,Rank\n' > "$q1s"
awk -F ',' -v OFS=',' -v min="$min_days" '
  { key = $17 "," $1 "," $19 "," $20; sum[key] += $15; n[key]++ }
  END { for (k in n) if (n[k] >= min) printf "%s,%.2f,%d\n", k, sum[k] / n[k], n[k] }
' "$tmp_joined" | sort -t ',' -k1,1 -k5,5nr | \
awk -F ',' -v OFS=',' '++count[$1] <= 5 { print $0, count[$1] }' >> "$q1s"

# ---------------------------------------------------------------- Q2: city vs national average
# National average = average AQI of every usable city row that year.
# Difference = city average - national average (positive means worse than the country).
q2n="$out_dir/q2_national_average.csv"
printf 'Year,NationalAvgAQI,Rows\n' > "$q2n"
awk -F ',' '
  { sum[$17] += $15; n[$17]++ }
  END { for (y in n) printf "%s,%.2f,%d\n", y, sum[y] / n[y], n[y] }
' "$tmp_city" | sort -t ',' -k1,1 >> "$q2n"

q2="$out_dir/q2_city_vs_national.csv"
printf 'City,Year,CityAvgAQI,NationalAvgAQI,Difference\n' > "$q2"
awk -F ',' -v min="$min_days" '
  {
    nat_sum[$17] += $15; nat_n[$17]++
    key = $1 "," $17
    sum[key] += $15; n[key]++
    city_of[key] = $1; year_of[key] = $17
  }
  END {
    for (k in n) {
      if (n[k] < min) continue
      y = year_of[k]
      city_avg = sum[k] / n[k]
      nat_avg = nat_sum[y] / nat_n[y]
      printf "%s,%s,%.2f,%.2f,%.2f\n", city_of[k], y, city_avg, nat_avg, city_avg - nat_avg
    }
  }
' "$tmp_city" | sort -t ',' -k1,1 -k2,2 >> "$q2"

# Could be done in the previous awk command, but it is cleaner to separate
q2_pivot="$out_dir/q2_city_vs_national_pivot.csv"
awk -F ',' '
NR == 1 {next}
{
  if (!($2 in seen_years)){
    years[++num_years]=$2
    seen_years[$2]++
  }
  year[$2]++
  cities[$1]++
  diff[$1, $2]=$5
}
END {
  # Selection sort. Should be really quick because the years are between 2015-2020
  for (i = 1; i <= num_years; i++) {
    min_index = i
    for (j = i+1; j <=num_years; j++){
      if (years[j]<years[min_index]){
        min_index = j
      }
    }
    if (min_index != i){
      tmp = years[min_index]
      years[min_index] = years[i]
      years[i] = tmp
    }
  }
  header = "City"
  for (i = 1; i <= num_years; i++){
    header = header "," years[i]
  }
  print header

  for (city in cities){
    row = city
    for (i = 1; i <= num_years; i++){
      row = row ","
      if ((city, years[i]) in diff){
        row = row diff[city, years[i]]
      }
    }
    print row
  }
}
' "$q2" > "$q2_pivot"

q2s="$out_dir/q2_state_average.csv"
printf 'State,Year,AvgAQI,Days\n' > "$q2s"
awk -F ',' -v min="$min_days" '
  { key = $20 "," $17; sum[key] += $15; n[key]++ }
  END { for (k in n) if (n[k] >= min) printf "%s,%.2f,%d\n", k, sum[k] / n[k], n[k] }
' "$tmp_joined" | sort -t ',' -k1,1 -k2,2 >> "$q2s"

# ---------------------------------------------------------------- Q3: lockdown (Apr-May 2020 vs Apr-May 2019)
# India's lockdown started March 25, 2020, so April and May 2020 were fully under lockdown.
# Percent change = (2020 average - 2019 average) / 2019 average * 100. Negative means cleaner air.
q3="$out_dir/q3_lockdown_change_by_city.csv"
printf 'City,AvgAQI_AprMay2019,AvgAQI_AprMay2020,PercentChange\n' > "$q3"
awk -F ',' -v min="$min_days" '
  ($18 == "04" || $18 == "05") && $17 == "2019" { s19[$1] += $15; n19[$1]++ }
  ($18 == "04" || $18 == "05") && $17 == "2020" { s20[$1] += $15; n20[$1]++ }
  END {
    for (c in n19) {
      if (n19[c] < min || n20[c] < min) continue
      a = s19[c] / n19[c]
      b = s20[c] / n20[c]
      printf "%s,%.2f,%.2f,%.2f\n", c, a, b, (b - a) / a * 100
    }
  }
' "$tmp_city" | sort -t ',' -k4,4n >> "$q3"

q3s="$out_dir/q3_lockdown_change_by_state.csv"
printf 'State,AvgAQI_AprMay2019,AvgAQI_AprMay2020,PercentChange\n' > "$q3s"
awk -F ',' -v min="$min_days" '
  ($18 == "04" || $18 == "05") && $17 == "2019" { s19[$20] += $15; n19[$20]++ }
  ($18 == "04" || $18 == "05") && $17 == "2020" { s20[$20] += $15; n20[$20]++ }
  END {
    for (s in n19) {
      if (n19[s] < min || n20[s] < min) continue
      a = s19[s] / n19[s]
      b = s20[s] / n20[s]
      printf "%s,%.2f,%.2f,%.2f\n", s, a, b, (b - a) / a * 100
    }
  }
' "$tmp_joined" | sort -t ',' -k4,4n >> "$q3s"

# Each pollutant across all cities. Blank values are skipped, so each pollutant has its own count.
q3p="$out_dir/q3_lockdown_change_by_pollutant.csv"
printf 'Pollutant,AvgAprMay2019,AvgAprMay2020,PercentChange\n' > "$q3p"
awk -F ',' '
  BEGIN {
    name[3] = "PM2.5"; name[4] = "PM10"; name[5] = "NO"; name[6] = "NO2"; name[7] = "NOx"
    name[8] = "NH3"; name[9] = "CO"; name[10] = "SO2"; name[11] = "O3"; name[12] = "Benzene"
    name[13] = "Toluene"; name[14] = "Xylene"; name[15] = "AQI"
  }
  $18 == "04" || $18 == "05" {
    for (i = 3; i <= 15; i++) {
      if ($i == "") continue
      if ($17 == "2019") { s19[i] += $i; n19[i]++ }
      if ($17 == "2020") { s20[i] += $i; n20[i]++ }
    }
  }
  END {
    for (i = 3; i <= 15; i++) {
      if (n19[i] == 0 || n20[i] == 0 || s19[i] == 0) continue
      a = s19[i] / n19[i]
      b = s20[i] / n20[i]
      printf "%s,%.2f,%.2f,%.2f\n", name[i], a, b, (b - a) / a * 100
    }
  }
' "$tmp_city" >> "$q3p"

# ---------------------------------------------------------------- summary file
# analysis.txt puts every result in one place, with a title above each table.
summary="$out_dir/analysis.txt"
printf 'Data Detectives - Air Quality in India (2015-2020)\n' > "$summary"
printf 'Made by scripts/analysis.sh on %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >> "$summary"
printf 'Rows used: good + caution (not outliers) with an AQI value. Groups need at least %s days.\n' "$min_days" >> "$summary"
for f in "$q1" "$q1s" "$q2n" "$q2" "$q2_pivot" "$q2s" "$q3" "$q3s" "$q3p"; do
  printf '\n== %s ==\n' "$(basename "$f")" >> "$summary"
  cat "$f" >> "$summary"
done

printf 'analysis: wrote %s and 9 CSV files in %s\n' "$summary" "$out_dir" >&2
printf 'analysis: finished %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2