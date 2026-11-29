# B3: loading the fact tables and quality checks

Task B3 of the brief: ETL of the fact table with quality checks (row counts, null values). This document says how the data of `clean/` is loaded into the warehouse `ONDA_DW` and how it is checked.

## 1. Method

The brief allows SSIS or T-SQL for this task. The dimensions are loaded by the SSIS package of Oussama (`ssis/ONDA_DW_ETL/Load_Dimensions.dtsx`). For the fact tables I used T-SQL, because the quality checks are written in SQL and the whole load runs in one transaction.

The load is in two steps:

1. `sql/06_load_clean_csv.sql` reads each CSV into a staging table (schema `stg`, all columns as text), then converts the text to the real types and inserts it in the tables created by `02_create_tables.sql`.
2. `sql/07_quality_checks.sql` runs the checks and writes the result in the table `dbo.etl_quality_log`.

The script can also load the four dimensions (`@load_dims = 1`), so the load can be done even without the SSIS package. A Python version of the same load, `sql/06b_load_clean_csv_python.py`, exists for the case where SQL Server cannot read the CSV files.

## 2. Order of the work

1. `01_create_database.sql` (or a plain `CREATE DATABASE ONDA_DW`) and `02_create_tables.sql`
2. `06_load_clean_csv.sql`: dimensions, then the three fact tables
3. `07_quality_checks.sql`

Re-running 06 is safe: it empties the tables first, inside one transaction. If anything fails, nothing is changed.

## 3. Conversion rules

- An empty cell in the CSV becomes `NULL`. It is never replaced by 0. This is the rule of the whole project.
- Flags (`is_estimated`, `flag_*`, `is_aggregate`...) are written as `0.0` / `1.0` in some rows of the CSV. They are converted to the type `BIT`.
- Numbers go through `TRY_CONVERT`. A text that cannot be converted would silently become NULL, so the quality checks compare the number of non-empty cells in the CSV with the number of non-NULL cells in the table.
- `fact_trafic_mensuel.csv` has two columns that are not in the table (`year`, `month`): they are already in `dim_temps` through `date_key`.
- `fact_trafic_annuel.csv` is not loaded (kept out of the cube, see `DATA_MAP.md`).

## 4. Quality checks

| Check | Expected |
|---|---|
| Rows of each CSV = rows of each table (7 tables) | equal |
| Non-empty cells of the CSV = non-NULL cells of the table (5 measures) | equal |
| No NULL key in `fact_trafic_mensuel` | 0 |
| No orphan key in `fact_trafic_par_type` and `fact_passagers_zone` | 0 |
| `scope = RESEAU` has no airport, `scope = AEROPORT` has one | 0 exceptions |
| Months of `dim_temps` without any fact row | 0 |
| `flag_zero_passengers` = rows with 0 passengers (observed) | equal |
| Estimated rows only in 2020 and 2021, all with an `estimation_method` | 0 exceptions |
| No negative measure | 0 |
| Sum of passengers per year (observed months) = figure of `qc_report.txt` (2019, 2022 to 2025) | equal |
| Rows where national + international differs from the total by more than 0.5% | information |
| Number of NULL cells per measure | information |

## 5. Figures of the current load

- `fact_trafic_mensuel`: 1,804 rows (1,468 observed + 336 estimated, 22 airports, 94 months).
- Dimensions: 22 airports, 94 months, 2 traffic types, 8 zones.
- NULL cells in `fact_trafic_mensuel`: passengers 2, movements 1, international passengers 732, national passengers 487, cargo 811.
- Zero passengers: 22 rows (small airports), flagged in `flag_zero_passengers`.

The NULL cells of cargo and of international passengers are mostly small airports. In the ONDA reports an empty cell probably means "none", but the files do not say it, so we keep NULL. The decision is open (see `DATA_MAP.md`, section 7).

## 6. If something goes wrong

| Message | Cause and fix |
|---|---|
| `Cannot bulk load because the file ... could not be opened. Operating system error code 5 (Access is denied)` | The SQL Server service account cannot read the folder. Give it read access (command below), or use `06b_load_clean_csv_python.py`. |
| `File not found or not readable by SQL Server` | `@clean` is wrong (it must end with `\`), or the same permission problem. |
| `Bulk load data conversion error` or a message about the row terminator | The files must have Windows line ends (CRLF), which is what `build_clean_data.py` writes on Windows. Files saved with LF only need `ROWTERMINATOR = '0x0a'` in the BULK INSERT options. |
| `String or binary data would be truncated` | A text is longer than its column. The message gives the row. |
| `The INSERT statement conflicted with the FOREIGN KEY constraint` | A dimension is empty or not loaded. Load the dimensions first (`@load_dims = 1`). |

Permission command (PowerShell as administrator):

```
icacls 'D:\Data_Warhouse_Project\clean' /grant 'NT SERVICE\MSSQL$SQLSERVER25:(OI)(CI)R'
```
