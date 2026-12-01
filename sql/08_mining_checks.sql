/* =====================================================================
   C2 - 08_mining_checks.sql
   Checks of the data mining results loaded in ONDA_DW:
     mining_forecast_reseau (A5, 26 rows), mining_clusters_aeroports (B5, 22 rows),
     mining_anomalies_mois (B6, 74 rows), mining_annual_view (B6, 7 rows).
   Same log table as 07_quality_checks.sql (dbo.etl_quality_log): status OK / FAIL / INFO.
   Expected values come from the CSV files in mining/output/ and from the docs B5 / B6.
   Run it after the three load scripts (load_forecast_to_sql.py, load_clusters_to_sql.py,
   load_anomalies_to_sql.py). Re-runnable: each run adds its own block (run_time).
   ===================================================================== */
USE ONDA_DW;
GO
IF OBJECT_ID('dbo.etl_quality_log') IS NULL
    CREATE TABLE dbo.etl_quality_log (
        log_id      INT IDENTITY(1,1) PRIMARY KEY,
        run_time    DATETIME2(0)   NOT NULL,
        table_name  NVARCHAR(60)   NOT NULL,
        check_name  NVARCHAR(100)  NOT NULL,
        expected    DECIMAL(18,2)  NULL,
        actual      DECIMAL(18,2)  NULL,
        status      NVARCHAR(10)   NOT NULL,      -- OK / FAIL / INFO
        comment     NVARCHAR(300)  NULL
    );
GO
DECLARE @t DATETIME2(0) = SYSDATETIME();

CREATE TABLE #c (table_name NVARCHAR(60), check_name NVARCHAR(100), expected DECIMAL(18,2) NULL,
                 actual DECIMAL(18,2), comment NVARCHAR(300) NULL);

-- ------------------------------------------------------------------ A5 forecast
INSERT #c VALUES
('mining_forecast_reseau', 'C2 row count (CSV = 26)', 26, (SELECT COUNT(*) FROM dbo.mining_forecast_reseau), NULL),
('mining_forecast_reseau', 'C2 HOLDOUT rows', 12, (SELECT COUNT(*) FROM dbo.mining_forecast_reseau WHERE kind = 'HOLDOUT'), 'Nov 2025 to Oct 2026'),
('mining_forecast_reseau', 'C2 FORECAST rows', 14, (SELECT COUNT(*) FROM dbo.mining_forecast_reseau WHERE kind = 'FORECAST'), 'Nov 2026 to Dec 2027'),
('mining_forecast_reseau', 'C2 last forecast month', 202712, (SELECT MAX(date_key) FROM dbo.mining_forecast_reseau), NULL),
('mining_forecast_reseau', 'C2 HOLDOUT months not in dim_temps', 0,
    (SELECT COUNT(*) FROM dbo.mining_forecast_reseau f WHERE f.kind = 'HOLDOUT'
       AND NOT EXISTS (SELECT 1 FROM dbo.dim_temps t WHERE t.date_key = f.date_key)), 'FORECAST months are after dim_temps, so not checked'),
('mining_forecast_reseau', 'C2 forecast outside its 95% interval', 0,
    (SELECT COUNT(*) FROM dbo.mining_forecast_reseau WHERE passengers_forecast < lower_95 OR passengers_forecast > upper_95), NULL),
('mining_forecast_reseau', 'C2 HOLDOUT rows without actual value', 0,
    (SELECT COUNT(*) FROM dbo.mining_forecast_reseau WHERE kind = 'HOLDOUT' AND passengers_actual IS NULL), NULL),
('mining_forecast_reseau', 'C2 FORECAST rows with an actual value', 0,
    (SELECT COUNT(*) FROM dbo.mining_forecast_reseau WHERE kind = 'FORECAST' AND passengers_actual IS NOT NULL), NULL),
('mining_forecast_reseau', 'C2 HOLDOUT actual <> fact table (> 0.05%)', 0,
    (SELECT COUNT(*) FROM dbo.mining_forecast_reseau m
       JOIN (SELECT date_key, SUM(passengers_total) AS p FROM dbo.fact_trafic_mensuel WHERE is_estimated = 0 GROUP BY date_key) f
         ON f.date_key = m.date_key
      WHERE m.kind = 'HOLDOUT' AND ABS(m.passengers_actual - f.p) > 0.0005 * f.p), 'cross-check with the warehouse'),
('mining_forecast_reseau', 'C2 distinct models', 1, (SELECT COUNT(DISTINCT model) FROM dbo.mining_forecast_reseau), 'SARIMA(1,1,0)(0,1,0)(12)');

-- ------------------------------------------------------------------ B5 clusters
INSERT #c VALUES
('mining_clusters_aeroports', 'C2 row count (CSV = 22)', 22, (SELECT COUNT(*) FROM dbo.mining_clusters_aeroports), NULL),
('mining_clusters_aeroports', 'C2 clustered airports', 19, (SELECT COUNT(cluster_id) FROM dbo.mining_clusters_aeroports), NULL),
('mining_clusters_aeroports', 'C2 not clustered (cluster_id NULL)', 3, (SELECT COUNT(*) FROM dbo.mining_clusters_aeroports WHERE cluster_id IS NULL), 'Bouarfa, Es-Smara, Benslimane'),
('mining_clusters_aeroports', 'C2 distinct clusters', 5, (SELECT COUNT(DISTINCT cluster_id) FROM dbo.mining_clusters_aeroports), 'k = 5'),
('mining_clusters_aeroports', 'C2 size of cluster 1', 6, (SELECT COUNT(*) FROM dbo.mining_clusters_aeroports WHERE cluster_id = 1), 'Major international'),
('mining_clusters_aeroports', 'C2 size of cluster 2', 3, (SELECT COUNT(*) FROM dbo.mining_clusters_aeroports WHERE cluster_id = 2), 'Seasonal summer'),
('mining_clusters_aeroports', 'C2 size of cluster 3', 3, (SELECT COUNT(*) FROM dbo.mining_clusters_aeroports WHERE cluster_id = 3), 'Regional domestic'),
('mining_clusters_aeroports', 'C2 size of cluster 4', 4, (SELECT COUNT(*) FROM dbo.mining_clusters_aeroports WHERE cluster_id = 4), 'Small international'),
('mining_clusters_aeroports', 'C2 size of cluster 5', 3, (SELECT COUNT(*) FROM dbo.mining_clusters_aeroports WHERE cluster_id = 5), 'Very small domestic'),
('mining_clusters_aeroports', 'C2 cluster_id disagrees with dim_aeroport.include_in_clustering', 0,
    (SELECT COUNT(*) FROM dbo.mining_clusters_aeroports c JOIN dbo.dim_aeroport a ON a.airport_code = c.airport_code
      WHERE CASE WHEN c.cluster_id IS NOT NULL THEN 1 ELSE 0 END <> a.include_in_clustering), NULL),
('mining_clusters_aeroports', 'C2 clustered airports without share_international', NULL,
    (SELECT COUNT(*) FROM dbo.mining_clusters_aeroports WHERE cluster_id IS NOT NULL AND share_international IS NULL), 'Tan-Tan, Zagora: 0 used in K-Means');

-- ------------------------------------------------------------------ B6 anomalies
INSERT #c VALUES
('mining_anomalies_mois', 'C2 row count (CSV = 74)', 74, (SELECT COUNT(*) FROM dbo.mining_anomalies_mois), 'real months only'),
('mining_anomalies_mois', 'C2 flagged by Z-score', 7, (SELECT COUNT(*) FROM dbo.mining_anomalies_mois WHERE flag_zscore = 1), NULL),
('mining_anomalies_mois', 'C2 flagged by Isolation Forest', 5, (SELECT COUNT(*) FROM dbo.mining_anomalies_mois WHERE flag_forest = 1), NULL),
('mining_anomalies_mois', 'C2 flagged by both methods', 5, (SELECT COUNT(*) FROM dbo.mining_anomalies_mois WHERE detected_by = 'BOTH methods'), NULL),
('mining_anomalies_mois', 'C2 abnormal months (detected_by not NULL)', 7, (SELECT COUNT(detected_by) FROM dbo.mining_anomalies_mois), NULL),
('mining_anomalies_mois', 'C2 detected_by inconsistent with the two flags', 0,
    (SELECT COUNT(*) FROM dbo.mining_anomalies_mois
      WHERE ISNULL(detected_by, '') <> CASE WHEN flag_zscore = 1 AND flag_forest = 1 THEN 'BOTH methods'
                                            WHEN flag_zscore = 1 THEN 'Z-score only'
                                            WHEN flag_forest = 1 THEN 'Isolation Forest only' ELSE '' END), NULL),
('mining_anomalies_mois', 'C2 rows in the estimated period (2020-01 to 2021-08)', 0,
    (SELECT COUNT(*) FROM dbo.mining_anomalies_mois WHERE date_key BETWEEN 202001 AND 202108), 'estimated months must never be analysed'),
('mining_anomalies_mois', 'C2 rows on a month that has estimated facts', 0,
    (SELECT COUNT(*) FROM dbo.mining_anomalies_mois a
      WHERE EXISTS (SELECT 1 FROM dbo.fact_trafic_mensuel f WHERE f.date_key = a.date_key AND f.is_estimated = 1)), NULL),
('mining_anomalies_mois', 'C2 real months of dim_temps without a row', 0,
    (SELECT COUNT(*) FROM dbo.dim_temps t
      WHERE t.date_key NOT BETWEEN 202001 AND 202108
        AND NOT EXISTS (SELECT 1 FROM dbo.mining_anomalies_mois a WHERE a.date_key = t.date_key)), NULL),
('mining_anomalies_mois', 'C2 passengers <> fact table (> 0.05%)', 0,
    (SELECT COUNT(*) FROM dbo.mining_anomalies_mois a
       JOIN (SELECT date_key, SUM(passengers_total) AS p FROM dbo.fact_trafic_mensuel WHERE is_estimated = 0 GROUP BY date_key) f
         ON f.date_key = a.date_key
      WHERE ABS(a.passengers - f.p) > 0.0005 * f.p), 'Dec 2024 differs by 0.02% (known, qc_total_vs_sum)'),
('mining_anomalies_mois', 'C2 forest flag without Z-score flag', 0,
    (SELECT COUNT(*) FROM dbo.mining_anomalies_mois WHERE flag_forest = 1 AND flag_zscore = 0), 'doc B6: all forest months are also Z-score months');

-- ------------------------------------------------------------------ B6 annual view
INSERT #c VALUES
('mining_annual_view', 'C2 row count (CSV = 7)', 7, (SELECT COUNT(*) FROM dbo.mining_annual_view), '2019 to 2025'),
('mining_annual_view', 'C2 passengers 2020 (HCP)', 7146214, (SELECT passengers FROM dbo.mining_annual_view WHERE [year] = 2020), NULL),
('mining_annual_view', 'C2 growth 2020 vs 2019 (%)', -71.4, (SELECT growth_vs_previous_year_pct FROM dbo.mining_annual_view WHERE [year] = 2020), 'the crisis year'),
('mining_annual_view', 'C2 years with a negative growth', 1, (SELECT COUNT(*) FROM dbo.mining_annual_view WHERE growth_vs_previous_year_pct < 0), 'only 2020');

INSERT dbo.etl_quality_log (run_time, table_name, check_name, expected, actual, status, comment)
SELECT @t, table_name, check_name, expected, actual,
       CASE WHEN expected IS NULL THEN 'INFO' WHEN expected = actual THEN 'OK' ELSE 'FAIL' END, comment
FROM #c;
DROP TABLE #c;

SELECT table_name, check_name, expected, actual, status, comment
FROM dbo.etl_quality_log
WHERE run_time = @t AND check_name LIKE 'C2 %'
ORDER BY CASE status WHEN 'FAIL' THEN 0 WHEN 'OK' THEN 1 ELSE 2 END, table_name, check_name;

SELECT status, COUNT(*) AS nb_checks
FROM dbo.etl_quality_log WHERE run_time = @t AND check_name LIKE 'C2 %' GROUP BY status;
GO
