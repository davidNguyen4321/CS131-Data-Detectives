#!/usr/bin/env bash
# inspect.sh - Inspection stage for the Data Detectives project.
# Usage: bash scripts/inspect.sh INPUT.csv OUTDIR KeyField
# Exit status: 0 ok, 1 processing failed, 2 bad usage or unreadable input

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

mkdir -p "$2"

#If third argument is a valid number (note: is naive, as the key could be more than one field)
printf "$3" | grep -Eq "^[0-9]+$"
if [[ "$?" -ne 0 ]]; then
	echo "Error (Usage): $3 is not a number." >&2
	exit 2
fi

script_directory="$(cd "$(dirname "$0")" && pwd)"

if [[ ! -x "${script_directory}/clean_quotes.sh" ]]; then
	echo "Error (Permission): clean_quotes.sh is not executable. Please verify that ${script_directory}/clean_quotes.sh exists and is executable." >&2
	exit 2
fi

#Creating temporary files
tmp_lf=$(mktemp "${2}/lf.XXXXXX")
quotecleaned=$(mktemp "${2}/tmp_qc.XXXXXX")
keycount=$(mktemp "${2}/tmp_kc.XXXXXX")
output=$(mktemp "${2}/tmp_out.XXXXXX")
trap 'rm -f "$output" "$keycount" "$quotecleaned" "$tmp_lf"' EXIT

tr -d '\r' < "$1" > "$tmp_lf"

"${script_directory}/clean_quotes.sh" "$tmp_lf" "$2" > "$quotecleaned"

#Verifying that the last command executed without complaint.
if [[ "$?" -ne 0 ]]; then
	exit "$?"
fi

#Creating report
echo "Report for file ${1} with keyfield ${3}: " > "$output"

printf "\nFile Format: " >> "$output"
file "$1" >> "$output"

printf "Number of lines: " >> "$output"
wc -l "$1" >> "$output"

printf "\nFirst 10 Columns:\n" >> "$output"
head -n 10 "$1" >> "$output"
echo "" >> "$output"

awk -F"," -v keycount="$keycount" -v keyfield="$3" '
NR == 1 {
	if (keyfield>NF){
		print "Error (Usage): selected key field " keyfield " is larger than the number of fields detailed in the header: " NF > "/dev/stderr"
		exitScript=1
		exit 5
	}
	headerLength = NF
	for (i = 1; i<=NF; i++){
		header[i] = $i
	}
	next
}
{
	columnCounts[NF]++
}
NF != headerLength {
	print "Error (Structure) Record " NR " has " NF " columns, which does not match the number of columns in the header (" headerLength "). Record has been skipped." > "/dev/stderr"
	next #Could be considered a cleaning step, but this is used purely to have summary statistics over valid columns (basic inspection).
}
{
	records[$keyfield]++
	for (i = 1; i<=NF; i++){
		val = $i
		gsub(/^[[:space:]]+|[[:space:]]+$/, "", val) #Whitespace

		if (val == "") {
			dataType[i]["missing"]++
		} else if (val ~ /^[+-]?[0-9]+$/ || val ~ /^[+-]?([0-9]+\.[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$/ || val ~ /^[+-]?[0-9]+[eE][+-]?[0-9]+$/) {
			dataType[i]["number"]++
		} else {
			dataType[i]["string"]++
		}
	}
}
END{
	if (exitScript>0) exit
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
}' "$quotecleaned" >> "$output"

#Verifying that the awk command executed without complaint.
if [[ "$?" -ne 0 ]]; then
	exit "$?"
fi

echo "Top Keys:" >> "$output"
sort -t $'\t' -k 1,1rn "$keycount" | head -n 10 >> "$output"

echo "Records by number of duplicates:" >> "$output"
sort "$1" | uniq -cd | sort -nr >> "$output"

cat "$output"

#Cleanup
rm -f "$quotecleaned" "$keycount" "$output" "$tmp_lf"
