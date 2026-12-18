/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: InstallJobs
 * Description: The install work for a sold lead: one row per phase (PreWire, Install) or service visit. Its crew,
 *              daily work logs and expenses hang off it, and WRK.vwInstallJobCosts adds them up. Proxy prefix WKJB.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: ACC.DealerTenants, QAL.Leads, MAC.Quotes, ACE.Customers, MAC.Invoices, ACE.Appointments
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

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
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobs') AND [name] = N'UX_InstallJobs_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_InstallJobs_Proxy] ON [WRK].[InstallJobs] ([Proxy]);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobs') AND [name] = N'IX_InstallJobs_LeadId')
    CREATE NONCLUSTERED INDEX [IX_InstallJobs_LeadId] ON [WRK].[InstallJobs] ([LeadId]) INCLUDE ([Phase], [Status]);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobs') AND [name] = N'IX_InstallJobs_Tenant_Status')
    CREATE NONCLUSTERED INDEX [IX_InstallJobs_Tenant_Status] ON [WRK].[InstallJobs] ([DealerTenantId], [Status], [ScheduledStart]) WHERE [IsActive] = 1;
GO
