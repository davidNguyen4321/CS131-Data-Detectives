import argparse
import pandas as pd
import seaborn as sns
import matplotlib.pyplot as plt
from pathlib import Path
from datetime import datetime
import hashlib
import sys

# The 9 CSV files made by analysis.sh that this script reads.
INPUT_FILES = [
    "q1_most_polluted_cities.csv",
    "q1_most_polluted_stations.csv",
    "q2_city_vs_national.csv",
    "q2_city_vs_national_pivot.csv",
    "q2_national_average.csv",
    "q2_state_average.csv",
    "q3_lockdown_change_by_city.csv",
    "q3_lockdown_change_by_pollutant.csv",
    "q3_lockdown_change_by_state.csv",
]

def sha256_of(path):
    # Same checksum that sha256sum (Linux) and shasum -a 256 (macOS) print in the other scripts.
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()

def parse_args():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "input_dir",
        nargs="?",
        default="./output",
    )
    parser.add_argument(
        "output_dir",
        nargs="?",
        default="./figures",
    )
    return parser.parse_args()

def main():
    args = parse_args()
    in_dir = Path(args.input_dir)
    out_dir = Path(args.output_dir)

    print(f"Visualize: started {datetime.now()}", file=sys.stderr)

    # Log each input's checksum to stderr, like the other steps, so analyze.sh puts it in logs/errors.log.
    for name in INPUT_FILES:
        path = in_dir / name
        if path.is_file():
            print(f"visualize: input sha256 {sha256_of(path)} {name}", file=sys.stderr)

    try:
        df_q1_cities = pd.read_csv(in_dir / "q1_most_polluted_cities.csv")
        df_q1_stations = pd.read_csv(in_dir / "q1_most_polluted_stations.csv")
        df_q2_cities = pd.read_csv(in_dir / "q2_city_vs_national.csv")
        df_q2_cities_pivot = pd.read_csv(in_dir / "q2_city_vs_national_pivot.csv").set_index('City')
        df_q2_nation = pd.read_csv(in_dir / "q2_national_average.csv")
        df_q2_states = pd.read_csv(in_dir / "q2_state_average.csv")
        df_q3_cities = pd.read_csv(in_dir / "q3_lockdown_change_by_city.csv")
        df_q3_pollutant = pd.read_csv(in_dir / "q3_lockdown_change_by_pollutant.csv")
        df_q3_states = pd.read_csv(in_dir / "q3_lockdown_change_by_state.csv")
    except FileNotFoundError as ex:
        print(f"{ex}. (Run the analysis stage first)")
        return
    
    out_dir.mkdir(parents=True, exist_ok=True)
    
    visualize_q1_cities(df_q1_cities, out_dir)
    visualize_q1_stations(df_q1_stations, out_dir)
    visualize_q2_cities(df_q2_cities, out_dir)
    visualize_q2_cities_pivot(df_q2_cities_pivot, out_dir)
    visualize_q2_nation(df_q2_nation, out_dir)
    visualize_q2_states(df_q2_states, out_dir)
    visualize_q3_cities(df_q3_cities, out_dir)
    visualize_q3_pollutant(df_q3_pollutant, out_dir)
    visualize_q3_states(df_q3_states, out_dir)

    print(f"Visualize: wrote 9 files in {out_dir}", file=sys.stderr)
    print(f"Visualize: finished {datetime.now()}", file=sys.stderr)

def visualize_q1_cities(df_q1_cities, out_dir):
    fig, ax = plt.subplots(figsize=(12, 6))

    sns.barplot(
        data=df_q1_cities,
        x="Year",
        y="AvgAQI",
        hue="Rank",
        palette="colorblind",
        legend=False,
        ax=ax,
    )

    for rank, container in enumerate(ax.containers, start=1):
        sub = df_q1_cities[df_q1_cities["Rank"] == rank].set_index("Year")
        labels = [f"{city}" if pd.notna(city) else "" for city in sub["City"]]
        
        ax.bar_label(
            container,
            labels=labels,
            rotation=90,
            padding=3,
            fontsize=8,
        )

    ax.margins(y=0.18)

    plt.xlabel("Year")
    plt.ylabel("Average AQI")
    plt.title("Most Polluted Cities By Year")
    plt.tight_layout()
    plt.savefig(out_dir / "q1_most_polluted_cities_bar.png")

def visualize_q1_stations(df_q1_stations, out_dir):
    fig, ax = plt.subplots(figsize=(12, 6))

    sns.barplot(
        data=df_q1_stations,
        x="Year",
        y="AvgAQI",
        hue="Rank",
        palette="colorblind",
        legend=False,
        ax=ax,
    )

    for rank, container in enumerate(ax.containers, start=1):
        sub = df_q1_stations[df_q1_stations["Rank"] == rank].set_index("Year")
        labels = [f"{sid}" if pd.notna(sid) else "" for sid in sub["StationId"]]
        
        ax.bar_label(
            container,
            labels=labels,
            rotation=90,
            padding=3,
            fontsize=8,
        )

    ax.margins(y=0.18)

    plt.xlabel("Year")
    plt.ylabel("Average AQI")
    plt.title("Most Polluted Stations By Year")
    plt.tight_layout()
    plt.savefig(out_dir / "q1_most_polluted_stations_bar.png")

def visualize_q2_cities(df_q2_cities, out_dir):
    def plot_national_average(data, **kwargs):
        national_average = data["NationalAvgAQI"].iloc[0]
        plt.axvline(national_average, color="red", linestyle="--", linewidth=2)
        plt.text(
            national_average + 5,
            plt.ylim()[1] * 0.85,
            f"National Average: {national_average:.1f}",
            color="red",
            fontweight="bold",
        )

    g = sns.FacetGrid(df_q2_cities, col="Year", col_wrap=3, height=4, palette="colorblind",)
    g.map_dataframe(sns.histplot, x="CityAvgAQI")
    g.map_dataframe(plot_national_average)
    plt.title("Average AQI Distribution by Year and City")
    plt.savefig(out_dir / "q2_city_vs_national_histogram.png")

def visualize_q2_cities_pivot(df_q2_cities_pivot, out_dir):
    fig, ax = plt.subplots(figsize=(10, 10))

    sns.heatmap(df_q2_cities_pivot, annot=True, cmap="coolwarm", ax=ax)
    plt.title("Difference from the National Average AQI by Year and City")
    plt.xlabel("Year")
    plt.ylabel("City")
    plt.savefig(out_dir / "q2_city_vs_national_pivot_heatmap.png")

def visualize_q2_nation(df_q2_nation, out_dir):
    fig, ax = plt.subplots(figsize=(6, 6))

    sns.lineplot(df_q2_nation, x="Year", y="NationalAvgAQI", ax=ax)
    ax.set_title("National Average By Year")
    ax.set_xlabel("Year")
    ax.set_ylabel("Average AQI")
    ax.set_ylim(0, None)
    plt.savefig(out_dir / "q2_national_average_line.png")

def visualize_q2_states(df_q2_states, out_dir):
    fig, ax = plt.subplots(figsize=(7, 7))

    sns.boxplot(df_q2_states, x="Year", y="AvgAQI", ax=ax)

    plt.title("Distribution of the Average AQI in States by Year")
    plt.xlabel("Year")
    plt.ylabel("Average AQI")
    plt.savefig(out_dir / "q2_state_average_box.png")

def visualize_q3_cities(df_q3_cities, out_dir):
    fig, ax = plt.subplots(figsize=(7, 7))

    sns.barplot(df_q3_cities, x="PercentChange", y="City", ax=ax)

    plt.title("Change in AQI From the Pandemic by City")
    plt.xlabel("Percent Change (%)")
    plt.ylabel("City")
    plt.savefig(out_dir / "q3_lockdown_change_by_city_bar.png")

def visualize_q3_pollutant(df_q3_pollutant, out_dir):
    fig, ax = plt.subplots(figsize=(7, 7))

    sns.barplot(df_q3_pollutant, x="PercentChange", y="Pollutant", ax=ax)

    plt.title("Change in AQI From the Pandemic by Pollutant")
    plt.xlabel("Percent Change (%)")
    plt.ylabel("Pollutant")
    plt.savefig(out_dir / "q3_lockdown_change_by_pollutant_bar.png")

def visualize_q3_states(df_q3_states, out_dir):
    fig, ax = plt.subplots(figsize=(7, 7))

    sns.barplot(df_q3_states, x="PercentChange", y="State", ax=ax)

    plt.title("Change in AQI From the Pandemic by State")
    plt.xlabel("Percent Change (%)")
    plt.ylabel("State")
    plt.savefig(out_dir / "q3_lockdown_change_by_state_bar.png")

if __name__ == "__main__":
    main()