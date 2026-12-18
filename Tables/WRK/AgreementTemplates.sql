/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: AgreementTemplates
 * Description: The kinds of contract the dealer offers its installers and sales reps (per foot, per job, hourly,
 *              sales commission): default terms and the contract text. A person's signed contract is a WRK.Agreements row
 *              made from one. IsDefault marks the template staff start from for its kind. Proxy prefix WKAT.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: ACC.DealerTenants
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'WRK.AgreementTemplates', N'U') IS NULL
BEGIN
    CREATE TABLE [WRK].[AgreementTemplates]
    (
        [AgreementTemplateID] [int] IDENTITY(1,1) NOT NULL,
        [Proxy] [varchar](100) NOT NULL,
        [PartKey] [varchar](6) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        -- e.g. "Installer 1099, per foot".
        [Name] [nvarchar](150) NOT NULL,
        -- InstallPerFoot, InstallPerJob, InstallHourly or SalesCommission.
        [AgreementKind] [varchar](20) NOT NULL,
        -- Employee, Contractor, or NULL for either.
        [WorkerType] [varchar](12) NULL,
        -- Dollars per foot, per job or per hour; for SalesCommission the commission as a fraction (0.10 = 10%)
        -- of the pre-tax amount (the deposit's pre-tax part, then the pre-tax subtotal).
        [Rate] [decimal](19, 6) NULL,
        -- SalesCommission: the rep's share of the price above the floor up to retail (0.5 = 50%) ...
        [BonusPercent] [decimal](9, 6) NULL,
        -- ... and of the price above retail (1 = 100%).
        [AboveRetailPercent] [decimal](9, 6) NULL,
        -- When approved work is paid: Daily (each approved work log), Weekly, or OnCompletion (when the job is done).
        [PaySchedule] [varchar](12) NOT NULL CONSTRAINT [DF_AgreementTemplates_PaySchedule] DEFAULT ('Daily'),
        [Description] [nvarchar](1000) NULL,
        -- The contract text (Handlebars, filled with the person and the terms), printed to PDF to be signed.
        [BodyTemplate] [nvarchar](max) NULL,
        -- Raised each time the contract text changes; an agreement keeps the version it was made from.
        [Version] [int] NOT NULL CONSTRAINT [DF_AgreementTemplates_Version] DEFAULT ((1)),
        [IsDefault] [bit] NOT NULL CONSTRAINT [DF_AgreementTemplates_IsDefault] DEFAULT ((0)),
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_AgreementTemplates_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_AgreementTemplates_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AgreementTemplates_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_AgreementTemplates_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AgreementTemplates_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_AgreementTemplates_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AgreementTemplates_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_AgreementTemplates] PRIMARY KEY CLUSTERED ([AgreementTemplateID] ASC),
        CONSTRAINT [FK_AgreementTemplates_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [CK_AgreementTemplates_Kind] CHECK ([AgreementKind] IN ('InstallPerFoot', 'InstallPerJob', 'InstallHourly', 'SalesCommission')),
        CONSTRAINT [CK_AgreementTemplates_WorkerType] CHECK ([WorkerType] IS NULL OR [WorkerType] IN ('Employee', 'Contractor')),
        CONSTRAINT [CK_AgreementTemplates_PaySchedule] CHECK ([PaySchedule] IN ('Daily', 'Weekly', 'OnCompletion')),
        CONSTRAINT [CK_AgreementTemplates_Rates] CHECK (([Rate] IS NULL OR [Rate] >= 0) AND ([BonusPercent] IS NULL OR [BonusPercent] BETWEEN 0 AND 1) AND ([AboveRetailPercent] IS NULL OR [AboveRetailPercent] BETWEEN 0 AND 1))
    );
    PRINT 'Created [WRK].[AgreementTemplates]';
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.AgreementTemplates') AND [name] = N'UX_AgreementTemplates_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_AgreementTemplates_Proxy] ON [WRK].[AgreementTemplates] ([Proxy]);
-- One default template per kind and tenant.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.AgreementTemplates') AND [name] = N'UX_AgreementTemplates_Default')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_AgreementTemplates_Default] ON [WRK].[AgreementTemplates] ([DealerTenantId], [AgreementKind]) WHERE [IsDefault] = 1 AND [IsActive] = 1;
GO
