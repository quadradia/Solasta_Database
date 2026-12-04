/*
Migration: 20261204_0810_AddACC_UsersIsServiceAccount
Author: Andres Sosa
Date: 2026-12-04
Description: ACC.Users.IsServiceAccount marks the users that integrations sign in as (the marketing Worker, GoHighLevel,
             Twilio and Meta webhooks, the Vista item import, the public MCP dealers), so the admin app's
             Settings > Users page lists people only and never lets staff invite, change or turn off one of them.
             Marked here: C1431C18-C4DC-4804-9050-EFFC611EAD8C (20261111_1700, the Worker, GoHighLevel, Twilio and
             Meta service user), D9F6669F-7A99-400D-870D-7D6FFB78E085 (20261126_0200, Vista import) and every
             ACC.DealerPublicProfiles.ServiceUserId (20261121_1500). A new service user's seed migration sets it to 1.
Dependencies:
  20261111_1700_SeedACC_MarketingWorkerServiceUser
  20261121_1500_AddPublicEstimatesForMcp
  20261126_0200_SeedACC_VistaImportServiceUser
Rollback:
  ALTER TABLE [ACC].[Users] DROP CONSTRAINT [DF_Users_IsServiceAccount];
  ALTER TABLE [ACC].[Users] DROP COLUMN [IsServiceAccount];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261204_0810_AddACC_UsersIsServiceAccount';
Expected impact: one new column on ACC.Users, 0 for every user except the service users above. No other data changes.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20261204_0810_AddACC_UsersIsServiceAccount';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF COL_LENGTH(N'ACC.Users', N'IsServiceAccount') IS NULL
    BEGIN
        ALTER TABLE [ACC].[Users] ADD [IsServiceAccount] [bit] NOT NULL
            CONSTRAINT [DF_Users_IsServiceAccount] DEFAULT (0) WITH VALUES;
        PRINT 'Added [ACC].[Users].[IsServiceAccount]';
    END;

    -- Dynamic SQL: the column did not exist when this batch was compiled.
    EXEC sys.sp_executesql N'
        UPDATE U SET [IsServiceAccount] = 1
        FROM [ACC].[Users] AS U
        WHERE U.[IsServiceAccount] = 0
          AND (U.[UserID] IN (''C1431C18-C4DC-4804-9050-EFFC611EAD8C'', ''D9F6669F-7A99-400D-870D-7D6FFB78E085'')
               OR EXISTS (SELECT 1 FROM [ACC].[DealerPublicProfiles] AS P WHERE P.[ServiceUserId] = U.[UserID]));
        PRINT CONCAT(''Marked '', @@ROWCOUNT, '' service users'');';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'ACC.Users.IsServiceAccount for integration users',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
