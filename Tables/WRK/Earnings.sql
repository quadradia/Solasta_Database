/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: Earnings
 * Description: One ledger of what each team member earned: installer pay (per approved work log, or at completion),
 *              the commission on the deposit, the final commission and the bonus, adjustments, and chargebacks (negative,
 *              ReversesEarningId) when a customer cancels. A person's balance is SUM(Amount) of Approved rows not yet paid.
 *              PayableAfter holds an earning until a date, such as the end of the 3-business-day right of rescission.
 *              Proxy prefix WKER.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: WRK.TeamMembers, WRK.Agreements, WRK.InstallJobs, WRK.InstallJobCrew, WRK.WorkLogs, WRK.SalesCredits, WRK.Payouts, QAL.Leads, MAC.Quotes, MAC.Payments, ACC.Users
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'WRK.Earnings', N'U') IS NULL
BEGIN
    CREATE TABLE [WRK].[Earnings]
    (
        [EarningID] [bigint] IDENTITY(1,1) NOT NULL,
        [Proxy] [varchar](100) NOT NULL,
        [PartKey] [varchar](6) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        [TeamMemberId] [int] NOT NULL,
        [AgreementId] [int] NULL,
        [InstallJobId] [bigint] NULL,
        [InstallJobCrewId] [bigint] NULL,
        [WorkLogId] [bigint] NULL,
        [SalesCreditId] [bigint] NULL,
        [LeadId] [bigint] NULL,
        [QuoteId] [bigint] NULL,
        -- The customer payment that earned it (the deposit, or the payment that paid the invoice in full).
        [PaymentId] [bigint] NULL,
        [PayoutId] [bigint] NULL,
        -- A chargeback or correction: the earning it takes back.
        [ReversesEarningId] [bigint] NULL,
        [ApprovedById] [uniqueidentifier] NULL,
        -- InstallPay, CommissionDeposit, CommissionFinal, Bonus, Adjustment or Chargeback.
        [Kind] [varchar](20) NOT NULL,
        [Description] [nvarchar](500) NULL,
        -- What the amount was worked out from: feet, hours, days, or dollars (a pre-tax amount).
        [Basis] [decimal](18, 4) NULL,
        [BasisUnit] [varchar](10) NULL,
        [Rate] [decimal](19, 6) NULL,
        -- Positive for money owed to the person, negative for a chargeback.
        [Amount] [decimal](18, 2) NOT NULL,
        -- Pending (waiting for approval or for PayableAfter), Approved, Paid or Void.
        [Status] [varchar](10) NOT NULL CONSTRAINT [DF_Earnings_Status] DEFAULT ('Pending'),
        [EarnedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Earnings_EarnedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [PayableAfter] [datetimeoffset](7) NULL,
        [ApprovedDate] [datetimeoffset](7) NULL,
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_Earnings_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_Earnings_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Earnings_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Earnings_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Earnings_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Earnings_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Earnings_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_Earnings] PRIMARY KEY CLUSTERED ([EarningID] ASC),
        CONSTRAINT [FK_Earnings_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_Earnings_TeamMembers] FOREIGN KEY ([TeamMemberId]) REFERENCES [WRK].[TeamMembers] ([TeamMemberID]),
        CONSTRAINT [FK_Earnings_Agreements] FOREIGN KEY ([AgreementId]) REFERENCES [WRK].[Agreements] ([AgreementID]),
        CONSTRAINT [FK_Earnings_InstallJobs] FOREIGN KEY ([InstallJobId]) REFERENCES [WRK].[InstallJobs] ([InstallJobID]),
        CONSTRAINT [FK_Earnings_InstallJobCrew] FOREIGN KEY ([InstallJobCrewId]) REFERENCES [WRK].[InstallJobCrew] ([InstallJobCrewID]),
        CONSTRAINT [FK_Earnings_WorkLogs] FOREIGN KEY ([WorkLogId]) REFERENCES [WRK].[WorkLogs] ([WorkLogID]),
        CONSTRAINT [FK_Earnings_SalesCredits] FOREIGN KEY ([SalesCreditId]) REFERENCES [WRK].[SalesCredits] ([SalesCreditID]),
        CONSTRAINT [FK_Earnings_Leads] FOREIGN KEY ([LeadId]) REFERENCES [QAL].[Leads] ([LeadID]),
        CONSTRAINT [FK_Earnings_Quotes] FOREIGN KEY ([QuoteId]) REFERENCES [MAC].[Quotes] ([QuoteID]),
        CONSTRAINT [FK_Earnings_Payments] FOREIGN KEY ([PaymentId]) REFERENCES [MAC].[Payments] ([PaymentID]),
        CONSTRAINT [FK_Earnings_Payouts] FOREIGN KEY ([PayoutId]) REFERENCES [WRK].[Payouts] ([PayoutID]),
        CONSTRAINT [FK_Earnings_Reverses] FOREIGN KEY ([ReversesEarningId]) REFERENCES [WRK].[Earnings] ([EarningID]),
        CONSTRAINT [FK_Earnings_ApprovedBy] FOREIGN KEY ([ApprovedById]) REFERENCES [ACC].[Users] ([UserID]),
        CONSTRAINT [CK_Earnings_Kind] CHECK ([Kind] IN ('InstallPay', 'CommissionDeposit', 'CommissionFinal', 'Bonus', 'Adjustment', 'Chargeback')),
        CONSTRAINT [CK_Earnings_Status] CHECK ([Status] IN ('Pending', 'Approved', 'Paid', 'Void')),
        CONSTRAINT [CK_Earnings_BasisUnit] CHECK ([BasisUnit] IS NULL OR [BasisUnit] IN ('Feet', 'Hours', 'Days', 'Dollars')),
        CONSTRAINT [CK_Earnings_Sign] CHECK (([Kind] = 'Chargeback' AND [Amount] < 0) OR ([Kind] = 'Adjustment') OR ([Kind] NOT IN ('Chargeback', 'Adjustment') AND [Amount] >= 0)),
        CONSTRAINT [CK_Earnings_Paid] CHECK ([Status] <> 'Paid' OR [PayoutId] IS NOT NULL)
    );
    PRINT 'Created [WRK].[Earnings]';
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Earnings') AND [name] = N'UX_Earnings_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Earnings_Proxy] ON [WRK].[Earnings] ([Proxy]);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Earnings') AND [name] = N'IX_Earnings_TeamMember_Status')
    CREATE NONCLUSTERED INDEX [IX_Earnings_TeamMember_Status] ON [WRK].[Earnings] ([TeamMemberId], [Status]) INCLUDE ([Amount], [Kind], [PayableAfter], [EarnedDate]) WHERE [IsActive] = 1;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Earnings') AND [name] = N'IX_Earnings_InstallJobId')
    CREATE NONCLUSTERED INDEX [IX_Earnings_InstallJobId] ON [WRK].[Earnings] ([InstallJobId]) INCLUDE ([Amount], [Kind], [Status]) WHERE [InstallJobId] IS NOT NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Earnings') AND [name] = N'IX_Earnings_LeadId')
    CREATE NONCLUSTERED INDEX [IX_Earnings_LeadId] ON [WRK].[Earnings] ([LeadId]) INCLUDE ([Amount], [Kind], [Status]) WHERE [LeadId] IS NOT NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Earnings') AND [name] = N'IX_Earnings_PayoutId')
    CREATE NONCLUSTERED INDEX [IX_Earnings_PayoutId] ON [WRK].[Earnings] ([PayoutId]) WHERE [PayoutId] IS NOT NULL;
-- A work log pays a person once (corrections are Adjustment rows without WorkLogId).
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Earnings') AND [name] = N'UX_Earnings_WorkLog')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Earnings_WorkLog] ON [WRK].[Earnings] ([WorkLogId]) WHERE [WorkLogId] IS NOT NULL AND [Kind] = 'InstallPay' AND [Status] IN ('Pending', 'Approved', 'Paid');
GO
