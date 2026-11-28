USE ONDA_DW;
GO
-- Q1. Passengers per year, full years 2022-2025 (network, observed)
SELECT t.[year], SUM(f.passengers_total) AS passengers,
       CAST(100.0*(SUM(f.passengers_total) - LAG(SUM(f.passengers_total)) OVER (ORDER BY t.[year]))
            / NULLIF(LAG(SUM(f.passengers_total)) OVER (ORDER BY t.[year]),0) AS DECIMAL(6,2)) AS growth_pct
FROM dbo.fact_trafic_mensuel f JOIN dbo.dim_temps t ON t.date_key = f.date_key
WHERE f.is_estimated = 0 AND t.[year] BETWEEN 2022 AND 2025
GROUP BY t.[year] ORDER BY t.[year];

-- Q2. Airport ranking 2025 with growth vs 2024
WITH y AS (
  SELECT f.airport_code, t.[year], SUM(f.passengers_total) AS pax
  FROM dbo.fact_trafic_mensuel f JOIN dbo.dim_temps t ON t.date_key = f.date_key
  WHERE f.is_estimated = 0 AND f.airport_code <> 'OTH' AND t.[year] IN (2024, 2025)
  GROUP BY f.airport_code, t.[year])
SELECT a.airport_name, a.region_name, p25.pax AS pax_2025,
       CAST(100.0*(p25.pax - p24.pax)/NULLIF(p24.pax,0) AS DECIMAL(6,2)) AS growth_pct
FROM y p25 JOIN y p24 ON p24.airport_code = p25.airport_code AND p24.[year] = 2024
JOIN dbo.dim_aeroport a ON a.airport_code = p25.airport_code
WHERE p25.[year] = 2025
ORDER BY p25.pax DESC;

-- Q3. Seasons: average monthly network passengers per season and year (2022-2025)
SELECT t.[year], t.season, AVG(m.pax) AS avg_monthly_pax
FROM (SELECT date_key, SUM(passengers_total) AS pax
      FROM dbo.fact_trafic_mensuel WHERE is_estimated = 0 GROUP BY date_key) m
JOIN dbo.dim_temps t ON t.date_key = m.date_key
WHERE t.[year] BETWEEN 2022 AND 2025
GROUP BY t.[year], t.season ORDER BY t.[year], MIN(t.month_num);

-- Q4. Year-to-date growth Jan-Oct 2026 vs 2025 by airport
WITH y AS (
  SELECT f.airport_code, t.[year], SUM(f.passengers_total) AS pax
  FROM dbo.fact_trafic_mensuel f JOIN dbo.dim_temps t ON t.date_key = f.date_key
  WHERE f.is_estimated = 0 AND f.airport_code <> 'OTH' AND t.month_num <= 10 AND t.[year] IN (2025, 2026)
  GROUP BY f.airport_code, t.[year])
SELECT a.airport_name, p25.pax AS pax_jan_oct_2025, p26.pax AS pax_jan_oct_2026,
       CAST(100.0*(p26.pax - p25.pax)/NULLIF(p25.pax,0) AS DECIMAL(6,2)) AS growth_pct
FROM y p25 JOIN y p26 ON p26.airport_code = p25.airport_code AND p26.[year] = 2026
JOIN dbo.dim_aeroport a ON a.airport_code = p25.airport_code
WHERE p25.[year] = 2025 ORDER BY p26.pax DESC;

-- Q5. International share by year (airport x month rows that have the split)
SELECT t.[year],
       CAST(100.0*SUM(f.passengers_international)/SUM(f.passengers_total) AS DECIMAL(5,2)) AS intl_share_pct
FROM dbo.fact_trafic_mensuel f JOIN dbo.dim_temps t ON t.date_key = f.date_key
WHERE f.is_estimated = 0 AND f.passengers_international IS NOT NULL AND t.[year] BETWEEN 2022 AND 2026
GROUP BY t.[year] ORDER BY t.[year];

-- Q6. Passengers by origin zone, 2025 (network level)
SELECT z.zone_label, SUM(p.passengers_international) AS pax_2025
FROM dbo.fact_passagers_zone p
JOIN dbo.dim_zone_origine z ON z.zone_code = p.zone_code
WHERE p.scope = 'RESEAU' AND p.date_key BETWEEN 202501 AND 202512
GROUP BY z.zone_label ORDER BY pax_2025 DESC;