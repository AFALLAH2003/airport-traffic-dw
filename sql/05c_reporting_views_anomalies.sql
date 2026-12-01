USE ONDA_DW;
GO
-- 94 months (from dim_temps). Estimated months have NULL passengers, so the chart shows the gap.
CREATE OR ALTER VIEW dbo.vw_rpt_anomalies_monthly AS
SELECT t.date_key, t.[date], t.year_month, t.[year],
       a.passengers, a.normal_level, a.deviation_pct, a.z_robust, a.detected_by,
       CASE WHEN a.date_key IS NULL THEN N'Not analysed (estimated)'
            WHEN a.detected_by = 'BOTH methods' THEN N'Both methods'
            WHEN a.detected_by IS NOT NULL THEN a.detected_by
            ELSE N'Normal' END                                          AS status_label,
       CASE WHEN a.detected_by = 'BOTH methods' THEN a.passengers END    AS passengers_both,
       CASE WHEN a.detected_by = 'Z-score only' THEN a.passengers END    AS passengers_z_only
FROM dbo.dim_temps t
LEFT JOIN dbo.mining_anomalies_mois a ON a.date_key = t.date_key;
GO
-- The abnormal months only (the B6 deliverable)
CREATE OR ALTER VIEW dbo.vw_rpt_anomalies_list AS
SELECT a.date_key, t.year_month, a.passengers, a.normal_level, a.deviation_pct, a.direction,
       a.z_robust, a.if_score, a.detected_by
FROM dbo.mining_anomalies_mois a
JOIN dbo.dim_temps t ON t.date_key = a.date_key
WHERE a.detected_by IS NOT NULL;
GO
-- Yearly view of the 2020 crisis (HCP for 2019-2021, ONDA after)
CREATE OR ALTER VIEW dbo.vw_rpt_annual_crisis AS
SELECT [year], CAST([year] AS NVARCHAR(4)) AS year_label, passengers, [source],
       growth_vs_previous_year_pct, vs_2019_pct
FROM dbo.mining_annual_view;
GO
-- Checks (expected: 94 / 74 / 20 ; 7 ; 7)
SELECT COUNT(*) AS months_total, COUNT(passengers) AS months_analysed,
       SUM(CASE WHEN status_label = N'Not analysed (estimated)' THEN 1 ELSE 0 END) AS months_not_analysed
FROM dbo.vw_rpt_anomalies_monthly;
SELECT COUNT(*) AS n_abnormal FROM dbo.vw_rpt_anomalies_list;
SELECT COUNT(*) AS n_years FROM dbo.vw_rpt_annual_crisis;
GO
