#!/usr/bin/env bash
# normalize.sh - Normalization stage for the Data Detectives project.
# Usage: bash scripts/normalize.sh INPUT OUTDIR
# Works on city_day, station_day, city_hour, and station_hour.
# Exit status: 0 ok, 1 processing failed, 2 bad usage or unreadable input, 3 wrong header

set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 INPUT OUTDIR" >&2
  exit 2
fi

input="$1"
outdir="$2"
expected_rest="PM2.5,PM10,NO,NO2,NOx,NH3,CO,SO2,O3,Benzene,Toluene,Xylene,AQI,AQI_Bucket"
first_date="2015-01-01"
last_date="2020-07-01"

if [[ ! -r "$input" ]]; then
  printf 'normalize: cannot read input file %s\n' "$input" >&2
  exit 2
fi

mkdir -p "$outdir"

# Output names come from the input name: city_hour.csv -> city_hour_normalized.csv
name=$(basename "$input" .csv)

# Linux has sha256sum; macOS has shasum -a 256. Both print the same checksum.
if command -v sha256sum > /dev/null; then
  checksum=$(sha256sum "$input" | cut -d ' ' -f 1)
else
  checksum=$(shasum -a 256 "$input" | cut -d ' ' -f 1)
fi

printf 'normalize: started %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2
printf 'normalize: input %s\n' "$input" >&2
printf 'normalize: input sha256 %s\n' "$checksum" >&2

# Temporary files go in the output directory. The trap deletes leftovers.
tmp_lf=$(mktemp "$outdir/.lf.XXXXXX")
tmp_tagged=$(mktemp "$outdir/.tagged.XXXXXX")
tmp_good=$(mktemp "$outdir/.good.XXXXXX")
tmp_rej=$(mktemp "$outdir/.rej.XXXXXX")
tmp_keys=$(mktemp "$outdir/.keys.XXXXXX")
out_norm=$(mktemp "$outdir/.out_norm.XXXXXX")
out_rej=$(mktemp "$outdir/.out_rej.XXXXXX")
out_keys=$(mktemp "$outdir/.out_keys.XXXXXX")
trap 'rm -f "$tmp_lf" "$tmp_tagged" "$tmp_good" "$tmp_rej" "$tmp_keys" "$out_norm" "$out_rej" "$out_keys"' EXIT

# Step 1: Windows line endings (\r\n) -> Unix line endings (\n).
tr -d '\r' < "$input" > "$tmp_lf"

# Step 2: check the header. Column 1 is City or StationId,
# column 2 is Date or Datetime, and the rest must match exactly.
header=$(head -n 1 "$tmp_lf")
key_name=$(echo "$header" | cut -d ',' -f 1)
time_name=$(echo "$header" | cut -d ',' -f 2)
rest=$(echo "$header" | cut -d ',' -f 3-)

if [[ "$key_name" != "City" && "$key_name" != "StationId" ]] ||
   [[ "$time_name" != "Date" && "$time_name" != "Datetime" ]] ||
   [[ "$rest" != "$expected_rest" ]]; then
  printf 'normalize: unexpected header in %s\n' "$input" >&2
  printf 'normalize:   expected: City or StationId, then Date or Datetime, then %s\n' "$expected_rest" >&2
  printf 'normalize:   found:    %s\n' "$header" >&2
  if [[ "$header" == version* ]]; then
    printf 'normalize: this is a Git LFS pointer, not the CSV. Run: git lfs install && git lfs pull\n' >&2
  fi
  exit 3
fi

# Daily files get Year,Month added. Hourly files get Year,Month,Hour added.
if [[ "$time_name" == "Datetime" ]]; then
  mode="datetime"
  new_header="$header,Year,Month,Hour"
else
  mode="date"
  new_header="$header,Year,Month"
fi
printf 'normalize: mode %s (key column %s)\n' "$mode" "$key_name" >&2

# awk counts the last line even if the file has no final newline.
input_rows=$(awk 'END { print NR - 1 }' "$tmp_lf")

# Step 3: dates and times.
#   rule 1: 1/2/15 -> 2015-1-2            (works for "1/2/15," and "1/2/15 3:00")
#   rule 2: pad a one-digit month          2015-1-2 -> 2015-01-2
#   rule 3: pad a one-digit day            2015-01-2 -> 2015-01-02
#   rule 4: pad a one-digit hour           2015-01-02 3:00 -> 2015-01-02 03:00
#   rule 5: add seconds                    2015-01-02 03:00 -> 2015-01-02 03:00:00
# Values already in YYYY-MM-DD or YYYY-MM-DD HH:MM:SS match none of the rules.
# Step 4: check every row and tag it OK or REJECT.
tail -n +2 "$tmp_lf" |
  sed -E \
    -e 's#^([^,]*),([0-9]{1,2})/([0-9]{1,2})/([0-9]{2})([ ,])#\1,20\4-\2-\3\5#' \
    -e 's#^([^,]*),([0-9]{4})-([0-9])-#\1,\2-0\3-#' \
    -e 's#^([^,]*),([0-9]{4}-[0-9]{2})-([0-9])([ ,])#\1,\2-0\3\4#' \
    -e 's#^([^,]*),([0-9]{4}-[0-9]{2}-[0-9]{2}) ([0-9]):#\1,\2 0\3:#' \
    -e 's#^([^,]*),([0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}),#\1,\2:00,#' |
  awk -F ',' -v OFS=',' -v first="$first_date" -v last="$last_date" -v mode="$mode" '
  {
    if (NF != 16) { print "REJECT", "field_count_" NF, $0; next }

    gsub(/^ +| +$/, "", $1)
    if ($1 == "") { print "REJECT", "missing_key", $0; next }

    if (mode == "date" && $2 !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) { print "REJECT", "bad_date_format", $0; next }
    if (mode == "datetime" && $2 !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9]$/) { print "REJECT", "bad_datetime_format", $0; next }

    month = substr($2, 6, 2) + 0
    day = substr($2, 9, 2) + 0
    if (month < 1 || month > 12 || day < 1 || day > 31) { print "REJECT", "impossible_date", $0; next }

    if (mode == "datetime") {
      hour = substr($2, 12, 2) + 0
      minute = substr($2, 15, 2) + 0
      if (hour > 23 || minute > 59) { print "REJECT", "impossible_time", $0; next }
    }

    # Only the YYYY-MM-DD part is compared with the date range.
    if (substr($2, 1, 10) < first || substr($2, 1, 10) > last) { print "REJECT", "date_out_of_range", $0; next }

    bad = 0
    for (i = 3; i <= 15; i++) {
      if ($i != "" && $i !~ /^[0-9]+(\.[0-9]+)?$/) bad = i
    }
    if (bad > 0) { print "REJECT", "not_a_number_in_field_" bad, $0; next }

    for (i = 3; i <= 15; i++) {
      if ($i != "") $i = $i + 0
    }

    if ($16 != "" && $16 !~ /^(Good|Satisfactory|Moderate|Poor|Very Poor|Severe)$/) { print "REJECT", "unknown_aqi_bucket", $0; next }

    # Key: one row per day (daily files) or one row per hour block (hourly files).
    # substr($2, 1, 13) is "YYYY-MM-DD HH", so 3:00 and 3:59 share a key.
    if (mode == "date") {
      if (seen[$1 "," $2]++) { print "REJECT", "duplicate_date", $0; next }
      print "OK", $0, substr($2, 1, 4), substr($2, 6, 2)
    } else {
      if (seen[$1 "," substr($2, 1, 13)]++) { print "REJECT", "duplicate_hour", $0; next }
      print "OK", $0, substr($2, 1, 4), substr($2, 6, 2), substr($2, 12, 2)
    }
  }' > "$tmp_tagged"

# Step 5: split OK and REJECT rows. grep exits 1 when nothing matches,
# which is normal for rejects, so that case is allowed with || true.
grep '^OK,' "$tmp_tagged" | cut -d ',' -f 2- | LC_ALL=C sort -t ',' -k1,1 -k2,2 > "$tmp_good" || true
grep '^REJECT,' "$tmp_tagged" | cut -d ',' -f 2- > "$tmp_rej" || true

good_rows=$(awk 'END { print NR }' "$tmp_good")
rej_rows=$(awk 'END { print NR }' "$tmp_rej")

# Step 6: every input row must land in exactly one output file.
if [[ $((good_rows + rej_rows)) -ne $input_rows ]]; then
  printf 'normalize: row counts do not add up: input=%s normalized=%s rejected=%s\n' "$input_rows" "$good_rows" "$rej_rows" >&2
  exit 1
fi
if [[ $good_rows -eq 0 ]]; then
  printf 'normalize: no rows survived normalization\n' >&2
  exit 1
fi

# Step 7: one row per city or station. Rows are sorted by key then time,
# so the first value seen is the earliest and the last is the latest.
cut -d ',' -f 1,2 "$tmp_good" |
  awk -F ',' -v OFS=',' '
  {
    count[$1]++
    if (count[$1] == 1) firstseen[$1] = $2
    lastseen[$1] = $2
  }
  END {
    for (k in count) print k, firstseen[k], lastseen[k], count[k]
  }' | LC_ALL=C sort -t ',' -k1,1 > "$tmp_keys"

# Step 8: add headers, then publish with mv.
printf '%s\n' "$new_header" > "$out_norm"
cat "$tmp_good" >> "$out_norm"

printf 'Reason,%s\n' "$header" > "$out_rej"
cat "$tmp_rej" >> "$out_rej"

printf '%s,First,Last,Rows\n' "$key_name" > "$out_keys"
cat "$tmp_keys" >> "$out_keys"

chmod 644 "$out_norm" "$out_rej" "$out_keys"
mv "$out_norm" "$outdir/${name}_normalized.csv"
mv "$out_rej" "$outdir/${name}_rejects.csv"
mv "$out_keys" "$outdir/${name}_keys.csv"

key_count=$(awk 'END { print NR - 1 }' "$outdir/${name}_keys.csv")
printf 'normalize: input rows      %s\n' "$input_rows" >&2
printf 'normalize: normalized rows %s\n' "$good_rows" >&2
printf 'normalize: rejected rows   %s\n' "$rej_rows" >&2
if [[ $rej_rows -gt 0 ]]; then
  printf 'normalize: rejects by reason:\n' >&2
  tail -n +2 "$outdir/${name}_rejects.csv" | cut -d ',' -f 1 | sort | uniq -c >&2
fi
printf 'normalize: %s values    %s\n' "$key_name" "$key_count" >&2
printf 'normalize: wrote %s_normalized.csv, %s_rejects.csv, %s_keys.csv in %s\n' "$name" "$name" "$name" "$outdir" >&2
printf 'normalize: finished %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2