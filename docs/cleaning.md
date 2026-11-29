# Cleaning (David Nguyen)

## What I did

I cleaned the csv files. More specifically, I checked to ensure that the values were believable, that they were within a reasonable range.

How to run it (from the project folder):

    bash scripts/normalize.sh data/raw/AirQualityDirty/AirQuality/city_day.csv data/normalized
    bash scripts/clean_aqi.sh data/normalized/city_day_normalized.csv data/cleaned

The script also works on the cleaned file, as long as it still has the same
16 columns.

## What my script makes
- clean_aqi_good.csv: the fixed data, sorted by (in order) AQI, Xylene, Toluene, Benzene, O3, SO2, CO, NH3, NOx, NO2, NO, PM10, and PM2.5 ascending.
- clean_aqi_caution.csv: usable rows, but ones "soft" rejected having an outlier or a calculated fields differing from recorded fields. Ordered by time of rejection.
- clean_aqi_rejected.csv: rows that my script could not process or would not be helpful for analysis
- places.csv: one line per place with its first date, last date, and number of rows

## Problems I found

- Windows line endings (\r\n) in each CSV. This should be removed by normalize.sh, but it is still important to be aware of.
- Many missing values, sometimes even full rows with nothing but the place (city/station) and time (date/datetime).
- The formula for AQI not matching the recorded AQI. This can be for a variety of reasons, such as the pollutants recorded in the CSV differing from the pollutants used in calculation. Official calculations use rolling averages, and only from those that have at minimum a certain number of recordings for each datapoint. Since the csv only has one pollutant measurement for each field in any given record, some fields that may appear to be eligible for calculation may not truly be. Likewise, due to the rolling average, there may be a case where the spike is not recorded, but is used in part of the initial AQI calculations.
- The formula for the AQI bucket not matching the recorded AQI bucket. Similarly to AQI, this is not necessarily a sign of illegimate data. Just something to be aware of.

Besides those discrepencies, I also checked for missing places (city/station) and time (date/datetime), invalid values in numerical columns, and number of fields. A fair amount of these should have already been covered by the normalization stage, but it is better to be safe than sorry.

## What I changed and why

1. I removed the \r characters. Since the return character is a character, it would have been counted in comparison, and made comparison difficult.
2. I updated AQI and AQI bucket when possible. This ensures that these columns reflect the data given in the csv files, even if the AQI and AQI bucket may have been calculated based off rolling averages that were not included in the dataset.
3. I sent records that had notable data conflicts into a separate caution file. The data can still be used, but as there were notable conflicts, caution should be used in using these data points.
4. I sent the most extreme outliers to the caution file. While these may reflect legitimate data points, there is a strong chance that they skew the data, so I put them in a separate file so that including these points is an opt-in.
5. I left blank values blank. A blank means nothing was recorded. If I turned
   blanks into 0, the air would look cleaner than it really was.
6. I rejected files with a header that does not match the normalized format. As these are not the same format, I cannot guarantee that the data inside does too.
7. I rejected rows with text in a number column. This should be already covered by normalization, but as I was directly working with the numbers in these columns, I had to double check that I was not working with strings.
8. I sorted by (in order) AQI, Xylene, Toluene, Benzene, O3, SO2, CO, NH3, NOx, NO2, NO, PM10, and PM2.5 ascending.
9. I rejected rows that had no data in them other than the place and time. Since this data is used for calculating statistics on pollution over time, points with no information on pollutants would be useless.
10. I made places.csv because the locations don't all start on the same date.

## Results

For city_day_normalized.csv (note: does not include headers):
- Rows in: 29530
- Rows accepted: 15755
- Rows cautioned: 12401
    - aqi_bucket_conflict: 7301
    - minor_aqi_conflict: 2357
    - major_aqi_conflict: 909
    - outlier_field_9: 367
    - outlier_field_12: 350
    - outlier_field_5: 261
    - outlier_field_10: 187
    - outlier_field_8: 159
    - outlier_field_13: 157
    - outlier_field_14: 122
    - outlier_field_3: 80
    - outlier_field_7: 62
    - outlier_field_4: 39
    - outlier_field_6: 32
    - outlier_field_11: 18
- Rows rejected: 1374
    - no_data: 1374
- Places: 26
- Time taken: 20s

For city_hour_normalized.csv:
- Rows in: 707875
- Rows accepted: 281798
- Rows cautioned: 375785
    - aqi_bucket_conflict: 240725
    - minor_aqi_conflict: 57059
    - major_aqi_conflict: 27616
    - outlier_field_9: 10852
    - outlier_field_5: 7629
    - outlier_field_12: 6080
    - outlier_field_13: 5463
    - outlier_field_10: 3889
    - outlier_field_8: 3708
    - outlier_field_3: 3056
    - outlier_field_7: 2863
    - outlier_field_14: 2449
    - outlier_field_6: 2265
    - outlier_field_4: 1006
    - outlier_field_11: 679
    - outlier_field_15: 446
- Rows rejected: 50292
    - no_data: 50292
- Time taken: 6m 9s

For station_day_normalized.csv:
- Rows in: 108034
- Rows accepted: 60864
- Rows cautioned: 40283
    - aqi_bucket_conflict: 22479
    - minor_aqi_conflict: 8385
    - major_aqi_conflict: 3161
    - outlier_field_5: 1109
    - outlier_field_12: 987
    - outlier_field_13: 935
    - outlier_field_9: 934
    - outlier_field_11: 510
    - outlier_field_10: 412
    - outlier_field_14: 410
    - outlier_field_8: 296
    - outlier_field_6: 236
    - outlier_field_7: 231
    - outlier_field_3: 186
    - outlier_field_4: 12
- Rows rejected: 6887
    - no_data: 6887
- Time taken: 1m 3s

For station_hour_normalized.csv:
- Rows in: 2589083
- Rows accepted: 1060649
- Rows cautioned: 1291594
    - aqi_bucket_conflict: 831375
    - minor_aqi_conflict: 203455
    - major_aqi_conflict: 120161
    - outlier_field_5: 29574
    - outlier_field_9: 23397
    - outlier_field_12: 17929
    - outlier_field_13: 15708
    - outlier_field_10: 11215
    - outlier_field_14: 9527
    - outlier_field_8: 6056
    - outlier_field_6: 5783
    - outlier_field_7: 5440
    - outlier_field_11: 5363
    - outlier_field_3: 5022
    - outlier_field_4: 1420
    - outlier_field_15: 169
- Rows rejected: 236840
    - no_data: 236840
- Time taken: 34m 9s

## How I checked my work

- The script checks that accepted rows plus cautioned rows plus rejected rows equal the input
  rows. If they don't match, it stops with an error.
- I wrote 120 tests with small fake files to check the argument validation, error handling, outlier handling, invalid data handling, data mismatch handling, aqi and aqi bucket classification, and piping capabilities. 
- I calculated many records by hand... many... records...
  - A large part of the discrepancies are because of the data presented being the first recorded instance per day/hour, whereas the actual calculation uses a rolling average.
- Running the script twice gives the exact same output.

## Notes for the team

- Analysis: The data is split into good, cautioned, and rejected. A large portion of the data is in cautioned, and still perfectly usable, just with some warnings about the data. The decision on whether to use cautioned data is up to you.