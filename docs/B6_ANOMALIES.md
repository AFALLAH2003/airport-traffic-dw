# B6: abnormal periods in the passenger traffic

Task B6 of the brief: detect abnormal periods such as the 2020 crisis (Python, Z-score and Isolation Forest). Deliverable: the list of abnormal months.

Script: `mining/b6_anomalies.py`. Results: `mining/output/`.

## 1. Data and an important limit

Input: `clean/ts_reseau_mensuel.csv` (passengers of the whole network, one row per month, 2019-01 to 2026-10) and `clean/fact_trafic_annuel.csv`.

The 2020 crisis cannot be detected month by month. There is no monthly report for 2020 and for January to August 2021 (see `DATA_MAP.md`), so these 20 months are estimated by spreading the yearly total with the 2019 shape. They only repeat the 2019 pattern and contain no information about the real crisis. If we searched for anomalies in them, we would find nothing, or an invented result.

So the monthly analysis uses only the **74 real months**: 2019 (12 months), September to December 2021 (4 months) and January 2022 to October 2026 (58 months). The 20 estimated months are left empty, and the gap stays visible in the charts. The 2020 crisis is shown at yearly level (section 6).

## 2. Method in five steps

1. **Remove the seasonality.** Summer is always higher than winter, which is normal and not an anomaly. For each calendar month we compute a seasonal index with the three complete normal years 2023, 2024 and 2025 (August = 1.19, February = 0.86, an average month = 1). Each month is divided by its index.
2. **Remove the trend.** The traffic grows over the years. Each month is compared with the normal level around it, which is the median of the 13 months around it (the median is not moved by a few extreme months). The distance is `deviation = log(value / normal level)`; the result is also given in percent (`deviation_pct`).
3. **Method 1, Z-score.** `z = (value - average) / standard deviation` tells how many standard deviations a month is from the others. A first test with the standard Z-score finds only 2 months (December 2021 and January 2022), because these two extreme months inflate the standard deviation and hide the others. So we use the robust version (modified Z-score), with the median instead of the average and the median absolute deviation (MAD) instead of the standard deviation. A month is abnormal when |z| is above 3.5, the usual limit for this score.
4. **Method 2, Isolation Forest.** This algorithm isolates the strange points: the easier a month is to separate from the others, the more abnormal it is. It receives two numbers per month: the deviation from the normal level and the change since the previous month. We set `contamination = 0.06`, which means we expect about 6% abnormal months (about 4 or 5 out of 74). This value is a choice, not a measure.
5. **Combine.** A month found by both methods is the most reliable. A month found by only one method is a candidate.

## 3. Result

| Month | Passengers | Distance from the normal level | Detected by |
|---|---|---|---|
| 2019-05 | 1,631,138 | -26% | both methods |
| 2021-12 | 209,931 | -84% | both methods |
| 2022-01 | 126,703 | -89% | both methods |
| 2022-02 | 798,996 | -33% | both methods |
| 2022-03 | 1,457,049 | +15% | both methods |
| 2022-04 | 1,405,692 | -13% | Z-score only |
| 2026-01 | 3,133,378 | +15% | Z-score only |

The Isolation Forest finds 5 months, all of them also found by the Z-score. The Z-score finds 7.

## 4. Reading of the results

- **December 2021, January 2022 and February 2022 are the real crisis.** Traffic falls by 84% and 89% compared with the normal level, then starts to recover in February. This matches the closing of the borders at the end of 2021. The reopening date, 7 February 2022, can be seen in the ONDA files themselves: the reports of that period only cover "7 to 28 February 2022". The closing at the end of November 2021 comes from public news, not from our data.
- **March and April 2022 are not independent anomalies.** They come just after the reopening, when the traffic climbs very fast: the normal level (median of 13 months) cannot follow such a quick change, so March looks 15% above it and April 13% below it. The most careful reading is that they belong to the same recovery period.
- **May 2019 is 26% below the normal level.** One possible reason is Ramadan, which in 2019 was from 6 May to 4 June and lowers travel. This explanation is a hypothesis, we did not test it with data. Ramadan also moves about 11 days earlier every year, so it is not removed by our seasonal index, and it may produce small deviations in other years.
- **January 2026 is 15% above the normal level** and is detected only by the Z-score, just above the limit (z = 3.7). We have no explanation for it. It is a weak candidate, not a confirmed anomaly.

The most reliable result: the 4 months found by both methods, December 2021 to February 2022 and May 2019, with March 2022 as the end of the recovery.

## 5. Robustness

The result depends on two choices. With `contamination` 0.04 the Isolation Forest finds only the 3 months of the crisis (December 2021, January and February 2022). With 0.08 it adds April 2022 (and still not January 2026). The 3 crisis months are found in all cases, and the other months depend on the limit chosen.

## 6. The 2020 crisis at yearly level

| Year | Passengers | Growth against the previous year | Against 2019 | Source |
|---|---|---|---|---|
| 2019 | 25,025,476 | | | HCP |
| 2020 | 7,146,214 | **-71%** | **-71%** | HCP |
| 2021 | 9,916,949 | +39% | -60% | HCP |
| 2022 | 20,599,173 | +108% | -18% | ONDA (December cumulative) |
| 2023 | 27,091,248 | +32% | +8% | ONDA |
| 2024 | 32,710,023 | +21% | +31% | ONDA |
| 2025 | 36,359,003 | +11% | +45% | ONDA |

2020 is the abnormal year: no other year falls, and the fall of 71% is far larger than any growth. The traffic goes back above the level of 2019 only in 2023. This is the evidence we have for 2020, since the monthly data does not exist.

## 7. Limits

- Only 74 real months, with a long gap between 2019 and September 2021.
- The seasonal index uses 2023 to 2025 and is applied to 2019 and 2021, assuming that the seasonal shape did not change.
- The normal level is not reliable during a very fast change (March and April 2022).
- The network total is used. An analysis by airport would find the anomalies of small airports (closed periods), but they have little data.
- The anomaly list says which months are abnormal, but not why. The explanations of section 4 come from outside our data.

## 8. Files

| File | Content |
|---|---|
| `mining/output/b6_anomalies_list.csv` | the abnormal months (the deliverable) |
| `mining/output/b6_anomalies_all_months.csv` | the 74 analysed months with deviation, z-scores, Isolation Forest score and result |
| `mining/output/b6_annual_view.csv` | yearly totals, growth, source |
| `mining/output/b6_monthly_series.png` | the series with the abnormal months |
| `mining/output/b6_deviation.png` | distance of each month from the normal level |
| `mining/output/b6_annual_view.png` | yearly view (2020 in red) |

To run it again: `python mining/b6_anomalies.py` (needs `scikit-learn` and `matplotlib`). The limits are at the top of the script: `Z_LIMIT = 3.5` and `CONTAMINATION = 0.06`.
