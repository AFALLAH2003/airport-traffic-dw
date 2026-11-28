/* =====================================================================
   A2 - 01_create_database.sql
   Creates the ONDA_DW database. Data files go on the external SSD
   (folder _sqldata inside the repo, never pushed to git).
   Run in SSMS (connected to localhost, Windows authentication).
   ===================================================================== */

-- Limit SQL Server memory (machine has 4 GB RAM)
EXEC sp_configure 'show advanced options', 1; RECONFIGURE;
EXEC sp_configure 'max server memory (MB)', 1024; RECONFIGURE;
GO

USE master;
GO

IF DB_ID(N'ONDA_DW') IS NULL
BEGIN
    CREATE DATABASE ONDA_DW
    ON PRIMARY
    (
        NAME = N'ONDA_DW',
        FILENAME = N'O:\University\SID\S1\Entrepôt de données et fouille de données\project\airport-traffic-dw\_sqldata\ONDA_DW.mdf',
        SIZE = 64MB, FILEGROWTH = 32MB
    )
    LOG ON
    (
        NAME = N'ONDA_DW_log',
        FILENAME = N'O:\University\SID\S1\Entrepôt de données et fouille de données\project\airport-traffic-dw\_sqldata\ONDA_DW_log.ldf',
        SIZE = 32MB, FILEGROWTH = 16MB
    );
    ALTER DATABASE ONDA_DW SET RECOVERY SIMPLE;   -- no log backups needed for a student project
END
GO

SELECT name, physical_name FROM ONDA_DW.sys.database_files;
GO
