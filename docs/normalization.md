# Normalization (Brandon Phan)

## What I did

My job was the normalization step. In class we learned that cleaning asks
"are the values right?" and normalization asks "is the data in a consistent
format?" So I didn't try to decide whether a number was believable. I just made
the files consistent so the cleaning and analysis scripts can work with them.

My script works on all 4 files that have AQI readings:

| File | One row is | Key column | Time column |
|---|---|---|---|
| city_day.csv | one city, one day | City | Date |
| station_day.csv | one station, one day | StationId | Date |
| city_hour.csv | one city, one hour | City | Datetime |
| station_hour.csv | one station, one hour | StationId | Datetime |

How to run it (from the project folder):

    bash scripts/normalize.sh data/raw/AirQualityDirty/AirQuality/city_day.csv data/normalized

analyze.sh runs it on all 4 files automatically.

How to run my tests:

    bash scripts/test_normalize.sh

## What my script makes

The output files are named after the input file. For city_hour.csv:

- city_hour_normalized.csv: the fixed data, sorted by city/station and time, with Year and Month added (and Hour for hourly files)
- city_hour_rejects.csv: rows I couldn't fix, with the reason in the first column
- city_hour_keys.csv: one line per city or station with its first time, last time, and number of rows

## Problems I found

- The files use Windows line endings (\r\n).
- Dates were written like 1/2/15 instead of 2015-01-02, in 4 different shapes.
  The hourly city file also has times like 1:00 instead of 01:00:00.
  (station_hour.csv already used 2017-11-24 17:00:00, so I matched that format.)
- One Delhi row in city_day (10/1/17) has "1,46" in the CO column. The comma
  inside the quotes splits it into 17 columns instead of 16.
- One station_day row (AP001) has the date 4/29/208, which isn't a real year.
- Zero shows up as 0 in some places instead of 0.0.
- The last line of the file has no newline at the end.

I also checked for repeated city/station + time rows, and dates outside 2015
to 2020. I didn't find any.

## What I changed and why

1. I removed the \r characters. If I didn't, the last column would read "Good\r"
   instead of "Good" and comparisons wouldn't work.
2. I changed every date to YYYY-MM-DD, and every hourly time to
   YYYY-MM-DD HH:MM:SS. This format sorts correctly, so we can use sort and
   compare dates easily.
3. I assumed a year like 15 means 2015. This is safe because the data only
   covers 2015 to 2020, and any date outside that range gets rejected.
4. I sent the "1,46" row and the 4/29/208 row to the rejects file instead of
   guessing what they should be.
5. I left blank values blank. A blank means nothing was recorded. If I turned
   blanks into 0, the air would look cleaner than it really was.
6. I made all numbers use the same format, so 0.0 and 0 both become 0. No number
   had more than 2 decimals, so nothing got rounded.
7. Rows with text in a number column, an unknown AQI_Bucket label, or an
   impossible time (like 25:00) go to the rejects file.
8. Each city or station can only have one row per day (daily files) or one row
   per hour (hourly files). This was David's idea: anything from 3:00 to 3:59
   counts as the same hour. A second row in the same day or hour goes to rejects.
9. I added Year and Month columns (and Hour for hourly files) so it's easier
   to group by time. Daily files end up with 18 columns and hourly files with 19,
   which is what David's clean_aqi.sh expects.
10. I sorted by city/station and then time.
11. I made the keys file because cities and stations don't all start on the
    same date. For example, Aizawl only starts in March 2020.

## Results

| File | Rows in | Normalized | Rejected | Reason |
|---|---|---|---|---|
| city_day | 29,531 | 29,530 | 1 | the Delhi "1,46" row (17 columns) |
| station_day | 108,035 | 108,034 | 1 | AP001 date 4/29/208 |
| city_hour | 707,875 | 707,875 | 0 | |
| station_hour | 2,589,083 | 2,589,083 | 0 | |

## How I checked my work

- The script checks that normalized rows plus rejected rows equal the input
  rows. If they don't match, it stops with an error.
- I wrote 23 tests with small fake files to check the dates, times, blanks,
  number format, every reject reason, the hour-block rule, station files,
  a missing file, a wrong header, and an empty file.
- I compared my city_day output to the original Kaggle copy and everything
  matched.
- Running the script twice gives the exact same output.
- I ran David's clean_aqi.sh on my output for all 4 files and it worked.

## Notes for the team

- Because normalize.sh runs before clean_quotes.sh, the Delhi "1,46" row is
  rejected by normalization and never reaches cleaning. That means it isn't in
  the final data. (The original Kaggle value is 0.46.)
- The city_hour file has one row spelled "Visakhaatnam" (missing the p) on
  2017-06-06 12:00. Normalization doesn't check spelling, so it passes through
  as a 27th city.
- Some cities only have data from 2019 or 2020, so be careful when comparing
  averages between cities.