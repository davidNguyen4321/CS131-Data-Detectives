#!/usr/bin/env bash
# clean_stations.sh - Cleaning stage for the Data Detectives project.
# Usage: bash scripts/clean_aqi.sh INPUT OUTDIR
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
trap 'rm -f "$tmp_good" "$tmp_rej" "$tmp_city" "tmp_state" "out_city" "out_state"' EXIT

input_rows=$( "scripts/clean_quotes.sh" "$input" "$outdir" "" | \
awk -F"," -v OFS="," -v rejected="$tmp_rej" -v good="$tmp_good" '
END {
	if (NR == 0) exit 3
	if (exitScript>0) exit exitScript
	print NR - 1 # To account for header
}
')

printf 'clean_aqi: finished %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2