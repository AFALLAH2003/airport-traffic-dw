# -*- coding: utf-8 -*-
"""
B6 - Detection of abnormal months in the monthly passengers of Moroccan airports.

Input : clean/ts_reseau_mensuel.csv      (passengers of the whole network, one row per month)
        clean/fact_trafic_annuel.csv     (yearly totals, used for the 2020 crisis)
Output: mining/output/b6_anomalies_list.csv        the abnormal months (the deliverable)
        mining/output/b6_anomalies_all_months.csv  all analysed months with their scores
        mining/output/b6_annual_view.csv           yearly totals and growth
        mining/output/b6_monthly_series.png        chart 1: the series and the abnormal months
        mining/output/b6_deviation.png             chart 2: distance of each month from the normal level
        mining/output/b6_annual_view.png           chart 3: yearly view (the 2020 crisis)

Run from the project folder:   python mining/b6_anomalies.py
Six steps, marked in the code.
"""
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from sklearn.ensemble import IsolationForest

ROOT = Path(__file__).resolve().parents[1]
OUT = Path(__file__).resolve().parent / "output"
OUT.mkdir(exist_ok=True)

Z_LIMIT = 3.5
CONTAMINATION = 0.06
SEED = 42


ts = pd.read_csv(ROOT / "clean" / "ts_reseau_mensuel.csv", encoding="utf-8-sig")
ts["date"] = pd.to_datetime(ts["date_key"].astype(str) + "01", format="%Y%m%d")
ts = ts.set_index("date")



passengers = ts["passengers_network"].where(ts["status"] == "OBSERVED")
print("months in the file:", len(ts), "| real (observed) months analysed:", passengers.notna().sum())




normal = passengers["2023":"2025"]
share = normal / normal.groupby(normal.index.year).transform("mean")
season = share.groupby(share.index.month).mean()
season = season / season.mean()
adjusted = passengers / passengers.index.month.map(season).values
print("\nseasonal index (1 = average month):\n", season.round(2).to_dict())



level = adjusted.rolling(13, center=True, min_periods=5).median()
deviation = np.log(adjusted / level)

df = pd.DataFrame({"passengers": passengers, "seasonal_index": passengers.index.month.map(season).values,
                   "adjusted": adjusted, "normal_level": level, "deviation": deviation}).dropna(subset=["deviation"])
df["deviation_pct"] = (np.exp(df["deviation"]) - 1) * 100


# z = (value - average) / standard deviation.   |z| large = far from the others.
df["z_standard"] = (df["deviation"] - df["deviation"].mean()) / df["deviation"].std()
median = df["deviation"].median()
mad = (df["deviation"] - median).abs().median()
df["z_robust"] = 0.6745 * (df["deviation"] - median) / mad
df["flag_zscore"] = df["z_robust"].abs() > Z_LIMIT
print("\nstandard z-score |z| > 2 finds only:", list(df.index[df["z_standard"].abs() > 2].strftime("%Y-%m")))


change = np.log(adjusted).diff().reindex(df.index).fillna(0)
features = pd.DataFrame({"deviation": df["deviation"], "change": change})
forest = IsolationForest(n_estimators=300, contamination=CONTAMINATION, random_state=SEED).fit(features)
df["if_score"] = -forest.score_samples(features)
df["flag_forest"] = forest.predict(features) == -1


def verdict(row):
    if row["flag_zscore"] and row["flag_forest"]:
        return "BOTH methods"
    if row["flag_zscore"]:
        return "Z-score only"
    if row["flag_forest"]:
        return "Isolation Forest only"
    return ""

df["detected_by"] = df.apply(verdict, axis=1)
df["direction"] = np.where(df["deviation"] < 0, "below normal", "above normal")
df.insert(0, "date_key", df.index.strftime("%Y%m").astype(int))

cols = ["date_key", "passengers", "normal_level", "deviation_pct", "direction", "z_standard", "z_robust",
        "flag_zscore", "if_score", "flag_forest", "detected_by"]
df[cols].round(3).to_csv(OUT / "b6_anomalies_all_months.csv", index=False, encoding="utf-8-sig")
abnormal = df[df["detected_by"] != ""]
abnormal[cols].round(3).to_csv(OUT / "b6_anomalies_list.csv", index=False, encoding="utf-8-sig")
print("\nABNORMAL MONTHS:\n", abnormal[["passengers", "deviation_pct", "z_robust", "detected_by"]].round(1).to_string())

annual = pd.read_csv(ROOT / "clean" / "fact_trafic_annuel.csv", encoding="utf-8-sig")
hcp = annual.groupby("year")["pax_total"].sum()
onda = annual.groupby("year")["pax_total_onda_cumul_dec"].sum()
rows = []
for year in range(2019, 2026):
    if hcp.get(year, 0) > 0:
        rows.append((year, hcp[year], "HCP"))
    elif onda.get(year, 0) > 0:
        rows.append((year, onda[year], "ONDA (December cumulative)"))
yearly = pd.DataFrame(rows, columns=["year", "passengers", "source"])
yearly["growth_vs_previous_year_pct"] = (yearly["passengers"].pct_change() * 100).round(1)
yearly["vs_2019_pct"] = ((yearly["passengers"] / yearly["passengers"].iloc[0] - 1) * 100).round(1)
yearly.to_csv(OUT / "b6_annual_view.csv", index=False, encoding="utf-8-sig")
print("\nyearly view:\n", yearly.to_string(index=False))


fig, ax = plt.subplots(figsize=(12, 5))
estimated = ts["passengers_network"].where(ts["status"] == "ESTIMATED")
ax.plot(estimated.index, estimated / 1e6, color="lightgrey", linestyle="--", label="estimated months (not analysed)")
for start, end in [("2019-01", "2019-12"), ("2021-09", "2026-10")]:
    part = passengers[start:end]
    ax.plot(part.index, part / 1e6, color="#1f77b4", label="real months" if start == "2019-01" else None)
for kind, color, size in [("BOTH methods", "red", 110), ("Z-score only", "orange", 70), ("Isolation Forest only", "gold", 70)]:
    part = abnormal[abnormal["detected_by"] == kind]
    ax.scatter(part.index, part["passengers"] / 1e6, color=color, s=size, zorder=3, label="abnormal: " + kind)
offsets = {"2019-05": (0, -18), "2021-12": (12, -4), "2022-01": (12, -14), "2022-02": (-5, -18),
           "2022-03": (-48, 6), "2022-04": (10, -16), "2026-01": (-30, 8)}
for date, row in abnormal.iterrows():
    key = date.strftime("%Y-%m")
    ax.annotate(key, (date, row["passengers"] / 1e6), textcoords="offset points",
                xytext=offsets.get(key, (5, 8)), fontsize=8)
ax.set_ylabel("passengers per month (millions)")
ax.set_title("Monthly passengers of Moroccan airports and abnormal months")
ax.legend(fontsize=8, loc="upper left"); ax.grid(alpha=0.3)
plt.tight_layout(); plt.savefig(OUT / "b6_monthly_series.png", dpi=150); plt.close()


fig, ax = plt.subplots(figsize=(12, 4.5))
colors = df["detected_by"].map({"BOTH methods": "red", "Z-score only": "orange",
                                "Isolation Forest only": "gold", "": "#9ecae1"})
ax.bar(df.index, df["deviation_pct"], width=25, color=colors)
ax.axhline(0, color="black", linewidth=0.8)
ax.set_ylabel("distance from the normal level (%)")
ax.set_title("How far each real month is from the normal level (seasonality and trend removed)")
ax.grid(alpha=0.3, axis="y")
plt.tight_layout(); plt.savefig(OUT / "b6_deviation.png", dpi=150); plt.close()


fig, ax = plt.subplots(figsize=(8, 4.5))
bar_colors = ["red" if y == 2020 else "#1f77b4" for y in yearly["year"]]
ax.bar(yearly["year"].astype(str), yearly["passengers"] / 1e6, color=bar_colors)
for i, r in yearly.iterrows():
    label = "" if pd.isna(r["growth_vs_previous_year_pct"]) else "%+.0f%%" % r["growth_vs_previous_year_pct"]
    ax.text(i, r["passengers"] / 1e6 + 0.5, label, ha="center", fontsize=9)
ax.set_ylabel("passengers per year (millions)")
ax.set_title("Yearly passengers (growth against the previous year)")
ax.grid(alpha=0.3, axis="y")
plt.tight_layout(); plt.savefig(OUT / "b6_annual_view.png", dpi=150); plt.close()
print("\nfiles written in", OUT)
