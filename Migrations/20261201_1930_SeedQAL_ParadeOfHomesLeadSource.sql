/*
Migration: 20261201_1930_SeedQAL_ParadeOfHomesLeadSource
Author: Andres Sosa
Date: 2026-12-01
Description: Adds the lead source 'Parade of Homes' for the Solasta Lighting tenant. Solasta lights
             Parade of Homes houses and runs a booth inside them during the event; visitors scan a QR
             code that opens the website's /parade page, and the quote form there sends
             campaign 'parade-of-homes' and the home it came from. The Solasta API files those leads
             under this source (and falls back to 'Website' when the row is missing).
             Data only: no table or column changes, so the AutoGenerator output does not change.
Dependencies:
  20261106_1600_SeedACC_SolastaLightingTenant
  20261117_0340_AddQAL_LeadIntake
Expected impact: one new QAL.LeadSources row.
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261201_1930_SeedQAL_ParadeOfHomesLeadSource';
    DECLARE @SolastaProxy VARCHAR(100) = 'SOLA:3176D:198205F5-C1E1-4D80-8BFB-C7C6688BFDB6';

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    DECLARE @TenantId INT = (SELECT [DealerTenantID] FROM [ACC].[DealerTenants] WHERE [Proxy] = @SolastaProxy);
    IF @TenantId IS NULL
        THROW 50001, 'The Solasta Lighting tenant is missing. Apply 20261106_1600_SeedACC_SolastaLightingTenant first.', 1;

    IF EXISTS (SELECT 1 FROM [QAL].[LeadSources] WHERE [DealerTenantId] = @TenantId AND [LeadSourceName] = N'Parade of Homes')
        PRINT 'Lead source Parade of Homes already exists';
    ELSE
    BEGIN
        INSERT INTO [QAL].[LeadSources] ([DealerTenantId], [LeadSourceName], [IsActive], [IsDeleted])
        VALUES (@TenantId, N'Parade of Homes', 1, 0);
        PRINT 'Added lead source Parade of Homes';
    END;

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'Seed the Parade of Homes lead source', 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

/*
ROLLBACK SCRIPT (only if no lead uses the source yet):
-- BEGIN TRANSACTION;
-- DELETE FROM [QAL].[LeadSources] WHERE [LeadSourceName] = N'Parade of Homes'
--     AND [DealerTenantId] = (SELECT [DealerTenantID] FROM [ACC].[DealerTenants] WHERE [Proxy] = 'SOLA:3176D:198205F5-C1E1-4D80-8BFB-C7C6688BFDB6');
-- DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261201_1930_SeedQAL_ParadeOfHomesLeadSource';
-- COMMIT TRANSACTION;
*/
