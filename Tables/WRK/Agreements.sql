/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: Agreements
 * Description: A contract a team member signed (or was sent): the template's terms, as staff set them for this person,
 *              and the e-signature evidence, like MAC.QuoteSignatures. Terms never change after signing; a new rate is a
 *              new agreement. IsDefault marks the agreement a job uses for this person when staff pick none (one per kind).
 *              Proxy prefix WKAG.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: ACC.DealerTenants, WRK.TeamMembers, WRK.AgreementTemplates, DOC.Documents
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'WRK.Agreements', N'U') IS NULL
BEGIN
    CREATE TABLE [WRK].[Agreements]
    (
        [AgreementID] [int] IDENTITY(1,1) NOT NULL,
        [Proxy] [varchar](100) NOT NULL,
        [PartKey] [varchar](6) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        [TeamMemberId] [int] NOT NULL,
        [AgreementTemplateId] [int] NULL,
        -- The contract PDF the person was sent, and the signed copy (with its certificate page).
        [UnsignedDocumentId] [bigint] NULL,
        [SignedDocumentId] [bigint] NULL,
        -- Copied from the template, then set by staff for this person.
        [Title] [nvarchar](150) NOT NULL,
        [AgreementKind] [varchar](20) NOT NULL,
        [TemplateVersion] [int] NULL,
        [Rate] [decimal](19, 6) NULL,
        [BonusPercent] [decimal](9, 6) NULL,
        [AboveRetailPercent] [decimal](9, 6) NULL,
        [PaySchedule] [varchar](12) NOT NULL CONSTRAINT [DF_Agreements_PaySchedule] DEFAULT ('Daily'),
        [EffectiveFrom] [date] NOT NULL,
        [EffectiveTo] [date] NULL,
        -- Draft, Sent (link emailed), Signed, Ended (replaced or the person left) or Revoked (never signed).
        [Status] [varchar](10) NOT NULL CONSTRAINT [DF_Agreements_Status] DEFAULT ('Draft'),
        [IsDefault] [bit] NOT NULL CONSTRAINT [DF_Agreements_IsDefault] DEFAULT ((0)),
        -- Signing link: only the SHA-256 (hex) of its token is kept.
        [TokenHash] [char](64) NULL,
        [SentToEmail] [nvarchar](256) NULL,
        [SentDate] [datetimeoffset](7) NULL,
        [ExpiresAt] [datetimeoffset](7) NULL,
        [SignerName] [nvarchar](150) NULL,
        [SignedDate] [datetimeoffset](7) NULL,
        [SignerIp] [varchar](45) NULL,
        [SignerUserAgent] [nvarchar](512) NULL,
        -- Typed or Drawn.
        [SignatureMethod] [varchar](10) NULL,
        [SignatureImage] [varbinary](max) NULL,
        -- The ESIGN consent wording the person agreed to, exactly as shown.
        [ConsentText] [nvarchar](2000) NULL,
        [SignedPdfSha256] [char](64) NULL,
        [Notes] [nvarchar](2000) NULL,
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_Agreements_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_Agreements_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Agreements_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Agreements_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Agreements_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Agreements_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Agreements_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_Agreements] PRIMARY KEY CLUSTERED ([AgreementID] ASC),
        CONSTRAINT [FK_Agreements_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_Agreements_TeamMembers] FOREIGN KEY ([TeamMemberId]) REFERENCES [WRK].[TeamMembers] ([TeamMemberID]),
        CONSTRAINT [FK_Agreements_AgreementTemplates] FOREIGN KEY ([AgreementTemplateId]) REFERENCES [WRK].[AgreementTemplates] ([AgreementTemplateID]),
        CONSTRAINT [FK_Agreements_UnsignedDocument] FOREIGN KEY ([UnsignedDocumentId]) REFERENCES [DOC].[Documents] ([DocumentID]),
        CONSTRAINT [FK_Agreements_SignedDocument] FOREIGN KEY ([SignedDocumentId]) REFERENCES [DOC].[Documents] ([DocumentID]),
        CONSTRAINT [CK_Agreements_Kind] CHECK ([AgreementKind] IN ('InstallPerFoot', 'InstallPerJob', 'InstallHourly', 'SalesCommission')),
        CONSTRAINT [CK_Agreements_PaySchedule] CHECK ([PaySchedule] IN ('Daily', 'Weekly', 'OnCompletion')),
        CONSTRAINT [CK_Agreements_Status] CHECK ([Status] IN ('Draft', 'Sent', 'Signed', 'Ended', 'Revoked')),
        CONSTRAINT [CK_Agreements_SignatureMethod] CHECK ([SignatureMethod] IS NULL OR [SignatureMethod] IN ('Typed', 'Drawn')),
        CONSTRAINT [CK_Agreements_Rates] CHECK (([Rate] IS NULL OR [Rate] >= 0) AND ([BonusPercent] IS NULL OR [BonusPercent] BETWEEN 0 AND 1) AND ([AboveRetailPercent] IS NULL OR [AboveRetailPercent] BETWEEN 0 AND 1)),
        CONSTRAINT [CK_Agreements_Dates] CHECK ([EffectiveTo] IS NULL OR [EffectiveTo] >= [EffectiveFrom]),
        CONSTRAINT [CK_Agreements_Signed] CHECK ([Status] <> 'Signed' OR [SignedDate] IS NOT NULL),
        CONSTRAINT [CK_Agreements_DefaultSigned] CHECK ([IsDefault] = 0 OR [Status] = 'Signed')
    );
    PRINT 'Created [WRK].[Agreements]';
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Agreements') AND [name] = N'UX_Agreements_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Agreements_Proxy] ON [WRK].[Agreements] ([Proxy]);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Agreements') AND [name] = N'IX_Agreements_TeamMemberId')
    CREATE NONCLUSTERED INDEX [IX_Agreements_TeamMemberId] ON [WRK].[Agreements] ([TeamMemberId]) INCLUDE ([AgreementKind], [Status], [IsDefault]);
-- One default agreement per person and kind.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Agreements') AND [name] = N'UX_Agreements_Default')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Agreements_Default] ON [WRK].[Agreements] ([TeamMemberId], [AgreementKind]) WHERE [IsDefault] = 1 AND [IsActive] = 1;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Agreements') AND [name] = N'UX_Agreements_TokenHash')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Agreements_TokenHash] ON [WRK].[Agreements] ([TokenHash]) WHERE [TokenHash] IS NOT NULL;
GO
