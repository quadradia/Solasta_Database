/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: SalesCredits
 * Description: The sales rep or reps credited on a lead's sale, and each one's share (SplitPercent; the shares of a lead
 *              add up to 1, checked by the API). Commission and bonus earnings are split by it. Position 1 is the lead's
 *              primary rep, replacing QAL.Leads.SalesRepId.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: QAL.Leads, MAC.Quotes, WRK.TeamMembers, WRK.Agreements
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'WRK.SalesCredits', N'U') IS NULL
BEGIN
    CREATE TABLE [WRK].[SalesCredits]
    (
        [SalesCreditID] [bigint] IDENTITY(1,1) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        [LeadId] [bigint] NOT NULL,
        -- The signed quote, once there is one.
        [QuoteId] [bigint] NULL,
        [TeamMemberId] [int] NOT NULL,
        -- The rep's SalesCommission agreement (their default unless staff pick another).
        [AgreementId] [int] NULL,
        [Position] [tinyint] NOT NULL CONSTRAINT [DF_SalesCredits_Position] DEFAULT ((1)),
        [SplitPercent] [decimal](9, 6) NOT NULL CONSTRAINT [DF_SalesCredits_SplitPercent] DEFAULT ((1)),
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_SalesCredits_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_SalesCredits_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_SalesCredits_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_SalesCredits_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_SalesCredits_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_SalesCredits_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_SalesCredits_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_SalesCredits] PRIMARY KEY CLUSTERED ([SalesCreditID] ASC),
        CONSTRAINT [FK_SalesCredits_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_SalesCredits_Leads] FOREIGN KEY ([LeadId]) REFERENCES [QAL].[Leads] ([LeadID]),
        CONSTRAINT [FK_SalesCredits_Quotes] FOREIGN KEY ([QuoteId]) REFERENCES [MAC].[Quotes] ([QuoteID]),
        CONSTRAINT [FK_SalesCredits_TeamMembers] FOREIGN KEY ([TeamMemberId]) REFERENCES [WRK].[TeamMembers] ([TeamMemberID]),
        CONSTRAINT [FK_SalesCredits_Agreements] FOREIGN KEY ([AgreementId]) REFERENCES [WRK].[Agreements] ([AgreementID]),
        CONSTRAINT [CK_SalesCredits_SplitPercent] CHECK ([SplitPercent] > 0 AND [SplitPercent] <= 1),
        CONSTRAINT [CK_SalesCredits_Position] CHECK ([Position] >= 1)
    );
    PRINT 'Created [WRK].[SalesCredits]';
END;
GO

-- A rep is credited on a lead once.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.SalesCredits') AND [name] = N'UX_SalesCredits_Lead_Member')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_SalesCredits_Lead_Member] ON [WRK].[SalesCredits] ([LeadId], [TeamMemberId]) WHERE [IsActive] = 1;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.SalesCredits') AND [name] = N'IX_SalesCredits_TeamMemberId')
    CREATE NONCLUSTERED INDEX [IX_SalesCredits_TeamMemberId] ON [WRK].[SalesCredits] ([TeamMemberId]) INCLUDE ([LeadId], [QuoteId], [SplitPercent]) WHERE [IsActive] = 1;
GO
