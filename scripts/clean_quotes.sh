#!/usr/bin/env bash
set -u

#Validating command arguments
if [[ "$#" -ne 2 ]]; then
	echo "Error (Usage): $0 INPUT.csv OUTDIR" >&2
	exit 2
fi

#Either piped or file
if [[ "$1" != "-" && "$1" != "/dev/stdin" && ! -r "$1" ]]; then
    echo "Error (Permission): $1 is not readable." >&2
    exit 2
fi

mkdir -p "$2"

#Creating temporary files
tmp_lf=$(mktemp "${2}/.lf.XXXXXX")
trap 'rm -f "$tmp_lf"' EXIT

tr -d '\r' < "$1" > "$tmp_lf"

awk -F'"' ' #Assumption: quoted text uses pairs of double quotes without any adjacent double quote
NF == 1 { #Shortcut if there are no quotes
    print
    next
}
{
    out = ""
    for (i = 1; i <= NF; i++) {
        if (i % 2 == 0) gsub(/,/, "", $i)
        out = out $i
    }
    print out
}
' "$tmp_lf"

rm -f "$tmp_lf"