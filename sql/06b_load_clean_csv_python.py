# -*- coding: utf-8 -*-
"""
B3 - 06b_load_clean_csv_python.py   (FALLBACK of 06_load_clean_csv.sql)

Use it only if BULK INSERT cannot read the CSV files (error "Access denied" or "Cannot bulk load").
Same result as the T-SQL script: loads 4 dimensions + 3 fact tables of clean/ into ONDA_DW, in one transaction.
An empty cell becomes NULL (never 0); the flags 0.0 / 1.0 become 0 / 1.

    pip install pyodbc pandas
    python sql/06b_load_clean_csv_python.py                       (server DESKTOP-9P4APPP\\SQLSERVER25)
    python sql/06b_load_clean_csv_python.py "OTHER\\INSTANCE"

Then run 07_quality_checks.sql (the row-count checks that compare with the CSV are skipped,
because this script does not create the staging tables; the row counts are printed here instead).
"""
import math
import sys
from pathlib import Path

import pandas as pd
import pyodbc

SERVER = sys.argv[1] if len(sys.argv) > 1 else r"DESKTOP-9P4APPP\SQLSERVER25"
CLEAN = Path(__file__).resolve().parents[1] / "clean"

BIT_COLS = ["is_aggregate", "code_is_internal", "in_onda_reports", "in_hcp", "include_in_clustering",
            "is_estimated", "flag_zero_passengers", "flag_split_mismatch", "flag_pax_from_split"]
INT_COLS = ["date_key", "months_observed_recent", "year", "quarter", "month_num"]


PLAN = [
    ("dim_aeroport", "dim_aeroport.csv",
     ["airport_code", "airport_name", "city", "is_aggregate", "region_code", "region_name", "airport_type", "latitude",
      "longitude", "csv_ident", "code_is_internal", "in_onda_reports", "in_hcp", "months_observed_recent",
      "avg_monthly_passengers_recent", "include_in_clustering"]),
    ("dim_temps", "dim_temps.csv",
     ["date_key", "date", "year", "quarter", "month_num", "month_name", "year_month", "season", "covid_phase"]),
    ("dim_type_trafic", "dim_type_trafic.csv", ["type_code", "type_label"]),
    ("dim_zone_origine", "dim_zone_origine.csv", ["zone_code", "zone_label", "zone_group"]),
    ("fact_trafic_mensuel", "fact_trafic_mensuel.csv",
     ["airport_code", "date_key", "passengers_total", "passengers_international", "passengers_national", "movements",
      "cargo_tonnes", "is_estimated", "estimation_method", "src_passengers", "src_movements", "src_cargo", "src_split",
      "flag_zero_passengers", "flag_split_mismatch", "flag_pax_from_split"]),
    ("fact_trafic_par_type", "fact_trafic_par_type.csv", ["airport_code", "date_key", "type_code", "passengers", "src_split"]),
    ("fact_passagers_zone", "fact_passagers_zone.csv",
     ["date_key", "zone_code", "airport_code", "scope", "passengers_international", "src_file"]),
]
DELETE_ORDER = ["fact_passagers_zone", "fact_trafic_par_type", "fact_trafic_mensuel",
                "dim_zone_origine", "dim_type_trafic", "dim_temps", "dim_aeroport"]


def prepare(csv_name, cols):
    """read one CSV and return the rows as python values (None for empty cells)"""
    df = pd.read_csv(CLEAN / csv_name, encoding="utf-8-sig", dtype=str, keep_default_na=False)
    df = df.apply(lambda s: s.str.strip())
    out = df[cols].copy()
    for c in cols:
        if c in BIT_COLS:
            out[c] = out[c].map(lambda v: 0 if v == "" or float(v) == 0 else 1)
        elif c in INT_COLS:
            out[c] = out[c].map(lambda v: None if v == "" else int(float(v)))
        elif out[c].str.fullmatch(r"-?\d+(\.\d+)?([eE][-+]?\d+)?").all() and c not in ("date",):
            out[c] = out[c].map(lambda v: None if v == "" else float(v))
        else:
            out[c] = out[c].map(lambda v: None if v == "" else v)

    for c in ("latitude", "longitude", "avg_monthly_passengers_recent", "passengers_total", "passengers_international",
              "passengers_national", "movements", "cargo_tonnes", "passengers", "passengers_international"):
        if c in out.columns:
            out[c] = out[c].map(lambda v: None if v in (None, "") else float(v))
    return [[(None if (isinstance(v, float) and math.isnan(v)) else v) for v in r]
            for r in out.itertuples(index=False, name=None)]


def connect():
    drivers = [d for d in pyodbc.drivers() if "SQL Server" in d]
    best = [d for d in drivers if "ODBC Driver 18" in d] or [d for d in drivers if "ODBC Driver 17" in d] or drivers
    if not best:
        raise SystemExit("No SQL Server ODBC driver found. Install 'ODBC Driver 18 for SQL Server'.")
    print("driver:", best[-1], "| server:", SERVER)
    return pyodbc.connect("DRIVER={%s};SERVER=%s;DATABASE=ONDA_DW;Trusted_Connection=yes;TrustServerCertificate=yes;"
                          % (best[-1], SERVER))


def main():
    data = {t: prepare(f, cols) for t, f, cols in PLAN}      # read everything first: a CSV problem stops here
    cn = connect()
    cur = cn.cursor()
    cur.fast_executemany = True
    try:
        for t in DELETE_ORDER:
            cur.execute("DELETE FROM dbo.%s" % t)
        for t, _, cols in PLAN:
            sql = "INSERT INTO dbo.%s (%s) VALUES (%s)" % (t, ",".join("[%s]" % c for c in cols), ",".join("?" * len(cols)))
            cur.executemany(sql, data[t])
            print("%-24s %5d rows" % (t, len(data[t])))
        cn.commit()
        print("\nCOMMIT done. Now run sql/07_quality_checks.sql in SSMS.")
    except Exception:
        cn.rollback()
        print("ROLLBACK: nothing was changed.")
        raise


if __name__ == "__main__":
    main()
