# A5: forecast of the monthly traffic (SARIMA)

Task A5 of the brief: forecast the monthly traffic with a time series model (Python). Deliverable: the forecast for the coming months.

Script: `mining/forecast_sarima.py`. Loader: `mining/load_forecast_to_sql.py`. Table: `dbo.mining_forecast_reseau` (`sql/03_create_mining_tables.sql`). Results: `mining/output/forecast_reseau.csv`, `mining/output/sarima_model_selection.csv`, charts in `report/img/` (`a5_forecast.png`, `a5_holdout.png`).

## 1. Data

Input: `clean/ts_reseau_mensuel.csv`, column `passengers_network`, observed months only.

Training starts in **March 2022** and ends in October 2026: 56 months, no gap (the script stops if a month is missing). The months before are not used:
- 2020 to August 2021 are estimated (the 2019 shape spread over a yearly total), so they contain no information about the real traffic.
- December 2021 to February 2022 are the border closing and reopening, a break that a seasonal model would read as a seasonal effect.

Prophet was not used: SARIMA is enough for one monthly series and is lighter to run.

## 2. Method

1. **Log transform.** The model works on `log(passengers)`, so the seasonal swings grow with the traffic level (multiplicative seasonality). The forecast is transformed back with `exp`, so the 95% interval is not symmetric.
2. **Differencing.** One regular difference (`d = 1`, removes the trend) and one seasonal difference (`D = 1`, season = 12 months).
3. **Model selection.** A grid of the 16 models with `p, q, P, Q` in {0, 1}, fitted on the training part only (the first 44 months). The model with the lowest AIC is kept.
4. **Holdout test.** The last 12 months (November 2025 to October 2026) are kept aside. The chosen model predicts them from the training part, and the error is compared with a seasonal naive forecast (same month of the previous year).
5. **Final forecast.** The chosen model is fitted again on all 56 months and predicts 14 months, November 2026 to December 2027.

## 3. Result

Chosen model: **SARIMA(1,1,0)(0,1,0)12**, AIC -74.1.

| Model | AIC | MAPE on the holdout |
|---|---|---|
| **SARIMA(1,1,0)(0,1,0)12 (chosen)** | **-74.1** | **2.98%** |
| Seasonal naive (same month last year) | | 8.51% |

- The model is about three times more accurate than the seasonal naive forecast on the holdout. The 12 actual values all fall inside the 95% interval.
- The four best models by AIC all have no seasonal AR/MA term. Models with seasonal terms have a worse AIC (-45 to -56) and a worse holdout error (4 to 12%): with 44 training points, the seasonal parameters are poorly estimated.
- The second model by AIC, (0,1,0)(0,1,0)12, has 3.14% on the holdout. The difference with the chosen model is small. The choice was made on the AIC, not on the holdout, so the holdout stays an independent test.

Forecast (passengers, whole network):

| Period | Forecast | 95% interval |
|---|---|---|
| Nov 2026 | 3,247,278 | 2,876,542 to 3,665,796 |
| Dec 2026 | 3,478,719 | 3,022,448 to 4,003,870 |
| Aug 2027 (summer peak) | 4,129,198 | 3,114,872 to 5,473,830 |
| Dec 2027 | 3,822,825 | 2,557,011 to 5,715,262 |

Yearly totals implied by the forecast:
- 2026: about 39.6 million (32.9 million observed from January to October, plus the two forecast months). That is +9.0% against 2025 (36.4 million).
- 2027: about 43.6 million, +9.9% against the 2026 estimate.

## 4. Limits

- **The interval widens with the horizon.** The width is about +/-11% around November 2026 and goes from -33% to +50% around December 2027. After about 6 months the forecast is an indication of the level and the season, not a precise figure.
- **Only 56 training months and 4 full years of seasonality.** Two of those years (2022, 2023) are partly a recovery after the reopening of the borders, which pulls the trend upwards.
- **The model repeats the recent trend and seasonality.** It knows nothing about events (airline capacity, holidays that move such as Ramadan, new routes). Ramadan moves about 11 days earlier each year, so it can create deviations of a few percent in some months.
- **Network level only.** There is no forecast per airport: the small airports have too few observed months.
- Residual check: the Ljung-Box test at lag 12 gives p = 0.714 (above 0.05), so there is no autocorrelation left in the residuals of the chosen model.

## 5. Files and use in the dashboard

| File | Content |
|---|---|
| `mining/output/forecast_reseau.csv` | 26 rows: 12 `HOLDOUT` (actual, prediction, interval) and 14 `FORECAST` |
| `mining/output/sarima_model_selection.csv` | the 16 models with AIC and holdout MAPE |
| `dbo.mining_forecast_reseau` | the same 26 rows in the warehouse (key `date_key` + `kind`) |
| `dbo.vw_rpt_monthly` | observed months from March 2022 plus the forecast, used by the SSRS dashboard |

To run it again: `python mining/forecast_sarima.py`, then `python mining/load_forecast_to_sql.py` (needs `statsmodels`, `matplotlib`, `pyodbc`).
