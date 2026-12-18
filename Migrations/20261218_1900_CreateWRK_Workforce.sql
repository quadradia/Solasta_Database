/*
Migration: 20261218_1900_CreateWRK_Workforce
Author: Andres Sosa
Date: 2026-12-18
Description: Installers and sales reps (quadradia/Solasta_Database#118), in the new WRK (workforce) schema.
               WRK.TeamMembers         installers, helpers and sales reps; Employee or Contractor (1099); optional
                                       login (ACC.Users). No SSN, tax id or bank data. Proxy WKTM.
               WRK.AgreementTemplates  the contracts offered: InstallPerFoot, InstallPerJob, InstallHourly,
                                       SalesCommission; default terms, pay schedule, contract text. Proxy WKAT.
               WRK.Agreements          a person's contract with its terms and e-signature evidence; one default
                                       per person and kind. Proxy WKAG.
               WRK.InstallJobs         install work per lead and phase (PreWire, Install, Service). Proxy WKJB.
               WRK.InstallJobCrew      who works a job under which agreement, terms copied; per-job amounts paid
                                       in PlannedDays daily shares.
               WRK.WorkLogs            one day of one person's work; approved Full days pay daily, Partial and
                                       NoShow days are held or paid an agreed amount. Proxy WKWL.
               WRK.InstallJobExpenses  rentals, tools, subcontractors (electrician) per job. Proxy WKEX.
               WRK.SalesCredits        reps credited on a lead and their split (replaces QAL.Leads.SalesRepId).
               WRK.ProductFloorPrices  the lowest price per unit a rep may sell a product at, dated.
               WRK.QuoteSalesTerms     a quote's floor, retail and sold subtotals for the bonus; staff override
                                       and below-floor approval.
               WRK.Payouts             payments to a person (Payroll export, or ACH/check/Zelle by hand). Proxy WKPO.
               WRK.Earnings            the ledger: InstallPay, CommissionDeposit (10% of the pre-tax deposit),
                                       CommissionFinal, Bonus (50% above the floor up to retail, 100% above
                                       retail), Adjustment, Chargeback; PayableAfter holds an earning until the
                                       rescission period ends. Proxy WKER.
               WRK.vwInstallJobCosts   per job: crew pay and expenses.
               WRK.vwLeadInstallCosts  per sold lead: labor, expenses, materials (INE), commission, bonus, margin.
             Rates and percentages live in agreements, not here: no rows are seeded. The legacy RSU and CME tables
             are left as they are.
Dependencies:
  20261120_0200_AddMAC_InvoicesAndPayments (MAC.Invoices, MAC.Payments)
  20261123_1530_AddACE_Appointments (ACE.Appointments)
  20261117_2230_AddMAC_QuoteBuilder (MAC.Quotes columns)
  INE (INE.Vendors, INE.StockItems, INE.Movements, INE.Locations) and DOC.Documents
Rollback:
  DROP VIEW [WRK].[vwLeadInstallCosts];
  DROP VIEW [WRK].[vwInstallJobCosts];
  DROP TABLE [WRK].[Earnings];
  DROP TABLE [WRK].[Payouts];
  DROP TABLE [WRK].[QuoteSalesTerms];
  DROP TABLE [WRK].[ProductFloorPrices];
  DROP TABLE [WRK].[SalesCredits];
  DROP TABLE [WRK].[InstallJobExpenses];
  DROP TABLE [WRK].[WorkLogs];
  DROP TABLE [WRK].[InstallJobCrew];
  DROP TABLE [WRK].[InstallJobs];
  DROP TABLE [WRK].[Agreements];
  DROP TABLE [WRK].[AgreementTemplates];
  DROP TABLE [WRK].[TeamMembers];
  DROP SCHEMA [WRK];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261218_1900_CreateWRK_Workforce';
Expected impact: a new schema with twelve empty tables and two views. No existing table or row changes.
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
SET XACT_ABORT ON;
GO

IF SCHEMA_ID(N'WRK') IS NULL
    EXEC (N'CREATE SCHEMA [WRK] AUTHORIZATION [dbo]');
GO

BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261218_1900_CreateWRK_Workforce';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'MAC.Invoices', N'U') IS NULL OR OBJECT_ID(N'MAC.Payments', N'U') IS NULL
       OR OBJECT_ID(N'ACE.Appointments', N'U') IS NULL OR OBJECT_ID(N'INE.Movements', N'U') IS NULL
       OR OBJECT_ID(N'INE.Vendors', N'U') IS NULL OR OBJECT_ID(N'DOC.Documents', N'U') IS NULL
       OR COL_LENGTH(N'MAC.Quotes', N'SubTotal') IS NULL
        THROW 50001, 'WRK needs MAC.Invoices and Payments, ACE.Appointments, INE, DOC.Documents and the quote builder columns.', 1;

    ---------------------------------------------------------------------------
    -- WRK.TeamMembers
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'WRK.TeamMembers', N'U') IS NULL
    BEGIN
        CREATE TABLE [WRK].[TeamMembers]
        (
            [TeamMemberID] [int] IDENTITY(1,1) NOT NULL,
            [Proxy] [varchar](100) NOT NULL,
            [PartKey] [varchar](6) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            -- The person's login (ACC.Users), NULL for a helper without one.
            [UserId] [uniqueidentifier] NULL,
            -- A helper who works under a contractor: that contractor's row.
            [ContractorTeamMemberId] [int] NULL,
            [FirstName] [nvarchar](50) NOT NULL,
            [LastName] [nvarchar](50) NOT NULL,
            [Email] [nvarchar](256) NULL,
            -- E.164, like MSG.Conversations.
            [PhoneMobile] [varchar](20) NULL,
            -- Employee (W-2, paid through payroll) or Contractor (1099, paid by the dealer directly).
            [WorkerType] [varchar](12) NOT NULL CONSTRAINT [DF_TeamMembers_WorkerType] DEFAULT ('Contractor'),
            -- A contractor's business name, when they invoice as a company.
            [CompanyName] [nvarchar](150) NULL,
            [IsInstaller] [bit] NOT NULL CONSTRAINT [DF_TeamMembers_IsInstaller] DEFAULT ((0)),
            [IsSalesRep] [bit] NOT NULL CONSTRAINT [DF_TeamMembers_IsSalesRep] DEFAULT ((0)),
            [IsCrewLead] [bit] NOT NULL CONSTRAINT [DF_TeamMembers_IsCrewLead] DEFAULT ((0)),
            [StartDate] [date] NULL,
            [EndDate] [date] NULL,
            [Notes] [nvarchar](max) NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_TeamMembers_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_TeamMembers_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_TeamMembers_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_TeamMembers_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_TeamMembers_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_TeamMembers_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_TeamMembers_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_TeamMembers] PRIMARY KEY CLUSTERED ([TeamMemberID] ASC),
            CONSTRAINT [FK_TeamMembers_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [FK_TeamMembers_Users] FOREIGN KEY ([UserId]) REFERENCES [ACC].[Users] ([UserID]),
            CONSTRAINT [FK_TeamMembers_Contractor] FOREIGN KEY ([ContractorTeamMemberId]) REFERENCES [WRK].[TeamMembers] ([TeamMemberID]),
            CONSTRAINT [CK_TeamMembers_WorkerType] CHECK ([WorkerType] IN ('Employee', 'Contractor')),
            CONSTRAINT [CK_TeamMembers_Dates] CHECK ([EndDate] IS NULL OR [StartDate] IS NULL OR [EndDate] >= [StartDate]),
            CONSTRAINT [CK_TeamMembers_NotOwnContractor] CHECK ([ContractorTeamMemberId] IS NULL OR [ContractorTeamMemberId] <> [TeamMemberID])
        );
        PRINT 'Created [WRK].[TeamMembers]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.TeamMembers') AND [name] = N'UX_TeamMembers_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_TeamMembers_Proxy] ON [WRK].[TeamMembers] ([Proxy]);
    -- One active team member per login and tenant.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.TeamMembers') AND [name] = N'UX_TeamMembers_Tenant_User')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_TeamMembers_Tenant_User] ON [WRK].[TeamMembers] ([DealerTenantId], [UserId]) WHERE [UserId] IS NOT NULL AND [IsActive] = 1;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.TeamMembers') AND [name] = N'IX_TeamMembers_Tenant_Name')
        CREATE NONCLUSTERED INDEX [IX_TeamMembers_Tenant_Name] ON [WRK].[TeamMembers] ([DealerTenantId], [LastName], [FirstName]) INCLUDE ([IsInstaller], [IsSalesRep], [WorkerType]) WHERE [IsActive] = 1;
    ---------------------------------------------------------------------------
    -- WRK.AgreementTemplates
    ---------------------------------------------------------------------------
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

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.AgreementTemplates') AND [name] = N'UX_AgreementTemplates_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_AgreementTemplates_Proxy] ON [WRK].[AgreementTemplates] ([Proxy]);
    -- One default template per kind and tenant.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.AgreementTemplates') AND [name] = N'UX_AgreementTemplates_Default')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_AgreementTemplates_Default] ON [WRK].[AgreementTemplates] ([DealerTenantId], [AgreementKind]) WHERE [IsDefault] = 1 AND [IsActive] = 1;
    ---------------------------------------------------------------------------
    -- WRK.Agreements
    ---------------------------------------------------------------------------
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

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Agreements') AND [name] = N'UX_Agreements_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_Agreements_Proxy] ON [WRK].[Agreements] ([Proxy]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Agreements') AND [name] = N'IX_Agreements_TeamMemberId')
        CREATE NONCLUSTERED INDEX [IX_Agreements_TeamMemberId] ON [WRK].[Agreements] ([TeamMemberId]) INCLUDE ([AgreementKind], [Status], [IsDefault]);
    -- One default agreement per person and kind.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Agreements') AND [name] = N'UX_Agreements_Default')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_Agreements_Default] ON [WRK].[Agreements] ([TeamMemberId], [AgreementKind]) WHERE [IsDefault] = 1 AND [IsActive] = 1;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Agreements') AND [name] = N'UX_Agreements_TokenHash')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_Agreements_TokenHash] ON [WRK].[Agreements] ([TokenHash]) WHERE [TokenHash] IS NOT NULL;
    ---------------------------------------------------------------------------
    -- WRK.InstallJobs
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'WRK.InstallJobs', N'U') IS NULL
    BEGIN
        CREATE TABLE [WRK].[InstallJobs]
        (
            [InstallJobID] [bigint] IDENTITY(1,1) NOT NULL,
            [Proxy] [varchar](100) NOT NULL,
            [PartKey] [varchar](6) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            [LeadId] [bigint] NOT NULL,
            -- The signed quote it installs.
            [QuoteId] [bigint] NULL,
            [CustomerId] [bigint] NULL,
            -- The invoice for this phase, once there is one.
            [InvoiceId] [bigint] NULL,
            -- The Installation (or Service Visit) appointment on the calendar.
            [AppointmentId] [bigint] NULL,
            -- PreWire, Install or Service (matches MAC.Invoices.Phase).
            [Phase] [varchar](10) NOT NULL CONSTRAINT [DF_InstallJobs_Phase] DEFAULT ('Install'),
            -- Scheduled, InProgress, Completed or Canceled.
            [Status] [varchar](12) NOT NULL CONSTRAINT [DF_InstallJobs_Status] DEFAULT ('Scheduled'),
            [ScheduledStart] [datetimeoffset](7) NULL,
            -- How many days the job should take: a per-job amount is paid in this many daily shares.
            [PlannedDays] [decimal](5, 2) NULL,
            [StartedDate] [datetimeoffset](7) NULL,
            [CompletedDate] [datetimeoffset](7) NULL,
            -- Feet on the quote, and feet confirmed installed on site.
            [PlannedFeet] [decimal](9, 2) NULL,
            [InstalledFeet] [decimal](9, 2) NULL,
            [CrewNotes] [nvarchar](max) NULL,
            -- Changes on every write, so the app cannot save over a newer change.
            [RowVersion] [rowversion] NOT NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_InstallJobs_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_InstallJobs_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_InstallJobs_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_InstallJobs_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_InstallJobs_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_InstallJobs_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_InstallJobs_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_InstallJobs] PRIMARY KEY CLUSTERED ([InstallJobID] ASC),
            CONSTRAINT [FK_InstallJobs_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [FK_InstallJobs_Leads] FOREIGN KEY ([LeadId]) REFERENCES [QAL].[Leads] ([LeadID]),
            CONSTRAINT [FK_InstallJobs_Quotes] FOREIGN KEY ([QuoteId]) REFERENCES [MAC].[Quotes] ([QuoteID]),
            CONSTRAINT [FK_InstallJobs_Customers] FOREIGN KEY ([CustomerId]) REFERENCES [ACE].[Customers] ([CustomerID]),
            CONSTRAINT [FK_InstallJobs_Invoices] FOREIGN KEY ([InvoiceId]) REFERENCES [MAC].[Invoices] ([InvoiceID]),
            CONSTRAINT [FK_InstallJobs_Appointments] FOREIGN KEY ([AppointmentId]) REFERENCES [ACE].[Appointments] ([AppointmentID]),
            CONSTRAINT [CK_InstallJobs_Phase] CHECK ([Phase] IN ('PreWire', 'Install', 'Service')),
            CONSTRAINT [CK_InstallJobs_Status] CHECK ([Status] IN ('Scheduled', 'InProgress', 'Completed', 'Canceled')),
            CONSTRAINT [CK_InstallJobs_Amounts] CHECK (([PlannedDays] IS NULL OR [PlannedDays] > 0) AND ([PlannedFeet] IS NULL OR [PlannedFeet] >= 0) AND ([InstalledFeet] IS NULL OR [InstalledFeet] >= 0)),
            CONSTRAINT [CK_InstallJobs_Completed] CHECK ([Status] <> 'Completed' OR [CompletedDate] IS NOT NULL)
        );
        PRINT 'Created [WRK].[InstallJobs]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobs') AND [name] = N'UX_InstallJobs_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_InstallJobs_Proxy] ON [WRK].[InstallJobs] ([Proxy]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobs') AND [name] = N'IX_InstallJobs_LeadId')
        CREATE NONCLUSTERED INDEX [IX_InstallJobs_LeadId] ON [WRK].[InstallJobs] ([LeadId]) INCLUDE ([Phase], [Status]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobs') AND [name] = N'IX_InstallJobs_Tenant_Status')
        CREATE NONCLUSTERED INDEX [IX_InstallJobs_Tenant_Status] ON [WRK].[InstallJobs] ([DealerTenantId], [Status], [ScheduledStart]) WHERE [IsActive] = 1;
    ---------------------------------------------------------------------------
    -- WRK.InstallJobCrew
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'WRK.InstallJobCrew', N'U') IS NULL
    BEGIN
        CREATE TABLE [WRK].[InstallJobCrew]
        (
            [InstallJobCrewID] [bigint] IDENTITY(1,1) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            [InstallJobId] [bigint] NOT NULL,
            [TeamMemberId] [int] NOT NULL,
            -- NULL only for a helper paid by hand (Adjustment earnings).
            [AgreementId] [int] NULL,
            -- Lead, Installer or Helper.
            [CrewRole] [varchar](10) NOT NULL CONSTRAINT [DF_InstallJobCrew_CrewRole] DEFAULT ('Installer'),
            -- Copied from the agreement: InstallPerFoot, InstallPerJob or InstallHourly.
            [AgreementKind] [varchar](20) NULL,
            [Rate] [decimal](19, 6) NULL,
            [PaySchedule] [varchar](12) NULL,
            -- Per job: this person's total for the job (Rate, or staff's figure), paid in PlannedDays daily shares.
            [JobAmount] [decimal](18, 2) NULL,
            [PlannedDays] [decimal](5, 2) NULL,
            -- This person's share of an amount the crew shares (0.5 = half). NULL: the whole amount.
            [SplitPercent] [decimal](9, 6) NULL,
            [Notes] [nvarchar](1000) NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_InstallJobCrew_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_InstallJobCrew_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_InstallJobCrew_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_InstallJobCrew_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_InstallJobCrew_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_InstallJobCrew_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_InstallJobCrew_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_InstallJobCrew] PRIMARY KEY CLUSTERED ([InstallJobCrewID] ASC),
            CONSTRAINT [FK_InstallJobCrew_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [FK_InstallJobCrew_InstallJobs] FOREIGN KEY ([InstallJobId]) REFERENCES [WRK].[InstallJobs] ([InstallJobID]),
            CONSTRAINT [FK_InstallJobCrew_TeamMembers] FOREIGN KEY ([TeamMemberId]) REFERENCES [WRK].[TeamMembers] ([TeamMemberID]),
            CONSTRAINT [FK_InstallJobCrew_Agreements] FOREIGN KEY ([AgreementId]) REFERENCES [WRK].[Agreements] ([AgreementID]),
            CONSTRAINT [CK_InstallJobCrew_CrewRole] CHECK ([CrewRole] IN ('Lead', 'Installer', 'Helper')),
            CONSTRAINT [CK_InstallJobCrew_Kind] CHECK ([AgreementKind] IS NULL OR [AgreementKind] IN ('InstallPerFoot', 'InstallPerJob', 'InstallHourly')),
            CONSTRAINT [CK_InstallJobCrew_PaySchedule] CHECK ([PaySchedule] IS NULL OR [PaySchedule] IN ('Daily', 'Weekly', 'OnCompletion')),
            CONSTRAINT [CK_InstallJobCrew_Amounts] CHECK (([Rate] IS NULL OR [Rate] >= 0) AND ([JobAmount] IS NULL OR [JobAmount] >= 0) AND ([PlannedDays] IS NULL OR [PlannedDays] > 0) AND ([SplitPercent] IS NULL OR ([SplitPercent] > 0 AND [SplitPercent] <= 1)))
        );
        PRINT 'Created [WRK].[InstallJobCrew]';
    END;

    -- A person is on a job once.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobCrew') AND [name] = N'UX_InstallJobCrew_Job_Member')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_InstallJobCrew_Job_Member] ON [WRK].[InstallJobCrew] ([InstallJobId], [TeamMemberId]) WHERE [IsActive] = 1;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobCrew') AND [name] = N'IX_InstallJobCrew_TeamMemberId')
        CREATE NONCLUSTERED INDEX [IX_InstallJobCrew_TeamMemberId] ON [WRK].[InstallJobCrew] ([TeamMemberId]) INCLUDE ([InstallJobId]) WHERE [IsActive] = 1;
    ---------------------------------------------------------------------------
    -- WRK.WorkLogs
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'WRK.WorkLogs', N'U') IS NULL
    BEGIN
        CREATE TABLE [WRK].[WorkLogs]
        (
            [WorkLogID] [bigint] IDENTITY(1,1) NOT NULL,
            [Proxy] [varchar](100) NOT NULL,
            [PartKey] [varchar](6) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            [InstallJobId] [bigint] NOT NULL,
            [InstallJobCrewId] [bigint] NOT NULL,
            [TeamMemberId] [int] NOT NULL,
            [ReviewedById] [uniqueidentifier] NULL,
            [WorkDate] [date] NOT NULL,
            [Hours] [decimal](5, 2) NULL,
            [FeetInstalled] [decimal](9, 2) NULL,
            -- Full (the planned day's work), Partial or NoShow.
            [DayOutcome] [varchar](10) NOT NULL CONSTRAINT [DF_WorkLogs_DayOutcome] DEFAULT ('Full'),
            [Notes] [nvarchar](2000) NULL,
            -- Submitted, Approved, Held (not paid until the job is done) or Rejected.
            [Status] [varchar](10) NOT NULL CONSTRAINT [DF_WorkLogs_Status] DEFAULT ('Submitted'),
            [ReviewedDate] [datetimeoffset](7) NULL,
            [ReviewNotes] [nvarchar](1000) NULL,
            -- A partial payment staff and the installer agreed on for this day, instead of the computed amount.
            [AgreedAmount] [decimal](18, 2) NULL,
            [RowVersion] [rowversion] NOT NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_WorkLogs_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_WorkLogs_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_WorkLogs_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_WorkLogs_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_WorkLogs_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_WorkLogs_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_WorkLogs_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_WorkLogs] PRIMARY KEY CLUSTERED ([WorkLogID] ASC),
            CONSTRAINT [FK_WorkLogs_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [FK_WorkLogs_InstallJobs] FOREIGN KEY ([InstallJobId]) REFERENCES [WRK].[InstallJobs] ([InstallJobID]),
            CONSTRAINT [FK_WorkLogs_InstallJobCrew] FOREIGN KEY ([InstallJobCrewId]) REFERENCES [WRK].[InstallJobCrew] ([InstallJobCrewID]),
            CONSTRAINT [FK_WorkLogs_TeamMembers] FOREIGN KEY ([TeamMemberId]) REFERENCES [WRK].[TeamMembers] ([TeamMemberID]),
            CONSTRAINT [FK_WorkLogs_ReviewedBy] FOREIGN KEY ([ReviewedById]) REFERENCES [ACC].[Users] ([UserID]),
            CONSTRAINT [CK_WorkLogs_DayOutcome] CHECK ([DayOutcome] IN ('Full', 'Partial', 'NoShow')),
            CONSTRAINT [CK_WorkLogs_Status] CHECK ([Status] IN ('Submitted', 'Approved', 'Held', 'Rejected')),
            CONSTRAINT [CK_WorkLogs_Amounts] CHECK (([Hours] IS NULL OR ([Hours] >= 0 AND [Hours] <= 24)) AND ([FeetInstalled] IS NULL OR [FeetInstalled] >= 0) AND ([AgreedAmount] IS NULL OR [AgreedAmount] >= 0))
        );
        PRINT 'Created [WRK].[WorkLogs]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.WorkLogs') AND [name] = N'UX_WorkLogs_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_WorkLogs_Proxy] ON [WRK].[WorkLogs] ([Proxy]);
    -- One log per person, job and day.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.WorkLogs') AND [name] = N'UX_WorkLogs_Crew_Date')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_WorkLogs_Crew_Date] ON [WRK].[WorkLogs] ([InstallJobCrewId], [WorkDate]) WHERE [IsActive] = 1;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.WorkLogs') AND [name] = N'IX_WorkLogs_TeamMember_Date')
        CREATE NONCLUSTERED INDEX [IX_WorkLogs_TeamMember_Date] ON [WRK].[WorkLogs] ([TeamMemberId], [WorkDate] DESC) INCLUDE ([Status]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.WorkLogs') AND [name] = N'IX_WorkLogs_Tenant_Status')
        CREATE NONCLUSTERED INDEX [IX_WorkLogs_Tenant_Status] ON [WRK].[WorkLogs] ([DealerTenantId], [Status]) WHERE [IsActive] = 1;
    ---------------------------------------------------------------------------
    -- WRK.InstallJobExpenses
    ---------------------------------------------------------------------------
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

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobExpenses') AND [name] = N'UX_InstallJobExpenses_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_InstallJobExpenses_Proxy] ON [WRK].[InstallJobExpenses] ([Proxy]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobExpenses') AND [name] = N'IX_InstallJobExpenses_InstallJobId')
        CREATE NONCLUSTERED INDEX [IX_InstallJobExpenses_InstallJobId] ON [WRK].[InstallJobExpenses] ([InstallJobId]) INCLUDE ([Amount], [ExpenseType]) WHERE [IsActive] = 1;
    ---------------------------------------------------------------------------
    -- WRK.SalesCredits
    ---------------------------------------------------------------------------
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

    -- A rep is credited on a lead once.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.SalesCredits') AND [name] = N'UX_SalesCredits_Lead_Member')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_SalesCredits_Lead_Member] ON [WRK].[SalesCredits] ([LeadId], [TeamMemberId]) WHERE [IsActive] = 1;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.SalesCredits') AND [name] = N'IX_SalesCredits_TeamMemberId')
        CREATE NONCLUSTERED INDEX [IX_SalesCredits_TeamMemberId] ON [WRK].[SalesCredits] ([TeamMemberId]) INCLUDE ([LeadId], [QuoteId], [SplitPercent]) WHERE [IsActive] = 1;
    ---------------------------------------------------------------------------
    -- WRK.ProductFloorPrices
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'WRK.ProductFloorPrices', N'U') IS NULL
    BEGIN
        CREATE TABLE [WRK].[ProductFloorPrices]
        (
            [ProductFloorPriceID] [int] IDENTITY(1,1) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            [ProductId] [int] NOT NULL,
            [FloorPricePerUnit] [decimal](19, 4) NOT NULL,
            [EffectiveFrom] [date] NOT NULL,
            [EffectiveTo] [date] NULL,
            [Notes] [nvarchar](500) NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_ProductFloorPrices_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_ProductFloorPrices_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ProductFloorPrices_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ProductFloorPrices_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ProductFloorPrices_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ProductFloorPrices_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ProductFloorPrices_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_ProductFloorPrices] PRIMARY KEY CLUSTERED ([ProductFloorPriceID] ASC),
            CONSTRAINT [FK_ProductFloorPrices_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [FK_ProductFloorPrices_Products] FOREIGN KEY ([ProductId]) REFERENCES [MAC].[Products] ([ProductID]),
            CONSTRAINT [CK_ProductFloorPrices_Price] CHECK ([FloorPricePerUnit] >= 0),
            CONSTRAINT [CK_ProductFloorPrices_Dates] CHECK ([EffectiveTo] IS NULL OR [EffectiveTo] >= [EffectiveFrom])
        );
        PRINT 'Created [WRK].[ProductFloorPrices]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.ProductFloorPrices') AND [name] = N'IX_ProductFloorPrices_Product')
        CREATE NONCLUSTERED INDEX [IX_ProductFloorPrices_Product] ON [WRK].[ProductFloorPrices] ([ProductId], [EffectiveFrom] DESC) INCLUDE ([FloorPricePerUnit], [EffectiveTo]) WHERE [IsActive] = 1;
    ---------------------------------------------------------------------------
    -- WRK.QuoteSalesTerms
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'WRK.QuoteSalesTerms', N'U') IS NULL
    BEGIN
        CREATE TABLE [WRK].[QuoteSalesTerms]
        (
            [QuoteSalesTermID] [bigint] IDENTITY(1,1) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            [QuoteId] [bigint] NOT NULL,
            [BelowFloorApprovedById] [uniqueidentifier] NULL,
            [FloorSubtotal] [decimal](18, 2) NULL,
            [RetailSubtotal] [decimal](18, 2) NULL,
            [SoldSubtotal] [decimal](18, 2) NULL,
            -- Staff set the floor for this quote instead of taking it from the products.
            [IsFloorOverride] [bit] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_IsFloorOverride] DEFAULT ((0)),
            [BelowFloorApprovedDate] [datetimeoffset](7) NULL,
            [Notes] [nvarchar](1000) NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuoteSalesTerms_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuoteSalesTerms_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuoteSalesTerms_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_QuoteSalesTerms] PRIMARY KEY CLUSTERED ([QuoteSalesTermID] ASC),
            CONSTRAINT [FK_QuoteSalesTerms_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [FK_QuoteSalesTerms_Quotes] FOREIGN KEY ([QuoteId]) REFERENCES [MAC].[Quotes] ([QuoteID]),
            CONSTRAINT [FK_QuoteSalesTerms_ApprovedBy] FOREIGN KEY ([BelowFloorApprovedById]) REFERENCES [ACC].[Users] ([UserID]),
            CONSTRAINT [CK_QuoteSalesTerms_Amounts] CHECK (([FloorSubtotal] IS NULL OR [FloorSubtotal] >= 0) AND ([RetailSubtotal] IS NULL OR [RetailSubtotal] >= 0) AND ([SoldSubtotal] IS NULL OR [SoldSubtotal] >= 0))
        );
        PRINT 'Created [WRK].[QuoteSalesTerms]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.QuoteSalesTerms') AND [name] = N'UX_QuoteSalesTerms_QuoteId')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_QuoteSalesTerms_QuoteId] ON [WRK].[QuoteSalesTerms] ([QuoteId]) WHERE [IsActive] = 1;
    ---------------------------------------------------------------------------
    -- WRK.Payouts
    ---------------------------------------------------------------------------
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

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Payouts') AND [name] = N'UX_Payouts_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_Payouts_Proxy] ON [WRK].[Payouts] ([Proxy]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.Payouts') AND [name] = N'IX_Payouts_TeamMember_PaidDate')
        CREATE NONCLUSTERED INDEX [IX_Payouts_TeamMember_PaidDate] ON [WRK].[Payouts] ([TeamMemberId], [PaidDate] DESC) INCLUDE ([Total], [Status], [Method]);
    ---------------------------------------------------------------------------
    -- WRK.Earnings
    ---------------------------------------------------------------------------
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

    ---------------------------------------------------------------------------
    -- Views
    ---------------------------------------------------------------------------

    -- vwInstallJobCosts
    EXEC sys.sp_executesql N'CREATE OR ALTER VIEW [WRK].[vwInstallJobCosts]
AS
    SELECT
        J.[DealerTenantId]
        , J.[InstallJobID]
        , J.[Proxy]
        , J.[LeadId]
        , J.[QuoteId]
        , J.[Phase]
        , J.[Status]
        , J.[ScheduledStart]
        , J.[CompletedDate]
        , J.[PlannedFeet]
        , J.[InstalledFeet]
        , ISNULL(C.[CrewCount], 0) AS [CrewCount]
        -- Installer pay that is owed or paid (Pending, Approved, Paid), adjustments included.
        , ISNULL(E.[LaborCost], 0) AS [LaborCost]
        , ISNULL(E.[LaborPaid], 0) AS [LaborPaid]
        , ISNULL(X.[ExpenseCost], 0) AS [ExpenseCost]
        , ISNULL(E.[LaborCost], 0) + ISNULL(X.[ExpenseCost], 0) AS [TotalCost]
    FROM [WRK].[InstallJobs] J
    OUTER APPLY (
        SELECT COUNT(*) AS [CrewCount]
        FROM [WRK].[InstallJobCrew] JC
        WHERE JC.[InstallJobId] = J.[InstallJobID] AND JC.[IsActive] = 1
    ) C
    OUTER APPLY (
        SELECT SUM(EA.[Amount]) AS [LaborCost]
            , SUM(CASE WHEN EA.[Status] = ''Paid'' THEN EA.[Amount] ELSE 0 END) AS [LaborPaid]
        FROM [WRK].[Earnings] EA
        WHERE EA.[InstallJobId] = J.[InstallJobID] AND EA.[IsActive] = 1 AND EA.[Status] <> ''Void''
          AND EA.[Kind] IN (''InstallPay'', ''Adjustment'')
    ) E
    OUTER APPLY (
        SELECT SUM(IX.[Amount]) AS [ExpenseCost]
        FROM [WRK].[InstallJobExpenses] IX
        WHERE IX.[InstallJobId] = J.[InstallJobID] AND IX.[IsActive] = 1
    ) X
    WHERE J.[IsActive] = 1;
';

    -- vwLeadInstallCosts
    EXEC sys.sp_executesql N'CREATE OR ALTER VIEW [WRK].[vwLeadInstallCosts]
AS
    SELECT
        L.[DealerTenantId]
        , L.[LeadID] AS [LeadId]
        , Q.[QuoteID] AS [SignedQuoteId]
        -- What the customer pays before tax (the signed quote''s subtotal).
        , Q.[SubTotal] AS [SoldSubtotal]
        , ISNULL(JC.[LaborCost], 0) AS [LaborCost]
        , ISNULL(JC.[ExpenseCost], 0) AS [ExpenseCost]
        -- Materials moved to the lead''s job location, less what came back, at the movement''s unit cost.
        , ISNULL(M.[MaterialCost], 0) AS [MaterialCost]
        , ISNULL(S.[CommissionCost], 0) AS [CommissionCost]
        , ISNULL(S.[BonusCost], 0) AS [BonusCost]
        , ISNULL(JC.[LaborCost], 0) + ISNULL(JC.[ExpenseCost], 0) + ISNULL(M.[MaterialCost], 0)
            + ISNULL(S.[CommissionCost], 0) + ISNULL(S.[BonusCost], 0) AS [TotalCost]
        , Q.[SubTotal] - (ISNULL(JC.[LaborCost], 0) + ISNULL(JC.[ExpenseCost], 0) + ISNULL(M.[MaterialCost], 0)
            + ISNULL(S.[CommissionCost], 0) + ISNULL(S.[BonusCost], 0)) AS [Margin]
    FROM [QAL].[Leads] L
    OUTER APPLY (
        SELECT TOP (1) QQ.[QuoteID], QQ.[SubTotal]
        FROM [MAC].[Quotes] QQ
        WHERE QQ.[LeadId] = L.[LeadID] AND QQ.[Status] = N''Signed'' AND QQ.[IsActive] = 1
        ORDER BY QQ.[QuoteID] DESC
    ) Q
    OUTER APPLY (
        SELECT SUM(V.[LaborCost]) AS [LaborCost], SUM(V.[ExpenseCost]) AS [ExpenseCost]
        FROM [WRK].[vwInstallJobCosts] V
        WHERE V.[LeadId] = L.[LeadID] AND V.[Status] <> ''Canceled''
    ) JC
    OUTER APPLY (
        -- The sign is worked out in the derived table: SQL Server refuses an aggregate that mixes an
        -- outer reference (L.LeadID) with inner columns (Msg 8124).
        SELECT SUM(MC.[LineCost]) AS [MaterialCost]
        FROM (
            SELECT ML.[Quantity] * ISNULL(ML.[UnitCost], 0)
                   * CASE WHEN TL.[LeadId] = L.[LeadID] THEN 1 ELSE -1 END AS [LineCost]
            FROM [INE].[Movements] MV
            JOIN [INE].[MovementLines] ML ON ML.[MovementId] = MV.[MovementID]
            LEFT JOIN [INE].[Locations] TL ON TL.[LocationID] = MV.[ToLocationId]
            LEFT JOIN [INE].[Locations] FL ON FL.[LocationID] = MV.[FromLocationId]
            WHERE (TL.[LeadId] = L.[LeadID] OR FL.[LeadId] = L.[LeadID])
              AND NOT (TL.[LeadId] = L.[LeadID] AND FL.[LeadId] = L.[LeadID])
        ) MC
    ) M
    OUTER APPLY (
        SELECT SUM(CASE WHEN EA.[Kind] IN (''CommissionDeposit'', ''CommissionFinal'')
                          OR (EA.[Kind] = ''Chargeback'' AND R.[Kind] IN (''CommissionDeposit'', ''CommissionFinal''))
                        THEN EA.[Amount] ELSE 0 END) AS [CommissionCost]
            , SUM(CASE WHEN EA.[Kind] = ''Bonus'' OR (EA.[Kind] = ''Chargeback'' AND R.[Kind] = ''Bonus'')
                       THEN EA.[Amount] ELSE 0 END) AS [BonusCost]
        FROM [WRK].[Earnings] EA
        LEFT JOIN [WRK].[Earnings] R ON R.[EarningID] = EA.[ReversesEarningId]
        WHERE EA.[LeadId] = L.[LeadID] AND EA.[IsActive] = 1 AND EA.[Status] <> ''Void''
          AND EA.[InstallJobId] IS NULL
    ) S
    WHERE L.[IsDeleted] = 0
      AND (Q.[QuoteID] IS NOT NULL
           OR EXISTS (SELECT 1 FROM [WRK].[InstallJobs] J WHERE J.[LeadId] = L.[LeadID] AND J.[IsActive] = 1));
';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'WRK schema: team members, agreements, install jobs, crews, work logs, expenses, sales credits, floor prices, earnings, payouts, cost views',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
