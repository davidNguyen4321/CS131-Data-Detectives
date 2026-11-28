#!/usr/bin/env bash
set -u

#Validating command arguments
if [[ "$#" -ne 4 ]]; then
	echo "Error (Usage): $0 INPUT.csv KeyField DateField DROPPED.csv" >&2
	exit 2
fi

#Either piped or file
if [[ "$1" != "-" && "$1" != "/dev/stdin" && ! -r "$1" ]]; then
    echo "Error (Permission): $1 is not readable." >&2
    exit 3
fi

#If second argument is a valid number (note: is naive, as the key could be more than one field)
if [[ ! "$2" =~ ^[0-9]+$ ]]; then
    echo "Error (Usage): $2 is not a number." >&2
    exit 4
fi

#If third argument is a valid number
if [[ ! "$3" =~ ^[0-9]+$ ]]; then
    echo "Error (Usage): $3 is not a number." >&2
    exit 4
fi

if [[ -f "$4" ]]; then
	if [[ ! -w "$4" ]]; then
		echo "Error (Permission): $4 exists but is not writable." >&2
		exit 5
	else
		echo "Warning (Data Loss): $4 exists and may be overwritten." >&2
	fi
fi

#Assumes no quotation marks
awk -F"," -v OFS="," -v keyfield="$2" -v datefield="$3" -v dropped="$4" '
BEGIN {
	#Not exhaustive, but covers most common month references
	months[1]=1
	months["jan"]=1
	months["january"]=1
	months[2]=2
	months["feb"]=2
	months["february"]=2
	months[3]=3
	months["mar"]=3
	months["march"]=3
	months[4]=4
	months["apr"]=4
	months["april"]=4
	months[5]=5
	months["may"]=5
	months[6]=6
	months["jun"]=6
	months["june"]=6
	months[7]=7
	months["jul"]=7
	months["july"]=7
	months[8]=8
	months["aug"]=8
	months["august"]=8
	months[9]=9
	months["sep"]=9
	months["sept"]=9
	months["september"]=9
	months[10]=10
	months["oct"]=10
	months["october"]=10
	months[11]=11
	months["nov"]=11
	months["november"]=11
	months[12]=12
	months["dec"]=12
	months["december"]=12
	# Days
	days[1]=31
	leapyears[2016]=1
	leapyears[2020]=1
	days[3]=31
	days[4]=30
	days[5]=31
	days[6]=30
	days[7]=31
	days[8]=31
	days[9]=30
	days[10]=31
	days[11]=30
	days[12]=31
}
NR == 1 {
	if ( datefield>NF ){
		print "Error (Usage): Selected date field " datefield " is larger than the number of fields detailed in the header: " NF > "/dev/stderr"
		exit 7
	}
	print $0
	headerLength = NF
	next
}
NF != headerLength {
	print "Error (Structure): Record " NR " has " NF " columns, which does not match the number of columns in the header (" headerLength "). Record has been skipped." > "/dev/stderr"
	print $0 > dropped
	next
}
{
	sub(/\r$/, "")
	split($datefield, date, "/")
	if ( length(date) != 3 ){
		print "Error (Invalid Value): Record " NR " has a date length of " length(date) " in the date field " datefield ", which does not fit the M/D/Y format. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	#Assumes no trailing whitespace
	month = tolower(date[1])
	#Check if the month can be interpreted as a number (if it is, then the expression will add zero and strip leading zeroes. Else, it will concatenate a zero.).
	if ( month+0==month ){
		month = month+0 #Strip leading zeroes
	}
	if ( ! ( month in months ) ){
		print "Error (Invalid Value): Record " NR " has a month of " date[1] ", which is not a valid month. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	month=months[month]
	#Common shorthand for year. In this specific dataset, all dates are in the 21st century, so appending 20 to the shorthand is the common long form.
	year=date[3]
	if ( length(year)==2 ){
		year="20" year
	}
	#Check if the year can be interpreted as a number (if it is, then the expression will add zero, and not change the value. Else, it will concatenate a zero).
	if ( year+0!=year ){
		print "Error (Invalid Value): Record " NR " has a year of " date[3] ", which cannot be interpreted as a number. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	year = year + 0 #Year is expected to be a number, so this should strip leading zeroes
	if ( length(year)!=4 ){
		print "Error (Invalid Value): Record " NR " has a year of " date[3] ", which is not a valid year. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	if ( year>2020 || year<2015) {
		print "Error (Invalid Value): Record " NR " has a year of " year ", which is not in the range between 2015, 2020 (inclusive). Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	#Find the highest day possible for the month and year
	if ( month==2 ){
		if ( year in leapyears ){
			maxDay = 29
		}
		else{
			maxDay = 28
		}
	}
	else{
		maxDay=days[month]
	}
	day = date[2]
	#Check if the day can be interpreted as a number (if it is, then the expression will add zero, and not change the value. Else, it will concatenate a zero).
	if ( day+0!=day ){
		print "Error (Invalid Value): Record " NR " has a day of " date[2] ", which cannot be interpreted as a number. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	day = day + 0 #Strips leading zeroes because the day is expected to be a number.
	if ( day>maxDay || day<1 ){
		print "Error (Invalid Value): Record " NR "has a day of " date[2] ", which is not within the range of 1<=x<=" maxDay " for month " date[1] " and year " date[3] ". Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	key = $keyfield ", " month "/" day "/" year
	if (key in records){
		print "Error (Duplicate Value): Record " NR "shares the same key and date as another record. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	$datefield = month "/" day "/" year
	print $0
	records[key]=1 #the array has to store a value, and the value is never accessed (only the key), so a small, arbitrary value is used
}' "$1"

#Verifying that the awk command executed without complaint.
if [[ "$?" -ne 0 ]]; then
	exit "$?"
fi
