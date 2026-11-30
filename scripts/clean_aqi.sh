#!/usr/bin/env bash
# clean_aqi.sh - Cleaning stage for the Data Detectives project.
# Usage: bash scripts/clean_aqi.sh INPUT OUTDIR MODE
# Exit status: 0 ok, 1 processing failed, 2 bad usage or unreadable input, 3 wrong header
set -euo pipefail

if [[ ! -x "scripts/clean_quotes.sh" ]]; then
	echo "Error (Permission): clean_quotes.sh is not executable. Please verify that scripts/clean_quotes.sh exists and is executable. (Run this from the project root)" >&2
	exit 2
fi

#Validate arguments
if [[ "$#" -ne 3 ]]; then
	echo "Error (Usage): $0 INPUT OUTDIR MODE" >&2
	exit 2
fi

input="$1"
outdir="$2"
mode="$3"

if [[ "$input" != "-" && "$input" != "/dev/stdin" && ! -r "$input" ]]; then
	echo "Error (Permission): $input is not readable." >&2
	exit 2
fi

if [[ ! "$mode" =~ ^(date|datetime)$ ]]; then
	echo "Error (Usage): $mode is not a valid mode (date, datetime)." >&2
	exit 2
fi

if [[ "$input" != "-" && "$input" != "/dev/stdin" ]]; then
    #file
  if command -v sha256sum > /dev/null; then
    checksum=$(sha256sum "$input" | cut -d ' ' -f 1)
  else
    checksum=$(shasum -a 256 "$input" | cut -d ' ' -f 1)
  fi
else
    #standard in
  checksum="stdin"
fi

printf 'clean_aqi: started %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2
printf 'clean_aqi: input %s\n' "$input" >&2
printf 'clean_aqi: input sha256 %s\n' "$checksum" >&2

mkdir -p "$outdir"

#Creating temporary files
tmp_outlier_step=$(mktemp "${outdir}/outlier_step.XXXXXX")
tmp_good=$(mktemp "${outdir}/good.XXXXXX")
tmp_caution=$(mktemp "${outdir}/caution.XXXXXX")
tmp_rej=$(mktemp "${outdir}/rej.XXXXXX")
tmp_place=$(mktemp "${outdir}/place.XXXXXX")
out_place=$(mktemp "${outdir}/out_place.XXXXXX")
trap 'rm -f "$tmp_outlier_step" "$tmp_good" "$tmp_caution" "$tmp_rej" "$tmp_place" "$out_place"' EXIT

separate_outliers() { #$1 is the input file, $2 is the key to check outliers on, $3 is the outlier file
	head -n 1 "$1"
	tail -n +2 "$1" | sort -t',' -k"$2","$2" -n | \
	awk -F"," -v OFS="," -v outliers="$3" -v key="$2" '
	{
		if ($key!=""){ #Only include numbers (non-numeric columns are assumed to be filtered, with the exception of empty strings)
			count++
			nums[count] = $key + 0
			records[count] = $0
		}
		else{
			print $0
		}
	}
	END {
		if (count < 4) { #file too small to separate
			for (i = 1; i <= count; i++){
				print records[i]
			}
			exit
		}
		# Excluding the 10% percentiles that skew too far off (modified iqr)
		bottom10Pos = int(0.1 * count)
		if (bottom10Pos<1){
			bottom10Pos=1
		}
    	top10Pos = int(0.9 * count)
		if (top10Pos<1){
			top10Pos=1
		}
		b10 = nums[bottom10Pos]
		t10 = nums[top10Pos]
		ir = t10-b10
		upperBound = t10 + 1.5 * ir
		lowerBound = b10 - 1.5 * ir

		for (i=1; i<=count; i++){
			if (nums[i]<lowerBound||nums[i]>upperBound){
				print "outlier_field_" key, records[i] >> outliers
			}
			else{
				print records[i]
			}
		}
	}
	' 
}

#Assumes that the data was already normalized. some basic checks are in place, but none of the complex ones
input_rows=$( "scripts/clean_quotes.sh" "$input" "$outdir" "" | \
awk -F"," -v OFS="," -v rejected="$tmp_rej" -v caution="$tmp_caution" -v mode="$mode" -v good="$tmp_good" '
{
	gsub(/^[ \t]+|[ \t]+$/, "", $0) #spaces at start/end of line
	gsub(/[ \t]*,[ \t]*/, ",", $0) #spaces at comas
}
NR == 1 {
	exitScript=0
	if (mode=="date") {
		if (NF != 18){
			print "Error (Usage): Header does not match the normalized format for csvs with dates." > "/dev/stderr"
			exitScript=3
			exit 3
		}
		expected_columns = 18
	}
	else {
		if (NF != 19){
			print "Error (Usage): Header does not match the normalized format for csvs with datetimes." > "/dev/stderr"
			exitScript=3
			exit 3
		}
		expected_columns = 19
	}
	print $0 > good
	print "Warning", $0 > caution
	print "Reason", $0 > rejected
	next
}
NF != expected_columns {
	print "field_count_" NF, $0 > rejected
	next
}
$1 == "" { #Even though this is checked in normalize.sh, it is a quick check, so it is included here. More complex checks are not included.
	print "missing_key", $0 > rejected
	next
}
$2 == "" { #Checking if the date, year, month, and potentialy hour match is a little more complex, so it is omitted
	print "invalid_" mode, $0 > rejected
	next
}
$17 == "" || $17 !~ /^[+-]?([0-9]+)$/ {
	print "invalid_year", $0 > rejected
	next
}
$18 == "" || $18 !~ /^[+-]?([0-9]+)$/ {
	print "invalid_month", $0 > rejected
	next
}
expected_columns == 19 && ($19 =="" || $19 !~ /^[+-]?([0-9]+)$/) {
	print "invalid_hour", $0 > rejected
	next
}
{
	nonNullDataColumns = 0
	pm25OrPm10 = 0
	aqiColumns = 0
	warning = ""
	for (i = 3; i <= 15; i++) {
	    if ($i != "") {
	        # Number regex
	        if ($i !~ /^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)$/) {
				print "non_numeric_column_" i, $0 > rejected
				next
	        } else if ($i + 0 < 0) {
				print "negative_number_column_" i, $0 > rejected
				next
	        } else {
	            $i = $i + 0 # Remove leading zeroes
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
			maxAqi=int(PM25)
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
			maxAqi=int(PM10)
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
				maxAqi = int(NOx)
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
				maxAqi=int(NH3)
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
				maxAqi=int(CO)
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
				maxAqi=int(SO2)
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
			else if ($11<=748){ #Calculating the formula, I noticed a discontinuity, so I substituted 539 with 540 to fix the discrepency
				O3=300+($11-208)*100/540
			}
			else if ($11>748){ #Highly suspected that the -400 in the documentation is a typo.
				O3=400+($11-748)*100/540
			}
			else{
				O3=0
			}
			if (O3>maxAqi){
				maxAqi=int(O3)
			}
		}
		#AQI
		if (aqiColumns>=3){
			#Round and check how close the values are
			maxAqi = int(maxAqi + 0.5)
			if ($15!=""){
				if ($15>maxAqi){
					smaller = maxAqi
					larger = $15
				}
				else {
					smaller = $15
					larger = maxAqi
				}
				if (larger-smaller>50){ #These occurances are not necessarily a sign of corrupted/invalid data. The
					warning = "major_aqi_conflict"
				}
				else if (larger-smaller>25){
					warning = "minor_aqi_conflict"
				}
			}
			$15=maxAqi
		}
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
			if($16!=""){ #calculated bucket and recorded bucket differ
				warning = "aqi_bucket_conflict"
			}
			$16 = newBucket
		}
	}
	if ($16 ~ /^(Good|Satisfactory|Moderate|Poor|Very Poor|Severe)$/) {
		nonNullDataColumns++
	}
	else if ($16!=""){ #Should have already been verified by normalize, but this check is simple enough to be put here
		print "unknown_aqi_bucket", $0 > rejected
		next
	}
	if (nonNullDataColumns<1){ #If the record has no data, then no insights can be drawn from the record.
		print "no_data", $0 > rejected
		next
	}
	if (warning==""){
		print $0 > good
	}
	else{
		print warning, $0 > caution
	}
}
END {
	if (NR == 0) exit 3
	if (exitScript>0) exit exitScript
	print NR - 1 # To account for header
}
')

for col in {3..15}; do
  separate_outliers "$tmp_good" "$col" "$tmp_caution" > "$tmp_outlier_step"
  mv "$tmp_outlier_step" "$tmp_good"
done

#skips header
good_rows=$(tail -n +2 < "$tmp_good" | wc -l)
caution_rows=$(tail -n +2 < "$tmp_caution" | wc -l)
rej_rows=$(tail -n +2 < "$tmp_rej" | wc -l)

if [[ $((good_rows + caution_rows + rej_rows)) -ne $input_rows ]]; then
  printf 'clean_aqi: row counts do not add up: input=%s accepted=%s caution=%s\n rejected=%s\n' "$input_rows" "$good_rows" "$caution_rows" "$rej_rows" >&2
  exit 1
fi
if [[ $good_rows -le 0 ]]; then
  printf 'clean_aqi: no rows survived cleaning\n' >&2
  exit 1
fi

tail -n +2 "$tmp_good" | cut -d ',' -f 1,2 | LC_ALL=C sort -t ',' -k1,1 -k2,2 |
  awk -F ',' -v OFS=',' '
  {
    count[$1]++
    if (count[$1] == 1) firsttime[$1] = $2
    lasttime[$1] = $2
  }
  END {
    for (c in count) print c, firsttime[c], lasttime[c], count[c]
  }' | LC_ALL=C sort -t ',' -k1,1 > "$tmp_place"

printf 'Place,First%s,Last%s,Rows\n' "${mode}" "${mode}" > "$out_place"
cat "$tmp_place" >> "$out_place"

printf "\nRow Counts:\n">&2
printf 'clean_aqi: input rows %s\n' "$input_rows" >&2
printf 'clean_aqi: accepted rows %s\n' "$good_rows" >&2
printf 'clean_aqi: caution rows %s\n' "$caution_rows" >&2
printf 'clean_aqi: rejected rows %s\n' "$rej_rows" >&2

chmod 644 "$tmp_good" "$tmp_caution" "$tmp_rej" "$out_place"
mv "$tmp_good" "${outdir}/clean_aqi_good.csv"
mv "$tmp_caution" "${outdir}/clean_aqi_caution.csv"
mv "$tmp_rej" "${outdir}/clean_aqi_rejected.csv"
mv "$out_place" "${outdir}/places.csv"

place_count=$(awk 'END { print NR - 1 }' "${outdir}/places.csv")
if [[ "$caution_rows" -gt 0 ]]; then
  printf 'clean_aqi: cautions by warning:\n' >&2
  tail -n +2 "${outdir}/clean_aqi_caution.csv" | cut -d ',' -f 1 | sort | uniq -c >&2
fi

if [[ "$rej_rows" -gt 0 ]]; then
  printf 'clean_aqi: rejects by reason:\n' >&2
  tail -n +2 "${outdir}/clean_aqi_rejected.csv" | cut -d ',' -f 1 | sort | uniq -c >&2
fi
printf 'clean_aqi: places %s\n' "$place_count" >&2
printf 'clean_aqi: wrote clean_aqi_caution.csv, clean_aqi_good.csv, clean_aqi_rejected.csv, places.csv in %s\n' "$outdir" >&2
printf 'clean_aqi: finished %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >&2