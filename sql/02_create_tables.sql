/* =====================================================================
   A2 - 02_create_tables.sql
   Constellation schema: 4 dimensions + 3 fact tables.
   Names and keys follow the CSV files in clean/ exactly.
   Columns of the CSVs that are NOT created here (SSIS must ignore them):
     fact_trafic_mensuel.year, .month  -> already in dim_temps through date_key
   All text columns are Unicode (NCHAR/NVARCHAR) so SSIS reads the UTF-8 CSVs without conversion.
   Re-runnable: drops the tables first (facts, then dimensions).
   fact_trafic_annuel is NOT loaded (kept out of the cube, see DATA_MAP.md).
   ===================================================================== */
USE ONDA_DW;
GO

-- ---------------------------------------------------------------- drop (re-run)
IF OBJECT_ID('dbo.fact_passagers_zone')   IS NOT NULL DROP TABLE dbo.fact_passagers_zone;
IF OBJECT_ID('dbo.fact_trafic_par_type')  IS NOT NULL DROP TABLE dbo.fact_trafic_par_type;
IF OBJECT_ID('dbo.fact_trafic_mensuel')   IS NOT NULL DROP TABLE dbo.fact_trafic_mensuel;
IF OBJECT_ID('dbo.dim_zone_origine')      IS NOT NULL DROP TABLE dbo.dim_zone_origine;
IF OBJECT_ID('dbo.dim_type_trafic')       IS NOT NULL DROP TABLE dbo.dim_type_trafic;
IF OBJECT_ID('dbo.dim_temps')             IS NOT NULL DROP TABLE dbo.dim_temps;
IF OBJECT_ID('dbo.dim_aeroport')          IS NOT NULL DROP TABLE dbo.dim_aeroport;
GO

-- ---------------------------------------------------------------- dimensions
CREATE TABLE dbo.dim_aeroport (
    airport_code                    NCHAR(3)        NOT NULL,
    airport_name                    NVARCHAR(100)  NOT NULL,
    city                            NVARCHAR(60)   NULL,
    is_aggregate                    BIT            NOT NULL DEFAULT 0,   -- 1 = 'Autres' line of ONDA
    region_code                     NVARCHAR(10)    NULL,                 -- ISO, e.g. MA-09
    region_name                     NVARCHAR(60)   NULL,
    airport_type                    NVARCHAR(30)    NULL,
    latitude                        DECIMAL(9,6)   NULL,
    longitude                       DECIMAL(9,6)   NULL,
    csv_ident                       NVARCHAR(20)    NULL,
    code_is_internal                BIT            NOT NULL DEFAULT 0,   -- 1 = BSM (no IATA code)
    in_onda_reports                 BIT            NOT NULL DEFAULT 0,
    in_hcp                          BIT            NOT NULL DEFAULT 0,
    months_observed_recent          INT            NULL,
    avg_monthly_passengers_recent   DECIMAL(14,2)  NULL,
    include_in_clustering           BIT            NOT NULL DEFAULT 0,
    CONSTRAINT pk_dim_aeroport PRIMARY KEY CLUSTERED (airport_code)
);

CREATE TABLE dbo.dim_temps (
    date_key     INT           NOT NULL,        -- YYYYMM
    [date]       DATE          NOT NULL,        -- first day of the month
    [year]       SMALLINT      NOT NULL,
    quarter      TINYINT       NOT NULL,
    month_num    TINYINT       NOT NULL,
    month_name   NVARCHAR(20)  NOT NULL,
    year_month   NCHAR(7)       NOT NULL,        -- 2023-03
    season       NVARCHAR(20)  NOT NULL,
    covid_phase  NVARCHAR(40)  NOT NULL,
    CONSTRAINT pk_dim_temps PRIMARY KEY CLUSTERED (date_key)
);

CREATE TABLE dbo.dim_type_trafic (
    type_code   NCHAR(3)       NOT NULL,         -- INT / NAT
    type_label  NVARCHAR(30)  NOT NULL,
    CONSTRAINT pk_dim_type_trafic PRIMARY KEY CLUSTERED (type_code)
);

CREATE TABLE dbo.dim_zone_origine (
    zone_code   NCHAR(3)       NOT NULL,         -- EUR, MAG, MOE, AFR, AMN, AMS, AUT, DOM
    zone_label  NVARCHAR(60)  NOT NULL,
    zone_group  NVARCHAR(30)  NOT NULL,         -- Europe / Maghreb / Moyen-Orient / Autres / Domestique
    CONSTRAINT pk_dim_zone_origine PRIMARY KEY CLUSTERED (zone_code)
);
GO

-- ---------------------------------------------------------------- facts
-- Grain: airport x month.  Empty value = unknown (NULL), never replaced by 0.
CREATE TABLE dbo.fact_trafic_mensuel (
    airport_code              NCHAR(3)        NOT NULL,
    date_key                  INT            NOT NULL,
    passengers_total          DECIMAL(14,2)  NULL,
    passengers_international  DECIMAL(14,2)  NULL,
    passengers_national       DECIMAL(14,2)  NULL,
    movements                 DECIMAL(12,2)  NULL,
    cargo_tonnes              DECIMAL(14,3)  NULL,
    is_estimated              BIT            NOT NULL DEFAULT 0,
    estimation_method         NVARCHAR(80)    NULL,
    src_passengers            NVARCHAR(400)  NULL,
    src_movements             NVARCHAR(400)  NULL,
    src_cargo                 NVARCHAR(400)  NULL,
    src_split                 NVARCHAR(400)  NULL,
    flag_zero_passengers      BIT            NOT NULL DEFAULT 0,
    flag_split_mismatch       BIT            NOT NULL DEFAULT 0,
    flag_pax_from_split       BIT            NOT NULL DEFAULT 0,
    CONSTRAINT pk_fact_trafic_mensuel PRIMARY KEY CLUSTERED (airport_code, date_key),
    CONSTRAINT fk_ftm_aeroport FOREIGN KEY (airport_code) REFERENCES dbo.dim_aeroport (airport_code),
    CONSTRAINT fk_ftm_temps    FOREIGN KEY (date_key)     REFERENCES dbo.dim_temps (date_key)
);

-- Grain: airport x month x traffic type (only where the split exists)
CREATE TABLE dbo.fact_trafic_par_type (
    airport_code  NCHAR(3)        NOT NULL,
    date_key      INT            NOT NULL,
    type_code     NCHAR(3)        NOT NULL,
    passengers    DECIMAL(14,2)  NOT NULL,
    src_split     NVARCHAR(400)  NULL,
    CONSTRAINT pk_fact_trafic_par_type PRIMARY KEY CLUSTERED (airport_code, date_key, type_code),
    CONSTRAINT fk_ftt_aeroport FOREIGN KEY (airport_code) REFERENCES dbo.dim_aeroport (airport_code),
    CONSTRAINT fk_ftt_temps    FOREIGN KEY (date_key)     REFERENCES dbo.dim_temps (date_key),
    CONSTRAINT fk_ftt_type     FOREIGN KEY (type_code)    REFERENCES dbo.dim_type_trafic (type_code)
);

-- Grain: month x zone (scope RESEAU, airport_code NULL) or airport x month x zone (scope AEROPORT)
-- airport_code can be NULL, so the primary key is a technical identity column.
CREATE TABLE dbo.fact_passagers_zone (
    zone_fact_id              INT IDENTITY(1,1) NOT NULL,
    date_key                  INT            NOT NULL,
    zone_code                 NCHAR(3)        NOT NULL,
    airport_code              NCHAR(3)        NULL,
    scope                     NVARCHAR(10)    NOT NULL,        -- RESEAU / AEROPORT
    passengers_international  DECIMAL(14,2)  NOT NULL,
    src_file                  NVARCHAR(400)  NULL,
    CONSTRAINT pk_fact_passagers_zone PRIMARY KEY CLUSTERED (zone_fact_id),
    CONSTRAINT ck_fpz_scope CHECK (scope IN ('RESEAU','AEROPORT')),
    CONSTRAINT fk_fpz_temps    FOREIGN KEY (date_key)     REFERENCES dbo.dim_temps (date_key),
    CONSTRAINT fk_fpz_zone     FOREIGN KEY (zone_code)    REFERENCES dbo.dim_zone_origine (zone_code),
    CONSTRAINT fk_fpz_aeroport FOREIGN KEY (airport_code) REFERENCES dbo.dim_aeroport (airport_code)
);
GO

-- ---------------------------------------------------------------- indexes on foreign keys
CREATE NONCLUSTERED INDEX ix_ftm_date  ON dbo.fact_trafic_mensuel  (date_key);
CREATE NONCLUSTERED INDEX ix_ftt_date  ON dbo.fact_trafic_par_type (date_key);
CREATE NONCLUSTERED INDEX ix_fpz_date  ON dbo.fact_passagers_zone  (date_key, zone_code);
GO

-- ---------------------------------------------------------------- check
SELECT t.name AS table_name, COUNT(c.column_id) AS nb_columns
FROM sys.tables t JOIN sys.columns c ON c.object_id = t.object_id
GROUP BY t.name ORDER BY t.name;
GO
