/*
Migration: 20261202_2015_AddMAC_QuotesPerFootOnCustomRail
Author: Andres Sosa
Date: 2026-12-02
Description: Lets a quote's per-foot discount (promo or typed) also come off its custom engineered rail
             (quadradia/solasta-lighting-est-api#141).
               MAC.Quotes         New PerFootAppliesToCustomRail (bit, NOT NULL, default 0). When 1, the
                                  per-foot discount is taken off every foot of the quote's Custom lines too;
                                  when 0 (every existing quote) it only comes off plain rail, as before.
Dependencies:
  20261117_2230_AddMAC_QuoteBuilder
  20261202_2000_AddMAC_QuoteLinesCustomRail
Rollback:
  ALTER TABLE [MAC].[Quotes] DROP CONSTRAINT [DF_Quotes_PerFootAppliesToCustomRail];
  ALTER TABLE [MAC].[Quotes] DROP COLUMN [PerFootAppliesToCustomRail];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261202_2015_AddMAC_QuotesPerFootOnCustomRail';
Expected impact: One NOT NULL bit column with a default of 0 added to MAC.Quotes; no existing quote reprices.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20261202_2015_AddMAC_QuotesPerFootOnCustomRail';

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'MAC.Quotes', N'U') IS NULL OR COL_LENGTH(N'MAC.QuoteLines', N'PriceMultiplier') IS NULL
        THROW 50001, 'Needs MAC.Quotes and custom rail (20261202_2000_AddMAC_QuoteLinesCustomRail).', 1;

    IF COL_LENGTH(N'MAC.Quotes', N'PerFootAppliesToCustomRail') IS NULL
        ALTER TABLE [MAC].[Quotes] ADD [PerFootAppliesToCustomRail] [bit] NOT NULL
            CONSTRAINT [DF_Quotes_PerFootAppliesToCustomRail] DEFAULT ((0));

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'Quote option: per-foot discount also on custom engineered rail', 1);

    COMMIT TRANSACTION;
    PRINT 'Migration completed successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
