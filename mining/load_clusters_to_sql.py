import math
from pathlib import Path
import pandas as pd
import pyodbc

ROOT = Path(__file__).resolve().parents[1]
df = pd.read_csv(ROOT / "mining" / "output" / "b5_clusters_aeroports.csv", encoding="utf-8-sig")

COLS = ["airport_code", "airport_name", "region_name", "cluster_id", "cluster_name", "months_used",
        "avg_monthly_passengers", "avg_monthly_movements", "avg_monthly_cargo_t", "share_international",
        "seasonality_summer_index", "pax_per_movement", "recovery_2025_vs_2019", "growth_2025_vs_2024",
        "data_note"]


def clean(v, col):
    if v is None or (isinstance(v, float) and math.isnan(v)):
        return None                                   # empty = NULL, never 0
    if col in ("cluster_id", "months_used"):
        return int(v)
    if col == "data_note":
        v = str(v).strip().rstrip(";").strip()
        return v or None
    if isinstance(v, str):
        return v.strip()
    return float(v)


drv = [d for d in pyodbc.drivers() if "SQL Server" in d][-1]
cn = pyodbc.connect("DRIVER={%s};SERVER=localhost;DATABASE=ONDA_DW;Trusted_Connection=yes;"
                    "TrustServerCertificate=yes;" % drv)
cur = cn.cursor()
try:
    cur.execute("DELETE FROM dbo.mining_clusters_aeroports")
    sql = "INSERT INTO dbo.mining_clusters_aeroports (%s) VALUES (%s)" % (",".join(COLS), ",".join("?" * len(COLS)))
    for r in df[COLS].itertuples(index=False):
        cur.execute(sql, *[clean(v, c) for v, c in zip(r, COLS)])
    cn.commit()
except Exception:
    cn.rollback()
    raise

n, nc = cur.execute("SELECT COUNT(*), COUNT(cluster_id) FROM dbo.mining_clusters_aeroports").fetchone()
print("rows loaded:", n, "| clustered:", nc, "| CSV rows:", len(df), "| CSV clustered:", int(df.cluster_id.notna().sum()))
