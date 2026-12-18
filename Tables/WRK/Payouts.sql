/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: Payouts
 * Description: A payment to a team member covering approved earnings. Employees are paid through payroll (Method
 *              Payroll: the payout is what was exported to it); contractors are paid by the dealer, for now by hand (ACH,
 *              check, Zelle ...), and recorded here. Proxy prefix WKPO.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: ACC.DealerTenants, WRK.TeamMembers, DOC.Documents
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'WRK.Payouts', N'U') IS NULL
BEGIN
    CREATE TABLE [WRK].[Payouts]
    (
        [PayoutID] [bigint] IDENTITY(1,1) NOT NULL,
        [Proxy] [varchar](100) NOT NULL,
        [PartKey] [varchar](6) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        [TeamMemberId] [int] NOT NULL,
        -- A pay stub, check image or transfer confirmation.
        [ReceiptDocumentId] [bigint] NULL,
        [PeriodStart] [date] NULL,
        [PeriodEnd] [date] NULL,
        [Total] [decimal](18, 2) NOT NULL,
        -- Payroll, ACH, Check, Zelle, Venmo, Cash or Other.
        [Method] [varchar](10) NOT NULL,
        -- Check number, transfer id or payroll run.
        [Reference] [nvarchar](100) NULL,
        -- Draft (being put together), Paid or Void.
        [Status] [varchar](10) NOT NULL CONSTRAINT [DF_Payouts_Status] DEFAULT ('Draft'),
        [PaidDate] [date] NULL,
        [Notes] [nvarchar](1000) NULL,
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_Payouts_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_Payouts_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Payouts_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Payouts_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Payouts_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Payouts_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Payouts_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_Payouts] PRIMARY KEY CLUSTERED ([PayoutID] ASC),
        CONSTRAINT [FK_Payouts_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_Payouts_TeamMembers] FOREIGN KEY ([TeamMemberId]) REFERENCES [WRK].[TeamMembers] ([TeamMemberID]),
        CONSTRAINT [FK_Payouts_Documents] FOREIGN KEY ([ReceiptDocumentId]) REFERENCES [DOC].[Documents] ([DocumentID]),
        CONSTRAINT [CK_Payouts_Method] CHECK ([Method] IN ('Payroll', 'ACH', 'Check', 'Zelle', 'Venmo', 'Cash', 'Other')),
        CONSTRAINT [CK_Payouts_Status] CHECK ([Status] IN ('Draft', 'Paid', 'Void')),
        CONSTRAINT [CK_Payouts_Paid] CHECK ([Status] <> 'Paid' OR [PaidDate] IS NOT NULL),
        CONSTRAINT [CK_Payouts_Period] CHECK ([PeriodEnd] IS NULL OR [PeriodStart] IS NULL OR [PeriodEnd] >= [PeriodStart])
    );
    PRINT 'Created [WRK].[Payouts]';
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Payouts') AND [name] = N'UX_Payouts_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Payouts_Proxy] ON [WRK].[Payouts] ([Proxy]);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Payouts') AND [name] = N'IX_Payouts_TeamMember_PaidDate')
    CREATE NONCLUSTERED INDEX [IX_Payouts_TeamMember_PaidDate] ON [WRK].[Payouts] ([TeamMemberId], [PaidDate] DESC) INCLUDE ([Total], [Status], [Method]);
GO
