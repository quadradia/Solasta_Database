/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: InstallJobExpenses
 * Description: Other costs of an install job: a rented lift, special tools bought for it, a hired electrician or any
 *              other subcontractor. Materials (rail, lights, wire) are not entered here: they move through inventory to
 *              the lead's JOB-{leadId} location and WRK.vwLeadInstallCosts takes their cost from INE. Proxy prefix WKEX.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: WRK.InstallJobs, INE.Vendors, INE.StockItems, DOC.Documents
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'WRK.InstallJobExpenses', N'U') IS NULL
BEGIN
    CREATE TABLE [WRK].[InstallJobExpenses]
    (
        [InstallJobExpenseID] [bigint] IDENTITY(1,1) NOT NULL,
        [Proxy] [varchar](100) NOT NULL,
        [PartKey] [varchar](6) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        [InstallJobId] [bigint] NOT NULL,
        -- The vendor, when it is one of the dealer's INE vendors (else VendorName).
        [VendorId] [int] NULL,
        -- The stock item, when the expense is an inventory item bought for this job.
        [StockItemId] [int] NULL,
        -- The receipt or the subcontractor's invoice.
        [ReceiptDocumentId] [bigint] NULL,
        -- Rental, ToolPurchase, Subcontractor, Equipment or Other.
        [ExpenseType] [varchar](15) NOT NULL,
        [Description] [nvarchar](300) NOT NULL,
        [VendorName] [nvarchar](150) NULL,
        [ExpenseDate] [date] NOT NULL,
        [Quantity] [decimal](19, 4) NOT NULL CONSTRAINT [DF_InstallJobExpenses_Quantity] DEFAULT ((1)),
        -- day, hour, each ...
        [Unit] [varchar](10) NULL,
        [UnitCost] [decimal](19, 4) NOT NULL,
        [Amount] [decimal](18, 2) NOT NULL,
        [Notes] [nvarchar](1000) NULL,
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_InstallJobExpenses_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_InstallJobExpenses_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_InstallJobExpenses_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_InstallJobExpenses_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_InstallJobExpenses_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_InstallJobExpenses_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_InstallJobExpenses_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_InstallJobExpenses] PRIMARY KEY CLUSTERED ([InstallJobExpenseID] ASC),
        CONSTRAINT [FK_InstallJobExpenses_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_InstallJobExpenses_InstallJobs] FOREIGN KEY ([InstallJobId]) REFERENCES [WRK].[InstallJobs] ([InstallJobID]),
        CONSTRAINT [FK_InstallJobExpenses_Vendors] FOREIGN KEY ([VendorId]) REFERENCES [INE].[Vendors] ([VendorID]),
        CONSTRAINT [FK_InstallJobExpenses_StockItems] FOREIGN KEY ([StockItemId]) REFERENCES [INE].[StockItems] ([StockItemID]),
        CONSTRAINT [FK_InstallJobExpenses_Documents] FOREIGN KEY ([ReceiptDocumentId]) REFERENCES [DOC].[Documents] ([DocumentID]),
        CONSTRAINT [CK_InstallJobExpenses_Type] CHECK ([ExpenseType] IN ('Rental', 'ToolPurchase', 'Subcontractor', 'Equipment', 'Other')),
        CONSTRAINT [CK_InstallJobExpenses_Amounts] CHECK ([Quantity] > 0 AND [UnitCost] >= 0 AND [Amount] >= 0)
    );
    PRINT 'Created [WRK].[InstallJobExpenses]';
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobExpenses') AND [name] = N'UX_InstallJobExpenses_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_InstallJobExpenses_Proxy] ON [WRK].[InstallJobExpenses] ([Proxy]);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobExpenses') AND [name] = N'IX_InstallJobExpenses_InstallJobId')
    CREATE NONCLUSTERED INDEX [IX_InstallJobExpenses_InstallJobId] ON [WRK].[InstallJobExpenses] ([InstallJobId]) INCLUDE ([Amount], [ExpenseType]) WHERE [IsActive] = 1;
GO
