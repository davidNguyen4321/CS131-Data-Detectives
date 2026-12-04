#!/usr/bin/env bash
# robustness.sh - Robustness checks for the Data Detectives project.
# Tests two claims in the report that the first analysis could not support:
#   Check 1 (composition): the national AQI fell every year, but cities were added over time.
#           Does the drop still appear when only cities present in EVERY year are used?
#   Check 2 (baseline): April-May 2020 AQI was lower than April-May 2019. But AQI was already
#           falling. How much of the change is extra, compared with Jan-Feb 2020 vs Jan-Feb 2019
#           (before the lockdown started on March 25, 2020)?
# Uses the same rows as analysis.sh: good + caution (not outliers), with an AQI value.
# Usage: bash scripts/robustness.sh CLEANDIR OUTDIR
#   CLEANDIR: folder made by the cleaning stage (data/cleaned)
#   OUTDIR:   folder with the analysis results (output); two CSVs are written here and
#             two titled tables are added to the end of OUTDIR/analysis.txt if it exists
# Exit status: 0 ok, 1 processing failed, 2 bad usage or missing input
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Error (Usage): $0 CLEANDIR OUTDIR" >&2
  exit 2
fi

clean_dir="$1"
out_dir="$2"
min_days=30
city_good="$clean_dir/city_day/clean_aqi_good.csv"
city_caution="$clean_dir/city_day/clean_aqi_caution.csv"

for f in "$city_good" "$city_caution"; do
  if [[ ! -r "$f" ]]; then
    echo "Error (Permission): $f is not readable (run the cleaning stage first)." >&2
    exit 2
  fi
done

mkdir -p "$out_dir"
printf 'robustness: started %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2

tmp_city=$(mktemp "$out_dir/.rob_city.XXXXXX")
tmp_c2=$(mktemp "$out_dir/.rob_c2.XXXXXX")
trap 'rm -f "$tmp_city" "$tmp_c2"' EXIT

# Usable rows. Columns: 1 City, 2 Date, 3-14 pollutants, 15 AQI, 16 AQI_Bucket, 17 Year, 18 Month
tail -n +2 "$city_good" | awk -F ',' '$15 != ""' > "$tmp_city"
tail -n +2 "$city_caution" | awk -F ',' '$1 !~ /^outlier/ && $16 != ""' | cut -d ',' -f 2- >> "$tmp_city"

rows=$(awk 'END { print NR }' "$tmp_city")
if [[ "$rows" -eq 0 ]]; then
  echo "Error (Data): no usable city rows found." >&2
  exit 1
fi
printf 'robustness: usable city rows %s\n' "$rows" >&2

# ------------------------------------------------------------ Check 1: same cities every year
# Panel = cities with at least min_days usable days in every year that has data (2015-2020).
q4="$out_dir/q4_constant_city_trend.csv"
{ printf 'Year,PanelAvgAQI,PanelCities,PanelDays,AllCitiesAvgAQI\n'
awk -F ',' -v OFS=',' -v min="$min_days" '
  { yk = $17; years[yk] = 1
    ck = $1 SUBSEP $17; n[ck]++
    all_sum[yk] += $15; all_n[yk]++
    cities[$1] = 1
    s[$1 SUBSEP yk] += $15 }
  END {
    ny = 0; for (y in years) ny++
    npanel = 0
    for (c in cities) {
      ok = 1
      for (y in years) if (n[c SUBSEP y] < min) { ok = 0; break }
      if (ok) { panel[c] = 1; npanel++ }
    }
    if (npanel == 0) { print "robustness: WARNING no city has " min "+ days in every year" > "/dev/stderr" }
    for (y in years) {
      ps = 0; pn = 0
      for (c in panel) { ps += s[c SUBSEP y]; pn += n[c SUBSEP y] }
      pa = (pn > 0) ? sprintf("%.2f", ps / pn) : ""
      printf "%s,%s,%d,%d,%.2f\n", y, pa, npanel, pn, all_sum[y] / all_n[y]
    }
    printf "robustness: %d cities have %d+ days in each of the %d years\n", npanel, min, ny > "/dev/stderr"
    for (c in panel) printf "robustness: panel city %s\n", c > "/dev/stderr"
  }
' "$tmp_city" | LC_ALL=C sort -t ',' -k1,1
} > "$q4"

# ------------------------------------------------------------ Check 2: baseline vs lockdown
# Per city: percent change Jan-Feb 2020 vs Jan-Feb 2019 (before lockdown) and
# Apr-May 2020 vs Apr-May 2019 (during lockdown). Extra change = lockdown change - baseline change.
# A city needs at least min_days in all four periods. The last row pools the qualifying cities.
q5="$out_dir/q5_lockdown_vs_baseline.csv"
{ printf 'City,JanFeb2019,JanFeb2020,BaselineChangePct,AprMay2019,AprMay2020,LockdownChangePct,ExtraChangePts\n'
awk -F ',' -v OFS=',' -v min="$min_days" -v totfile="$tmp_c2" '
  { m = $18; y = $17
    if      ((m == "01" || m == "02") && y == "2019") p = "pre19"
    else if ((m == "01" || m == "02") && y == "2020") p = "pre20"
    else if ((m == "04" || m == "05") && y == "2019") p = "lock19"
    else if ((m == "04" || m == "05") && y == "2020") p = "lock20"
    else next
    s[$1 SUBSEP p] += $15; n[$1 SUBSEP p]++; cities[$1] = 1 }
  END {
    split("pre19 pre20 lock19 lock20", ps, " ")
    for (c in cities) {
      ok = 1
      for (i = 1; i <= 4; i++) if (n[c SUBSEP ps[i]] < min) ok = 0
      if (!ok) continue
      a = s[c SUBSEP "pre19"] / n[c SUBSEP "pre19"]; b = s[c SUBSEP "pre20"] / n[c SUBSEP "pre20"]
      d = s[c SUBSEP "lock19"] / n[c SUBSEP "lock19"]; e = s[c SUBSEP "lock20"] / n[c SUBSEP "lock20"]
      pre = (b - a) / a * 100; lock = (e - d) / d * 100
      printf "%s,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f\n", c, a, b, pre, d, e, lock, lock - pre
      for (i = 1; i <= 4; i++) { ts[ps[i]] += s[c SUBSEP ps[i]]; tn[ps[i]] += n[c SUBSEP ps[i]] }
      k++
    }
    if (k == 0) { print "robustness: WARNING no city has " min "+ days in all four periods" > "/dev/stderr"; exit }
    a = ts["pre19"] / tn["pre19"]; b = ts["pre20"] / tn["pre20"]
    d = ts["lock19"] / tn["lock19"]; e = ts["lock20"] / tn["lock20"]
    pre = (b - a) / a * 100; lock = (e - d) / d * 100
    printf "ALL_MATCHED_CITIES(%d),%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f\n", k, a, b, pre, d, e, lock, lock - pre > totfile
  }
' "$tmp_city" | LC_ALL=C sort -t ',' -k1,1
cat "$tmp_c2"
} > "$q5"

panel_rows=$(awk 'END { print NR - 1 }' "$q4")
match_rows=$(awk 'END { print NR - 1 }' "$q5")
printf 'robustness: wrote %s (%s rows) and %s (%s rows)\n' "$q4" "$panel_rows" "$q5" "$match_rows" >&2

if [[ -w "$out_dir/analysis.txt" ]]; then
  for f in "$q4" "$q5"; do
    printf '\n== %s ==\n' "$(basename "$f")" >> "$out_dir/analysis.txt"
    cat "$f" >> "$out_dir/analysis.txt"
  done
fi
printf 'robustness: finished %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2
