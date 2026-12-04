#!/usr/bin/env bash
# clean_stations.sh - Cleaning stage for the Data Detectives project.
# Usage: bash scripts/clean_stations.sh INPUT OUTDIR
# Exit status: 0 ok, 1 processing failed, 2 bad usage or unreadable input, 3 wrong header
set -euo pipefail

if [[ ! -x "scripts/clean_quotes.sh" ]]; then
	echo "Error (Permission): clean_quotes.sh is not executable. Please verify that scripts/clean_quotes.sh exists and is executable. (Run this from the project root)" >&2
	exit 2
fi

#Validate arguments
if [[ "$#" -ne 2 ]]; then
	echo "Error (Usage): $0 INPUT OUTDIR" >&2
	exit 2
fi

input="$1"
outdir="$2"

if [[ "$input" != "-" && "$input" != "/dev/stdin" && ! -r "$input" ]]; then
	echo "Error (Permission): $input is not readable." >&2
	exit 2
fi

if [[ "$input" != "-" && "$input" != "/dev/stdin" ]]; then
    #file
  if command -v sha256sum > /dev/null; then
    checksum=$(sha256sum "$input" | cut -d ' ' -f 1)
  else
    checksum=$(shasum -a 256 "$input" | cut -d ' ' -f 1)
  fi
else
    #standard in
  checksum="stdin"
fi

printf 'clean_stations: started %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2
printf 'clean_stations: input %s\n' "$input" >&2
printf 'clean_stations: input sha256 %s\n' "$checksum" >&2

mkdir -p "$outdir"

#Creating temporary files
tmp_good=$(mktemp "${outdir}/good.XXXXXX")
tmp_rej=$(mktemp "${outdir}/rej.XXXXXX")
tmp_city=$(mktemp "${outdir}/city.XXXXXX")
tmp_state=$(mktemp "${outdir}/state.XXXXXX")
out_city=$(mktemp "${outdir}/out_city.XXXXXX")
out_state=$(mktemp "${outdir}/out_state.XXXXXX")
trap 'rm -f "$tmp_good" "$tmp_rej" "$tmp_city" "$tmp_state" "$out_city" "$out_state"' EXIT

input_rows=$( "scripts/clean_quotes.sh" "$input" "$outdir" "" | \
LC_ALL=C awk -F"," -v OFS="," -v rejected="$tmp_rej" -v good="$tmp_good" '
NR == 1{
    # Added incase a spreadsheet tool saves it with an invisible byte mark
    sub(/^\357\273\277/, "", $0) # octal for the byte mark, works in every awk
    if ($0!="StationId,StationName,City,State,Status"){
        	print "Error (Usage): Header does not match the expected format for stations." > "/dev/stderr"
            print $0 > "/dev/stderr"
			exitScript=3
			exit 3
    }
    print $0 > good
    print "Reason", $0 > rejected
    next
}
NF != 5 {
	print "field_count_" NF, $0 > rejected
	next
}
{
	gsub(/^[ \t]+|[ \t]+$/, "", $0) #spaces at start/end of line
	gsub(/[ \t]*,[ \t]*/, ",", $0) #spaces at comas
}
# A station with a missing city has its Status shifted into the State column (UP013).
# Reject it instead of guessing the city.
(toupper($4) == "ACTIVE" || toupper($4) == "INACTIVE") && $5 == "" {
    print "shifted_columns_missing_city", $0 > rejected
    next
}
$1 == "" {
    print "missing_station_id", $0 > rejected
    next
}
$3 == "" {
    print "missing_city", $0 > rejected
    next
}
{
    if (toupper($5) == "INACTIVE"){ #After inspecting the data, it is clear the intentions of the inactive status: to be null, or missing
        $5=""
    }
    else if (toupper($5) == "ACTIVE"){
        $5="Active"
    }
    else if ($5 != ""){
        print "invalid_status", $0 > rejected
        next
    }
    if ($1 in seen){
        print "duplicate_station", $0 > rejected
	    next
    }
    else{
        seen[$1]=0
        print $0 > good
    }
}
END {
	if (NR == 0) exit 3
	if (exitScript>0) exit exitScript
	print NR - 1 # To account for header
}
')

#skips header
good_rows=$(tail -n +2 < "$tmp_good" | wc -l)
rej_rows=$(tail -n +2 < "$tmp_rej" | wc -l)

if [[ $((good_rows + rej_rows)) -ne $input_rows ]]; then
  printf 'clean_stations: row counts do not add up: input=%s accepted=%s rejected=%s\n' "$input_rows" "$good_rows" "$rej_rows" >&2
  exit 1
fi
if [[ $good_rows -le 0 ]]; then
  printf 'clean_stations: no rows survived cleaning\n' >&2
  exit 1
fi

tail -n +2 "$tmp_good" | cut -d ',' -f 3,4 | LC_ALL=C sort -t ',' -k1,1 -k2,2 |
awk -F ',' -v OFS=',' -v states="$tmp_state" '
{
    city[$1]++
    state_station[$2]++
    if (seen_pair[$2 "," $1]++ == 0) state_cities[$2]++ #counts each city once per state; a city on a state boundary counts in both
}
END {
    for (c in city) print c, city[c]
    for (ss in state_station) print ss, state_cities[ss], state_station[ss] > states
}' | LC_ALL=C sort -t ',' -k1,1 > "$tmp_city"


printf 'City,Stations\n' > "$out_city"
cat "$tmp_city" >> "$out_city"

printf 'State,Cities,Stations\n' > "$out_state"
LC_ALL=C sort -t ',' -k1,1 "$tmp_state" >> "$out_state"

printf "\nRow Counts:\n">&2
printf 'clean_stations: input rows %s\n' "$input_rows" >&2
printf 'clean_stations: accepted rows %s\n' "$good_rows" >&2
printf 'clean_stations: rejected rows %s\n' "$rej_rows" >&2

chmod 644 "$tmp_good" "$tmp_rej" "$out_city" "$out_state"
mv "$tmp_good" "${outdir}/clean_stations_good.csv"
mv "$tmp_rej" "${outdir}/clean_stations_rejected.csv"
mv "$out_city" "${outdir}/cities.csv"
mv "$out_state" "${outdir}/states.csv"

city_count=$(awk 'END { print NR - 1 }' "${outdir}/cities.csv")
state_count=$(awk 'END { print NR - 1 }' "${outdir}/states.csv")

if [[ "$rej_rows" -gt 0 ]]; then
  printf 'clean_stations: rejects by reason:\n' >&2
  tail -n +2 "${outdir}/clean_stations_rejected.csv" | cut -d ',' -f 1 | sort | uniq -c >&2
fi
printf 'clean_stations: cities %s\n' "$city_count" >&2
printf 'clean_stations: states %s\n' "$state_count" >&2
printf 'clean_stations: wrote cities.csv, clean_stations_good.csv, clean_stations_rejected.csv, states.csv in %s\n' "$outdir" >&2
printf 'clean_stations: finished %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2