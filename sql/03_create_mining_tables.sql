USE ONDA_DW;
GO
IF OBJECT_ID('dbo.mining_forecast_reseau') IS NOT NULL DROP TABLE dbo.mining_forecast_reseau;
CREATE TABLE dbo.mining_forecast_reseau (
    date_key             INT            NOT NULL,
    [year]               SMALLINT       NOT NULL,
    [month]              TINYINT        NOT NULL,
    kind                 NVARCHAR(10)   NOT NULL,   -- HOLDOUT / FORECAST
    passengers_actual    DECIMAL(14,0)  NULL,
    passengers_forecast  DECIMAL(14,0)  NOT NULL,
    lower_95             DECIMAL(14,0)  NOT NULL,
    upper_95             DECIMAL(14,0)  NOT NULL,
    model                NVARCHAR(60)   NOT NULL,
    CONSTRAINT pk_mining_forecast PRIMARY KEY (date_key, kind)
);
GO