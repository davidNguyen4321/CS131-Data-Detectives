Data Detectives - CS 131 Final Project
Air Quality in India (2015-2020)

Team: Brandon Phan, David Nguyen, Ragavardhini Pattangi, Vihaan Khandelwal

------------------------------------------------------------
HOW TO RUN
------------------------------------------------------------

1. Put the 5 CSV files from the instructor's modified AirQuality.zip in:

     data/raw/AirQualityDirty/AirQuality/

   The files are: city_day.csv, city_hour.csv, station_day.csv,
   station_hour.csv, stations.csv

2. Create a virtual environment:

  If this is your first time creating a virtual environment, and you're using WSL, install the venv and pip package with:
  
    bash sudo apt update && sudo apt install -y python3-venv
    bash sudo apt install python3-pip
  
  If you have not created a virtual environment folder in this project yet, create one with:
  
    python3 -m venv .venv
  
  To activate the virtual entirement, run:

    source .venv/bin/activate

  For the first time running, make sure to install the necessary requirements with:

    pip install -r requirements.txt

  To deactivate the virtual environment, run:

    deactivate

  For your convenience, the script will automatically enter and exit the virtual environment. You will need to set up the virtual environment with its requirements, but after that, the program can run the python file.

3. From this folder, run:

     bash analyze.sh

   Or, if the CSV files are somewhere else:

     bash analyze.sh /path/to/AirQuality

4. Results are written to output/analysis.txt.
   Every message from every step is written to logs/errors.log.

The full run takes about 5.5 minutes (5 min 32 s on an M5 MacBook Pro). It works on macOS and Linux and
only needs bash, awk, sed, sort, other standard Unix tools, and python3.
Running it again is safe. It rebuilds every output from the raw data.

Exit status of analyze.sh: 0 = success, 1 = a step failed, 2 = missing files or bad usage.
The individual scripts also use 3 for a wrong header; analyze.sh reports that as 1.

------------------------------------------------------------
WHAT analyze.sh DOES
------------------------------------------------------------

1. Checks that all scripts and raw files exist
2. Normalizes the 4 AQI files (scripts/normalize.sh)
3. Cleans the 4 AQI files (scripts/clean_aqi.sh)
4. Cleans stations.csv (scripts/clean_stations.sh)
5. Runs the analysis (scripts/analysis.sh)
6. Runs the robustness checks (scripts/robustness.sh)
7. Draws the charts (scripts/visualize.py)

------------------------------------------------------------
DIRECTORY CONTENTS
------------------------------------------------------------

README.txt          this file
analyze.sh          runs the whole workflow from the raw data
requirements.txt    Python packages for the charts (pip install -r requirements.txt)
report.pdf          final report

scripts/
  normalize.sh      fixes formats: line endings, dates, number format,
                    adds Year/Month (and Hour for hourly files)
  clean_quotes.sh   removes commas inside quoted values
  clean_aqi.sh      recalculates AQI and AQI_Bucket, flags outliers,
                    splits rows into good / caution / rejected
  clean_stations.sh cleans stations.csv (status, duplicates, missing fields)
  analysis.sh       answers the 3 research questions
  robustness.sh     tests two results: national trend with the same cities every
                    year, and lockdown change compared with a Jan-Feb baseline
  visualize.py      creates visualizations from the analysis (optional)
  inspect.sh        prints a quick summary of a CSV file
  test_*.sh         tests for each script (bash scripts/test_normalize.sh,
                    bash scripts/test_robustness.sh, ...)

docs/
  normalization.md  normalization decisions and evidence
  cleaning.md       cleaning decisions and evidence
  data_dictionary.md  what each column means

data/               (created by analyze.sh, not included in the submission)
  raw/              the instructor's CSV files go here
  normalized/       output of normalize.sh
  cleaned/          output of clean_aqi.sh and clean_stations.sh

figures/            the 9 charts made by visualize.py (PNG)

output/
  analysis.txt      all results in one file
  q1_*.csv          most polluted cities and stations per year
  q2_*.csv          national, city, and state averages per year
  q3_*.csv          lockdown change (Apr-May 2020 vs Apr-May 2019)
  q4_*.csv          national trend using only cities present in every year
  q5_*.csv          lockdown change compared with the Jan-Feb baseline

logs/
  errors.log        messages from every step of the last run

------------------------------------------------------------
RESEARCH QUESTIONS (approved by the professor)
------------------------------------------------------------

1. Which cities were the most polluted each year?
2. How does each city's average AQI compare with the national average?
3. How did pollution change during the 2020 lockdown?