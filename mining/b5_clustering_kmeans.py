
"""
B5 - Clustering of the airports with K-Means.

Input : clean/features_aeroports_kmeans.csv        (one row per airport, built by build_clean_data.py)
Output: mining/output/b5_clusters_aeroports.csv    (the cluster of each airport)
        mining/output/b5_cluster_profiles.csv      (average of each cluster)
        mining/output/b5_choice_of_k.png           (chart 1: how k was chosen)
        mining/output/b5_clusters_map.png          (chart 2: the airports and their cluster)
        mining/output/b5_cluster_profiles.png      (chart 3: what makes each cluster different)

Run from the project folder:   python mining/b5_clustering_kmeans.py
The script follows 6 steps. Each step is marked in the code.
"""
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from sklearn.cluster import KMeans
from sklearn.metrics import silhouette_score
from sklearn.preprocessing import StandardScaler

ROOT = Path(__file__).resolve().parents[1]
OUT = Path(__file__).resolve().parent / "output"
OUT.mkdir(exist_ok=True)

K = 5
SEED = 42

df = pd.read_csv(ROOT / "clean" / "features_aeroports_kmeans.csv", encoding="utf-8-sig")
print("airports in the file:", len(df))


data = df[df["include_in_clustering"] == 1].copy().reset_index(drop=True)
print("airports used for the clustering:", len(data))

data["log_passengers"] = np.log10(data["avg_monthly_passengers"])
data["log_cargo"] = np.log10(data["avg_monthly_cargo_t"].fillna(0) + 1)


data["share_international_used"] = data["share_international"].fillna(0)

FEATURES = ["log_passengers",
            "share_international_used",
            "seasonality_summer_index",
            "pax_per_movement",
            "log_cargo"]


X = StandardScaler().fit_transform(data[FEATURES])

rows = []
for k in range(2, 7):
    km = KMeans(n_clusters=k, n_init=50, random_state=SEED).fit(X)
    rows.append({"k": k, "inertia": km.inertia_, "silhouette": silhouette_score(X, km.labels_)})
choice = pd.DataFrame(rows)
print("\nchoice of k:\n", choice.round(3).to_string(index=False))

fig, ax = plt.subplots(1, 2, figsize=(10, 4))
ax[0].plot(choice["k"], choice["inertia"], marker="o", color="#1f77b4")
ax[0].set_title("Inertia (lower = tighter clusters)")
ax[0].set_xlabel("number of clusters k"); ax[0].set_ylabel("inertia")
ax[1].plot(choice["k"], choice["silhouette"], marker="o", color="#2ca02c")
ax[1].axvline(K, color="grey", linestyle="--"); ax[1].text(K + 0.05, choice["silhouette"].min(), "chosen k = %d" % K)
ax[1].set_title("Silhouette (higher = better separated)")
ax[1].set_xlabel("number of clusters k"); ax[1].set_ylabel("silhouette")
plt.tight_layout(); plt.savefig(OUT / "b5_choice_of_k.png", dpi=150); plt.close()


km = KMeans(n_clusters=K, n_init=50, random_state=SEED).fit(X)
data["raw_cluster"] = km.labels_


order = data.groupby("raw_cluster")["avg_monthly_passengers"].mean().sort_values(ascending=False).index
data["cluster_id"] = data["raw_cluster"].map({old: new + 1 for new, old in enumerate(order)})


profile = data.groupby("cluster_id").agg(
    n_airports=("airport_code", "count"),
    airports=("airport_code", lambda s: " ".join(s)),
    avg_monthly_passengers=("avg_monthly_passengers", "mean"),
    share_international=("share_international_used", "mean"),
    seasonality_summer_index=("seasonality_summer_index", "mean"),
    pax_per_movement=("pax_per_movement", "mean"),
    avg_monthly_cargo_t=("avg_monthly_cargo_t", "mean"),
)

def name_clusters(p):
    """simple rules on the average of each cluster"""
    names = {}
    names[p["avg_monthly_passengers"].idxmax()] = "Major international airports"
    left = [c for c in p.index if c not in names]
    small = p.loc[left, "pax_per_movement"].idxmin()
    names[small] = "Very small domestic airports"
    left = [c for c in left if c != small]
    seasonal = p.loc[left, "seasonality_summer_index"].idxmax()
    names[seasonal] = "Seasonal summer airports"
    left = [c for c in left if c != seasonal]
    if len(left) == 2:
        intl = p.loc[left, "share_international"].idxmax()
        names[intl] = "Small international airports"
        names[[c for c in left if c != intl][0]] = "Regional domestic airports"
    for c in p.index:
        names.setdefault(c, "Cluster %d" % c)
    return names

names = name_clusters(profile)
profile.insert(0, "cluster_name", [names[c] for c in profile.index])
data["cluster_name"] = data["cluster_id"].map(names)
print("\nclusters:\n", profile.round(2).to_string())


data["data_note"] = ""
data.loc[data["share_international"].isna(), "data_note"] += "share_international missing, 0 used; "
data.loc[data["months_used"] < 40, "data_note"] += "only %s months of data; "
data["data_note"] = [n % m if "%s" in n else n for n, m in zip(data["data_note"], data["months_used"])]

result_cols = ["airport_code", "airport_name", "region_name", "cluster_id", "cluster_name", "months_used",
               "avg_monthly_passengers", "avg_monthly_movements", "avg_monthly_cargo_t", "share_international",
               "seasonality_summer_index", "pax_per_movement", "recovery_2025_vs_2019", "growth_2025_vs_2024", "data_note"]
clustered = data[result_cols].sort_values(["cluster_id", "avg_monthly_passengers"], ascending=[True, False])


left_out = df[df["include_in_clustering"] == 0].copy()
left_out["cluster_id"] = np.nan
left_out["cluster_name"] = "Not clustered (too little data)"
left_out["data_note"] = "less than 24 recent months or less than 1000 passengers per month"
result = pd.concat([clustered, left_out[result_cols]], ignore_index=True)
result.to_csv(OUT / "b5_clusters_aeroports.csv", index=False, encoding="utf-8-sig")
profile.reset_index().to_csv(OUT / "b5_cluster_profiles.csv", index=False, encoding="utf-8-sig")

colors = plt.get_cmap("tab10")

LABEL_OFFSET = {"RBA": (5, -12), "EUN": (-26, 5), "VIL": (5, -12), "TTA": (5, -12), "OZG": (-26, 5)}   # avoid overlapping labels
fig, ax = plt.subplots(figsize=(9, 6))
for cid, g in data.groupby("cluster_id"):
    known = g["share_international"].notna()
    ax.scatter(g.loc[known, "avg_monthly_passengers"], g.loc[known, "share_international_used"], s=90,
               color=colors(cid - 1), label="%d - %s" % (cid, names[cid]), edgecolor="white")
    ax.scatter(g.loc[~known, "avg_monthly_passengers"], g.loc[~known, "share_international_used"], s=90,
               facecolors="none", edgecolors=colors(cid - 1), linewidths=2)
    for _, r in g.iterrows():
        ax.annotate(r["airport_code"], (r["avg_monthly_passengers"], r["share_international_used"]),
                    textcoords="offset points", xytext=LABEL_OFFSET.get(r["airport_code"], (5, 5)), fontsize=8)
ax.set_xscale("log")
ax.set_xlabel("average monthly passengers (log scale)")
ax.set_ylabel("share of international passengers")
ax.set_title("Moroccan airports grouped by traffic profile (K-Means, k = %d)" % K)
ax.text(0.01, 0.99, "empty circle = international share unknown (set to 0)", transform=ax.transAxes,
        va="top", fontsize=8, color="grey")
ax.legend(fontsize=8, loc="lower right"); ax.grid(alpha=0.3)
plt.tight_layout(); plt.savefig(OUT / "b5_clusters_map.png", dpi=150); plt.close()


z = pd.DataFrame(X, columns=FEATURES); z["cluster_id"] = data["cluster_id"]
zp = z.groupby("cluster_id").mean()
labels = ["size (log passengers)", "international share", "summer peak", "passengers per flight", "cargo (log)"]
fig, ax = plt.subplots(figsize=(9, 4.5))
im = ax.imshow(zp.values, cmap="RdBu_r", vmin=-2, vmax=2, aspect="auto")
ax.set_xticks(range(len(labels))); ax.set_xticklabels(labels, rotation=20, ha="right")
ax.set_yticks(range(len(zp))); ax.set_yticklabels(["%d - %s" % (c, names[c]) for c in zp.index])
for i in range(zp.shape[0]):
    for j in range(zp.shape[1]):
        ax.text(j, i, "%.1f" % zp.values[i, j], ha="center", va="center", fontsize=9,
                color="white" if abs(zp.values[i, j]) > 1.5 else "black")
ax.set_title("Cluster profiles (red = above the average of all airports, blue = below)")
plt.colorbar(im, ax=ax, fraction=0.03); plt.tight_layout()
plt.savefig(OUT / "b5_cluster_profiles.png", dpi=150); plt.close()

print("\nfiles written in", OUT)
