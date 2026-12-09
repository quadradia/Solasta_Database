/*******************************************************************************
 * Object Type: Table
 * Schema: QAL
 * Name: Builders
 * Description: A home builder in the builder program: contact, billing email and address, and its terms.
 *              DiscountPercent and DepositPercent are copied onto each new quote for one of its lots; BillToBuilder
 *              makes its lots' invoices bill the builder. Proxy prefix QLBD.
 * Author: Andres Sosa
 * Created: 2026-12-09
 * Dependencies: ACC.DealerTenants
 * Migrations: 20261209_1900_AddQAL_Builders
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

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
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.Builders') AND [name] = N'UX_Builders_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Builders_Proxy] ON [QAL].[Builders] ([Proxy]);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.Builders') AND [name] = N'UX_Builders_Tenant_Name')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Builders_Tenant_Name]
        ON [QAL].[Builders] ([DealerTenantId], [Name]) WHERE [IsActive] = 1;
GO
