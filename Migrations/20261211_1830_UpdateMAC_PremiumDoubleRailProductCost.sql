/*
Migration: 20261211_1830_UpdateMAC_PremiumDoubleRailProductCost
Author: Andres Sosa
Date: 2026-12-11
Description: Sets the product cost of Premium Double Rail (D002) to $12.50 per foot for the Solasta Lighting
             tenant. The pricing catalog seed (20261117_0330) left it NULL because the workbook had none, so
             the quote builder showed its product cost as unknown. Draft quotes for D002 that copied the
             missing cost get it too; Sent, Signed and older quotes keep what they were priced with.
             Data only: no table or column changes, so the AutoGenerator output does not change.
Dependencies:
  20261106_1600_SeedACC_SolastaLightingTenant
  20261117_0330_CreateMAC_PricingCatalog
  20261117_2230_AddMAC_QuoteBuilder
Expected impact: one MAC.Products row; D002 Draft quotes with no product cost.
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261211_1830_UpdateMAC_PremiumDoubleRailProductCost';
    DECLARE @SolastaProxy VARCHAR(100) = 'SOLA:3176D:198205F5-C1E1-4D80-8BFB-C7C6688BFDB6';
    DECLARE @ProductCost DECIMAL(19, 4) = 12.50;

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    DECLARE @TenantId INT = (SELECT [DealerTenantID] FROM [ACC].[DealerTenants] WHERE [Proxy] = @SolastaProxy);
    IF @TenantId IS NULL
        THROW 50001, 'The Solasta Lighting tenant is missing. Apply 20261106_1600_SeedACC_SolastaLightingTenant first.', 1;

    UPDATE [MAC].[Products]
    SET [ProductCostPerUnit] = @ProductCost, [ModifiedDate] = SYSDATETIMEOFFSET()
    WHERE [DealerTenantId] = @TenantId AND [Sku] = 'D002' AND [ProductCostPerUnit] IS NULL;
    PRINT CONCAT('Products updated: ', @@ROWCOUNT);

    UPDATE [MAC].[Quotes]
    SET [ProductCostPerFoot] = @ProductCost, [ModifiedDate] = SYSDATETIMEOFFSET()
    WHERE [DealerTenantId] = @TenantId AND [ProductSku] = 'D002' AND [Status] = N'Draft' AND [ProductCostPerFoot] IS NULL;
    PRINT CONCAT('Draft quotes updated: ', @@ROWCOUNT);

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'Premium Double Rail product cost $12.50/ft', 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

/*
ROLLBACK SCRIPT:
-- BEGIN TRANSACTION;
-- UPDATE [MAC].[Products] SET [ProductCostPerUnit] = NULL WHERE [Sku] = 'D002'
--     AND [DealerTenantId] = (SELECT [DealerTenantID] FROM [ACC].[DealerTenants] WHERE [Proxy] = 'SOLA:3176D:198205F5-C1E1-4D80-8BFB-C7C6688BFDB6');
-- DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261211_1830_UpdateMAC_PremiumDoubleRailProductCost';
-- COMMIT TRANSACTION;
*/
