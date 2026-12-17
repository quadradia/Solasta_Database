/*******************************************************************************
 * Object Type: Table
 * Schema: ACT
 * Name: Tasks
 * Description: One thing a staff member has to do, assigned to a user or waiting in a team queue (Sales, CSR,
               Install), tied to the lead, customer, quote, invoice, appointment or conversation it is about. Goal
               (SetAppointment, QuoteFollowUp, CollectPayment, CallBack) is what has to happen; the API closes the
               task when it does. Proxy prefix ATTK.
 * Author: Andres Sosa
 * Created: 2026-12-17
 * Dependencies: ACC.DealerTenants, ACC.Users, ACT.TaskTypes, QAL.Leads, ACE.Customers, MAC.Quotes, MAC.Invoices,
                 ACE.Appointments, MSG.Conversations
 * Migrations: 20261217_1900_CreateACT_Tasks
 ******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID(N'ACT.Tasks', N'U') IS NULL
BEGIN
    CREATE TABLE [ACT].[Tasks]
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
        -- Who finished or canceled it.
        [CompletedById] [uniqueidentifier] NULL,
        [Title] [nvarchar](200) NOT NULL,
        [Notes] [nvarchar](max) NULL,
        -- What has to happen; the API closes the task when it does. NULL: closed by hand only.
        [Goal] [varchar](30) NULL,
        [Priority] [varchar](10) NOT NULL CONSTRAINT [DF_Tasks_Priority] DEFAULT ('Normal'),
        [Status] [varchar](20) NOT NULL CONSTRAINT [DF_Tasks_Status] DEFAULT ('Open'),
        [Team] [varchar](20) NULL,
        [DueDate] [datetimeoffset](7) NULL,
        -- 0: due on DueDate's day, any time (shown without a time, overdue the day after).
        [DueHasTime] [bit] NOT NULL CONSTRAINT [DF_Tasks_DueHasTime] DEFAULT ((1)),
        -- When to remind the assignee; ReminderSentDate is set once the reminder went out.
        [ReminderDate] [datetimeoffset](7) NULL,
        [ReminderSentDate] [datetimeoffset](7) NULL,
        [CompletedDate] [datetimeoffset](7) NULL,
        -- What happened, e.g. "Left a voicemail", "Booked for Friday".
        [Outcome] [nvarchar](1000) NULL,
        [Source] [varchar](20) NOT NULL CONSTRAINT [DF_Tasks_Source] DEFAULT ('Manual'),
        -- The automatic rule that made it (Source Rule), so a rule never makes the same task twice.
        [RuleCode] [varchar](50) NULL,
        -- Where an imported task came from: GHL (GoHighLevel id) or LEADNOTE (QAL.LeadNotes id).
        [ExternalSource] [varchar](20) NULL,
        [ExternalId] [nvarchar](100) NULL,
        [RowVersion] [rowversion] NOT NULL,
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_Tasks_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_Tasks_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Tasks_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Tasks_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Tasks_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Tasks_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Tasks_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_Tasks] PRIMARY KEY CLUSTERED ([TaskID] ASC),
        CONSTRAINT [FK_Tasks_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_Tasks_TaskTypes] FOREIGN KEY ([TaskTypeId]) REFERENCES [ACT].[TaskTypes] ([TaskTypeID]),
        CONSTRAINT [FK_Tasks_AssignedUsers] FOREIGN KEY ([AssignedToUserId]) REFERENCES [ACC].[Users] ([UserID]),
        CONSTRAINT [FK_Tasks_Leads] FOREIGN KEY ([LeadId]) REFERENCES [QAL].[Leads] ([LeadID]),
        CONSTRAINT [FK_Tasks_Customers] FOREIGN KEY ([CustomerId]) REFERENCES [ACE].[Customers] ([CustomerID]),
        CONSTRAINT [FK_Tasks_Quotes] FOREIGN KEY ([QuoteId]) REFERENCES [MAC].[Quotes] ([QuoteID]),
        CONSTRAINT [FK_Tasks_Invoices] FOREIGN KEY ([InvoiceId]) REFERENCES [MAC].[Invoices] ([InvoiceID]),
        CONSTRAINT [FK_Tasks_Appointments] FOREIGN KEY ([AppointmentId]) REFERENCES [ACE].[Appointments] ([AppointmentID]),
        CONSTRAINT [FK_Tasks_Conversations] FOREIGN KEY ([ConversationId]) REFERENCES [MSG].[Conversations] ([ConversationID]),
        CONSTRAINT [FK_Tasks_CompletedUsers] FOREIGN KEY ([CompletedById]) REFERENCES [ACC].[Users] ([UserID]),
        CONSTRAINT [CK_Tasks_Title] CHECK (LEN([Title]) > 0),
        CONSTRAINT [CK_Tasks_Goal] CHECK ([Goal] IS NULL OR [Goal] IN ('SetAppointment', 'QuoteFollowUp', 'CollectPayment', 'CallBack')),
        CONSTRAINT [CK_Tasks_Priority] CHECK ([Priority] IN ('Low', 'Normal', 'High')),
        CONSTRAINT [CK_Tasks_Status] CHECK ([Status] IN ('Open', 'Done', 'Canceled')),
        CONSTRAINT [CK_Tasks_Team] CHECK ([Team] IS NULL OR [Team] IN ('Sales', 'CSR', 'Install')),
        CONSTRAINT [CK_Tasks_Completed] CHECK (([Status] = 'Open' AND [CompletedDate] IS NULL)
                                            OR ([Status] <> 'Open' AND [CompletedDate] IS NOT NULL)),
        CONSTRAINT [CK_Tasks_Source] CHECK ([Source] IN ('Manual', 'Rule', 'Import')),
        CONSTRAINT [CK_Tasks_External] CHECK (([ExternalSource] IS NULL AND [ExternalId] IS NULL)
                                           OR ([ExternalSource] IS NOT NULL AND [ExternalId] IS NOT NULL))
    );
END;

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.Tasks') AND [name] = N'UX_Tasks_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Tasks_Proxy] ON [ACT].[Tasks] ([Proxy]);
-- My Work: a person's open tasks by due date.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.Tasks') AND [name] = N'IX_Tasks_AssignedToUserId')
    CREATE NONCLUSTERED INDEX [IX_Tasks_AssignedToUserId] ON [ACT].[Tasks] ([AssignedToUserId], [Status], [DueDate])
        WHERE [AssignedToUserId] IS NOT NULL AND [IsDeleted] = 0;
-- Team queues: unassigned open tasks.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.Tasks') AND [name] = N'IX_Tasks_Queue')
    CREATE NONCLUSTERED INDEX [IX_Tasks_Queue] ON [ACT].[Tasks] ([DealerTenantId], [Team], [Status], [DueDate])
        WHERE [AssignedToUserId] IS NULL AND [IsDeleted] = 0;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.Tasks') AND [name] = N'IX_Tasks_LeadId')
    CREATE NONCLUSTERED INDEX [IX_Tasks_LeadId] ON [ACT].[Tasks] ([LeadId], [Status]) WHERE [LeadId] IS NOT NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.Tasks') AND [name] = N'IX_Tasks_CustomerId')
    CREATE NONCLUSTERED INDEX [IX_Tasks_CustomerId] ON [ACT].[Tasks] ([CustomerId], [Status]) WHERE [CustomerId] IS NOT NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.Tasks') AND [name] = N'IX_Tasks_QuoteId')
    CREATE NONCLUSTERED INDEX [IX_Tasks_QuoteId] ON [ACT].[Tasks] ([QuoteId], [Status]) WHERE [QuoteId] IS NOT NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.Tasks') AND [name] = N'IX_Tasks_InvoiceId')
    CREATE NONCLUSTERED INDEX [IX_Tasks_InvoiceId] ON [ACT].[Tasks] ([InvoiceId], [Status]) WHERE [InvoiceId] IS NOT NULL;
-- Reminders still to send.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.Tasks') AND [name] = N'IX_Tasks_Reminder')
    CREATE NONCLUSTERED INDEX [IX_Tasks_Reminder] ON [ACT].[Tasks] ([ReminderDate])
        WHERE [ReminderDate] IS NOT NULL AND [ReminderSentDate] IS NULL AND [Status] = 'Open' AND [IsDeleted] = 0;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'ACT.Tasks') AND [name] = N'UX_Tasks_External')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_Tasks_External] ON [ACT].[Tasks] ([DealerTenantId], [ExternalSource], [ExternalId])
        WHERE [ExternalSource] IS NOT NULL;
GO
