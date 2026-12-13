/*
Migration: 20261213_0600_AddCardSurcharge
Author: Andres Sosa
Date: 2026-12-13
Description: A surcharge on credit card payments (3% for Solasta), charged only on cards the gateway's BIN lookup
             reports as CREDIT; debit, prepaid and unknown cards pay no surcharge (card network rules).
             - MCH.DealerGatewaySettings.CardSurchargePercent: the surcharge as a fraction (0.0300 = 3%), NULL = none.
               At most 3%, the Visa cap.
             - MCH.TransactionRequests.SurchargeAmount: the part of Amount that is the surcharge (Amount is what the
               card was charged, surcharge included). CardFundingSource: what the BIN lookup said (CREDIT, DEBIT,
               PREPAID, ...), NULL when not looked up.
             - MAC.Payments.SurchargeAmount: the part of Amount that is the surcharge. It is never applied to an
               invoice: CK_Payments_Amounts now keeps AmountApplied <= Amount - SurchargeAmount.
             Existing rows get 0 / NULL, so nothing changes for them.
             Run the AutoGenerator afterwards: the three generated models get the new columns.
Dependencies:
  20261120_0200_AddMAC_InvoicesAndPayments
  20261120_0400_CreateMCH_MerchantServices
Expected impact: three nullable or defaulted columns and two check constraints; no rows change.
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261213_0600_AddCardSurcharge';

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'[MAC].[Payments]', N'U') IS NULL
        THROW 50001, 'MAC.Payments is missing. Apply 20261120_0200_AddMAC_InvoicesAndPayments first.', 1;
    IF OBJECT_ID(N'[MCH].[TransactionRequests]', N'U') IS NULL OR OBJECT_ID(N'[MCH].[DealerGatewaySettings]', N'U') IS NULL
        THROW 50001, 'The MCH tables are missing. Apply 20261120_0400_CreateMCH_MerchantServices first.', 1;

    -- MCH.DealerGatewaySettings.CardSurchargePercent
    IF COL_LENGTH(N'MCH.DealerGatewaySettings', N'CardSurchargePercent') IS NULL
    BEGIN
        ALTER TABLE [MCH].[DealerGatewaySettings] ADD [CardSurchargePercent] [decimal](5, 4) NULL;
        PRINT 'Added MCH.DealerGatewaySettings.CardSurchargePercent.';
    END;
    IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_DealerGatewaySettings_CardSurchargePercent')
        EXEC (N'ALTER TABLE [MCH].[DealerGatewaySettings] WITH CHECK ADD CONSTRAINT [CK_DealerGatewaySettings_CardSurchargePercent]
                CHECK ([CardSurchargePercent] IS NULL OR ([CardSurchargePercent] > 0 AND [CardSurchargePercent] <= 0.03));');

    -- MCH.TransactionRequests.SurchargeAmount, CardFundingSource
    IF COL_LENGTH(N'MCH.TransactionRequests', N'SurchargeAmount') IS NULL
    BEGIN
        ALTER TABLE [MCH].[TransactionRequests] ADD [SurchargeAmount] [decimal](18, 2) NOT NULL
            CONSTRAINT [DF_TransactionRequests_SurchargeAmount] DEFAULT ((0));
        PRINT 'Added MCH.TransactionRequests.SurchargeAmount.';
    END;
    IF COL_LENGTH(N'MCH.TransactionRequests', N'CardFundingSource') IS NULL
    BEGIN
        ALTER TABLE [MCH].[TransactionRequests] ADD [CardFundingSource] [varchar](20) NULL;
        PRINT 'Added MCH.TransactionRequests.CardFundingSource.';
    END;
    IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_TransactionRequests_SurchargeAmount')
        EXEC (N'ALTER TABLE [MCH].[TransactionRequests] WITH CHECK ADD CONSTRAINT [CK_TransactionRequests_SurchargeAmount]
                CHECK ([SurchargeAmount] >= 0 AND [SurchargeAmount] < [Amount]);');

    -- MAC.Payments.SurchargeAmount
    IF COL_LENGTH(N'MAC.Payments', N'SurchargeAmount') IS NULL
    BEGIN
        ALTER TABLE [MAC].[Payments] ADD [SurchargeAmount] [decimal](18, 2) NOT NULL
            CONSTRAINT [DF_Payments_SurchargeAmount] DEFAULT ((0));
        PRINT 'Added MAC.Payments.SurchargeAmount.';
    END;
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_Payments_Amounts' AND [parent_object_id] = OBJECT_ID(N'[MAC].[Payments]'))
        ALTER TABLE [MAC].[Payments] DROP CONSTRAINT [CK_Payments_Amounts];
    EXEC (N'ALTER TABLE [MAC].[Payments] WITH CHECK ADD CONSTRAINT [CK_Payments_Amounts]
            CHECK ([Amount] > 0 AND [SurchargeAmount] >= 0 AND [SurchargeAmount] < [Amount]
                   AND [AmountApplied] >= 0 AND [AmountApplied] <= [Amount] - [SurchargeAmount]);');
    PRINT 'CK_Payments_Amounts keeps the surcharge out of AmountApplied.';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'Credit card surcharge: setting, surcharge on card requests and payments', 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

/*
ROLLBACK SCRIPT (loses the surcharge amounts recorded since; roll back the API first):
-- BEGIN TRANSACTION;
-- ALTER TABLE [MAC].[Payments] DROP CONSTRAINT [CK_Payments_Amounts];
-- ALTER TABLE [MAC].[Payments] DROP CONSTRAINT [DF_Payments_SurchargeAmount];
-- ALTER TABLE [MAC].[Payments] DROP COLUMN [SurchargeAmount];
-- ALTER TABLE [MAC].[Payments] WITH CHECK ADD CONSTRAINT [CK_Payments_Amounts]
--     CHECK ([Amount] > 0 AND [AmountApplied] >= 0 AND [AmountApplied] <= [Amount]);
-- ALTER TABLE [MCH].[TransactionRequests] DROP CONSTRAINT [CK_TransactionRequests_SurchargeAmount];
-- ALTER TABLE [MCH].[TransactionRequests] DROP CONSTRAINT [DF_TransactionRequests_SurchargeAmount];
-- ALTER TABLE [MCH].[TransactionRequests] DROP COLUMN [SurchargeAmount], [CardFundingSource];
-- ALTER TABLE [MCH].[DealerGatewaySettings] DROP CONSTRAINT [CK_DealerGatewaySettings_CardSurchargePercent];
-- ALTER TABLE [MCH].[DealerGatewaySettings] DROP COLUMN [CardSurchargePercent];
-- DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261213_0600_AddCardSurcharge';
-- COMMIT TRANSACTION;
*/
