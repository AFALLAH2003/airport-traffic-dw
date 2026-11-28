import math
from pathlib import Path
import pandas as pd
import pyodbc

ROOT = Path(__file__).resolve().parents[1]
df = pd.read_csv(ROOT / "mining" / "output" / "forecast_reseau.csv", encoding="utf-8-sig")
drv = [d for d in pyodbc.drivers() if "SQL Server" in d][-1]
cn = pyodbc.connect("DRIVER={%s};SERVER=localhost;DATABASE=ONDA_DW;Trusted_Connection=yes;"
                    "TrustServerCertificate=yes;" % drv)
cur = cn.cursor()
cur.execute("DELETE FROM dbo.mining_forecast_reseau")
for r in df.itertuples(index=False):
    v = [None if (isinstance(x, float) and math.isnan(x)) else x for x in r]
    cur.execute("INSERT INTO dbo.mining_forecast_reseau VALUES (?,?,?,?,?,?,?,?,?)",
                int(v[0]), int(v[1]), int(v[2]), v[3], v[4], v[5], v[6], v[7], v[8])
cn.commit()
print("rows loaded:", cur.execute("SELECT COUNT(*) FROM dbo.mining_forecast_reseau").fetchone()[0])