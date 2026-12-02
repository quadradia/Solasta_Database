/*
Migration: 20261202_2000_AddMAC_QuoteLinesCustomRail
Author: Andres Sosa
Date: 2026-12-02
Description: Custom engineered rail on quotes (quadradia/Solasta_Database#80, quadradia/solasta-lighting-est-api#141).
               MAC.QuoteLines     LineType allows 'Custom': rail that is engineered for the job (for example a
                                  curved roofline), priced at the quote's rail price per foot (plus its color's
                                  adder) times PriceMultiplier. When it names a Location, its feet are taken off
                                  that location's rail row by the API, so they are not charged twice.
                                  New PriceMultiplier (decimal(9,4), NULL): the factor, set only on Custom lines
                                  and greater than 0 (the API's default is 3).
Dependencies:
  20261117_2230_AddMAC_QuoteBuilder
  20261128_1500_AddMAC_CameraCategory
Rollback:
  -- Only when no quote line is Custom:
  ALTER TABLE [MAC].[QuoteLines] DROP CONSTRAINT [CK_QuoteLines_PriceMultiplier];
  ALTER TABLE [MAC].[QuoteLines] DROP COLUMN [PriceMultiplier];
  -- Then put back CK_QuoteLines_LineType ('Rail', 'Fixed', 'AddOn', 'Camera').
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261202_2000_AddMAC_QuoteLinesCustomRail';
Expected impact: One CHECK constraint widened, one nullable column and its CHECK constraint added; no existing row changes.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20261202_2000_AddMAC_QuoteLinesCustomRail';

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'MAC.QuoteLines', N'U') IS NULL OR COL_LENGTH(N'MAC.QuoteLines', N'ItemDiscount') IS NULL
        THROW 50001, 'Custom rail needs MAC.QuoteLines with ItemDiscount (20261128_1500_AddMAC_CameraCategory).', 1;

    ---------------------------------------------------------------------------
    -- LineType 'Custom'
    ---------------------------------------------------------------------------
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_QuoteLines_LineType'
               AND [parent_object_id] = OBJECT_ID(N'MAC.QuoteLines'))
        ALTER TABLE [MAC].[QuoteLines] DROP CONSTRAINT [CK_QuoteLines_LineType];
    ALTER TABLE [MAC].[QuoteLines] WITH CHECK ADD CONSTRAINT [CK_QuoteLines_LineType]
        CHECK ([LineType] IN ('Rail', 'Fixed', 'AddOn', 'Camera', 'Custom'));

    ---------------------------------------------------------------------------
    -- MAC.QuoteLines.PriceMultiplier
    ---------------------------------------------------------------------------
    IF COL_LENGTH(N'MAC.QuoteLines', N'PriceMultiplier') IS NULL
        ALTER TABLE [MAC].[QuoteLines] ADD [PriceMultiplier] [decimal](9, 4) NULL;

    IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_QuoteLines_PriceMultiplier'
                   AND [parent_object_id] = OBJECT_ID(N'MAC.QuoteLines'))
        EXEC sys.sp_executesql N'ALTER TABLE [MAC].[QuoteLines] WITH CHECK ADD CONSTRAINT [CK_QuoteLines_PriceMultiplier]
            CHECK (([LineType] = ''Custom'' AND [PriceMultiplier] > 0) OR ([LineType] <> ''Custom'' AND [PriceMultiplier] IS NULL))';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'Custom engineered rail quote lines with a price multiplier', 1);

    COMMIT TRANSACTION;
    PRINT 'Migration completed successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
