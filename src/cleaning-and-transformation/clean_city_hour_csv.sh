#!/usr/bin/env bash
set -u

#Validate arguments
if [[ "$#" -ne 3 ]]; then
	echo "Error (Usage): $0 INPUT.csv OUTPUT.csv DROPPED.csv" >&2
	exit 2
fi

if [[ ! -r "$1" ]]; then
	echo "Error (Permission): $1 is not readable." >&2
	exit 3
fi

if [[ -f "$2" ]]; then
	if [[ ! -w "$2" ]]; then
		echo "Error (Permission): $2 exists but is not writable." >&2
		exit 4
	else
		echo "Warning (Data Loss): $2 exists and may be overwritten." >&2
	fi
fi

if [[ -f "$3" ]]; then
	if [[ ! -w "$3" ]]; then
		echo "Error (Permission): $3 exists but is not writable." >&2
		exit 5
	else
		echo "Warning (Data Loss): $3 exists and may be overwritten." >&2
	fi
fi

script_directory="$(cd "$(dirname "$0")" && pwd)"

if [[ ! -x "${script_directory}/clean_quotes.sh" ]]; then
	echo "Error (Permission): clean_quotes.sh is not executable. Please verify that ${script_directory}/clean_quotes.sh exists and is executable." >&2
	exit 6
fi

#Creating temporary files
quotecleaned=$(mktemp temporary.XXXXXX)
datetimecleaned=$(mktemp temporary.XXXXXX)
droppedoutput=$(mktemp temporary.XXXXXX)
droppedtransfer=$(mktemp temporary.XXXXXX)
trap 'rm -f "$droppedtransfer" "$droppedoutput" "$datetimecleaned" "$quotecleaned"' EXIT


"${script_directory}/clean_quotes.sh" "$1" > "$quotecleaned"

#Verifying that the last command executed without complaint.
if [[ "$?" -ne 0 ]]; then
	exit "$?"
fi

if [[ ! -x "${script_directory}/clean_datetime.sh" ]]; then
	echo "Error (Permission): clean_datetime.sh is not executable. Please verify that ${script_directory}/clean_datetime.sh exists and is executable." >&2
	exit 6
fi

"${script_directory}/clean_datetime.sh" "$quotecleaned" 1 2 "$droppedtransfer" > "$datetimecleaned"

#Verifying that the last command executed without complaint.
if [[ "$?" -ne 0 ]]; then
	exit "$?"
fi

cat "$droppedtransfer" > "$droppedoutput"

printf "" > "$droppedtransfer"

rm -f "$quotecleaned"

awk -F"," -v OFS="," -v dropped="$droppedtransfer" '
BEGIN { #Adding the valid buckets. Please note that the values are never read, so the values are arbitrary. The keys are being read though.
	Buckets["Good"]=1
	Buckets["Satisfactory"]=1
	Buckets["Moderate"]=1
	Buckets["Poor"]=1
	Buckets["Very Poor"]=1
	Buckets["Severe"]=1
}
{
	sub(/\r$/, "")
}
NR == 1 {
	print $0
	next
}
NF != 16 {
	print "Error (Structure): Record " NR "has " NF " fields instead of the expected 16. Record skipped." > "/dev/stderr"
	print $0 > dropped
	next
}
$1 == "" {
	print "Error (Missing Value): Record " NR " has an empty city column. This is neccessary for joining operations later. Record skipped." > "/dev/stderr"
	print $0 > dropped
	next
}
{
	nonNullDataColumns = 0
	pm25OrPm10 = 0
	aqiColumns = 0
	#Whitespace
	for (i = 1; i <= NF; i++) {
	    gsub(/^[ \t]+|[ \t]+$/, "", $i)
	}
	for (i = 3; i <= 15; i++) {
	    if ($i != "") {
	        # Number regex
	        if ($i !~ /^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)$/) {
	            print "Warning (Invalid Value): Record " NR " column " i " is non-numeric (" $i "). Set to null." > "/dev/stderr"
	            $i = ""
	        } else if ($i + 0 < 0) {
	            print "Warning (Invalid Value): Record " NR " column " i " is negative (" $i "). Set to null." > "/dev/stderr"
	            $i = ""
	        } else {
	            $i = $i + 0   # Remove leading zeroes
	            nonNullDataColumns++
	        }
	    }
	}
	maxAqi = 0
	#PM2.5
	if ($3!=""){
		pm25OrPm10++
		aqiColumns++
		if ($3<=30){
			PM25=$3*50/30
		}
		else if ($3<=60){
			PM25=50+($3-30)*50/30
		}
		else if ($3<=90){
			PM25=100+($3-60)*100/30
		}
		else if ($3<=120){
			PM25=200+($3-90)*100/30
		}
		else if ($3<=250){
			PM25=300+($3-120)*100/130
		}
		else if ($3>250){
			PM25=400+($3-250)*100/130
		}
		else{ #Following the formula exactly.
			PM25=0
		}
		if (PM25>maxAqi){
			maxAqi=PM25
		}
	}
	#PM10
	if ($4!=""){
		pm25OrPm10++
		aqiColumns++
		if ($4<=50){
			PM10=$4
		}
		else if ($4<=100){
			PM10=$4 #Yes, this is the exact formula given.
		}
		else if ($4<=250){
			PM10=100+($4-100)*100/150
		}
		else if ($4<=350){
			PM10=200+($4-250)
		}
		else if ($4<=430){
			PM10=300+($4-350)*100/80
		}
		else if ($4>430){
			PM10=400+($4-430)*100/80
		}
		else{
			PM10=0
		}
		if (PM10>maxAqi){
			maxAqi=PM10
		}
	}
	if (pm25OrPm10>0){
		#NOx
		if ($7!=""){
			aqiColumns++
			if ($7<=40){
				NOx=$7*50/40
			}
			else if ($7<=80){
				NOx=50+($7-40)*50/40
			}
			else if ($7<=180){
				NOx=100+($7-80)*100/100
			}
			else if ($7<=280){
				NOx=200+($7-180)*100/100
			}
			else if ($7<=400){
				NOx=300+($7-280)*100/120
			}
			else if ($7>400){
				NOx=400+($7-400)*100/120
			}
			else{
				NOx=0
			}
			if(NOx>maxAqi){
				maxAqi = NOx
			}
		}
		#NH3
		if ($8!=""){
			aqiColumns++
			if ($8<=200){
				NH3=$8*50/200
			}
			else if ($8<=400){
				NH3=50+($8-200)*50/200
			}
			else if ($8<=800){
				NH3=100+($8-400)*100/400
			}
			else if ($8<=1200){
				NH3=200+($8-800)*100/400
			}
			else if ($8<=1800){
				NH3=300+($8-1200)*100/600
			}
			else if ($8>1800){
				NH3=400+($8-1800)*100/600
			}
			else{
				NH3=0
			}
			if (NH3>maxAqi){
				maxAqi=NH3
			}
		}
		#CO
		if ($9!=""){
			aqiColumns++
			if ($9<=1){
				CO=$9*50/1
			}
			else if ($9<=2){
				CO=50+($9-1)*50/1
			}
			else if ($9<=10){
				CO=100+($9-2)*100/8
			}
			else if ($9<=17){
				CO=200+($9-10)*100/7
			}
			else if ($9<=34){
				CO=300+($9-17)*100/17
			}
			else if ($9>34){
				CO=400+($9-34)*100/17
			}
			else{
				CO=0
			}
			if (CO>maxAqi){
				maxAqi=CO
			}
		}
		#SO2
		if ($10!=""){
			aqiColumns++
			if ($10<=40){
				SO2=$10*50/40
			}
			else if ($10<=80){
				SO2=50+($10-40)*50/40
			}
			else if ($10<=380){
				SO2=100+($10-80)*100/300
			}
			else if ($10<=800){
				SO2=200+($10-380)*100/420
			}
			else if ($10<=1600){
				SO2=300+($10-800)*100/800
			}
			else if ($10>1600){
				SO2=400+($10-1600)*100/800
			}
			else{
				SO2=0
			}
			if (SO2>maxAqi){
				maxAqi=SO2
			}
		}
		#O3
		if ($11!=""){
			aqiColumns++
			if ($11<=50){
				O3=$11*50/50
			}
			else if ($11<=100){
				O3=50+($11-50)*50/50
			}
			else if ($11<=168){
				O3=100+($11-100)*100/68
			}
			else if ($11<=208){
				O3=200+($11-168)*100/40
			}
			else if ($11<=748){
				O3=300+($11-208)*100/539
			}
			else if ($11>748){ #Highly suspected that the -400 is a typo.
				O3=400+($11-748)*100/539
			}
			if (O3>maxAqi){
				maxAqi=O3
			}
		}
		#AQI
		if (aqiColumns>=3){
			#Round and check how close the values are
			maxAqi = sprintf("%.1f", maxAqi) + 0
			if ($15!=""){
				if ($15>maxAqi){
					smaller = maxAqi
					larger = $15
				}
				else {
					smaller = $15
					larger = maxAqi
				}
				if (larger-smaller>5){
					#Smaller differences are not reported.
					print "Warning (Conflicting Data): Calculated AQI " maxAqi " and Recorded AQI " $15 " on record " NR " differ by over 5 (" larger-smaller"). This could be because of differences in recording windows." > "/dev/stderr"
				}
			}
			print "Warning (Diagnostics): Updating AQI on record " NR " to " maxAqi "." > "/dev/stderr"
			$15=maxAqi
		}
		else {
			print "Warning (Missing Values): Not enough contributing columns are present on record " NR ". AQI cannot be verified." > "/dev/stderr"
		}
	}
	else {
		print "Warning (Missing Values): Both PM2.5 and PM10 are missing on record " NR ". AQI cannot be verified." > "/dev/stderr"
	}
	if ($15!=""){
		#Re-classifying
		if ($15<=50){
			newBucket = "Good"
		}
		else if ($15<=100){
			newBucket = "Satisfactory"
		}
		else if ($15<=200){
			newBucket = "Moderate"
		}
		else if ($15<=300){
			newBucket = "Poor"
		}
		else if ($15<=400){
			newBucket = "Very Poor"
		}
		else if ($15>400){
			newBucket = "Severe"
		}
		if ($16!=newBucket){
			print "Warning (Conflicting Data): AQI bucket does not match AQI. Overwriting bucket." > "/dev/stderr"
			$16 = newBucket
		}
	}
	else{
		print "Warning (Missing Values): AQI is missing on record " NR ". AQI Bucket cannot be verified based on AQI." > "/dev/stderr"
	}
	if ($16 in Buckets){
		nonNullDataColumns++
	}
	else if ($16!=""){
		print "Warning (Invalid Values): AQI Bucket has a non-null value that is not a valid bucket: " $16 ". Bucket will be set to null." > "/dev/stderr"
		$16=""
	}
	if (nonNullDataColumns<1){
		print "Error (Missing Values): No data is provided on record " NR " other than the city and date. Record will be skipped for lack of information." > "/dev/stderr"
		print $0 > dropped
		next
	}
	print $0
}
' "$datecleaned" > "$2"

cat "$droppedtransfer" >> "$droppedoutput"

cat "$droppedoutput" > "$3"
rm -f "$datecleaned" "$droppedtransfer" "$droppedoutput"
