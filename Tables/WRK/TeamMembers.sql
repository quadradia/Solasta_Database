/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: TeamMembers
 * Description: A person who installs or sells for the dealer: an employee or a 1099 contractor, an installer, a sales
 *              rep or both. UserId is the person's login (NULL for helpers, who have no login for now). Helpers can work
 *              under a contractor (ContractorTeamMemberId). No SSN, tax id, bank account or driver's license is kept here:
 *              W-9s, insurance certificates and IDs are DOC files. Proxy prefix WKTM.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: ACC.DealerTenants, ACC.Users
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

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
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.TeamMembers') AND [name] = N'UX_TeamMembers_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_TeamMembers_Proxy] ON [WRK].[TeamMembers] ([Proxy]);
-- One active team member per login and tenant.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.TeamMembers') AND [name] = N'UX_TeamMembers_Tenant_User')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_TeamMembers_Tenant_User] ON [WRK].[TeamMembers] ([DealerTenantId], [UserId]) WHERE [UserId] IS NOT NULL AND [IsActive] = 1;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.TeamMembers') AND [name] = N'IX_TeamMembers_Tenant_Name')
    CREATE NONCLUSTERED INDEX [IX_TeamMembers_Tenant_Name] ON [WRK].[TeamMembers] ([DealerTenantId], [LastName], [FirstName]) INCLUDE ([IsInstaller], [IsSalesRep], [WorkerType]) WHERE [IsActive] = 1;
GO
