/*
Migration: 20261209_1900_AddQAL_Builders
Author: Andres Sosa
Date: 2026-12-09
Description: The builder program for new construction (quadradia/Solasta_Database#96, phase 2 after #84).
               QAL.Builders       a home builder Solasta works with: contact, billing email and address, and its
                                  terms. DiscountPercent and DepositPercent (fractions, like MAC.Quotes) are copied
                                  onto each new quote for one of its lots; staff can still change them on the quote.
                                  BillToBuilder: invoices of its lots bill the builder instead of the homeowner.
                                  Proxy prefix QLBD.
               QAL.BuilderPlans   a builder's floor plan (and elevation): its drawing set (DOC.Documents) and the
                                  reviewed measurement (MAC.Measurements, on any lead) that new lots on the plan copy.
                                  Proxy prefix QLBP.
               QAL.Leads          BuilderId and BuilderPlanId: the lot belongs to a builder in the program and is built
                                  from one of its plans. BuilderName (free text) stays for builders not in the program.
               MAC.Invoices       BuilderId: the invoice bills that builder (for the builder's open balance).
Dependencies:
  20261204_0100_AddNewConstructionPhases (QAL.Leads new-construction columns)
  20261117_0400_CreateMAC_Measurements (MAC.Measurements)
  20261120_0200_AddMAC_InvoicesAndPayments (MAC.Invoices)
Rollback:
  ALTER TABLE [MAC].[Invoices] DROP CONSTRAINT [FK_Invoices_Builders];
  DROP INDEX [IX_Invoices_BuilderId] ON [MAC].[Invoices];
  ALTER TABLE [MAC].[Invoices] DROP COLUMN [BuilderId];
  ALTER TABLE [QAL].[Leads] DROP CONSTRAINT [FK_Leads_BuilderPlans];
  ALTER TABLE [QAL].[Leads] DROP CONSTRAINT [FK_Leads_Builders];
  DROP INDEX [IX_Leads_BuilderId] ON [QAL].[Leads];
  ALTER TABLE [QAL].[Leads] DROP COLUMN [BuilderPlanId], [BuilderId];
  DROP TABLE [QAL].[BuilderPlans];
  DROP TABLE [QAL].[Builders];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261209_1900_AddQAL_Builders';
Expected impact: two new, empty tables and three nullable columns. No existing row changes.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20261209_1900_AddQAL_Builders';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF COL_LENGTH(N'QAL.Leads', N'IsNewConstruction') IS NULL OR OBJECT_ID(N'MAC.Measurements', N'U') IS NULL
       OR OBJECT_ID(N'MAC.Invoices', N'U') IS NULL OR OBJECT_ID(N'DOC.Documents', N'U') IS NULL
        THROW 50001, 'The builder program needs new-construction leads (20261204_0100), MAC.Measurements, MAC.Invoices and DOC.Documents.', 1;

    ---------------------------------------------------------------------------
    -- QAL.Builders
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'QAL.Builders', N'U') IS NULL
    BEGIN
        CREATE TABLE [QAL].[Builders]
        (
            [BuilderID] [int] IDENTITY(1,1) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            [Proxy] [nvarchar](100) NOT NULL,
            [PartKey] [varchar](6) NOT NULL,
            -- The company, e.g. "Ivory Homes". Unique per tenant among active builders.
            [Name] [nvarchar](150) NOT NULL,
            [ContactName] [nvarchar](100) NULL,
            [Email] [varchar](256) NULL,
            -- E.164, like MSG.Conversations.
            [Phone] [varchar](20) NULL,
            -- Where invoices go, when not the contact's email.
            [BillingEmail] [varchar](256) NULL,
            [BillingAddress] [nvarchar](300) NULL,
            -- Copied onto each new quote for one of its lots (fractions, 0.1 = 10%). NULL: the usual quote defaults.
            [DiscountPercent] [decimal](9, 6) NULL,
            [DepositPercent] [decimal](9, 6) NULL,
            -- Invoices of its lots bill the builder (its name, billing email and address) instead of the homeowner.
            [BillToBuilder] [bit] NOT NULL CONSTRAINT [DF_Builders_BillToBuilder] DEFAULT ((1)),
            [Notes] [nvarchar](max) NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_Builders_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_Builders_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Builders_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Builders_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Builders_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Builders_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Builders_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_Builders] PRIMARY KEY CLUSTERED ([BuilderID] ASC),
            CONSTRAINT [FK_Builders_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [CK_Builders_DiscountPercent] CHECK ([DiscountPercent] IS NULL OR ([DiscountPercent] >= 0 AND [DiscountPercent] <= 1)),
            CONSTRAINT [CK_Builders_DepositPercent] CHECK ([DepositPercent] IS NULL OR ([DepositPercent] >= 0 AND [DepositPercent] <= 1))
        );
        PRINT 'Created [QAL].[Builders]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.Builders') AND [name] = N'UX_Builders_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_Builders_Proxy] ON [QAL].[Builders] ([Proxy]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.Builders') AND [name] = N'UX_Builders_Tenant_Name')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_Builders_Tenant_Name]
            ON [QAL].[Builders] ([DealerTenantId], [Name]) WHERE [IsActive] = 1;

    ---------------------------------------------------------------------------
    -- QAL.BuilderPlans
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'QAL.BuilderPlans', N'U') IS NULL
    BEGIN
        CREATE TABLE [QAL].[BuilderPlans]
        (
            [BuilderPlanID] [int] IDENTITY(1,1) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            [BuilderId] [int] NOT NULL,
            [Proxy] [nvarchar](100) NOT NULL,
            [PartKey] [varchar](6) NOT NULL,
            -- The plan's name, e.g. "The Aspen", and its elevation, e.g. "B" (NULL when the builder has only one).
            [Name] [nvarchar](100) NOT NULL,
            [Elevation] [nvarchar](30) NULL,
            -- The drawing set (PDF) in DOC.
            [DocumentId] [bigint] NULL,
            -- The reviewed measurement new lots on this plan copy (on any lead, usually the first lot built).
            [MeasurementId] [bigint] NULL,
            [Notes] [nvarchar](max) NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_BuilderPlans_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_BuilderPlans_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuilderPlans_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_BuilderPlans_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuilderPlans_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_BuilderPlans_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuilderPlans_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_BuilderPlans] PRIMARY KEY CLUSTERED ([BuilderPlanID] ASC),
            CONSTRAINT [FK_BuilderPlans_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [FK_BuilderPlans_Builders] FOREIGN KEY ([BuilderId]) REFERENCES [QAL].[Builders] ([BuilderID]),
            CONSTRAINT [FK_BuilderPlans_Documents] FOREIGN KEY ([DocumentId]) REFERENCES [DOC].[Documents] ([DocumentID]),
            CONSTRAINT [FK_BuilderPlans_Measurements] FOREIGN KEY ([MeasurementId]) REFERENCES [MAC].[Measurements] ([MeasurementID])
        );
        PRINT 'Created [QAL].[BuilderPlans]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.BuilderPlans') AND [name] = N'UX_BuilderPlans_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_BuilderPlans_Proxy] ON [QAL].[BuilderPlans] ([Proxy]);
    -- Plans by builder. The API refuses a second active plan with the same name and elevation.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.BuilderPlans') AND [name] = N'IX_BuilderPlans_BuilderId')
        CREATE NONCLUSTERED INDEX [IX_BuilderPlans_BuilderId] ON [QAL].[BuilderPlans] ([BuilderId]) INCLUDE ([Name], [Elevation]);

    ---------------------------------------------------------------------------
    -- QAL.Leads: the lot's builder and plan
    ---------------------------------------------------------------------------
    IF COL_LENGTH(N'QAL.Leads', N'BuilderId') IS NULL
        ALTER TABLE [QAL].[Leads] ADD [BuilderId] [int] NULL;
    IF COL_LENGTH(N'QAL.Leads', N'BuilderPlanId') IS NULL
        ALTER TABLE [QAL].[Leads] ADD [BuilderPlanId] [int] NULL;
    IF OBJECT_ID(N'QAL.FK_Leads_Builders', N'F') IS NULL
        EXEC sys.sp_executesql N'ALTER TABLE [QAL].[Leads] WITH CHECK ADD CONSTRAINT [FK_Leads_Builders]
            FOREIGN KEY ([BuilderId]) REFERENCES [QAL].[Builders] ([BuilderID])';
    IF OBJECT_ID(N'QAL.FK_Leads_BuilderPlans', N'F') IS NULL
        EXEC sys.sp_executesql N'ALTER TABLE [QAL].[Leads] WITH CHECK ADD CONSTRAINT [FK_Leads_BuilderPlans]
            FOREIGN KEY ([BuilderPlanId]) REFERENCES [QAL].[BuilderPlans] ([BuilderPlanID])';
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.Leads') AND [name] = N'IX_Leads_BuilderId')
        EXEC sys.sp_executesql N'CREATE NONCLUSTERED INDEX [IX_Leads_BuilderId] ON [QAL].[Leads] ([BuilderId]) WHERE [BuilderId] IS NOT NULL';

    ---------------------------------------------------------------------------
    -- MAC.Invoices: billed to a builder
    ---------------------------------------------------------------------------
    IF COL_LENGTH(N'MAC.Invoices', N'BuilderId') IS NULL
        ALTER TABLE [MAC].[Invoices] ADD [BuilderId] [int] NULL;
    IF OBJECT_ID(N'MAC.FK_Invoices_Builders', N'F') IS NULL
        EXEC sys.sp_executesql N'ALTER TABLE [MAC].[Invoices] WITH CHECK ADD CONSTRAINT [FK_Invoices_Builders]
            FOREIGN KEY ([BuilderId]) REFERENCES [QAL].[Builders] ([BuilderID])';
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'MAC.Invoices') AND [name] = N'IX_Invoices_BuilderId')
        EXEC sys.sp_executesql N'CREATE NONCLUSTERED INDEX [IX_Invoices_BuilderId] ON [MAC].[Invoices] ([BuilderId]) WHERE [BuilderId] IS NOT NULL';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'Builder program: QAL.Builders, QAL.BuilderPlans, lead builder and plan, invoices billed to a builder',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
