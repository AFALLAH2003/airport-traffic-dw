/* =====================================================================
   C2 / A6 - 03b_create_clustering_table.sql
   Result of Bilal's K-Means (B5): mining/output/b5_clusters_aeroports.csv
   One row per airport (22). cluster_id is NULL for the 3 airports that were
   not clustered (Bouarfa, Es-Smara, Benslimane). Empty = NULL, never 0.
   Text columns are Unicode. Re-runnable.
   ===================================================================== */
USE ONDA_DW;
GO
IF OBJECT_ID('dbo.mining_clusters_aeroports') IS NOT NULL DROP TABLE dbo.mining_clusters_aeroports;
GO
CREATE TABLE dbo.mining_clusters_aeroports (
    airport_code              NCHAR(3)       NOT NULL,
    airport_name              NVARCHAR(100)  NOT NULL,
    region_name               NVARCHAR(60)   NULL,
    cluster_id                TINYINT        NULL,      -- 1 = largest ... 5 = smallest; NULL = not clustered
    cluster_name              NVARCHAR(60)   NOT NULL,
    months_used               INT            NULL,
    avg_monthly_passengers    DECIMAL(14,2)  NULL,
    avg_monthly_movements     DECIMAL(12,2)  NULL,
    avg_monthly_cargo_t       DECIMAL(14,3)  NULL,
    share_international       DECIMAL(6,4)   NULL,      -- NULL for Tan-Tan, Zagora, Es-Smara, Benslimane
    seasonality_summer_index  DECIMAL(8,4)   NULL,
    pax_per_movement          DECIMAL(8,2)   NULL,
    recovery_2025_vs_2019     DECIMAL(10,4)  NULL,      -- Beni Mellal = 91.29 (almost no traffic in 2019)
    growth_2025_vs_2024       DECIMAL(8,4)   NULL,
    data_note                 NVARCHAR(200)  NULL,
    CONSTRAINT pk_mining_clusters PRIMARY KEY CLUSTERED (airport_code),
    CONSTRAINT fk_mc_aeroport FOREIGN KEY (airport_code) REFERENCES dbo.dim_aeroport (airport_code)
);
GO
