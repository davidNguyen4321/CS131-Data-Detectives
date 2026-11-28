# CS131-Data-Detectives
How has air quality in India changed over time?

DO NOT use "/data/raw/AirQualityOriginal". That dataset exists only for reference. Instead, use "/data/raw/AirQualityDirty".

To run the pipeline, run the following command while in the project root directory:

```bash
src/main/AirQualityFullRun.sh $(<src/main/config.txt)
```

To inspect a csv, run the following command while in the project root directory:

```bash
src/inspection/AirQualityInspect.sh INPUT.csv KeyField
```

For your convenience, the arguments for the pipeline have already been provided in config.txt. To change parameters, set each argument accordingly.

Data sourced from: https://www.kaggle.com/datasets/rohanrao/air-quality-data-in-india/data