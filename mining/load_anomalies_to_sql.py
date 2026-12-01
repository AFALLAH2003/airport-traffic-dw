import math
from pathlib import Path
import pandas as pd
import pyodbc

ROOT = Path(__file__).resolve().parents[1]
OUTD = ROOT / "mining" / "output"

PLANS = [
    ("mining_anomalies_mois", "b6_anomalies_all_months.csv",
     ["date_key", "passengers", "normal_level", "deviation_pct", "direction", "z_standard", "z_robust",
      "flag_zscore", "if_score", "flag_forest", "detected_by"]),
    ("mining_annual_view", "b6_annual_view.csv",
     ["year", "passengers", "source", "growth_vs_previous_year_pct", "vs_2019_pct"]),
]
INT_COLS = ("date_key", "year")
BIT_COLS = ("flag_zscore", "flag_forest")


def clean(v, col):
    if v is None or (isinstance(v, float) and math.isnan(v)):
        return None                                   # empty = NULL, never 0
    if col in INT_COLS:
        return int(v)
    if col in BIT_COLS:
        return 1 if str(v).strip().lower() in ("true", "1", "1.0") else 0
    if isinstance(v, str):
        return v.strip() or None
    return float(v)


drv = [d for d in pyodbc.drivers() if "SQL Server" in d][-1]
cn = pyodbc.connect("DRIVER={%s};SERVER=localhost;DATABASE=ONDA_DW;Trusted_Connection=yes;"
                    "TrustServerCertificate=yes;" % drv)
cur = cn.cursor()
try:
    for table, csv, cols in PLANS:
        df = pd.read_csv(OUTD / csv, encoding="utf-8-sig")
        cur.execute("DELETE FROM dbo.%s" % table)
        sql = "INSERT INTO dbo.%s (%s) VALUES (%s)" % (
            table, ",".join("[%s]" % c for c in cols), ",".join("?" * len(cols)))
        for r in df[cols].itertuples(index=False):
            cur.execute(sql, *[clean(v, c) for v, c in zip(r, cols)])
        print("%-24s CSV rows: %d" % (table, len(df)))
    cn.commit()
except Exception:
    cn.rollback()
    raise

n, nz, nf, nb = cur.execute(
    "SELECT COUNT(*), SUM(CAST(flag_zscore AS INT)), SUM(CAST(flag_forest AS INT)), "
    "SUM(CASE WHEN detected_by = 'BOTH methods' THEN 1 ELSE 0 END) FROM dbo.mining_anomalies_mois").fetchone()
print("mining_anomalies_mois rows:", n, "| z-score:", nz, "| forest:", nf, "| both:", nb)
print("mining_annual_view rows:", cur.execute("SELECT COUNT(*) FROM dbo.mining_annual_view").fetchone()[0])
