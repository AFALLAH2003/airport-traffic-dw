USE ONDA_DW;
GO
-- One row per airport (22), for the map / table of the clusters page
CREATE OR ALTER VIEW dbo.vw_rpt_clusters AS
SELECT c.airport_code, c.airport_name, c.region_name,
       c.cluster_id,
       ISNULL(c.cluster_id, 99)                                  AS cluster_sort,
       CASE WHEN c.cluster_id IS NULL THEN N'Not clustered'
            ELSE CAST(c.cluster_id AS NVARCHAR(2)) + N' - ' + c.cluster_name END AS cluster_label,
       c.cluster_name, c.months_used,
       c.avg_monthly_passengers, c.avg_monthly_movements, c.avg_monthly_cargo_t,
       c.share_international, c.seasonality_summer_index, c.pax_per_movement,
       c.recovery_2025_vs_2019, c.growth_2025_vs_2024, c.data_note,
       a.latitude, a.longitude
FROM dbo.mining_clusters_aeroports c
JOIN dbo.dim_aeroport a ON a.airport_code = c.airport_code;
GO
-- One row per cluster (5): same averages as b5_cluster_profiles.csv
-- (share_international: empty values counted as 0, as in the clustering)
CREATE OR ALTER VIEW dbo.vw_rpt_cluster_profile AS
SELECT cluster_id,
       CAST(cluster_id AS NVARCHAR(2)) + N' - ' + MIN(cluster_name) AS cluster_label,
       MIN(cluster_name)                                       AS cluster_name,
       COUNT(*)                                                AS n_airports,
       STRING_AGG(CAST(airport_code AS NVARCHAR(3)), N' ') WITHIN GROUP (ORDER BY avg_monthly_passengers DESC) AS airports,
       CAST(AVG(avg_monthly_passengers)        AS DECIMAL(14,0)) AS avg_monthly_passengers,
       CAST(AVG(ISNULL(share_international,0)) AS DECIMAL(6,2))  AS share_international,
       CAST(AVG(seasonality_summer_index)      AS DECIMAL(6,2))  AS seasonality_summer_index,
       CAST(AVG(pax_per_movement)              AS DECIMAL(8,0))  AS pax_per_movement,
       CAST(AVG(avg_monthly_cargo_t)           AS DECIMAL(12,1)) AS avg_monthly_cargo_t
FROM dbo.mining_clusters_aeroports
WHERE cluster_id IS NOT NULL
GROUP BY cluster_id;
GO
-- Check against b5_cluster_profiles.csv (expected: 6/3/3/4/3 airports; 412,233 / 65,323 / 19,807 / 17,554 / 1,539 pax)
SELECT * FROM dbo.vw_rpt_cluster_profile ORDER BY cluster_id;
SELECT COUNT(*) AS n_airports, COUNT(cluster_id) AS n_clustered FROM dbo.vw_rpt_clusters;   -- 22 / 19
GO
