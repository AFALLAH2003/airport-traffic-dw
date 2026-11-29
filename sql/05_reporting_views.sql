USE ONDA_DW;
GO
CREATE OR ALTER VIEW dbo.vw_rpt_annual AS
SELECT t.[year], SUM(f.passengers_total) AS passengers,
       CAST(100.0*(SUM(f.passengers_total) - LAG(SUM(f.passengers_total)) OVER (ORDER BY t.[year]))
            / NULLIF(LAG(SUM(f.passengers_total)) OVER (ORDER BY t.[year]),0) AS DECIMAL(6,2)) AS growth_pct
FROM dbo.fact_trafic_mensuel f JOIN dbo.dim_temps t ON t.date_key = f.date_key
WHERE f.is_estimated = 0 AND t.[year] BETWEEN 2022 AND 2025
GROUP BY t.[year];
GO
CREATE OR ALTER VIEW dbo.vw_rpt_airport_year AS
WITH y AS (
  SELECT f.airport_code, t.[year], COUNT(f.passengers_total) AS months_observed, SUM(f.passengers_total) AS passengers
  FROM dbo.fact_trafic_mensuel f JOIN dbo.dim_temps t ON t.date_key = f.date_key
  WHERE f.is_estimated = 0 AND f.airport_code <> 'OTH' AND t.[year] BETWEEN 2022 AND 2025
  GROUP BY f.airport_code, t.[year]),
g AS (
  SELECT *, LAG(passengers) OVER (PARTITION BY airport_code ORDER BY [year]) AS prev_pax,
         LAG(months_observed) OVER (PARTITION BY airport_code ORDER BY [year]) AS prev_months,
         LAG([year]) OVER (PARTITION BY airport_code ORDER BY [year]) AS prev_year
  FROM y)
SELECT g.airport_code, a.airport_name, a.region_name, g.[year], g.months_observed, g.passengers,
       CASE WHEN g.prev_year = g.[year]-1 AND g.months_observed = 12 AND g.prev_months = 12 AND g.prev_pax > 0
            THEN CAST(100.0*(g.passengers - g.prev_pax)/g.prev_pax AS DECIMAL(7,2)) END AS growth_pct
FROM g JOIN dbo.dim_aeroport a ON a.airport_code = g.airport_code;
GO
CREATE OR ALTER VIEW dbo.vw_rpt_monthly AS
SELECT t.[date], t.date_key, CAST('Observed' AS NVARCHAR(10)) AS series,
       SUM(f.passengers_total) AS passengers, CAST(NULL AS DECIMAL(14,0)) AS lower_95, CAST(NULL AS DECIMAL(14,0)) AS upper_95
FROM dbo.fact_trafic_mensuel f JOIN dbo.dim_temps t ON t.date_key = f.date_key
WHERE f.is_estimated = 0 AND t.date_key >= 202203
GROUP BY t.[date], t.date_key
UNION ALL
SELECT DATEFROMPARTS([year],[month],1), date_key, 'Forecast', passengers_forecast, lower_95, upper_95
FROM dbo.mining_forecast_reseau WHERE kind = 'FORECAST';
GO
CREATE OR ALTER VIEW dbo.vw_rpt_zone AS
SELECT t.[year], z.zone_label, SUM(p.passengers_international) AS passengers
FROM dbo.fact_passagers_zone p
JOIN dbo.dim_temps t ON t.date_key = p.date_key
JOIN dbo.dim_zone_origine z ON z.zone_code = p.zone_code
WHERE p.scope = 'RESEAU' AND t.[year] BETWEEN 2022 AND 2025
GROUP BY t.[year], z.zone_label;
GO
SELECT 'annual' v, COUNT(*) n FROM dbo.vw_rpt_annual UNION ALL
SELECT 'airport_year', COUNT(*) FROM dbo.vw_rpt_airport_year UNION ALL
SELECT 'monthly', COUNT(*) FROM dbo.vw_rpt_monthly UNION ALL
SELECT 'zone', COUNT(*) FROM dbo.vw_rpt_zone;