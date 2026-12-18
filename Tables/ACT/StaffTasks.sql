/*******************************************************************************
 * Object Type: Table
 * Schema: ACT
 * Name: StaffTasks
 * Description: One thing a staff member has to do, assigned to a user or waiting in a team queue (Sales, CSR,
               Install), tied to the lead, customer, quote, invoice, appointment or conversation it is about. Goal
               (SetAppointment, QuoteFollowUp, CollectPayment, CallBack) is what has to happen; the API closes the
               task when it does. Proxy prefix ATTK.
 * Author: Andres Sosa
 * Created: 2026-12-17
 * Dependencies: ACC.DealerTenants, ACC.Users, ACT.TaskTypes, QAL.Leads, ACE.Customers, MAC.Quotes, MAC.Invoices,
                 ACE.Appointments, MSG.Conversations
 * Migrations: 20261217_1900_CreateACT_StaffTasks
 ******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID(N'ACT.StaffTasks', N'U') IS NULL
BEGIN
    CREATE TABLE [ACT].[StaffTasks]
    (
        [StaffTaskID] [bigint] IDENTITY(1,1) NOT NULL,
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
        CONSTRAINT [PK_StaffTasks] PRIMARY KEY CLUSTERED ([StaffTaskID] ASC),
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
GO
