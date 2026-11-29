/* =====================================================================
   B3 - 07_quality_checks.sql
   Quality checks after the load (row counts, null values, keys, totals).
   Each check is written in dbo.etl_quality_log with the status OK / FAIL / INFO,
   so the result can be shown in the report. Run it right after 06_load_clean_csv.sql
   (the row-count checks compare the CSV staging tables with the loaded tables).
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
DECLARE @has_stg BIT = CASE WHEN OBJECT_ID('stg.fact_trafic_mensuel') IS NULL THEN 0 ELSE 1 END;


IF @has_stg = 1
INSERT dbo.etl_quality_log (run_time, table_name, check_name, expected, actual, status, comment)
SELECT @t, v.t, 'row count CSV = table', v.e, v.a, CASE WHEN v.e = v.a THEN 'OK' ELSE 'FAIL' END, NULL
FROM (VALUES
  ('dim_aeroport',         (SELECT COUNT(*) FROM stg.dim_aeroport),         (SELECT COUNT(*) FROM dbo.dim_aeroport)),
  ('dim_temps',            (SELECT COUNT(*) FROM stg.dim_temps),            (SELECT COUNT(*) FROM dbo.dim_temps)),
  ('dim_type_trafic',      (SELECT COUNT(*) FROM stg.dim_type_trafic),      (SELECT COUNT(*) FROM dbo.dim_type_trafic)),
  ('dim_zone_origine',     (SELECT COUNT(*) FROM stg.dim_zone_origine),     (SELECT COUNT(*) FROM dbo.dim_zone_origine)),
  ('fact_trafic_mensuel',  (SELECT COUNT(*) FROM stg.fact_trafic_mensuel),  (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel)),
  ('fact_trafic_par_type', (SELECT COUNT(*) FROM stg.fact_trafic_par_type), (SELECT COUNT(*) FROM dbo.fact_trafic_par_type)),
  ('fact_passagers_zone',  (SELECT COUNT(*) FROM stg.fact_passagers_zone),  (SELECT COUNT(*) FROM dbo.fact_passagers_zone))
) AS v(t, e, a);


IF @has_stg = 1
INSERT dbo.etl_quality_log (run_time, table_name, check_name, expected, actual, status, comment)
SELECT @t, 'fact_trafic_mensuel', 'values kept: ' + x.c, x.e, x.a, CASE WHEN x.e = x.a THEN 'OK' ELSE 'FAIL' END,
       'non-empty cells in the CSV vs non-NULL cells in the table'
FROM (VALUES
  ('passengers_total',
     (SELECT COUNT(*) FROM stg.fact_trafic_mensuel WHERE NULLIF(LTRIM(RTRIM(passengers_total)), '') IS NOT NULL),
     (SELECT COUNT(passengers_total) FROM dbo.fact_trafic_mensuel)),
  ('passengers_international',
     (SELECT COUNT(*) FROM stg.fact_trafic_mensuel WHERE NULLIF(LTRIM(RTRIM(passengers_international)), '') IS NOT NULL),
     (SELECT COUNT(passengers_international) FROM dbo.fact_trafic_mensuel)),
  ('passengers_national',
     (SELECT COUNT(*) FROM stg.fact_trafic_mensuel WHERE NULLIF(LTRIM(RTRIM(passengers_national)), '') IS NOT NULL),
     (SELECT COUNT(passengers_national) FROM dbo.fact_trafic_mensuel)),
  ('movements',
     (SELECT COUNT(*) FROM stg.fact_trafic_mensuel WHERE NULLIF(LTRIM(RTRIM(movements)), '') IS NOT NULL),
     (SELECT COUNT(movements) FROM dbo.fact_trafic_mensuel)),
  ('cargo_tonnes',
     (SELECT COUNT(*) FROM stg.fact_trafic_mensuel WHERE NULLIF(LTRIM(RTRIM(cargo_tonnes)), '') IS NOT NULL),
     (SELECT COUNT(cargo_tonnes) FROM dbo.fact_trafic_mensuel))
) AS x(c, e, a);


INSERT dbo.etl_quality_log (run_time, table_name, check_name, expected, actual, status, comment)
SELECT @t, 'fact_trafic_mensuel', 'NULL key (airport_code / date_key)', 0, COUNT(*),
       CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FAIL' END, NULL
FROM dbo.fact_trafic_mensuel WHERE airport_code IS NULL OR date_key IS NULL
UNION ALL
SELECT @t, 'fact_trafic_par_type', 'orphan keys', 0, COUNT(*), CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FAIL' END, NULL
FROM dbo.fact_trafic_par_type f
LEFT JOIN dbo.dim_aeroport a ON a.airport_code = f.airport_code
LEFT JOIN dbo.dim_temps t ON t.date_key = f.date_key
LEFT JOIN dbo.dim_type_trafic y ON y.type_code = f.type_code
WHERE a.airport_code IS NULL OR t.date_key IS NULL OR y.type_code IS NULL
UNION ALL
SELECT @t, 'fact_passagers_zone', 'orphan keys', 0, COUNT(*), CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FAIL' END, NULL
FROM dbo.fact_passagers_zone f
LEFT JOIN dbo.dim_temps t ON t.date_key = f.date_key
LEFT JOIN dbo.dim_zone_origine z ON z.zone_code = f.zone_code
WHERE t.date_key IS NULL OR z.zone_code IS NULL
UNION ALL
SELECT @t, 'fact_passagers_zone', 'scope RESEAU has no airport / scope AEROPORT has one', 0, COUNT(*),
       CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FAIL' END, NULL
FROM dbo.fact_passagers_zone
WHERE (scope = 'RESEAU' AND airport_code IS NOT NULL) OR (scope = 'AEROPORT' AND airport_code IS NULL);


INSERT dbo.etl_quality_log (run_time, table_name, check_name, expected, actual, status, comment)
SELECT @t, 'fact_trafic_mensuel', 'months of dim_temps without any row', 0, COUNT(*),
       CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FAIL' END, NULL
FROM dbo.dim_temps t
WHERE NOT EXISTS (SELECT 1 FROM dbo.fact_trafic_mensuel f WHERE f.date_key = t.date_key);


INSERT dbo.etl_quality_log (run_time, table_name, check_name, expected, actual, status, comment)
SELECT @t, 'fact_trafic_mensuel', 'flag_zero_passengers = rows with 0 passengers (observed)',
       (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE passengers_total = 0 AND is_estimated = 0),
       (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE flag_zero_passengers = 1),
       CASE WHEN (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE passengers_total = 0 AND is_estimated = 0) =
                 (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE flag_zero_passengers = 1) THEN 'OK' ELSE 'FAIL' END, NULL
UNION ALL
SELECT @t, 'fact_trafic_mensuel', 'estimated rows only in 2020-2021', 0,
       (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE is_estimated = 1 AND date_key NOT BETWEEN 202001 AND 202112),
       CASE WHEN (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE is_estimated = 1 AND date_key NOT BETWEEN 202001 AND 202112) = 0
            THEN 'OK' ELSE 'FAIL' END, NULL
UNION ALL
SELECT @t, 'fact_trafic_mensuel', 'estimated rows without estimation_method', 0,
       (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE is_estimated = 1 AND estimation_method IS NULL),
       CASE WHEN (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE is_estimated = 1 AND estimation_method IS NULL) = 0
            THEN 'OK' ELSE 'FAIL' END, NULL
UNION ALL
SELECT @t, 'fact_trafic_mensuel', 'negative measure', 0,
       (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE passengers_total < 0 OR movements < 0 OR cargo_tonnes < 0),
       CASE WHEN (SELECT COUNT(*) FROM dbo.fact_trafic_mensuel WHERE passengers_total < 0 OR movements < 0 OR cargo_tonnes < 0) = 0
            THEN 'OK' ELSE 'FAIL' END, NULL;


INSERT dbo.etl_quality_log (run_time, table_name, check_name, expected, actual, status, comment)
SELECT @t, 'fact_trafic_mensuel', 'rows where national + international differs from total by > 0.5%', NULL, COUNT(*), 'INFO',
       'already flagged in flag_split_mismatch (known: small airports)'
FROM dbo.fact_trafic_mensuel
WHERE passengers_international IS NOT NULL AND passengers_national IS NOT NULL AND passengers_total > 0
  AND ABS(passengers_international + passengers_national - passengers_total) > 0.005 * passengers_total;


INSERT dbo.etl_quality_log (run_time, table_name, check_name, expected, actual, status, comment)
SELECT @t, 'fact_trafic_mensuel', 'NULL ' + x.c, NULL, x.n, 'INFO', 'empty = unknown, never replaced by 0'
FROM (VALUES
  ('passengers_total',         (SELECT COUNT(*) - COUNT(passengers_total)         FROM dbo.fact_trafic_mensuel)),
  ('passengers_international', (SELECT COUNT(*) - COUNT(passengers_international) FROM dbo.fact_trafic_mensuel)),
  ('passengers_national',      (SELECT COUNT(*) - COUNT(passengers_national)      FROM dbo.fact_trafic_mensuel)),
  ('movements',                (SELECT COUNT(*) - COUNT(movements)                FROM dbo.fact_trafic_mensuel)),
  ('cargo_tonnes',             (SELECT COUNT(*) - COUNT(cargo_tonnes)             FROM dbo.fact_trafic_mensuel))
) AS x(c, n);



INSERT dbo.etl_quality_log (run_time, table_name, check_name, expected, actual, status, comment)
SELECT @t, 'fact_trafic_mensuel', 'sum of passengers ' + CAST(r.y AS NVARCHAR(4)) + ' (observed) = qc_report', r.e,
       s.total, CASE WHEN ABS(s.total - r.e) <= 1 THEN 'OK' ELSE 'FAIL' END,
       'compared with section 7 of qc_report.txt'
FROM (VALUES (2019, 25075677), (2022, 20599033), (2023, 26956340), (2024, 32652602), (2025, 36353756)) AS r(y, e)
CROSS APPLY (SELECT ISNULL(SUM(passengers_total), 0) AS total FROM dbo.fact_trafic_mensuel
             WHERE is_estimated = 0 AND date_key / 100 = r.y) AS s;


SELECT table_name, check_name, expected, actual, status, comment
FROM dbo.etl_quality_log WHERE run_time = @t
ORDER BY CASE status WHEN 'FAIL' THEN 0 WHEN 'OK' THEN 1 ELSE 2 END, table_name, check_name;

SELECT status, COUNT(*) AS nb_checks FROM dbo.etl_quality_log WHERE run_time = @t GROUP BY status;
GO
