/*
Migration: 20261217_1900_CreateACT_StaffTasks
Author: Andres Sosa
Date: 2026-12-17
Description: Staff tasks, phase 1 of "tasks and notifications" (a to-do list per person, like HubSpot's tasks).
               ACT (schema)    Activities: tasks now, notifications in phase 2.
               ACT.TaskTypes   How a task is done (Call, Text, Email, To-do, Site Visit, Install, Service), per tenant,
                               seeded for every tenant. Team says which shared queue it falls in by default.
               ACT.StaffTasks       One thing someone has to do, assigned to a user (AssignedToUserId) or left in a team's
                               queue (Team: Sales, CSR, Install), tied to the lead, customer, quote, invoice,
                               appointment or conversation it is about. Goal (SetAppointment, QuoteFollowUp,
                               CollectPayment, CallBack) is what has to happen; the API closes a task when it does.
                               Source Manual, Rule (made by an automatic rule, RuleCode) or Import. RowVersion for
                               concurrent edits. Proxy prefix ATTK. Named StaffTasks, not Tasks: the generated
                                    class Task would clash with System.Threading.Tasks.Task.
               QAL.Leads       OwnerUserId: the staff member who owns the lead (whoever creates it in the admin app;
                               leads from the website, Meta and imports stay unowned until someone takes them).
                               Added at the end, then GEN.spTableRebuildColumnOrder puts it with the other FKs.
             Existing tasks in QAL.LeadNotes (Kind Task, mostly from the GoHighLevel import) are copied into ACT.StaffTasks
             (Source Import; ExternalSource GHL with the same ExternalId, or LEADNOTE with the LeadNoteID). The
             LeadNotes rows are not changed.
Dependencies:
  20261202_1600_AddQAL_LeadNotesAndGhlImport (QAL.LeadNotes)
  20261123_1530_AddACE_Appointments (ACE.Appointments)
  20261120_0200_AddMAC_InvoicesAndPayments (MAC.Invoices)
  20261216_0100_CreateGEN_spTableRebuildColumnOrder (GEN.spTableRebuildColumnOrder)
Rollback:
  DROP TABLE [ACT].[StaffTasks];
  DROP TABLE [ACT].[TaskTypes];
  DROP SCHEMA [ACT];
  ALTER TABLE [QAL].[Leads] DROP CONSTRAINT [FK_Leads_OwnerUsers];
  DROP INDEX [IX_Leads_OwnerUserId] ON [QAL].[Leads];
  ALTER TABLE [QAL].[Leads] DROP COLUMN [OwnerUserId];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261217_1900_CreateACT_StaffTasks';
Expected impact: a new schema and two new tables (types seeded per tenant, tasks copied from lead notes), and one
             nullable column on QAL.Leads. QAL.Leads is rebuilt (TABLOCKX until commit; rowversion values renewed).
             Take a backup first, and run the AGC (--profile solasta, with ACT in its schemas) afterwards.
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261217_1900_CreateACT_StaffTasks';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'QAL.LeadNotes', N'U') IS NULL OR OBJECT_ID(N'ACE.Appointments', N'U') IS NULL
       OR OBJECT_ID(N'MAC.Invoices', N'U') IS NULL OR OBJECT_ID(N'GEN.spTableRebuildColumnOrder', N'P') IS NULL
       OR OBJECT_ID(N'UTL.fxGetPartKey', N'FN') IS NULL
        THROW 50001, 'Staff tasks need QAL.LeadNotes, ACE.Appointments, MAC.Invoices, GEN.spTableRebuildColumnOrder and UTL.fxGetPartKey.', 1;

    IF SCHEMA_ID(N'ACT') IS NULL
        EXEC (N'CREATE SCHEMA [ACT] AUTHORIZATION [dbo]');

    ---------------------------------------------------------------------------
    -- ACT.TaskTypes
    ---------------------------------------------------------------------------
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
        PRINT 'Created [ACT].[TaskTypes]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.TaskTypes') AND [name] = N'UX_TaskTypes_Tenant_Code')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_TaskTypes_Tenant_Code] ON [ACT].[TaskTypes] ([DealerTenantId], [Code]);

    ---------------------------------------------------------------------------
    -- ACT.StaffTasks
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'ACT.StaffTasks', N'U') IS NULL
    BEGIN
        CREATE TABLE [ACT].[StaffTasks]
        (
            [TaskID] [bigint] IDENTITY(1,1) NOT NULL,
            [Proxy] [varchar](100) NOT NULL,
            [PartKey] [varchar](6) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            [TaskTypeId] [int] NOT NULL,
            -- Who does it. NULL: it waits in the Team queue until someone takes it.
            [AssignedToUserId] [uniqueidentifier] NULL,
            -- What it is about (any that apply; a task with none is a personal to-do).
            [LeadId] [bigint] NULL,
            [CustomerId] [bigint] NULL,
            [QuoteId] [bigint] NULL,
            [InvoiceId] [bigint] NULL,
            [AppointmentId] [bigint] NULL,
            [ConversationId] [bigint] NULL,
            -- Who finished or canceled it (a user id like CreatedById, without a foreign key: the AGC names a navigation
            -- after its table, so a second key to ACC.Users would clash with AssignedToUserId's).
            [CompletedById] [uniqueidentifier] NULL,
            [Title] [nvarchar](200) NOT NULL,
            [Notes] [nvarchar](max) NULL,
            -- What has to happen; the API closes the task when it does. NULL: closed by hand only.
            [Goal] [varchar](30) NULL,
            [Priority] [varchar](10) NOT NULL CONSTRAINT [DF_StaffTasks_Priority] DEFAULT ('Normal'),
            [Status] [varchar](20) NOT NULL CONSTRAINT [DF_StaffTasks_Status] DEFAULT ('Open'),
            [Team] [varchar](20) NULL,
            [DueDate] [datetimeoffset](7) NULL,
            -- 0: due on DueDate's day, any time (shown without a time, overdue the day after).
            [DueHasTime] [bit] NOT NULL CONSTRAINT [DF_StaffTasks_DueHasTime] DEFAULT ((1)),
            -- When to remind the assignee; ReminderSentDate is set once the reminder went out.
            [ReminderDate] [datetimeoffset](7) NULL,
            [ReminderSentDate] [datetimeoffset](7) NULL,
            [CompletedDate] [datetimeoffset](7) NULL,
            -- What happened, e.g. "Left a voicemail", "Booked for Friday".
            [Outcome] [nvarchar](1000) NULL,
            [Source] [varchar](20) NOT NULL CONSTRAINT [DF_StaffTasks_Source] DEFAULT ('Manual'),
            -- The automatic rule that made it (Source Rule), so a rule never makes the same task twice.
            [RuleCode] [varchar](50) NULL,
            -- Where an imported task came from: GHL (GoHighLevel id) or LEADNOTE (QAL.LeadNotes id).
            [ExternalSource] [varchar](20) NULL,
            [ExternalId] [nvarchar](100) NULL,
            [RowVersion] [rowversion] NOT NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_StaffTasks_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_StaffTasks_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_StaffTasks_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_StaffTasks_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_StaffTasks_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_StaffTasks_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_StaffTasks_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_StaffTasks] PRIMARY KEY CLUSTERED ([TaskID] ASC),
            CONSTRAINT [FK_StaffTasks_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [FK_StaffTasks_TaskTypes] FOREIGN KEY ([TaskTypeId]) REFERENCES [ACT].[TaskTypes] ([TaskTypeID]),
            CONSTRAINT [FK_StaffTasks_AssignedUsers] FOREIGN KEY ([AssignedToUserId]) REFERENCES [ACC].[Users] ([UserID]),
            CONSTRAINT [FK_StaffTasks_Leads] FOREIGN KEY ([LeadId]) REFERENCES [QAL].[Leads] ([LeadID]),
            CONSTRAINT [FK_StaffTasks_Customers] FOREIGN KEY ([CustomerId]) REFERENCES [ACE].[Customers] ([CustomerID]),
            CONSTRAINT [FK_StaffTasks_Quotes] FOREIGN KEY ([QuoteId]) REFERENCES [MAC].[Quotes] ([QuoteID]),
            CONSTRAINT [FK_StaffTasks_Invoices] FOREIGN KEY ([InvoiceId]) REFERENCES [MAC].[Invoices] ([InvoiceID]),
            CONSTRAINT [FK_StaffTasks_Appointments] FOREIGN KEY ([AppointmentId]) REFERENCES [ACE].[Appointments] ([AppointmentID]),
            CONSTRAINT [FK_StaffTasks_Conversations] FOREIGN KEY ([ConversationId]) REFERENCES [MSG].[Conversations] ([ConversationID]),
            CONSTRAINT [CK_StaffTasks_Title] CHECK (LEN([Title]) > 0),
            CONSTRAINT [CK_StaffTasks_Goal] CHECK ([Goal] IS NULL OR [Goal] IN ('SetAppointment', 'QuoteFollowUp', 'CollectPayment', 'CallBack')),
            CONSTRAINT [CK_StaffTasks_Priority] CHECK ([Priority] IN ('Low', 'Normal', 'High')),
            CONSTRAINT [CK_StaffTasks_Status] CHECK ([Status] IN ('Open', 'Done', 'Canceled')),
            CONSTRAINT [CK_StaffTasks_Team] CHECK ([Team] IS NULL OR [Team] IN ('Sales', 'CSR', 'Install')),
            CONSTRAINT [CK_StaffTasks_Completed] CHECK (([Status] = 'Open' AND [CompletedDate] IS NULL)
                                                OR ([Status] <> 'Open' AND [CompletedDate] IS NOT NULL)),
            CONSTRAINT [CK_StaffTasks_Source] CHECK ([Source] IN ('Manual', 'Rule', 'Import')),
            CONSTRAINT [CK_StaffTasks_External] CHECK (([ExternalSource] IS NULL AND [ExternalId] IS NULL)
                                               OR ([ExternalSource] IS NOT NULL AND [ExternalId] IS NOT NULL))
        );
        PRINT 'Created [ACT].[StaffTasks]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.StaffTasks') AND [name] = N'UX_StaffTasks_Proxy')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_StaffTasks_Proxy] ON [ACT].[StaffTasks] ([Proxy]);
    -- My Work: a person's open tasks by due date.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.StaffTasks') AND [name] = N'IX_StaffTasks_AssignedToUserId')
        CREATE NONCLUSTERED INDEX [IX_StaffTasks_AssignedToUserId] ON [ACT].[StaffTasks] ([AssignedToUserId], [Status], [DueDate])
            WHERE [AssignedToUserId] IS NOT NULL AND [IsDeleted] = 0;
    -- Team queues: unassigned open tasks.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.StaffTasks') AND [name] = N'IX_StaffTasks_Queue')
        CREATE NONCLUSTERED INDEX [IX_StaffTasks_Queue] ON [ACT].[StaffTasks] ([DealerTenantId], [Team], [Status], [DueDate])
            WHERE [AssignedToUserId] IS NULL AND [IsDeleted] = 0;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.StaffTasks') AND [name] = N'IX_StaffTasks_LeadId')
        CREATE NONCLUSTERED INDEX [IX_StaffTasks_LeadId] ON [ACT].[StaffTasks] ([LeadId], [Status]) WHERE [LeadId] IS NOT NULL;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.StaffTasks') AND [name] = N'IX_StaffTasks_CustomerId')
        CREATE NONCLUSTERED INDEX [IX_StaffTasks_CustomerId] ON [ACT].[StaffTasks] ([CustomerId], [Status]) WHERE [CustomerId] IS NOT NULL;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.StaffTasks') AND [name] = N'IX_StaffTasks_QuoteId')
        CREATE NONCLUSTERED INDEX [IX_StaffTasks_QuoteId] ON [ACT].[StaffTasks] ([QuoteId], [Status]) WHERE [QuoteId] IS NOT NULL;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.StaffTasks') AND [name] = N'IX_StaffTasks_InvoiceId')
        CREATE NONCLUSTERED INDEX [IX_StaffTasks_InvoiceId] ON [ACT].[StaffTasks] ([InvoiceId], [Status]) WHERE [InvoiceId] IS NOT NULL;
    -- Reminders still to send.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.StaffTasks') AND [name] = N'IX_StaffTasks_Reminder')
        CREATE NONCLUSTERED INDEX [IX_StaffTasks_Reminder] ON [ACT].[StaffTasks] ([ReminderDate])
            WHERE [ReminderDate] IS NOT NULL AND [ReminderSentDate] IS NULL AND [Status] = 'Open' AND [IsDeleted] = 0;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.StaffTasks') AND [name] = N'UX_StaffTasks_External')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_StaffTasks_External] ON [ACT].[StaffTasks] ([DealerTenantId], [ExternalSource], [ExternalId])
            WHERE [ExternalSource] IS NOT NULL;

    ---------------------------------------------------------------------------
    -- QAL.Leads: the lead's owner
    ---------------------------------------------------------------------------
    IF COL_LENGTH(N'QAL.Leads', N'OwnerUserId') IS NULL
        ALTER TABLE [QAL].[Leads] ADD [OwnerUserId] [uniqueidentifier] NULL;
    IF OBJECT_ID(N'QAL.FK_Leads_OwnerUsers', N'F') IS NULL
        EXEC sys.sp_executesql N'ALTER TABLE [QAL].[Leads] WITH CHECK ADD CONSTRAINT [FK_Leads_OwnerUsers]
            FOREIGN KEY ([OwnerUserId]) REFERENCES [ACC].[Users] ([UserID])';

    -- ADD puts the column after the audit columns; rebuild the table into the constitutional order.
    DECLARE @Needs bit = NULL;
    EXEC [GEN].[spTableRebuildColumnOrder] @SchemaName = N'QAL', @TableName = N'Leads', @Execute = 1, @NeedsRebuild = @Needs OUTPUT;
    SET @Needs = NULL;
    EXEC [GEN].[spTableRebuildColumnOrder] @SchemaName = N'QAL', @TableName = N'Leads', @Execute = 0, @NeedsRebuild = @Needs OUTPUT;
    IF @Needs = 1
        THROW 50002, 'QAL.Leads still does not follow the column order rule after its rebuild.', 1;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.Leads') AND [name] = N'IX_Leads_OwnerUserId')
        EXEC sys.sp_executesql N'CREATE NONCLUSTERED INDEX [IX_Leads_OwnerUserId] ON [QAL].[Leads] ([OwnerUserId]) WHERE [OwnerUserId] IS NOT NULL';

    ---------------------------------------------------------------------------
    -- Seeds: task types for every tenant (staff can rename, add or retire them)
    ---------------------------------------------------------------------------
    INSERT INTO [ACT].[TaskTypes] ([DealerTenantId], [Code], [Name], [Kind], [Team], [Color], [DefaultDueMinutes], [SortOrder])
    SELECT T.[DealerTenantID], S.[Code], S.[Name], S.[Kind], S.[Team], S.[Color], S.[Minutes], S.[SortOrder]
    FROM [ACC].[DealerTenants] T
    CROSS JOIN (VALUES
        ('CALL', N'Call', 'Call', 'Sales', '#16A34A', 60, 10),
        ('TEXT', N'Text', 'Text', 'Sales', '#0891B2', 60, 20),
        ('EMAIL', N'Email', 'Email', 'Sales', '#2563EB', 1440, 30),
        ('TODO', N'To-do', 'ToDo', NULL, '#6B7280', 1440, 40),
        ('SITE_VISIT', N'Site Visit', 'Visit', 'Sales', '#9333EA', NULL, 50),
        ('INSTALL', N'Install', 'Visit', 'Install', '#EA580C', NULL, 60),
        ('SERVICE', N'Service', 'Visit', 'Install', '#DC2626', NULL, 70)
    ) AS S ([Code], [Name], [Kind], [Team], [Color], [Minutes], [SortOrder])
    WHERE T.[IsDeleted] = 0
      AND NOT EXISTS (SELECT 1 FROM [ACT].[TaskTypes] A WHERE A.[DealerTenantId] = T.[DealerTenantID] AND A.[Code] = S.[Code]);

    ---------------------------------------------------------------------------
    -- Copy the tasks kept in QAL.LeadNotes (Kind Task) into ACT.StaffTasks. Dynamic SQL, so the batch still
    -- compiles before ACT.StaffTasks exists.
    ---------------------------------------------------------------------------
    EXEC sys.sp_executesql N'
    INSERT INTO [ACT].[StaffTasks] ([Proxy], [PartKey], [DealerTenantId], [TaskTypeId], [LeadId], [Title], [Notes], [Priority], [Status],
                               [Team], [DueDate], [DueHasTime], [CompletedDate], [Source], [ExternalSource], [ExternalId],
                               [ModifiedDate], [ModifiedById], [CreatedDate], [CreatedById])
    SELECT ''ATTK:'' + P.[PartKey] + '':'' + CAST(NEWID() AS varchar(36)), P.[PartKey], N.[DealerTenantId], TT.[TaskTypeID], N.[LeadId],
           LEFT(ISNULL(NULLIF(LTRIM(RTRIM(REPLACE(F.[FirstLine], CHAR(13), ''''))), ''''), N''Task''), 200),
           N.[Body], ''Normal'',
           CASE WHEN N.[CompletedDate] IS NULL THEN ''Open'' ELSE ''Done'' END,
           ''Sales'', N.[DueDate], 1, N.[CompletedDate], ''Import'',
           CASE WHEN N.[ExternalSource] = ''GHL'' THEN ''GHL'' ELSE ''LEADNOTE'' END,
           CASE WHEN N.[ExternalSource] = ''GHL'' THEN N.[ExternalId] ELSE CAST(N.[LeadNoteID] AS nvarchar(100)) END,
           N.[ModifiedDate], N.[ModifiedById], N.[CreatedDate], N.[CreatedById]
    FROM [QAL].[LeadNotes] N
    JOIN [ACT].[TaskTypes] TT ON TT.[DealerTenantId] = N.[DealerTenantId] AND TT.[Code] = ''TODO''
    CROSS APPLY (SELECT [UTL].[fxGetPartKey]() AS [PartKey]) P
    CROSS APPLY (SELECT CASE WHEN CHARINDEX(CHAR(10), N.[Body]) > 0
                             THEN LEFT(N.[Body], CHARINDEX(CHAR(10), N.[Body]) - 1) ELSE N.[Body] END AS [FirstLine]) F
    WHERE N.[Kind] = ''Task'' AND N.[IsActive] = 1 AND N.[IsDeleted] = 0
      AND NOT EXISTS (SELECT 1 FROM [ACT].[StaffTasks] X
                      WHERE X.[DealerTenantId] = N.[DealerTenantId]
                        AND X.[ExternalSource] = CASE WHEN N.[ExternalSource] = ''GHL'' THEN ''GHL'' ELSE ''LEADNOTE'' END
                        AND X.[ExternalId] = CASE WHEN N.[ExternalSource] = ''GHL'' THEN N.[ExternalId] ELSE CAST(N.[LeadNoteID] AS nvarchar(100)) END);
    PRINT ''Copied '' + CAST(@@ROWCOUNT AS nvarchar(10)) + '' lead note task(s) into [ACT].[StaffTasks]'';';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'Staff tasks: ACT schema, ACT.TaskTypes (seeded per tenant), ACT.StaffTasks (lead note tasks copied), QAL.Leads.OwnerUserId',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
