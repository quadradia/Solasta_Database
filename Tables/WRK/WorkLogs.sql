/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: WorkLogs
 * Description: One day of one person's work on an install job, submitted from the app and approved by staff. An approved
 *              Full day pays the agreement's daily amount (hours x rate, feet x rate, or one daily share of a per-job
 *              amount). A Partial or NoShow day is held until the job is done, unless staff agree on AgreedAmount.
 *              Proxy prefix WKWL.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: WRK.InstallJobs, WRK.InstallJobCrew, WRK.TeamMembers, ACC.Users
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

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
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.WorkLogs') AND [name] = N'UX_WorkLogs_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_WorkLogs_Proxy] ON [WRK].[WorkLogs] ([Proxy]);
-- One log per person, job and day.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.WorkLogs') AND [name] = N'UX_WorkLogs_Crew_Date')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_WorkLogs_Crew_Date] ON [WRK].[WorkLogs] ([InstallJobCrewId], [WorkDate]) WHERE [IsActive] = 1;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.WorkLogs') AND [name] = N'IX_WorkLogs_TeamMember_Date')
    CREATE NONCLUSTERED INDEX [IX_WorkLogs_TeamMember_Date] ON [WRK].[WorkLogs] ([TeamMemberId], [WorkDate] DESC) INCLUDE ([Status]);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.WorkLogs') AND [name] = N'IX_WorkLogs_Tenant_Status')
    CREATE NONCLUSTERED INDEX [IX_WorkLogs_Tenant_Status] ON [WRK].[WorkLogs] ([DealerTenantId], [Status]) WHERE [IsActive] = 1;
GO
