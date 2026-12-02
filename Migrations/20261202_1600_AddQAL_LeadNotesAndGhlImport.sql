/*
Migration: 20261202_1600_AddQAL_LeadNotesAndGhlImport
Author: Andres Sosa
Date: 2026-12-02
Description: Lead notes, and what the GoHighLevel import needs to keep GoHighLevel's ids.
             New table:
               QAL.LeadNotes  notes on a lead: staff notes from now on, and the notes, tasks, call logs and opportunity
                              history imported from GoHighLevel. Kind is Note, Task, Call or Opportunity; NoteDate is
                              when it happened (GoHighLevel's date for imported rows); tasks also have DueDate and
                              CompletedDate. ExternalSource + ExternalId (unique per tenant when set) let the import run
                              again without adding anything twice.
             Changed constraints:
               MSG.Messages.Provider                    also allows 'GHL' (imported texts and emails keep their
                                                        GoHighLevel message id in ProviderMessageId, which
                                                        UX_Messages_ProviderMessageId keeps unique)
               ACE.Appointments.ExternalCalendarProvider also allows 'GHL' (imported appointments keep their id)
Dependencies:
  20261117_0340_AddQAL_LeadIntake (QAL.Leads), 20261118_2215_CreateMSG_Messaging (MSG.Messages),
  20261123_1530_AddACE_Appointments (ACE.Appointments)
Rollback:
  DROP TABLE [QAL].[LeadNotes];
  (put CK_Messages_Provider back to ('Twilio', 'Smtp') and CK_Appointments_ExternalProvider back to ('Google', 'Microsoft')
   only after deleting the rows that use 'GHL')
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261202_1600_AddQAL_LeadNotesAndGhlImport';
Expected impact: one new, empty table; two CHECK constraints widened. No existing data changes.
After: run the AutoGenerator (profile solasta) for the new QAL.LeadNotes model, repository and unit of work entry.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20261202_1600_AddQAL_LeadNotesAndGhlImport';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'QAL.Leads', N'U') IS NULL OR OBJECT_ID(N'MSG.Messages', N'U') IS NULL OR OBJECT_ID(N'ACE.Appointments', N'U') IS NULL
        THROW 50001, 'Lead notes require QAL.Leads, MSG.Messages and ACE.Appointments.', 1;

    ---------------------------------------------------------------------------
    -- QAL.LeadNotes
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'QAL.LeadNotes', N'U') IS NULL
    BEGIN
        CREATE TABLE [QAL].[LeadNotes]
        (
            [LeadNoteID] [bigint] IDENTITY(1,1) NOT NULL,
            [DealerTenantId] [int] NOT NULL,
            [LeadId] [bigint] NOT NULL,
            -- Note (free text), Task (something to do, with DueDate and CompletedDate), Call (a call log) or
            -- Opportunity (a GoHighLevel opportunity: pipeline, stage, status and value).
            [Kind] [varchar](20) NOT NULL CONSTRAINT [DF_LeadNotes_Kind] DEFAULT ('Note'),
            [Body] [nvarchar](max) NOT NULL,
            -- When it happened: now for a staff note, GoHighLevel's date for an imported one.
            [NoteDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_LeadNotes_NoteDate] DEFAULT (SYSDATETIMEOFFSET()),
            [DueDate] [datetimeoffset](7) NULL,
            [CompletedDate] [datetimeoffset](7) NULL,
            -- Who wrote it when that person is not a Solasta user (GoHighLevel's user name); staff notes use CreatedById.
            [AuthorName] [nvarchar](100) NULL,
            -- Where an imported note came from (GHL) and its id there; unique per tenant, so an import can run again.
            [ExternalSource] [varchar](20) NULL,
            [ExternalId] [nvarchar](100) NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_LeadNotes_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_LeadNotes_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_LeadNotes_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_LeadNotes_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_LeadNotes_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_LeadNotes_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_LeadNotes_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_LeadNotes] PRIMARY KEY CLUSTERED ([LeadNoteID] ASC),
            CONSTRAINT [FK_LeadNotes_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
            CONSTRAINT [FK_LeadNotes_Leads] FOREIGN KEY ([LeadId]) REFERENCES [QAL].[Leads] ([LeadID]),
            CONSTRAINT [CK_LeadNotes_Kind] CHECK ([Kind] IN ('Note', 'Task', 'Call', 'Opportunity')),
            CONSTRAINT [CK_LeadNotes_Body] CHECK (LEN([Body]) > 0),
            CONSTRAINT [CK_LeadNotes_TaskDates] CHECK ([Kind] = 'Task' OR ([DueDate] IS NULL AND [CompletedDate] IS NULL)),
            CONSTRAINT [CK_LeadNotes_External] CHECK (([ExternalSource] IS NULL AND [ExternalId] IS NULL) OR
                                                      ([ExternalSource] IN ('GHL') AND [ExternalId] IS NOT NULL))
        );
        PRINT 'Created [QAL].[LeadNotes]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.LeadNotes') AND [name] = N'IX_LeadNotes_LeadId')
        CREATE NONCLUSTERED INDEX [IX_LeadNotes_LeadId] ON [QAL].[LeadNotes] ([LeadId], [NoteDate] DESC) INCLUDE ([Kind], [IsActive]);

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.LeadNotes') AND [name] = N'UX_LeadNotes_External')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_LeadNotes_External] ON [QAL].[LeadNotes] ([DealerTenantId], [ExternalSource], [ExternalId])
            WHERE [ExternalId] IS NOT NULL;

    ---------------------------------------------------------------------------
    -- MSG.Messages: imported GoHighLevel messages
    ---------------------------------------------------------------------------
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_Messages_Provider'
                 AND [parent_object_id] = OBJECT_ID(N'MSG.Messages') AND [definition] NOT LIKE '%GHL%')
        ALTER TABLE [MSG].[Messages] DROP CONSTRAINT [CK_Messages_Provider];
    IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_Messages_Provider'
                     AND [parent_object_id] = OBJECT_ID(N'MSG.Messages'))
        ALTER TABLE [MSG].[Messages] ADD CONSTRAINT [CK_Messages_Provider]
            CHECK ([Provider] IS NULL OR [Provider] IN ('Twilio', 'Smtp', 'GHL'));

    ---------------------------------------------------------------------------
    -- ACE.Appointments: imported GoHighLevel appointments
    ---------------------------------------------------------------------------
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_Appointments_ExternalProvider'
                 AND [parent_object_id] = OBJECT_ID(N'ACE.Appointments') AND [definition] NOT LIKE '%GHL%')
        ALTER TABLE [ACE].[Appointments] DROP CONSTRAINT [CK_Appointments_ExternalProvider];
    IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_Appointments_ExternalProvider'
                     AND [parent_object_id] = OBJECT_ID(N'ACE.Appointments'))
        ALTER TABLE [ACE].[Appointments] ADD CONSTRAINT [CK_Appointments_ExternalProvider]
            CHECK ([ExternalCalendarProvider] IS NULL OR [ExternalCalendarProvider] IN ('Google', 'Microsoft', 'GHL'));

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'Lead notes (QAL.LeadNotes); GHL allowed as message provider and appointment source for the GoHighLevel import',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
