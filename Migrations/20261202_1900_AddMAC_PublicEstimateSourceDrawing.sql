/*
Migration: 20261202_1900_AddMAC_PublicEstimateSourceDrawing
Author: Andres Sosa
Date: 2026-12-02
Description: Lets MAC.PublicEstimates.Source be 'Drawing': a price range the public AI quoting MCP server got from
             the roof plan of an architectural drawing set (PDF) sent to POST api/public/{dealer}/drawing-estimates.
             The stored PDF's DOC proxy and the takeoff summary go in DetailJson.
Dependencies:
  20261121_1500_AddPublicEstimatesForMcp
Rollback:
  (only once no row has Source 'Drawing')
  ALTER TABLE [MAC].[PublicEstimates] DROP CONSTRAINT [CK_PublicEstimates_Source];
  ALTER TABLE [MAC].[PublicEstimates] WITH CHECK ADD CONSTRAINT [CK_PublicEstimates_Source] CHECK ([Source] IN ('Footprint', 'Kml', 'Typed'));
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261202_1900_AddMAC_PublicEstimateSourceDrawing';
Expected impact: The CHECK constraint is replaced; no data changes. No generated code changes (Source is already
  varchar(10)).
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261202_1900_AddMAC_PublicEstimateSourceDrawing';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'MAC.PublicEstimates', N'U') IS NULL
        THROW 50001, 'Run 20261121_1500_AddPublicEstimatesForMcp first.', 1;

    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_PublicEstimates_Source'
                                                     AND [parent_object_id] = OBJECT_ID(N'MAC.PublicEstimates'))
        ALTER TABLE [MAC].[PublicEstimates] DROP CONSTRAINT [CK_PublicEstimates_Source];

    ALTER TABLE [MAC].[PublicEstimates] WITH CHECK
        ADD CONSTRAINT [CK_PublicEstimates_Source] CHECK ([Source] IN ('Footprint', 'Kml', 'Typed', 'Drawing'));

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'Allow MAC.PublicEstimates.Source Drawing (estimates from architectural drawing sets)',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
