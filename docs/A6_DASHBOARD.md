# A6: SSRS dashboard

Task A6 of the brief: a dashboard that summarises the results (airport traffic, growth, forecasts, anomalies). Tool: SSRS (Report Builder / SSDT).

Project: `ssrs/ONDA_DW_Reports/ONDA_DW_Reports.sln`, reports in `ssrs/ONDA_DW_Reports/ONDA_DW_Reports/`. Four reports (`.rdl`), all reading from the database `ONDA_DW` through one shared data source (`ONDA_DW`). Every report reads **views** (`sql/05_reporting_views.sql`, `05b_*`, `05c_*`), not the tables, so the rules below are written once in SQL.

## 1. Reports

| Report | Content | Views used |
|---|---|---|
| `A6_Dashboard.rdl` | network level: chart and table of yearly passengers and growth (2022 to 2025), chart of the monthly passengers with the SARIMA forecast | `vw_rpt_annual`, `vw_rpt_monthly` |
| `A6_Airports.rdl` | airports: table (passengers, months observed and growth per airport and year), top 10 airports by passengers, international passengers by origin zone | `vw_rpt_airport_year`, `vw_rpt_zone`, a top-10 query |
| `A6_Clusters.rdl` | the 5 K-Means clusters: scatter chart (size against international share), profile of each cluster, table of the 22 airports | `vw_rpt_clusters`, `vw_rpt_cluster_profile` |
| `A6_Anomalies.rdl` | abnormal months: monthly series with the abnormal months marked, table of the 7 abnormal months, yearly view with 2020 in red | `vw_rpt_anomalies_monthly`, `vw_rpt_anomalies_list`, `vw_rpt_annual_crisis` |

## 2. Rules applied in the views

- **Only observed months** in the analyses of the reports (`is_estimated = 0`). The 20 estimated months (2020 to August 2021) are never shown as data. In the anomalies report they appear as a gap.
- **Full years 2022 to 2025** for the yearly views. 2026 has 10 months, so it is not compared with a full year (the year-to-date comparison January to October is in the MDX / SQL queries of A4).
- **Growth per airport** is computed only when both years have 12 observed months (`vw_rpt_airport_year`). Otherwise it is empty, not a misleading number.
- **The aggregate line `OTH`** ("Autres" of ONDA) is left out of the airport views.
- **Empty is not zero.** An unknown value stays empty in the charts and tables.
- **Zones:** only the network level (`scope = RESEAU`), so the network total and the airport detail are never added together.

## 3. Points to read with care

- **Béni Mellal** shows +93% in the airport ranking query of A4 (Q2): only 7 months are observed in 2024 against 12 in 2025, so the two years are not comparable. The view of the dashboard leaves this growth empty.
- **Benslimane** has 16 passengers in 2025: its large negative growth (-76%, -87.5%) is not meaningful. **Tan-Tan** has -33% in the first ten months of 2026 against 2025, on small numbers.
- **Seasons:** "Hiver" is January + February + December of the same calendar year (not December of the previous year). Winter 2022 is low because of the border closing in January 2022.
- **Growth of 2023** (+31%) is partly the recovery after the reopening of the borders, not only a trend.
- **Zone data for 2022** lack January, February and September (no source), so the zone totals of 2022 are lower than the real traffic.
- **The clusters** are a classification of 19 airports (silhouette 0.40): one airport changing group changes the result. Tan-Tan and Zagora have no international share (0 used).

## 4. How to open and test

- No Report Server is available. The deliverable is the `.rdl` files plus Visual Studio preview screenshots (`report/img/a6_*.png`).
- Open `ssrs/ONDA_DW_Reports/ONDA_DW_Reports.sln` in Visual Studio 2022 (SSDT, Reporting Services). The shared data source `ONDA_DW.rds` points to `localhost`, Windows authentication, database `ONDA_DW`: each person sets their own server name and does not commit that change.
- Order of the SQL objects (SSMS): `sql/03_create_mining_tables.sql`, `03b_*`, `03c_*`, the three loaders in `mining/`, then `sql/05_reporting_views.sql`, `05b_*`, `05c_*`. The checks `sql/08_mining_checks.sql` must show 0 FAIL.
- Then open each report and click Preview.

## 5. Checks done

`sql/08_mining_checks.sql` (task C2): 36 checks on the forecast, clusters, anomalies and annual view: 35 OK, 1 information (clustered airports without international share), 0 FAIL. It includes cross-checks of the passengers of the mining tables with `fact_trafic_mensuel`.
