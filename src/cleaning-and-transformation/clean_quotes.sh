#!/usr/bin/env bash
set -u

#Validating command arguments
if [[ "$#" -ne 1 ]]; then
	echo "Error (Usage): $0 INPUT.csv" >&2
	exit 2
fi

if [[ ! -r "$1" ]]; then
	echo "Error (Permission): $1 is not readable." >&2
	exit 3
fi

awk -F'"' ' #Assumption: quoted text uses pairs of double quotes without any adjacent double quote
NF == 1 { #Shortcut if there are no quotes
    sub(/\r$/, "")
    print
    next
}
{
    sub(/\r$/, "")
    out = ""
    for (i = 1; i <= NF; i++) {
        if (i % 2 == 0) gsub(/,/, "", $i)
        out = out $i
    }
    print out
}
' "$1"
