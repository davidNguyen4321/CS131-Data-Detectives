# Data dictionary (normalized files)

This covers the output of normalize.sh for all 4 AQI files:
city_day, station_day, city_hour, and station_hour.

Each row is one city or station for one day (daily files) or one hour (hourly files).
No city/station shows up twice for the same day or hour.
A blank means nothing was recorded. It does not mean 0.

| Column | What it is |
|---|---|
| City or StationId | City name (city files) or station code like AP001 (station files) |
| Date | The day, written YYYY-MM-DD (daily files) |
| Datetime | The hour, written YYYY-MM-DD HH:MM:SS (hourly files) |
| PM2.5, PM10 | Amount of small particles in the air |
| NO, NO2, NOx | Nitrogen gases |
| NH3 | Ammonia |
| CO | Carbon monoxide |
| SO2 | Sulfur dioxide |
| O3 | Ozone |
| Benzene, Toluene, Xylene | Other chemicals in the air |
| AQI | Air Quality Index, one number that sums up the air for that day or hour |
| AQI_Bucket | Label for the AQI: Good, Satisfactory, Moderate, Poor, Very Poor, Severe, or blank |
| Year | Taken from Date or Datetime |
| Month | Taken from Date or Datetime |
| Hour | Taken from Datetime, 00 to 23 (hourly files only) |

Daily files have 18 columns. Hourly files have 19 (the extra one is Hour).

Units: the Kaggle page doesn't list them. I think most are µg/m³ and CO is
mg/m³, but we need to double-check before putting units in the report.
My script doesn't change any units.

## What the AQI_Bucket labels mean

| AQI | Label |
|---|---|
| 0 to 50 | Good |
| 51 to 100 | Satisfactory |
| 101 to 200 | Moderate |
| 201 to 300 | Poor |
| 301 to 400 | Very Poor |
| 401 to 500 | Severe |

The scale is supposed to stop at 500, but some rows in the data go higher.

## Station list (stations.csv)

| Column | What it is |
|---|---|
| StationId | Station code, like AP001. Matches StationId in the station files |
| StationName | Full name of the station |
| City | City the station is in |
| State | State the city is in |
| Status | Active, or blank if the station is not active |

analysis.sh joins the station files with this list on StationId to get each
station's City and State.