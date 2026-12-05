/*
Migration: 20261205_0430_AddRowVersionToLeadsCustomersQuotes
Author: Andres Sosa
Date: 2026-12-05
Description: A [RowVersion] (rowversion) column on QAL.Leads, ACE.Customers and MAC.Quotes. SQL Server changes it on
             every write, so the API can refuse a save made from an old copy of the row (optimistic concurrency):
             the admin app sends back the version it loaded, and when someone else saved in between the API
             answers 409 instead of silently overwriting their changes. The audit triggers
             (trgAutoGen_Leads_CUD, trgAutoGen_Customers_CUD) list their columns, so they are unaffected.
             Run the AGC afterwards (needs the AGC fix that maps rowversion/timestamp to byte[] with [Timestamp]).
Dependencies:
  20261204_0100_AddNewConstructionPhases
Rollback:
  ALTER TABLE [QAL].[Leads] DROP COLUMN [RowVersion];
  ALTER TABLE [ACE].[Customers] DROP COLUMN [RowVersion];
  ALTER TABLE [MAC].[Quotes] DROP COLUMN [RowVersion];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261205_0430_AddRowVersionToLeadsCustomersQuotes';
Expected impact: one new 8-byte column per table, filled by SQL Server for existing rows. No data changes.
             Deploy this before the API that reads the column.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20261205_0430_AddRowVersionToLeadsCustomersQuotes';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF COL_LENGTH(N'QAL.Leads', N'RowVersion') IS NULL
    BEGIN
        ALTER TABLE [QAL].[Leads] ADD [RowVersion] [rowversion] NOT NULL;
        PRINT 'Added [QAL].[Leads].[RowVersion]';
    END;

    IF COL_LENGTH(N'ACE.Customers', N'RowVersion') IS NULL
    BEGIN
        ALTER TABLE [ACE].[Customers] ADD [RowVersion] [rowversion] NOT NULL;
        PRINT 'Added [ACE].[Customers].[RowVersion]';
    END;

    IF COL_LENGTH(N'MAC.Quotes', N'RowVersion') IS NULL
    BEGIN
        ALTER TABLE [MAC].[Quotes] ADD [RowVersion] [rowversion] NOT NULL;
        PRINT 'Added [MAC].[Quotes].[RowVersion]';
    END;

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'RowVersion on QAL.Leads, ACE.Customers and MAC.Quotes for optimistic concurrency',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
