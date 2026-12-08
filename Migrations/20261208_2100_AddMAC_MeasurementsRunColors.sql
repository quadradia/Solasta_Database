/*
Migration: 20261208_2100_AddMAC_MeasurementsRunColors
Author: Andres Sosa
Date: 2026-12-08
Description: MAC.Measurements.RunColors keeps the color staff picked for each run of a measurement, as JSON of run
             number to #RRGGBB ({"1":"#f2b84b","2":"#4fc3f7"}). The admin app's Measure on map, the Measurement
             page and the KML the API writes for a map measurement all use it, so a run is the same color everywhere
             (and in screenshots for a quote). NULL = the default palette.
Dependencies:
  20261117_0400_CreateMAC_Measurements
Rollback:
  ALTER TABLE [MAC].[Measurements] DROP COLUMN [RunColors];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261208_2100_AddMAC_MeasurementsRunColors';
Expected impact: one new nullable column on MAC.Measurements. No data changes.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20261208_2100_AddMAC_MeasurementsRunColors';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF COL_LENGTH(N'MAC.Measurements', N'RunColors') IS NULL
    BEGIN
        ALTER TABLE [MAC].[Measurements] ADD [RunColors] [nvarchar](2000) NULL;
        PRINT 'Added [MAC].[Measurements].[RunColors]';
    END;

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'MAC.Measurements.RunColors for run colors staff pick',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
