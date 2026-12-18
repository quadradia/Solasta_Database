/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: InstallJobCrew
 * Description: Who works an install job and how they are paid on it: the agreement (the person's default unless staff
 *              pick another) and its terms copied when they are assigned, so a later agreement never reprices the job.
 *              A per-job amount (JobAmount) is paid in PlannedDays daily shares; a per-foot or per-job amount shared by the
 *              crew takes SplitPercent.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: WRK.InstallJobs, WRK.TeamMembers, WRK.Agreements
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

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
GO

-- A person is on a job once.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobCrew') AND [name] = N'UX_InstallJobCrew_Job_Member')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_InstallJobCrew_Job_Member] ON [WRK].[InstallJobCrew] ([InstallJobId], [TeamMemberId]) WHERE [IsActive] = 1;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.InstallJobCrew') AND [name] = N'IX_InstallJobCrew_TeamMemberId')
    CREATE NONCLUSTERED INDEX [IX_InstallJobCrew_TeamMemberId] ON [WRK].[InstallJobCrew] ([TeamMemberId]) INCLUDE ([InstallJobId]) WHERE [IsActive] = 1;
GO
