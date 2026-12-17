/*******************************************************************************
 * Object Type: Table
 * Schema: ACT
 * Name: TaskTypes
 * Description: How a staff task is done (Kind Call, Text, Email, Visit, ToDo), per tenant, with the team queue it
               falls in by default. Seeded for every tenant: CALL, TEXT, EMAIL, TODO, SITE_VISIT, INSTALL, SERVICE.
 * Author: Andres Sosa
 * Created: 2026-12-17
 * Dependencies: ACC.DealerTenants
 * Migrations: 20261217_1900_CreateACT_StaffTasks
 ******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID(N'ACT.TaskTypes', N'U') IS NULL
BEGIN
    CREATE TABLE [ACT].[TaskTypes]
    (
        [TaskTypeID] [int] IDENTITY(1,1) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        -- Made from the name, unique per tenant, e.g. CALL, SITE_VISIT.
        [Code] [varchar](30) NOT NULL,
        [Name] [nvarchar](60) NOT NULL,
        -- How it is done, which picks the icon and the quick action: Call, Text, Email, Visit or ToDo.
        [Kind] [varchar](20) NOT NULL,
        -- The shared queue a task of this type falls in when nobody is assigned: Sales, CSR or Install.
        [Team] [varchar](20) NULL,
        -- #RRGGBB
        [Color] [varchar](7) NULL,
        -- A new task of this type is due this many minutes after it is made, when no due date is given.
        [DefaultDueMinutes] [int] NULL,
        [SortOrder] [int] NOT NULL CONSTRAINT [DF_TaskTypes_SortOrder] DEFAULT ((0)),
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_TaskTypes_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_TaskTypes_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_TaskTypes_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_TaskTypes_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_TaskTypes_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_TaskTypes_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_TaskTypes_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_TaskTypes] PRIMARY KEY CLUSTERED ([TaskTypeID] ASC),
        CONSTRAINT [FK_TaskTypes_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [CK_TaskTypes_Kind] CHECK ([Kind] IN ('Call', 'Text', 'Email', 'Visit', 'ToDo')),
        CONSTRAINT [CK_TaskTypes_Team] CHECK ([Team] IS NULL OR [Team] IN ('Sales', 'CSR', 'Install')),
        CONSTRAINT [CK_TaskTypes_Color] CHECK ([Color] IS NULL OR [Color] LIKE '#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]'),
        CONSTRAINT [CK_TaskTypes_DefaultDueMinutes] CHECK ([DefaultDueMinutes] IS NULL OR [DefaultDueMinutes] >= 0)
    );
END;

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.TaskTypes') AND [name] = N'UX_TaskTypes_Tenant_Code')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_TaskTypes_Tenant_Code] ON [ACT].[TaskTypes] ([DealerTenantId], [Code]);
GO
