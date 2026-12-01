# Data Warehouse: air traffic at Moroccan airports (ONDA)

Data warehouse project on SQL Server (SSIS for the ETL, SSAS for the cube, SSRS for the dashboard), with the data mining done in Python. The subject is the monthly traffic of Moroccan airports: passengers, aircraft movements and cargo.

Team: Bilal (tasks B1 to B6) and Oussama (tasks A1 to A6). Shared tasks C1 to C3. Deadline: 11 December 2026.

## What is in this repository

```
.
├── README.md
├── requirements.txt
├── build_clean_data.py        ETL script that builds everything in clean/
├── morocco_airports.csv       airport reference (OurAirports)
├── hcp_raw/                   HCP yearly data (raw)
├── onda_excel/                ONDA monthly reports (raw)
├── onda_pdf/                  ONDA press releases (raw, not used by the script)
├── clean/                     output: dimensions, facts, mining files, quality reports
├── sql/                       database, tables, loads, views and quality checks (01 to 08)
├── ssis/                      SSIS project (dimensions load)
├── ssas/                      SSAS Multidimensional project (cube ONDA_CUBE) and MDX queries
├── ssrs/                      SSRS reports (.rdl) of the dashboard
├── mining/                    Python: forecast (A5), clusters (B5), anomalies (B6), loaders, output/
├── docs/                      data map, ETL script, B3 to B6 notes, star schema diagram
├── report/img/                screenshots for the report
└── exploration/               scripts and reports used to inspect the raw files (B1)
```

## Start here

1. Read [docs/DATA_MAP.md](docs/DATA_MAP.md): the data, the files in `clean/`, the task each one is for, and what is still missing.
2. Open `clean/qc_report.txt` for the quality summary of the last run.
3. To rebuild the data:

```
pip install -r requirements.txt
python build_clean_data.py
```

## Star schema (constellation)

Three fact tables share the same dimensions, because the sources do not have the same grain (explained in `docs/DATA_MAP.md`, section 3).

| Table | Type | Grain |
|---|---|---|
| `fact_trafic_mensuel` | Fact | airport x month |
| `fact_trafic_par_type` | Fact | airport x month x traffic type |
| `fact_passagers_zone` | Fact | month x origin zone (x airport when available) |
| `dim_aeroport` | Dimension | airport (name, city, region) |
| `dim_temps` | Dimension | month (quarter, year, season) |
| `dim_type_trafic` | Dimension | national / international |
| `dim_zone_origine` | Dimension | Europe, Maghreb, Middle/Far East, Africa, Americas, other, domestic |

Mining results stored in the warehouse: `mining_forecast_reseau`, `mining_clusters_aeroports`, `mining_anomalies_mois`, `mining_annual_view`.

## Data status

- Monthly data from January 2019 to October 2026.
- 2020 and January to August 2021 have no monthly report: they are estimated and flagged `is_estimated = 1`. They are never used for forecasting or anomaly detection.
- National / international split and origin zone exist for 67 of the 94 months.
- Details and open decisions: `docs/DATA_MAP.md`, sections 6 and 7.

## Tasks

| Task | Who | Status |
|---|---|---|
| B1 Collect the data | Bilal | Done |
| B2 Clean and harmonise, airport reference table | Bilal | Done (`build_clean_data.py`, `dim_aeroport.csv`) |
| B3 ETL of the fact table with quality checks | Bilal | Done (`sql/06_*`, `sql/07_quality_checks.sql`, `docs/B3_FACT_LOAD.md`) |
| B4 SSAS cube | Bilal | Done (`docs/B4_SSAS_CUBE.md`) |
| B5 Clustering | Bilal | Done (`mining/b5_clustering_kmeans.py`, `docs/B5_CLUSTERING.md`) |
| B6 Abnormal periods | Bilal | Done (`mining/b6_anomalies.py`, `docs/B6_ANOMALIES.md`) |
| A1 Star schema diagram | Oussama | Done (`docs/schema_constellation.drawio`) |
| A2 Create database and tables | Oussama | Done (`sql/01_*`, `sql/02_*`) |
| A3 ETL of the dimensions | Oussama | Done (`ssis/ONDA_DW_ETL`) |
| A4 OLAP and MDX | Oussama | Done (`ssas/a4_queries.mdx`, `sql/04_olap_queries.sql`) |
| A5 Forecast | Oussama | Done (`mining/forecast_sarima.py`, SARIMA) |
| A6 Dashboard | Oussama | Done: 4 reports in `ssrs/ONDA_DW_Reports/ONDA_DW_Reports/` (dashboard, airports, clusters, anomalies) |
| C1 Read the project, install the tools | Both | Done |
| C2 Integrate and test | Both | Done (`sql/03*_`, `sql/05*_`, `sql/08_mining_checks.sql`) |
| C3 Report and presentation | Both | To do |

## Data sources

- ONDA statistics (monthly reports, Excel).
- HCP (yearly data).
- OurAirports (`morocco_airports.csv`).
