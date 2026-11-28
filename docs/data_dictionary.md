# Data dictionary (city_day_normalized.csv)

Each row is one city on one day. No city + date shows up twice.
A blank means nothing was recorded. It does not mean 0.

| Column | What it is |
|---|---|
| City | One of 26 cities in India |
| Date | The day, written YYYY-MM-DD (2015-01-01 to 2020-07-01) |
| PM2.5, PM10 | Amount of small particles in the air |
| NO, NO2, NOx | Nitrogen gases |
| NH3 | Ammonia |
| CO | Carbon monoxide |
| SO2 | Sulfur dioxide |
| O3 | Ozone |
| Benzene, Toluene, Xylene | Other chemicals in the air |
| AQI | Air Quality Index, one number that sums up the air for that day |
| AQI_Bucket | Label for the AQI: Good, Satisfactory, Moderate, Poor, Very Poor, Severe, or blank |
| Year | Taken from Date |
| Month | Taken from Date |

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