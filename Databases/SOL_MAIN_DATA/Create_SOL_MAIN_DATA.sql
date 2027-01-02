/*******************************************************************************
 * Database: SOL_MAIN_DATA
 * Description: Large reference data kept out of SOL_MAIN (its backups and size), on the same SQL Server.
 *              Each kind of data has its own schema. Nothing here is tenant data.
 *                GEO                  Map data.
 *                GEO.BuildingOutlines Our own copy of Overture Maps building outlines (OpenStreetMap, Esri
 *                                     Community Maps and Microsoft footprints), filed under each 1/500-degree
 *                                     grid cell a building's box touches. Loaded by Scripts/BuildingOutlines;
 *                                     the API reads it through SOL_MAIN's MAC.vwBuildingOutlines.
 *              Safe to run again: it only creates what is missing. Run it connected to master, as an administrator
 *              (sysadmin, or dbcreator for a new database; the deploy login is db_owner of SOL_MAIN only); the deploy
 *              wrapper Scripts/deploy/Deploy_20270102_1845_SOL_MAIN_DATA_BuildingOutlines.ps1 does, before the
 *              SOL_MAIN migration that adds the view.
 *              The API's SQL login (solasta-api, when it exists on this server) gets read access to GEO:
 *              a view that reads another database needs the caller to be a user there too.
 *              Recovery model SIMPLE: everything here can be loaded again from its source.
 *              License: Overture's buildings are ODbL; whatever shows a measurement from them credits
 *              "© OpenStreetMap contributors, Overture Maps Foundation".
 * Author: Andres Sosa
 * Created: 2027-01-02
 * Rollback (after the SOL_MAIN view is dropped): DROP DATABASE [SOL_MAIN_DATA];
 ******************************************************************************/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_ID(N'SOL_MAIN_DATA') IS NULL
BEGIN
    CREATE DATABASE [SOL_MAIN_DATA];
    IF DB_ID(N'SOL_MAIN_DATA') IS NULL
        THROW 50000, 'SOL_MAIN_DATA was not created. Run this as an administrator (sysadmin or dbcreator).', 1;
    ALTER DATABASE [SOL_MAIN_DATA] SET RECOVERY SIMPLE;
    PRINT 'Created database [SOL_MAIN_DATA] (recovery SIMPLE)';
END;
GO

USE [SOL_MAIN_DATA];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF SCHEMA_ID(N'GEO') IS NULL
    EXEC (N'CREATE SCHEMA [GEO] AUTHORIZATION [dbo]');
GO

IF OBJECT_ID(N'GEO.BuildingOutlines', N'U') IS NULL
BEGIN
    CREATE TABLE [GEO].[BuildingOutlines]
    (
        [BuildingOutlineID] [bigint] IDENTITY(1,1) NOT NULL,
        -- (floor(latitude * 500) + 45000) * 1000000 + floor(longitude * 500) + 90000. A cell is about 220 m north
        -- to south and 170 m east to west in Utah. A building is filed once in each cell its bounding box
        -- touches, so a lookup only reads the cells around the point.
        [GridCell] [bigint] NOT NULL,
        -- The building's Overture id (GERS), the same in every cell it is filed in.
        [SourceId] [varchar](64) NOT NULL,
        -- Where Overture got it: OpenStreetMap, Esri Community Maps, Microsoft ML Buildings, ...
        [Source] [varchar](50) NOT NULL,
        -- The Overture release it came from, such as 2026-12-16.0. A refresh loads the new one, then deletes the old.
        [Release] [varchar](20) NOT NULL,
        -- The outer ring as JSON [[latitude, longitude], ...], first point repeated last.
        [Points] [varchar](max) NOT NULL,
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_BuildingOutlines_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_BuildingOutlines_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuildingOutlines_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_BuildingOutlines_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuildingOutlines_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_BuildingOutlines_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuildingOutlines_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_BuildingOutlines] PRIMARY KEY NONCLUSTERED ([BuildingOutlineID] ASC)
    );
    PRINT 'Created [GEO].[BuildingOutlines]';
END;
GO

-- Clustered by cell, so the rows around an address are read together. Page compression makes Utah about 0.5 GB
-- instead of 1.3 GB; the loader rebuilds the index after a load so every page is compressed.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'GEO.BuildingOutlines') AND [name] = N'IX_BuildingOutlines_Cell')
    CREATE CLUSTERED INDEX [IX_BuildingOutlines_Cell] ON [GEO].[BuildingOutlines] ([GridCell]) WITH (DATA_COMPRESSION = PAGE);
GO

-- The API's login reads GEO (through SOL_MAIN's MAC.vwBuildingOutlines). Only where that login exists: a
-- developer's local API usually signs in with Windows auth as an administrator.
IF SUSER_ID(N'solasta-api') IS NOT NULL AND DATABASE_PRINCIPAL_ID(N'solasta-api') IS NULL
BEGIN
    CREATE USER [solasta-api] FOR LOGIN [solasta-api];
    PRINT 'Created user [solasta-api]';
END;
IF DATABASE_PRINCIPAL_ID(N'solasta-api') IS NOT NULL
    GRANT SELECT ON SCHEMA::[GEO] TO [solasta-api];
GO

-- The deploy login (solasta-deploy, Scripts/deploy/New-DeployLogin.ps1) owns SOL_MAIN_DATA too, so the SOL_MAIN
-- migration can see GEO.BuildingOutlines and Load-BuildingOutlines.ps1 can load it with -CredentialName Prod.
IF SUSER_ID(N'solasta-deploy') IS NOT NULL AND DATABASE_PRINCIPAL_ID(N'solasta-deploy') IS NULL
BEGIN
    CREATE USER [solasta-deploy] FOR LOGIN [solasta-deploy];
    PRINT 'Created user [solasta-deploy]';
END;
IF DATABASE_PRINCIPAL_ID(N'solasta-deploy') IS NOT NULL
    ALTER ROLE [db_owner] ADD MEMBER [solasta-deploy];
GO

PRINT 'SOL_MAIN_DATA is ready.';
GO
