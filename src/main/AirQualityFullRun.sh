#!/usr/bin/env bash
set -u

#Validate command arguments
if [[ "$#" -ne 10 ]]; then
	echo "Error (Usage): $0 srcDirectory rawDirectory cleanedDirectory curatedDirectory checkpointDirectory cityDayCsv cityHourCsv stationDayCsv stationHourCsv stationsCsv" >&2
	exit 2
fi

"$1/inspection/AirQualityValidate.sh" "$3" "${2}/${6}" "${2}/${7}" "${2}/${8}" "${2}/${9}" "${2}/${10}"
