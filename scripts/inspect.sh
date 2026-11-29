#!/usr/bin/env bash
# inspect.sh - Inspection stage for the Data Detectives project.
# Usage: bash scripts/inspect.sh INPUT.csv OUTDIR KeyField
# Exit status: 0 ok, 1 processing failed, 2 bad usage or unreadable input, 3 wrong header

set -euo pipefail


script="scripts/inspect.sh"
if [[ ! -r "$script" ]]; then
  echo "Run this from the project root" >&2
  exit 2
fi

#Validating command arguments
if [[ "$#" -ne 3 ]]; then
	echo "Error (Usage): $0 INPUT.csv OUTDIR KeyField" >&2
	exit 2
fi

if [[ ! -r "$1" ]]; then
	echo "Error (Permission): $1 is not readable." >&2
	exit 2
fi

#If third argument is a valid number (note: is naive, as the key could be more than one field)
if [[ ! "$3" =~ ^[0-9]+$ ]]; then
    echo "Error (Usage): $3 is not a number." >&2
    exit 2
fi

if [[ ! -x "scripts/clean_quotes.sh" ]]; then
	echo "Error (Permission): clean_quotes.sh is not executable. Please verify that scripts/clean_quotes.sh exists and is executable." >&2
	exit 2
fi

#Never intended to be piped. DO NOT PIPE.
if command -v sha256sum > /dev/null; then
  checksum=$(sha256sum "$1" | cut -d ' ' -f 1)
else
  checksum=$(shasum -a 256 "$1" | cut -d ' ' -f 1)
fi

printf 'inspect: started %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2
printf 'inspect: input %s\n' "$1" >&2
printf 'inspect: input sha256 %s\n\n' "$checksum" >&2

mkdir -p "$2"

#Creating temporary files
keycount=$(mktemp "${2}/tmp_kc.XXXXXX")
output=$(mktemp "${2}/tmp_out.XXXXXX")
tmp_good=$(mktemp "${2}/good.XXXXXX")
tmp_rej=$(mktemp "${2}/rej.XXXXXX")
trap 'rm -f "$output" "$keycount" "$tmp_good" "$tmp_rej"' EXIT

#Creating report
printf "\nReport for file ${1} with keyfield ${3}:\n" > "$output"

printf "\nFile Format: " >> "$output"
file "$1" >> "$output"

printf "Number of lines: " >> "$output"
input_rows=$(wc -l < "$1")
printf "${input_rows}\n" >> "$output"

printf "\nFirst 10 Columns:\n" >> "$output"
head -n 10 "$1" >> "$output"
echo "" >> "$output"

tr -d '\r' < "$1" | \
"scripts/clean_quotes.sh" - "$2" | \
awk -F"," -v keycount="$keycount" -v keyfield="$3" -v good="$tmp_good" -v reject="$tmp_rej" '
NR == 1 {
	if (keyfield>NF){
		print "Error (Header): selected key field " keyfield " is larger than the number of fields detailed in the header: " NF > "/dev/stderr"
		exitScript=3
		exit 3
	}
	headerLength = NF
	for (i = 1; i<=NF; i++){
		header[i] = $i
	}
	print $0 > good
	print "Reason", $0 > reject
	next
}
{
	columnCounts[NF]++
	original = $0
	gsub(/^[ \t]+|[ \t]+$/, "", $0) #spaces at start/end of line
	gsub(/[ \t]*,[ \t]*/, ",", $0) #spaces at comas
}
NF != headerLength {
	print "field_count_" NF, $0 > reject
	next #Could be considered a cleaning step, but this is used purely to have summary statistics over valid columns (basic inspection).
}
{
	print $0 > good
	records[$keyfield]++
	for (i = 1; i <= NF; i++) {
		if ($i == "") {
			dataType[i]["missing"]++
		} else if ($i ~ /^[+-]?[0-9]+$/ || $i ~ /^[+-]?([0-9]+\.[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$/ || $i ~ /^[+-]?[0-9]+[eE][+-]?[0-9]+$/) {
			dataType[i]["number"]++
		} else {
			dataType[i]["string"]++
		}
	}
}
END{
	if (exitScript>0) exit exitScript
	print "Column Counts:"
	for (columnCount in columnCounts)
		print "\tColumn count " columnCount ": " columnCounts[columnCount]
	print "\nColumn Data Types: "
	for (i in dataType){
		print "\tColumn " header[i] " (" i "):"
		for (type in dataType[i]){
			print "\t\t" type " (" dataType[i][type] ")"
		}
	}
	#Counts of fields by key
	for (key in records){
		#Assumes tab character does not appear naturally
		print records[key] "\t" key > keycount
	}
}' >> "$output"

#Verifying that the pipeline command executed without complaint.
if [[ "$?" -ne 0 ]]; then
	exit "$?"
fi

good_rows=$(wc -l < "$tmp_good")
rej_rows=$(wc -l < "$tmp_rej")

#-2 to account for header added
if [[ $((good_rows + rej_rows - 2)) -ne $input_rows ]]; then
  printf 'inspect: row counts do not add up: input=%s accepted=%s rejected=%s\n' "$input_rows" "$good_rows" "$rej_rows" >&2
  exit 1
fi
if [[ $good_rows -le 1 ]]; then
  printf 'inspect: no rows survived inspection\n' >&2
  exit 1
fi

echo "Top Keys:" >> "$output"
sort -t $'\t' -k 1,1rn "$keycount" | head -n 10 >> "$output"

printf "\nRecords by number of duplicates:\n" >> "$output"
sort "$1" | uniq -cd | sort -nr >> "$output"

cat "$output"

printf "\nRow Counts:\n"
printf 'inspect: input rows %s\n' "$input_rows" >&2
printf 'inspect: accepted rows %s\n' "$good_rows" >&2
printf 'inspect: rejected rows %s\n' "$rej_rows" >&2

chmod 644 "$tmp_good" "$tmp_rej"
mv "$tmp_good" "$2/inspected_good.csv"
mv "$tmp_rej" "$2/inspected_rejected.csv"

printf 'inspect: finished %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2

#Cleanup
rm -f "$keycount" "$output" "$tmp_good" "$tmp_rej"