/* =====================================================================
   C2 / A6 - 03c_create_anomalies_table.sql
   Results of Bilal's anomaly detection (B6):
     mining/output/b6_anomalies_all_months.csv -> dbo.mining_anomalies_mois (74 real months)
     mining/output/b6_annual_view.csv          -> dbo.mining_annual_view    (7 years)
   detected_by is NULL for normal months (empty in the CSV, never ''). Re-runnable.
   The 20 estimated months (2020 to Aug 2021) are NOT in the first table on purpose.
   ===================================================================== */
USE ONDA_DW;
GO
IF OBJECT_ID('dbo.mining_anomalies_mois') IS NOT NULL DROP TABLE dbo.mining_anomalies_mois;
IF OBJECT_ID('dbo.mining_annual_view')    IS NOT NULL DROP TABLE dbo.mining_annual_view;
GO
CREATE TABLE dbo.mining_anomalies_mois (
    date_key       INT            NOT NULL,
    passengers     DECIMAL(14,0)  NOT NULL,
    normal_level   DECIMAL(14,1)  NOT NULL,
    deviation_pct  DECIMAL(8,3)   NOT NULL,
    direction      NVARCHAR(15)   NOT NULL,      -- below normal / above normal
    z_standard     DECIMAL(8,3)   NOT NULL,
    z_robust       DECIMAL(8,3)   NOT NULL,
    flag_zscore    BIT            NOT NULL,
    if_score       DECIMAL(6,3)   NOT NULL,
    flag_forest    BIT            NOT NULL,
    detected_by    NVARCHAR(30)   NULL,          -- BOTH methods / Z-score only / Isolation Forest only / NULL
    CONSTRAINT pk_mining_anomalies PRIMARY KEY CLUSTERED (date_key),
    CONSTRAINT fk_ma_temps FOREIGN KEY (date_key) REFERENCES dbo.dim_temps (date_key)
);

CREATE TABLE dbo.mining_annual_view (
    [year]                       SMALLINT      NOT NULL,
    passengers                   DECIMAL(14,0) NOT NULL,
    [source]                     NVARCHAR(40)  NOT NULL,   -- HCP / ONDA (December cumulative)
    growth_vs_previous_year_pct  DECIMAL(7,1)  NULL,
    vs_2019_pct                  DECIMAL(7,1)  NULL,
    CONSTRAINT pk_mining_annual PRIMARY KEY CLUSTERED ([year])
);
GO
