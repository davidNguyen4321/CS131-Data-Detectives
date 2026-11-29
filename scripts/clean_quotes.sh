#!/usr/bin/env bash
set -uo pipefail

#Validating command arguments
if [[ "$#" -ne 3 ]]; then
	echo "Error (Usage): $0 INPUT.csv OUTDIR SUBSTITUTE" >&2
	exit 2
fi

#Either piped or file
if [[ "$1" != "-" && "$1" != "/dev/stdin" && ! -r "$1" ]]; then
    echo "Error (Permission): $1 is not readable." >&2
    exit 2
fi

if [[ "$1" != "-" && "$1" != "/dev/stdin" ]]; then
    #file
  if command -v sha256sum > /dev/null; then
    checksum=$(sha256sum "$1" | cut -d ' ' -f 1)
  else
    checksum=$(shasum -a 256 "$1" | cut -d ' ' -f 1)
  fi
else
    #standard in
  checksum="stdin"
fi

printf 'clean_quotes: started %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2
printf 'clean_quotes: input %s\n' "$1" >&2
printf 'clean_quotes: input sha256 %s\n' "$checksum" >&2

mkdir -p "$2"

#change input method based on file or stdin
{ [[ "$1" == "-" ]] && tr -d '\r' || tr -d '\r' < "$1"; } | \
awk -F'"' -v substitute="$3" ' #Assumption: quoted text uses pairs of double quotes without any adjacent double quote
NF == 1 { #Shortcut if there are no quotes
    print
    next
}
{
    out = ""
    for (i = 1; i <= NF; i++) {
        if (i % 2 == 0) gsub(/,/, substitute, $i)
        out = out $i
    }
    print out
}
'

#Verify pipeline ran without complaint
if [[ "$?" -ne 0 ]]; then
	exit "$?"
fi

printf 'clean_quotes: finished %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2