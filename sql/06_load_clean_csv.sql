/* =====================================================================
   B3 - 06_load_clean_csv.sql
   Loads the CSV files of clean/ into ONDA_DW (4 dimensions + 3 fact tables).

   How it works
     1. each CSV is read as text into a staging table (schema stg), column by column
     2. the text is converted to the real types (TRY_CONVERT) and inserted in dbo.*
     3. everything happens in ONE transaction: if one step fails, nothing is changed

   Rules kept from the project
     - an empty cell becomes NULL, never 0
     - the flags (BIT) arrive as 0.0 / 1.0 / empty in the CSV, they are converted to 0 / 1
     - the files are UTF-8 with CRLF line ends (written by build_clean_data.py on Windows)

   Before running: set @clean below. The SQL Server service account must be able to read
   that folder (see docs/B3_FACT_LOAD.md, "If BULK INSERT says Access denied").
   Re-runnable: it empties the facts first (and the dimensions if @load_dims = 1).
   ===================================================================== */
USE ONDA_DW;
GO


IF SCHEMA_ID('stg') IS NULL EXEC('CREATE SCHEMA stg');
GO
DROP TABLE IF EXISTS stg.dim_aeroport, stg.dim_temps, stg.dim_type_trafic, stg.dim_zone_origine,
                     stg.fact_trafic_mensuel, stg.fact_trafic_par_type, stg.fact_passagers_zone;


CREATE TABLE stg.dim_aeroport (
    airport_code NVARCHAR(50), airport_name NVARCHAR(200), city NVARCHAR(200), is_aggregate NVARCHAR(50),
    region_code NVARCHAR(50), region_name NVARCHAR(200), airport_type NVARCHAR(100), latitude NVARCHAR(50),
    longitude NVARCHAR(50), csv_ident NVARCHAR(50), code_is_internal NVARCHAR(50), in_onda_reports NVARCHAR(50),
    in_hcp NVARCHAR(50), months_observed_recent NVARCHAR(50), avg_monthly_passengers_recent NVARCHAR(50),
    include_in_clustering NVARCHAR(50));
CREATE TABLE stg.dim_temps (
    date_key NVARCHAR(50), [date] NVARCHAR(50), [year] NVARCHAR(50), quarter NVARCHAR(50), month_num NVARCHAR(50),
    month_name NVARCHAR(100), year_month NVARCHAR(50), season NVARCHAR(100), covid_phase NVARCHAR(100));
CREATE TABLE stg.dim_type_trafic (type_code NVARCHAR(50), type_label NVARCHAR(200));
CREATE TABLE stg.dim_zone_origine (zone_code NVARCHAR(50), zone_label NVARCHAR(200), zone_group NVARCHAR(100));
CREATE TABLE stg.fact_trafic_mensuel (
    airport_code NVARCHAR(50), date_key NVARCHAR(50), [year] NVARCHAR(50), [month] NVARCHAR(50),
    passengers_total NVARCHAR(50), passengers_international NVARCHAR(50), passengers_national NVARCHAR(50),
    movements NVARCHAR(50), cargo_tonnes NVARCHAR(50), is_estimated NVARCHAR(50), estimation_method NVARCHAR(200),
    src_passengers NVARCHAR(1000), src_movements NVARCHAR(1000), src_cargo NVARCHAR(1000), src_split NVARCHAR(1000),
    flag_zero_passengers NVARCHAR(50), flag_split_mismatch NVARCHAR(50), flag_pax_from_split NVARCHAR(50));
CREATE TABLE stg.fact_trafic_par_type (
    airport_code NVARCHAR(50), date_key NVARCHAR(50), type_code NVARCHAR(50), passengers NVARCHAR(50),
    src_split NVARCHAR(1000));
CREATE TABLE stg.fact_passagers_zone (
    date_key NVARCHAR(50), zone_code NVARCHAR(50), airport_code NVARCHAR(50), scope NVARCHAR(50),
    passengers_international NVARCHAR(50), src_file NVARCHAR(1000));
GO


DECLARE @clean NVARCHAR(300) = N'D:\Data_Warhouse_Project\clean\';   -- <<< CHANGE ME if needed. Must end with \
DECLARE @load_dims BIT = 1;                                         -- 1 = (re)load the 4 dimensions too


DECLARE @files TABLE (tbl SYSNAME, f NVARCHAR(100));
INSERT @files VALUES ('dim_aeroport','dim_aeroport.csv'), ('dim_temps','dim_temps.csv'),
    ('dim_type_trafic','dim_type_trafic.csv'), ('dim_zone_origine','dim_zone_origine.csv'),
    ('fact_trafic_mensuel','fact_trafic_mensuel.csv'), ('fact_trafic_par_type','fact_trafic_par_type.csv'),
    ('fact_passagers_zone','fact_passagers_zone.csv');

DECLARE @exist TABLE (file_exists INT, is_dir INT, parent_exists INT);
DECLARE @tbl SYSNAME, @f NVARCHAR(100), @path NVARCHAR(400), @sql NVARCHAR(MAX), @ok INT;
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT tbl, f FROM @files;
OPEN c; FETCH NEXT FROM c INTO @tbl, @f;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @path = @clean + @f;
    DELETE @exist;
    INSERT @exist EXEC master.dbo.xp_fileexist @path;
    SELECT @ok = file_exists FROM @exist;
    IF @ok <> 1
    BEGIN
        DECLARE @msg NVARCHAR(600) = N'File not found or not readable by SQL Server: ' + @path
            + N'. Check @clean, and the folder permission (docs/B3_FACT_LOAD.md).';
        THROW 50001, @msg, 1;
    END
    FETCH NEXT FROM c INTO @tbl, @f;
END
CLOSE c; DEALLOCATE c;


DECLARE c2 CURSOR LOCAL FAST_FORWARD FOR SELECT tbl, f FROM @files;
OPEN c2; FETCH NEXT FROM c2 INTO @tbl, @f;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'BULK INSERT stg.' + QUOTENAME(@tbl) + N' FROM ''' + @clean + @f + N''' WITH ('
             + N'FORMAT = ''CSV'', FIRSTROW = 2, CODEPAGE = ''65001'', FIELDTERMINATOR = '','', '
             + N'KEEPNULLS, TABLOCK);';
    EXEC sys.sp_executesql @sql;
    FETCH NEXT FROM c2 INTO @tbl, @f;
END
CLOSE c2; DEALLOCATE c2;


BEGIN TRY
    BEGIN TRAN;

    DELETE FROM dbo.fact_passagers_zone;
    DELETE FROM dbo.fact_trafic_par_type;
    DELETE FROM dbo.fact_trafic_mensuel;
    IF @load_dims = 1
    BEGIN
        DELETE FROM dbo.dim_zone_origine;
        DELETE FROM dbo.dim_type_trafic;
        DELETE FROM dbo.dim_temps;
        DELETE FROM dbo.dim_aeroport;

        INSERT dbo.dim_aeroport (airport_code, airport_name, city, is_aggregate, region_code, region_name, airport_type,
               latitude, longitude, csv_ident, code_is_internal, in_onda_reports, in_hcp, months_observed_recent,
               avg_monthly_passengers_recent, include_in_clustering)
        SELECT LTRIM(RTRIM(airport_code)), airport_name, NULLIF(LTRIM(RTRIM(city)), ''),
               CASE WHEN ISNULL(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(is_aggregate)), '')), 0) = 0 THEN 0 ELSE 1 END,
               NULLIF(LTRIM(RTRIM(region_code)), ''), NULLIF(LTRIM(RTRIM(region_name)), ''), NULLIF(LTRIM(RTRIM(airport_type)), ''),
               TRY_CONVERT(DECIMAL(9,6), NULLIF(LTRIM(RTRIM(latitude)), '')),
               TRY_CONVERT(DECIMAL(9,6), NULLIF(LTRIM(RTRIM(longitude)), '')),
               NULLIF(LTRIM(RTRIM(csv_ident)), ''),
               CASE WHEN ISNULL(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(code_is_internal)), '')), 0) = 0 THEN 0 ELSE 1 END,
               CASE WHEN ISNULL(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(in_onda_reports)), '')), 0) = 0 THEN 0 ELSE 1 END,
               CASE WHEN ISNULL(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(in_hcp)), '')), 0) = 0 THEN 0 ELSE 1 END,
               CAST(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(months_observed_recent)), '')) AS INT),
               TRY_CONVERT(DECIMAL(14,2), NULLIF(LTRIM(RTRIM(avg_monthly_passengers_recent)), '')),
               CASE WHEN ISNULL(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(include_in_clustering)), '')), 0) = 0 THEN 0 ELSE 1 END
        FROM stg.dim_aeroport;

        INSERT dbo.dim_temps (date_key, [date], [year], quarter, month_num, month_name, year_month, season, covid_phase)
        SELECT TRY_CONVERT(INT, date_key), TRY_CONVERT(DATE, [date]), TRY_CONVERT(SMALLINT, [year]),
               TRY_CONVERT(TINYINT, quarter), TRY_CONVERT(TINYINT, month_num), month_name, year_month, season, covid_phase
        FROM stg.dim_temps;

        INSERT dbo.dim_type_trafic (type_code, type_label)
        SELECT LTRIM(RTRIM(type_code)), type_label FROM stg.dim_type_trafic;

        INSERT dbo.dim_zone_origine (zone_code, zone_label, zone_group)
        SELECT LTRIM(RTRIM(zone_code)), zone_label, zone_group FROM stg.dim_zone_origine;
    END

    INSERT dbo.fact_trafic_mensuel (airport_code, date_key, passengers_total, passengers_international,
           passengers_national, movements, cargo_tonnes, is_estimated, estimation_method, src_passengers,
           src_movements, src_cargo, src_split, flag_zero_passengers, flag_split_mismatch, flag_pax_from_split)
    SELECT LTRIM(RTRIM(airport_code)), TRY_CONVERT(INT, date_key),
           TRY_CONVERT(DECIMAL(14,2), NULLIF(LTRIM(RTRIM(passengers_total)), '')),
           TRY_CONVERT(DECIMAL(14,2), NULLIF(LTRIM(RTRIM(passengers_international)), '')),
           TRY_CONVERT(DECIMAL(14,2), NULLIF(LTRIM(RTRIM(passengers_national)), '')),
           TRY_CONVERT(DECIMAL(12,2), NULLIF(LTRIM(RTRIM(movements)), '')),
           TRY_CONVERT(DECIMAL(14,3), NULLIF(LTRIM(RTRIM(cargo_tonnes)), '')),
           CASE WHEN ISNULL(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(is_estimated)), '')), 0) = 0 THEN 0 ELSE 1 END,
           NULLIF(LTRIM(RTRIM(estimation_method)), ''),
           NULLIF(LTRIM(RTRIM(src_passengers)), ''), NULLIF(LTRIM(RTRIM(src_movements)), ''),
           NULLIF(LTRIM(RTRIM(src_cargo)), ''), NULLIF(LTRIM(RTRIM(src_split)), ''),
           CASE WHEN ISNULL(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(flag_zero_passengers)), '')), 0) = 0 THEN 0 ELSE 1 END,
           CASE WHEN ISNULL(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(flag_split_mismatch)), '')), 0) = 0 THEN 0 ELSE 1 END,
           CASE WHEN ISNULL(TRY_CONVERT(DECIMAL(9,2), NULLIF(LTRIM(RTRIM(flag_pax_from_split)), '')), 0) = 0 THEN 0 ELSE 1 END
    FROM stg.fact_trafic_mensuel;

    INSERT dbo.fact_trafic_par_type (airport_code, date_key, type_code, passengers, src_split)
    SELECT LTRIM(RTRIM(airport_code)), TRY_CONVERT(INT, date_key), LTRIM(RTRIM(type_code)),
           TRY_CONVERT(DECIMAL(14,2), NULLIF(LTRIM(RTRIM(passengers)), '')),
           NULLIF(LTRIM(RTRIM(src_split)), '')
    FROM stg.fact_trafic_par_type;

    INSERT dbo.fact_passagers_zone (date_key, zone_code, airport_code, scope, passengers_international, src_file)
    SELECT TRY_CONVERT(INT, date_key), LTRIM(RTRIM(zone_code)), NULLIF(LTRIM(RTRIM(airport_code)), ''),
           LTRIM(RTRIM(scope)), TRY_CONVERT(DECIMAL(14,2), NULLIF(LTRIM(RTRIM(passengers_international)), '')),
           NULLIF(LTRIM(RTRIM(src_file)), '')
    FROM stg.fact_passagers_zone;

    COMMIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;     -- shows the real error, nothing was changed
END CATCH;


SELECT 'dim_aeroport' AS tbl, COUNT(*) AS n FROM dbo.dim_aeroport
UNION ALL SELECT 'dim_temps', COUNT(*) FROM dbo.dim_temps
UNION ALL SELECT 'dim_type_trafic', COUNT(*) FROM dbo.dim_type_trafic
UNION ALL SELECT 'dim_zone_origine', COUNT(*) FROM dbo.dim_zone_origine
UNION ALL SELECT 'fact_trafic_mensuel', COUNT(*) FROM dbo.fact_trafic_mensuel
UNION ALL SELECT 'fact_trafic_par_type', COUNT(*) FROM dbo.fact_trafic_par_type
UNION ALL SELECT 'fact_passagers_zone', COUNT(*) FROM dbo.fact_passagers_zone;
GO
