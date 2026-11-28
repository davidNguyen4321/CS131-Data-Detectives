#!/usr/bin/env bash
set -u

#Validating command arguments
if [[ "$#" -ne 4 ]]; then
	echo "Error (Usage): $0 INPUT.csv KeyField DatetimeField DROPPED.csv" >&2
	exit 2
fi

#Either file or stdin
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
    exit 5
fi

if [[ -f "$4" ]]; then
	if [[ ! -w "$4" ]]; then
		echo "Error (Permission): $4 exists but is not writable." >&2
		exit 6
	else
		echo "Warning (Data Loss): $4 exists and may be overwritten." >&2
	fi
fi

script_directory="$(cd "$(dirname "$0")" && pwd)"

if [[ ! -x "${script_directory}/clean_quotes.sh" ]]; then
	echo "Error (Permission): clean_quotes.sh is not executable. Please verify that ${script_directory}/clean_quotes.sh exists and is executable." >&2
	exit 7
fi

#Creating temporary files
quotecleaned=$(mktemp temporary.XXXXXX)
trap 'rm -f "$quotecleaned"' EXIT

"${script_directory}/clean_quotes.sh" "$1" > "$quotecleaned"

#Verifying that the last command executed without complaint.
if [[ "$?" -ne 0 ]]; then
	exit "$?"
fi

awk -F"," -v OFS="," -v keyfield="$2" -v datetimefield="$3" -v dropped="$4" '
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
	if ( datetimefield>NF ){
		print "Error (Usage): Selected datetime field " datetimefield " is larger than the number of fields detailed in the header: " NF > "/dev/stderr"
		exit 7
	}
	if ( keyfield>NF ){
		print "Error (Usage): Selected keyfield field " keyfield " is larger than the number of fields detailed in the header: " NF > "/dev/stderr"
		exit 8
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
	split($datetimefield, datetime, "/")
	if ( length(datetime) != 3 ){
		print "Error (Invalid Value): Record " NR " has a datetime length of " length(datetime) " in the datetime field " datetimefield ", which does not fit the M/D/Y h:m:s, M/D/Y h:m, or M/D/Y h format. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	#Assumes no trailing whitespace
	month = tolower(datetime[1])
	#Check if the month can be interpreted as a number (if it is, then the expression will add zero and strip leading zeroes. Else, it will concatenate a zero.).
	if ( month+0==month ){
		month = month+0 #Strip leading zeroes
	}
	if ( ! ( month in months ) ){
		print "Error (Invalid Value): Record " NR " has a month of " datetime[1] ", which is not a valid month. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	month=months[month]
	#Assumes that the format is M/D/Y h:m
	split(datetime[3], yearAndTime, " ")
	if ( length(yearAndTime)!=2 ){
		print "Error (Invalid Value): Record " NR " is not formatted like M/D/Y h:m:s, M/D/Y h:m, or M/D/Y h. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	year=yearAndTime[1]
	#Check if the year can be interpreted as a number (if it is, then the expression will add zero, and not change the value. Else, it will concatenate a zero).
	if ( year+0!=year ){
		print "Error (Invalid Value): Record " NR " has a year of " year ", which cannot be interpreted as a number. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	year = year + 0 # Remove leading zeros
	#Common shorthand for year. In this specific dataset, all dates are in the 21st century, so appending 20 to the shorthand is the common long form.
	if ( length(year)==2 ){
		year="20" year
	}
	if ( length(year)!=4 ){
		print "Error (Invalid Value): Record " NR " has a year of " year ", which is not a valid year. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	if ( year>2020 || year<2015) {
		print "Error (Invalid Value): Record " NR " has a year of " year ", which is not in the range between 2015, 2020 (inclusive). Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	#time is a keyword, so timePart was used instead
	split(yearAndTime[2], timePart, ":")
	if ( length(timePart)>3 || length(timePart)<1 ){
		print "Error (Invalid Value): Record " NR " does not have a time format of h:m:s, h:m, or h. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	hour = timePart[1]
	#Check if the hour can be interpreted as a number (if it is, then the expression will add zero, and not change the value. Else, it will concatenate a zero).
	if ( hour+0!=hour ){
		print "Error (Invalid Value): Record " NR " has an hour of " timePart[1] ", which cannot be interpreted as a number. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	hour = hour + 0 #Strips leading zeroes because the hour is expected to be a number.
	if ( hour>23 || hour<0 ){
		print "Error (Invalid Value): Record " NR " has an hour of " timePart[1] ", which is not within the range of 0<=x<=23. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	if (length(timePart)>1){
		minute = timePart[2]
		#Check if the minute can be interpreted as a number (if it is, then the expression will add zero, and not change the value. Else, it will concatenate a zero).
		if ( minute+0!=minute ){
			print "Error (Invalid Value): Record " NR " has a minute of " timePart[2] ", which cannot be interpreted as a number. Record skipped." > "/dev/stderr"
			print $0 > dropped
			next
		}
		minute = minute + 0 #Strips leading zeroes because the minute is expected to be a number.
		if ( minute>59 || minute<0 ){
			print "Error (Invalid Value): Record " NR " has a minute of " timePart[2] ", which is not within the range of 0<=x<=59. Record skipped." > "/dev/stderr"
			print $0 > dropped
			next
		}
		if ( length(minute)==1 ){ #Since we guaranteed that the number is either double-digit or single-digit, this means that single digits will have a 0 appended infront of them to make them appear double-digit
			minute = "0" minute
		}
		if (length(timePart)>2){
			second = timePart[3]
			#Check if the second can be interpreted as a number (if it is, then the expression will add zero, and not change the value. Else, it will concatenate a zero).
			if ( second+0!=second ){
				print "Error (Invalid Value): Record " NR " has a second of " timePart[3] ", which cannot be interpreted as a number. Record skipped." > "/dev/stderr"
				print $0 > dropped
				next
			}
			second = second + 0 #Strips leading zeroes because the second is expected to be a number.
			if ( second>59 || second<0 ){
				print "Error (Invalid Value): Record " NR " has a second of " timePart[3] ", which is not within the range of 0<=x<=59. Record skipped." > "/dev/stderr"
				print $0 > dropped
				next
			}
			if ( length(second)==1 ){ #Since we guaranteed that the number is either double-digit or single-digit, this means that single digits will have a 0 appended infront of them to make them appear double-digit
				second = "0" second
			}

		}
		else{
			second = "00"
		}
	}
	else{
		minute = "00"
		second = "00"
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
	day = datetime[2]
	#Check if the day can be interpreted as a number (if it is, then the expression will add zero, and not change the value. Else, it will concatenate a zero).
	if ( day+0!=day ){
		print "Error (Invalid Value): Record " NR " has a day of " datetime[2] ", which cannot be interpreted as a number. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	day = day + 0 #Strips leading zeroes because the day is expected to be a number.
	if ( day>maxDay || day<1 ){
		print "Error (Invalid Value): Record " NR "has a day of " datetime[2] ", which is not within the range of 1<=x<=" maxDay " for month " datetime[1] " and year " year ". Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	key = $keyfield ", " month "/" day "/" year " " hour
	if (key in records){
		print "Error (Duplicate Value): Record " NR "shares the same key, date, and hour as another record. Record skipped." > "/dev/stderr"
		print $0 > dropped
		next
	}
	$datetimefield = month "/" day "/" year " " hour ":" minute ":" second
	print $0
	records[key]=1 # The array has to store a value, even if the value is never read, so the value is small but arbitrary.
}' "$quotecleaned"

#Verifying that the awk command executed without complaint.
if [[ "$?" -ne 0 ]]; then
	exit "$?"
fi
