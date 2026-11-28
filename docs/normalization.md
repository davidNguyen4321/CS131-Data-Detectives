# Normalization (Brandon Phan)

## What I did

My job was the normalization step. In class we learned that cleaning asks
"are the values right?" and normalization asks "is the data in a consistent
format?" So I didn't try to decide whether a number was believable. I just made
the file consistent so the rest of the team can work with it.

How to run it (from the project folder):

    bash scripts/normalize.sh data/raw/AirQualityDirty/AirQuality/city_day.csv data/normalized

How to run my tests:

    bash scripts/test_normalize.sh

The script also works on the cleaned file, as long as it still has the same
16 columns.

## What my script makes

- city_day_normalized.csv: the fixed data, sorted by city and date, with Year and Month added
- normalize_rejects.csv: rows I couldn't fix, with the reason in the first column
- cities.csv: one line per city with its first date, last date, and number of rows

## Problems I found

When I looked at the raw file in the terminal I found:

- The file uses Windows line endings (\r\n). I counted them with grep -c $'\r'.
- Dates were written like 1/2/15 instead of 2015-01-02. They came in 4 different
  shapes, and they don't sort in the right order.
- One Delhi row (10/1/17) has "1,46" in the CO column. The comma inside the
  quotes splits it into 17 columns instead of 16.
- Zero shows up as 0 in some places instead of 0.0.
- The last line of the file has no newline at the end.

I also checked for duplicate city + date rows, misspelled city names, and dates
outside 2015 to 2020. I didn't find any.

## What I changed and why

1. I removed the \r characters. If I didn't, the last column would read "Good\r"
   instead of "Good" and comparisons wouldn't work.
2. I changed every date to YYYY-MM-DD. This format sorts correctly, so we can
   use sort and compare dates easily.
3. I assumed a year like 15 means 2015. This is safe because the data only
   covers 2015 to 2020, and any date outside that range gets rejected.
4. I sent the "1,46" row to the rejects file instead of guessing what it should
   be. That's a cleaning decision.
5. I left blank values blank. A blank means nothing was recorded. If I turned
   blanks into 0, the air would look cleaner than it really was.
6. I made all numbers use the same format, so 0.0 and 0 both become 0. No number
   had more than 2 decimals, so nothing got rounded.
7. Rows with text in a number column, an unknown AQI_Bucket label, or a repeated
   city + date go to the rejects file so someone can look at them.
8. I added Year and Month columns so it's easier to group by time.
9. I sorted by city and then date.
10. I made cities.csv because the cities don't all start on the same date.
    For example, Aizawl only starts in March 2020.

## Results

- Rows in: 29,531
- Rows normalized: 29,530
- Rows rejected: 1 (the Delhi "1,46" row)
- Cities: 26

## How I checked my work

- The script checks that normalized rows plus rejected rows equal the input
  rows. If they don't match, it stops with an error.
- I wrote 16 tests with small fake files to check the dates, blanks, number
  format, every reject reason, a missing file, a wrong header, and an empty file.
- I compared my output to the original Kaggle copy and everything matched.
- Running the script twice gives the exact same output.

## Notes for the team

- Cleaning: someone needs to decide what to do with the Delhi "1,46" row. After
  that, just rerun my script.
- Cleaning: I didn't touch AQI values over 500 (543 rows) or rows where PM2.5 is
  bigger than PM10 (256 rows). Those are cleaning checks.
- Analysis: some cities only have data from 2019 or 2020, so be careful when
  comparing averages between cities.