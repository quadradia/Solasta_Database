/*
Migration: 20261204_0100_AddNewConstructionPhases
Author: Andres Sosa
Date: 2026-12-04
Description: Quoting new construction in two phases: a pre-wire while the house is framed, then the lights once the
             exterior is finished (quadradia/Solasta_Database#84, quadradia/solasta-lighting-est-api#151).
               MAC.Products       Category allows 'PreWire': pre-wire work, quoted one line each like an add-on.
               MAC.QuoteLines     LineType allows 'PreWire'; CK_QuoteLines_ItemDiscount lets PreWire lines carry an
                                  ItemDiscount like AddOn and Camera lines. A quote with PreWire lines is a two-phase
                                  quote: the pre-wire total plus the deposit percent of the rest is due at signing, the
                                  balance when the lights are installed (computed by the API, nothing stored).
               MAC.Invoices       New Phase (varchar(10), NULL): PreWire or Install when a signed quote is invoiced by
                                  phase; NULL for an invoice of the whole quote or one typed by staff.
               QAL.Leads          New-construction details: IsNewConstruction (bit, default 0), BuilderName,
                                  Subdivision, LotNumber, ExpectedFramingDate, ExpectedCompletionDate.
             Seeds one pre-wire product for the Solasta Lighting tenant (NC-PREWIRE, per foot of roofline).
Dependencies:
  20261120_0200_AddMAC_InvoicesAndPayments
  20261128_1500_AddMAC_CameraCategory
  20261202_2000_AddMAC_QuoteLinesCustomRail
Rollback:
  -- Only when no product, quote line or invoice uses the new values:
  DELETE FROM [MAC].[Products] WHERE [Category] = 'PreWire';
  ALTER TABLE [MAC].[Invoices] DROP CONSTRAINT [CK_Invoices_Phase];
  ALTER TABLE [MAC].[Invoices] DROP COLUMN [Phase];
  ALTER TABLE [QAL].[Leads] DROP CONSTRAINT [CK_Leads_ExpectedDates];
  ALTER TABLE [QAL].[Leads] DROP CONSTRAINT [DF_Leads_IsNewConstruction];
  ALTER TABLE [QAL].[Leads] DROP COLUMN [IsNewConstruction], [BuilderName], [Subdivision], [LotNumber],
      [ExpectedFramingDate], [ExpectedCompletionDate];
  -- Then put back CK_Products_Category ('Rail', 'Fixed', 'AddOn', 'Camera'),
  -- CK_QuoteLines_LineType ('Rail', 'Fixed', 'AddOn', 'Camera', 'Custom') and
  -- CK_QuoteLines_ItemDiscount (LineType IN ('AddOn', 'Camera')).
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261204_0100_AddNewConstructionPhases';
Expected impact: Three CHECK constraints widened, seven nullable or defaulted columns added, one product seeded;
                 no existing row changes.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20261204_0100_AddNewConstructionPhases';
    DECLARE @SolastaProxy VARCHAR(100) = 'SOLA:3176D:198205F5-C1E1-4D80-8BFB-C7C6688BFDB6';

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'MAC.Invoices', N'U') IS NULL OR COL_LENGTH(N'MAC.QuoteLines', N'PriceMultiplier') IS NULL
        THROW 50001, 'New-construction phases need MAC.Invoices (20261120_0200) and custom rail (20261202_2000).', 1;

    ---------------------------------------------------------------------------
    -- Product category and quote line type 'PreWire'
    ---------------------------------------------------------------------------
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_Products_Category'
               AND [parent_object_id] = OBJECT_ID(N'MAC.Products'))
        ALTER TABLE [MAC].[Products] DROP CONSTRAINT [CK_Products_Category];
    ALTER TABLE [MAC].[Products] WITH CHECK ADD CONSTRAINT [CK_Products_Category]
        CHECK ([Category] IN ('Rail', 'Fixed', 'AddOn', 'Camera', 'PreWire'));

    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_QuoteLines_LineType'
               AND [parent_object_id] = OBJECT_ID(N'MAC.QuoteLines'))
        ALTER TABLE [MAC].[QuoteLines] DROP CONSTRAINT [CK_QuoteLines_LineType];
    ALTER TABLE [MAC].[QuoteLines] WITH CHECK ADD CONSTRAINT [CK_QuoteLines_LineType]
        CHECK ([LineType] IN ('Rail', 'Fixed', 'AddOn', 'Camera', 'Custom', 'PreWire'));

    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_QuoteLines_ItemDiscount'
               AND [parent_object_id] = OBJECT_ID(N'MAC.QuoteLines'))
        ALTER TABLE [MAC].[QuoteLines] DROP CONSTRAINT [CK_QuoteLines_ItemDiscount];
    ALTER TABLE [MAC].[QuoteLines] WITH CHECK ADD CONSTRAINT [CK_QuoteLines_ItemDiscount]
        CHECK ([ItemDiscount] IS NULL OR ([ItemDiscount] >= 0 AND [LineType] IN ('AddOn', 'Camera', 'PreWire')));

    ---------------------------------------------------------------------------
    -- MAC.Invoices.Phase
    ---------------------------------------------------------------------------
    IF COL_LENGTH(N'MAC.Invoices', N'Phase') IS NULL
        ALTER TABLE [MAC].[Invoices] ADD [Phase] [varchar](10) NULL;

    IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_Invoices_Phase'
                   AND [parent_object_id] = OBJECT_ID(N'MAC.Invoices'))
        EXEC sys.sp_executesql N'ALTER TABLE [MAC].[Invoices] WITH CHECK ADD CONSTRAINT [CK_Invoices_Phase]
            CHECK ([Phase] IS NULL OR ([Phase] IN (''PreWire'', ''Install'') AND [QuoteId] IS NOT NULL))';

    ---------------------------------------------------------------------------
    -- QAL.Leads new-construction details
    ---------------------------------------------------------------------------
    IF COL_LENGTH(N'QAL.Leads', N'IsNewConstruction') IS NULL
        ALTER TABLE [QAL].[Leads] ADD [IsNewConstruction] [bit] NOT NULL
            CONSTRAINT [DF_Leads_IsNewConstruction] DEFAULT ((0));
    IF COL_LENGTH(N'QAL.Leads', N'BuilderName') IS NULL
        ALTER TABLE [QAL].[Leads] ADD [BuilderName] [nvarchar](150) NULL;
    IF COL_LENGTH(N'QAL.Leads', N'Subdivision') IS NULL
        ALTER TABLE [QAL].[Leads] ADD [Subdivision] [nvarchar](100) NULL;
    IF COL_LENGTH(N'QAL.Leads', N'LotNumber') IS NULL
        ALTER TABLE [QAL].[Leads] ADD [LotNumber] [nvarchar](30) NULL;
    IF COL_LENGTH(N'QAL.Leads', N'ExpectedFramingDate') IS NULL
        ALTER TABLE [QAL].[Leads] ADD [ExpectedFramingDate] [date] NULL;
    IF COL_LENGTH(N'QAL.Leads', N'ExpectedCompletionDate') IS NULL
        ALTER TABLE [QAL].[Leads] ADD [ExpectedCompletionDate] [date] NULL;

    IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_Leads_ExpectedDates'
                   AND [parent_object_id] = OBJECT_ID(N'QAL.Leads'))
        EXEC sys.sp_executesql N'ALTER TABLE [QAL].[Leads] WITH CHECK ADD CONSTRAINT [CK_Leads_ExpectedDates]
            CHECK ([ExpectedFramingDate] IS NULL OR [ExpectedCompletionDate] IS NULL
                   OR [ExpectedCompletionDate] >= [ExpectedFramingDate])';

    ---------------------------------------------------------------------------
    -- Seed the Solasta Lighting tenant's pre-wire product
    ---------------------------------------------------------------------------
    DECLARE @TenantId INT = (SELECT [DealerTenantID] FROM [ACC].[DealerTenants] WHERE [Proxy] = @SolastaProxy);
    IF @TenantId IS NULL
        PRINT 'Solasta Lighting tenant not found; skipping the pre-wire seed.';
    ELSE IF NOT EXISTS (SELECT 1 FROM [MAC].[Products] WHERE [DealerTenantId] = @TenantId AND [Sku] = 'NC-PREWIRE')
        -- Per foot of roofline: the wire runs to the eaves, the controller's power and the boxes, before drywall.
        INSERT INTO [MAC].[Products]
            ([DealerTenantId], [Sku], [Name], [Category], [Unit], [PricePerUnit], [InstallCostPerUnit], [ProductCostPerUnit],
             [SortOrder], [IsPublic])
        VALUES (@TenantId, 'NC-PREWIRE', N'New Construction Pre-Wire (during framing)', 'PreWire', 'ft', 4.00, NULL, NULL, 90, 0);

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'New construction: pre-wire quote lines, invoices by phase and lead details', 1);

    COMMIT TRANSACTION;
    PRINT 'Migration completed successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
