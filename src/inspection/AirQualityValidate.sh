#!/usr/bin/env bash
set -u

#Validating command arguments
if [[ "$#" -ne 6 ]]; then #Check for valid number of arguments
	echo "Error (Usage): $0 OutputDirectory CityDayCsv CityHourCsv StationDayCsv StationHourCsv StationsCsv" >&2
	exit 2
fi

if [[ ! -d "$1" ]]; then #Check for existance of output directory
	echo "Warning (Usage): Output directory does not exist: $1. A directory will be made to fit that path." >&2
	mkdir -p "$1"
fi

if [[ ! -x "$1" ]] || [[ ! -w "$1" ]]; then #Check for writability and executability of output directory.
	echo "Error (Permission): Output directory is not writable or executable: $1." >&2
	exit 3
fi

for csv in "$2" "$3" "$4" "$5" "$6"; do
	if [[ ! -r "$csv" ]]; then
		echo "Error (Permission): $csv is not readable." >&2
		exit 4
	fi
done
