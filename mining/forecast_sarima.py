# -*- coding: utf-8 -*-
"""
A5 - Forecast of monthly network passengers with SARIMA (statsmodels).
Input : clean/ts_reseau_mensuel.csv  (column passengers_network, status OBSERVED only)
Output: mining/output/forecast_reseau.csv, mining/output/sarima_model_selection.csv,
        report/img/a5_forecast.png, report/img/a5_holdout.png
Training starts in 2022-03 (2020 to Aug 2021 are estimated, Dec 2021 to Feb 2022 = border reopening).
Light on purpose: 16 small models on ~56 points.
"""
import itertools
import warnings
from pathlib import Path

import numpy as np
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from statsmodels.tsa.statespace.sarimax import SARIMAX
from statsmodels.stats.diagnostic import acorr_ljungbox

warnings.filterwarnings("ignore")

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "clean" / "ts_reseau_mensuel.csv"
OUT = ROOT / "mining" / "output"
IMG = ROOT / "report" / "img"
OUT.mkdir(parents=True, exist_ok=True)
IMG.mkdir(parents=True, exist_ok=True)

TRAIN_START = 202203   # first month used for training
HOLDOUT = 12           # months kept for testing
HORIZON = 14           # Nov 2026 -> Dec 2027
SEASON = 12


def mape(a, f):
    a, f = np.asarray(a, float), np.asarray(f, float)
    return float(np.mean(np.abs(a - f) / a) * 100)


def fit(y, order, seas):
    m = SARIMAX(y, order=order, seasonal_order=seas + (SEASON,),
                enforce_stationarity=False, enforce_invertibility=False)
    return m.fit(disp=False, maxiter=200)


# ---------------------------------------------------------------- data
df = pd.read_csv(SRC, encoding="utf-8-sig")
df = df[(df["status"] == "OBSERVED") & (df["date_key"] >= TRAIN_START)].copy()
df["date"] = pd.to_datetime(df["date_key"].astype(str), format="%Y%m")
s = df.set_index("date")["passengers_network"].astype(float).asfreq("MS")
assert s.notna().all(), "gap in the series: %s" % s[s.isna()].index.tolist()
print("series: %s -> %s  (%d months)" % (s.index[0].strftime("%Y-%m"), s.index[-1].strftime("%Y-%m"), len(s)))

y = np.log(s)
y_tr, y_te = y.iloc[:-HOLDOUT], y.iloc[-HOLDOUT:]
s_te = s.iloc[-HOLDOUT:]

# ---------------------------------------------------------------- model selection (train only)
rows, best = [], None
for p, q, P, Q in itertools.product((0, 1), repeat=4):
    order, seas = (p, 1, q), (P, 1, Q)
    try:
        res = fit(y_tr, order, seas)
        pred = np.exp(res.get_forecast(HOLDOUT).predicted_mean.values)
        row = dict(order=str(order), seasonal=str(seas + (SEASON,)), aic=res.aic, holdout_mape=mape(s_te, pred))
        rows.append(row)
        if best is None or res.aic < best[0]:
            best = (res.aic, order, seas, res, pred)
    except Exception as e:
        print("skip", order, seas, e)

sel = pd.DataFrame(rows).sort_values("aic").reset_index(drop=True)
sel.to_csv(OUT / "sarima_model_selection.csv", index=False, encoding="utf-8-sig")
print("\nmodels ranked by AIC (train only):")
print(sel.round(2).to_string())

aic, order, seas, res_tr, pred_te = best
naive = s.shift(SEASON).iloc[-HOLDOUT:]            # same month last year
m_model, m_naive = mape(s_te, pred_te), mape(s_te, naive)
lb = acorr_ljungbox(res_tr.resid.iloc[SEASON + 1:], lags=[12], return_df=True)["lb_pvalue"].iloc[0]
print("\nCHOSEN: SARIMA%s x %s%s | AIC %.1f" % (order, seas, (SEASON,), aic))
print("holdout MAPE  SARIMA: %.2f %%   seasonal naive: %.2f %%" % (m_model, m_naive))
print("Ljung-Box p-value on residuals (lag 12): %.3f  (> 0.05 = no leftover autocorrelation)" % lb)

# ---------------------------------------------------------------- final fit on all data + forecast
res_all = fit(y, order, seas)
fc = res_all.get_forecast(HORIZON).summary_frame(alpha=0.05)
fc_idx = pd.date_range(s.index[-1] + pd.offsets.MonthBegin(1), periods=HORIZON, freq="MS")
fc.index = fc_idx
fc_val = np.exp(fc[["mean", "mean_ci_lower", "mean_ci_upper"]])

# ---------------------------------------------------------------- CSV for SQL Server (C2) / SSRS
def block(idx, actual, f, lo, hi, kind):
    return pd.DataFrame({
        "date_key": [int(d.strftime("%Y%m")) for d in idx],
        "year": idx.year, "month": idx.month, "kind": kind,
        "passengers_actual": actual, "passengers_forecast": np.round(f, 0),
        "lower_95": lo, "upper_95": hi})

ci_te = res_tr.get_forecast(HOLDOUT).summary_frame(alpha=0.05)
out = pd.concat([
    block(s_te.index, s_te.values, pred_te, np.round(np.exp(ci_te["mean_ci_lower"].values), 0),
          np.round(np.exp(ci_te["mean_ci_upper"].values), 0), "HOLDOUT"),
    block(fc_idx, np.nan, fc_val["mean"].values, np.round(fc_val["mean_ci_lower"].values, 0),
          np.round(fc_val["mean_ci_upper"].values, 0), "FORECAST"),
], ignore_index=True)
out["model"] = "SARIMA%s%s%s" % (order, seas, (SEASON,))
out.to_csv(OUT / "forecast_reseau.csv", index=False, encoding="utf-8-sig")
print("\nforecast (passengers):")
print(out[out.kind == "FORECAST"][["date_key", "passengers_forecast", "lower_95", "upper_95"]].to_string(index=False))

# ---------------------------------------------------------------- charts
fig, ax = plt.subplots(figsize=(11, 4.8))
ax.plot(s.index, s / 1e6, color="black", lw=1.6, label="Observed")
ax.plot(s_te.index, pred_te / 1e6, color="tab:blue", ls="--", lw=1.4, label="Holdout prediction")
ax.plot(fc_idx, fc_val["mean"] / 1e6, color="tab:red", lw=1.8, label="Forecast")
ax.fill_between(fc_idx, fc_val["mean_ci_lower"] / 1e6, fc_val["mean_ci_upper"] / 1e6,
                color="tab:red", alpha=0.18, label="95% interval")
ax.axvline(s.index[-1], color="grey", ls=":", lw=1)
ax.set_title("Monthly network passengers: SARIMA forecast to Dec 2027")
ax.set_ylabel("Passengers (millions)"); ax.grid(alpha=0.3); ax.legend(loc="upper left")
fig.tight_layout(); fig.savefig(IMG / "a5_forecast.png", dpi=150); plt.close(fig)

fig, ax = plt.subplots(figsize=(11, 4.4))
ax.plot(s_te.index, s_te / 1e6, color="black", marker="o", label="Actual")
ax.plot(s_te.index, pred_te / 1e6, color="tab:blue", marker="s", ls="--",
        label="SARIMA (MAPE %.1f%%)" % m_model)
ax.plot(s_te.index, naive / 1e6, color="tab:orange", marker="^", ls=":",
        label="Seasonal naive (MAPE %.1f%%)" % m_naive)
ax.set_title("Holdout test: last 12 months")
ax.set_ylabel("Passengers (millions)"); ax.grid(alpha=0.3); ax.legend()
fig.tight_layout(); fig.savefig(IMG / "a5_holdout.png", dpi=150); plt.close(fig)
print("\nDONE -> mining/output/ and report/img/")