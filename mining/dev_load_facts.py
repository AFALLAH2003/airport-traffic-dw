# -*- coding: utf-8 -*-
"""Dev-only load of the 3 fact tables from clean/ into the LOCAL ONDA_DW.
Bilal's SSIS package is the official load (B3). Re-runnable: it empties the facts first."""
import math
from pathlib import Path
import pandas as pd
import pyodbc

ROOT = Path(__file__).resolve().parents[1]
CLEAN = ROOT / "clean"
drv = [d for d in pyodbc.drivers() if "SQL Server" in d][-1]
cn = pyodbc.connect("DRIVER={%s};SERVER=localhost;DATABASE=ONDA_DW;Trusted_Connection=yes;"
                    "TrustServerCertificate=yes;" % drv)
cur = cn.cursor()
cur.fast_executemany = True

def clean(v):
    return None if (isinstance(v, float) and math.isnan(v)) else v

def load(table, csv, cols, conv=None):
    df = pd.read_csv(CLEAN / csv, encoding="utf-8-sig")
    for c in ("is_estimated", "flag_zero_passengers", "flag_split_mismatch", "flag_pax_from_split"):
        if c in df.columns:
            df[c] = df[c].fillna(0).astype(int)
    rows = []
    for r in df[cols].itertuples(index=False):
        rows.append([clean(x.item() if hasattr(x, "item") else x) for x in r])
    sql = "INSERT INTO dbo.%s (%s) VALUES (%s)" % (table, ",".join(cols), ",".join("?" * len(cols)))
    cur.executemany(sql, rows)
    cn.commit()
    print("%-24s %d rows" % (table, len(rows)))

# empty facts (dimensions stay as loaded by SSIS)
for t in ("fact_passagers_zone", "fact_trafic_par_type", "fact_trafic_mensuel"):
    cur.execute("DELETE FROM dbo.%s" % t)
cn.commit()

load("fact_trafic_mensuel", "fact_trafic_mensuel.csv",
     ["airport_code", "date_key", "passengers_total", "passengers_international", "passengers_national",
      "movements", "cargo_tonnes", "is_estimated", "estimation_method", "src_passengers", "src_movements",
      "src_cargo", "src_split", "flag_zero_passengers", "flag_split_mismatch", "flag_pax_from_split"])
load("fact_trafic_par_type", "fact_trafic_par_type.csv",
     ["airport_code", "date_key", "type_code", "passengers", "src_split"])
load("fact_passagers_zone", "fact_passagers_zone.csv",
     ["date_key", "zone_code", "airport_code", "scope", "passengers_international", "src_file"])

print("\nchecks:")
for q in ("SELECT COUNT(*) FROM dbo.fact_trafic_mensuel",
          "SELECT SUM(passengers_total) FROM dbo.fact_trafic_mensuel WHERE date_key BETWEEN 202501 AND 202512 AND is_estimated=0 AND airport_code<>'OTH'"):
    print(q[:70], "->", cur.execute(q).fetchone()[0])