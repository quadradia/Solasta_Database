/*
Migration: 20270102_1845_CreateMAC_vwBuildingOutlines
Author: Andres Sosa
Date: 2027-01-02
Description: Our own copy of building outlines, so the public AI quoting server can measure a home that
             OpenStreetMap has not drawn. The outlines live in their own database, SOL_MAIN_DATA (schema GEO,
             Databases/SOL_MAIN_DATA/Create_SOL_MAIN_DATA.sql), so they never grow SOL_MAIN or its backups.
               MAC.vwBuildingOutlines  The active rows of SOL_MAIN_DATA.GEO.BuildingOutlines. The API reads the
                                       few grid cells around an address through it (GET
                                       api/public/building-outlines), with its one SOL_MAIN connection, and the
                                       AGC generates its model like any other view.
             Not tenant data: outlines are public map data, the same for every dealer.
             After applying it, run the AGC (--profile solasta): MAC is already in the profile.
Dependencies: database SOL_MAIN_DATA with GEO.BuildingOutlines (run Create_SOL_MAIN_DATA.sql first; the deploy
              wrapper does).
Rollback:
  DROP VIEW [MAC].[vwBuildingOutlines];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20270102_1845_CreateMAC_vwBuildingOutlines';
Expected impact: one new view. Nothing existing changes.
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20270102_1845_CreateMAC_vwBuildingOutlines';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'SOL_MAIN_DATA.GEO.BuildingOutlines', N'U') IS NULL
        THROW 50000, 'SOL_MAIN_DATA.GEO.BuildingOutlines is missing. Run Databases/SOL_MAIN_DATA/Create_SOL_MAIN_DATA.sql first.', 1;

    EXEC (N'CREATE OR ALTER VIEW [MAC].[vwBuildingOutlines]
AS
    SELECT B.[BuildingOutlineID], B.[GridCell], B.[SourceId], B.[Source], B.[Release], B.[Points]
    FROM [SOL_MAIN_DATA].[GEO].[BuildingOutlines] AS B
    WHERE B.[IsActive] = 1 AND B.[IsDeleted] = 0;');
    PRINT 'Created [MAC].[vwBuildingOutlines]';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'MAC.vwBuildingOutlines over SOL_MAIN_DATA.GEO.BuildingOutlines, for address estimates.',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'FAILED: ' + LEFT(@ErrorMessage, 490), 0);
    PRINT 'Migration failed: ' + @ErrorMessage;
    THROW;
END CATCH;
GO
