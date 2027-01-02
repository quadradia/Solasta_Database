/*
Migration: 20270101_2345_CreateAIQ_EstimateChat
Author: Andres Sosa
Date: 2027-01-01
Description: The website estimate chat (SosaNuvol/solasta-ai-quoter) keeps its data in SOL_MAIN, in its own schema.
               AIQ (schema)         AI quoting: the chat behind "Get an instant estimate" on mysolasta.com.
               AIQ.Chats            One visitor's chat: a random id known to their browser, a keyed hash of their IP
                                    address (never the address), the work queue (Status, Round, Attempts, lease) and
                                    the estimates last shown.
               AIQ.ChatMessages     What the visitor and the assistant wrote, in order.
               AIQ.ChatEvents       What each step did and the AI tokens it used, only ever added to (staff stats).
               AIQ.ChatCheckpoints  A reply's saved progress, so a restart never prices an address twice. Deleted
                                    once the reply is sent.
               AIQ.AccessKeys       Hashes of the keys the website's Worker (role website) and staff (role staff) use.
               AIQ_ChatService      Database role for the service's login: read and write AIQ only, nothing else.
             The service runs on QUADITMAPP001 and reaches this database with its own SQL login, a member of
             AIQ_ChatService. The login is not made here (no passwords in scripts); see "Service login" below.
             Chats are not tenant data: the service prices through the public MCP server (dealer solasta), and the
             estimates it gets are saved by the API in MAC.PublicEstimates like any other. So there is no
             DealerTenantId here and no tenant guard. The API never reads AIQ, so the AGC needs no change (AIQ is
             not in its solasta profile and must not be added).
             Audit columns: the service writes only ModifiedDate and CreatedDate (UTC); the rest keep their defaults.
             delete-old (python -m solasta_chat delete-old --days 90) deletes old chats outright, for privacy.
Dependencies: none
Service login (run once on SOLITMDB001, in SSMS; type the password there, never save it in a file):
  CREATE LOGIN [solasta_chat] WITH PASSWORD = N'<a long random password>', CHECK_POLICY = ON;
  USE [SOL_MAIN];
  CREATE USER [solasta_chat] FOR LOGIN [solasta_chat] WITH DEFAULT_SCHEMA = [AIQ];
  ALTER ROLE [AIQ_ChatService] ADD MEMBER [solasta_chat];
Rollback:
  DROP TABLE [AIQ].[ChatCheckpoints];
  DROP TABLE [AIQ].[ChatEvents];
  DROP TABLE [AIQ].[ChatMessages];
  DROP TABLE [AIQ].[AccessKeys];
  DROP TABLE [AIQ].[Chats];
  ALTER ROLE [AIQ_ChatService] DROP MEMBER [solasta_chat];  -- if the login was made
  DROP ROLE [AIQ_ChatService];
  DROP SCHEMA [AIQ];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20270101_2345_CreateAIQ_EstimateChat';
Expected impact: a new schema, five empty tables and a role. Nothing existing changes.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20270101_2345_CreateAIQ_EstimateChat';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF SCHEMA_ID(N'AIQ') IS NULL
        EXEC (N'CREATE SCHEMA [AIQ] AUTHORIZATION [dbo]');

    ---------------------------------------------------------------------------
    -- AIQ.Chats
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'AIQ.Chats', N'U') IS NULL
    BEGIN
        CREATE TABLE [AIQ].[Chats]
        (
            -- A random UUID made by the service. Known only to the visitor's browser and to staff: whoever has it can
            -- read the chat.
            [ChatID] [varchar](36) NOT NULL,
            -- A keyed hash (HMAC-SHA256 with the service's CHAT_SECRET) of the visitor's IP address, never the address.
            [VisitorHash] [varchar](64) NOT NULL,
            [Language] [varchar](5) NOT NULL,
            -- Queued: the visitor wrote and a worker will answer. Working: a worker holds it until LeaseUntil.
            -- Ready: answered, the visitor's turn.
            [Status] [varchar](20) NOT NULL CONSTRAINT [DF_Chats_Status] DEFAULT ('Queued'),
            -- Goes up with each message from the visitor. An answer to an older one is thrown away.
            [Round] [int] NOT NULL CONSTRAINT [DF_Chats_Round] DEFAULT ((1)),
            [Attempts] [int] NOT NULL CONSTRAINT [DF_Chats_Attempts] DEFAULT ((0)),
            [NextAttemptDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Chats_NextAttemptDate] DEFAULT (SYSDATETIMEOFFSET()),
            [LeaseToken] [varchar](36) NULL,
            [LeaseUntil] [datetimeoffset](7) NULL,
            -- The estimates last shown, one for each product (JSON).
            [OfferJson] [nvarchar](max) NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_Chats_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_Chats_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Chats_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Chats_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Chats_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_Chats_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_Chats_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            [DEX_ROW] [bigint] IDENTITY(1,1) NOT NULL,
            CONSTRAINT [PK_Chats] PRIMARY KEY CLUSTERED ([ChatID] ASC),
            CONSTRAINT [CK_Chats_Status] CHECK ([Status] IN ('Queued', 'Working', 'Ready')),
            CONSTRAINT [CK_Chats_Language] CHECK ([Language] IN ('en', 'es'))
        );
        PRINT 'Created [AIQ].[Chats]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.Chats') AND [name] = N'IX_Chats_Status')
        CREATE NONCLUSTERED INDEX [IX_Chats_Status] ON [AIQ].[Chats] ([Status], [NextAttemptDate]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.Chats') AND [name] = N'IX_Chats_Visitor')
        CREATE NONCLUSTERED INDEX [IX_Chats_Visitor] ON [AIQ].[Chats] ([VisitorHash], [CreatedDate]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.Chats') AND [name] = N'IX_Chats_ModifiedDate')
        CREATE NONCLUSTERED INDEX [IX_Chats_ModifiedDate] ON [AIQ].[Chats] ([ModifiedDate]);

    ---------------------------------------------------------------------------
    -- AIQ.ChatMessages
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'AIQ.ChatMessages', N'U') IS NULL
    BEGIN
        CREATE TABLE [AIQ].[ChatMessages]
        (
            [ChatMessageID] [bigint] IDENTITY(1,1) NOT NULL,
            [ChatId] [varchar](36) NOT NULL,
            -- The browser's own id for a visitor's message (reply:{chat}:{round} for ours), so a resend isn't a second
            -- message.
            [ExternalRef] [varchar](80) NOT NULL,
            -- visitor or us
            [Sender] [varchar](10) NOT NULL,
            [Text] [nvarchar](max) NOT NULL,
            -- The estimates shown with this message, if any (JSON).
            [OfferJson] [nvarchar](max) NULL,
            -- Whether the website shows a link to the quote form with it.
            [ShowForm] [bit] NOT NULL CONSTRAINT [DF_ChatMessages_ShowForm] DEFAULT ((0)),
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_ChatMessages_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_ChatMessages_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ChatMessages_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ChatMessages_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ChatMessages_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ChatMessages_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ChatMessages_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_ChatMessages] PRIMARY KEY CLUSTERED ([ChatMessageID] ASC),
            CONSTRAINT [FK_ChatMessages_Chats] FOREIGN KEY ([ChatId]) REFERENCES [AIQ].[Chats] ([ChatID]),
            CONSTRAINT [CK_ChatMessages_Sender] CHECK ([Sender] IN ('visitor', 'us'))
        );
        PRINT 'Created [AIQ].[ChatMessages]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.ChatMessages') AND [name] = N'UX_ChatMessages_ExternalRef')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_ChatMessages_ExternalRef] ON [AIQ].[ChatMessages] ([ExternalRef]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.ChatMessages') AND [name] = N'IX_ChatMessages_Chat')
        CREATE NONCLUSTERED INDEX [IX_ChatMessages_Chat] ON [AIQ].[ChatMessages] ([ChatId], [ChatMessageID]);

    ---------------------------------------------------------------------------
    -- AIQ.ChatEvents
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'AIQ.ChatEvents', N'U') IS NULL
    BEGIN
        CREATE TABLE [AIQ].[ChatEvents]
        (
            [ChatEventID] [bigint] IDENTITY(1,1) NOT NULL,
            [ChatId] [varchar](36) NOT NULL,
            -- claimed, read, priced, not_priced, write, review, gate, replied, retrying, failed
            [Kind] [varchar](40) NOT NULL,
            -- What happened, with the AI model and tokens used, if any (JSON).
            [DetailJson] [nvarchar](max) NOT NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_ChatEvents_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_ChatEvents_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ChatEvents_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ChatEvents_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ChatEvents_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ChatEvents_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ChatEvents_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_ChatEvents] PRIMARY KEY CLUSTERED ([ChatEventID] ASC),
            CONSTRAINT [FK_ChatEvents_Chats] FOREIGN KEY ([ChatId]) REFERENCES [AIQ].[Chats] ([ChatID])
        );
        PRINT 'Created [AIQ].[ChatEvents]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.ChatEvents') AND [name] = N'IX_ChatEvents_Chat')
        CREATE NONCLUSTERED INDEX [IX_ChatEvents_Chat] ON [AIQ].[ChatEvents] ([ChatId], [ChatEventID]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.ChatEvents') AND [name] = N'IX_ChatEvents_Kind')
        CREATE NONCLUSTERED INDEX [IX_ChatEvents_Kind] ON [AIQ].[ChatEvents] ([Kind], [CreatedDate]);

    ---------------------------------------------------------------------------
    -- AIQ.ChatCheckpoints
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'AIQ.ChatCheckpoints', N'U') IS NULL
    BEGIN
        CREATE TABLE [AIQ].[ChatCheckpoints]
        (
            -- The workflow framework's checkpoint id.
            [ChatCheckpointID] [varchar](36) NOT NULL,
            [ChatId] [varchar](36) NOT NULL,
            [Round] [int] NOT NULL,
            [WorkflowName] [varchar](100) NOT NULL,
            -- The saved progress of one reply (JSON). Deleted once the reply is sent.
            [Payload] [nvarchar](max) NOT NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_ChatCheckpoints_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_ChatCheckpoints_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ChatCheckpoints_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ChatCheckpoints_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ChatCheckpoints_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ChatCheckpoints_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ChatCheckpoints_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            [DEX_ROW] [bigint] IDENTITY(1,1) NOT NULL,
            CONSTRAINT [PK_ChatCheckpoints] PRIMARY KEY CLUSTERED ([ChatCheckpointID] ASC),
            CONSTRAINT [FK_ChatCheckpoints_Chats] FOREIGN KEY ([ChatId]) REFERENCES [AIQ].[Chats] ([ChatID])
        );
        PRINT 'Created [AIQ].[ChatCheckpoints]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.ChatCheckpoints') AND [name] = N'IX_ChatCheckpoints_Chat')
        CREATE NONCLUSTERED INDEX [IX_ChatCheckpoints_Chat] ON [AIQ].[ChatCheckpoints] ([ChatId], [Round]);

    ---------------------------------------------------------------------------
    -- AIQ.AccessKeys
    ---------------------------------------------------------------------------
    IF OBJECT_ID(N'AIQ.AccessKeys', N'U') IS NULL
    BEGIN
        CREATE TABLE [AIQ].[AccessKeys]
        (
            [AccessKeyID] [varchar](36) NOT NULL,
            -- Who or what the key is for, e.g. website.
            [Name] [nvarchar](80) NOT NULL,
            -- website (the website's Worker) or staff (reads chats and stats)
            [Role] [varchar](10) NOT NULL,
            -- SHA-256 of the key (hex). The key itself is shown once, when it is made, and never stored.
            [KeyHash] [char](64) NOT NULL,
            -- IsActive 0: revoked (python -m solasta_chat revoke-key).
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_AccessKeys_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_AccessKeys_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AccessKeys_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_AccessKeys_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AccessKeys_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_AccessKeys_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AccessKeys_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            [DEX_ROW] [bigint] IDENTITY(1,1) NOT NULL,
            CONSTRAINT [PK_AccessKeys] PRIMARY KEY CLUSTERED ([AccessKeyID] ASC),
            CONSTRAINT [CK_AccessKeys_Role] CHECK ([Role] IN ('website', 'staff'))
        );
        PRINT 'Created [AIQ].[AccessKeys]';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.AccessKeys') AND [name] = N'UX_AccessKeys_Name')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_AccessKeys_Name] ON [AIQ].[AccessKeys] ([Name]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'AIQ.AccessKeys') AND [name] = N'UX_AccessKeys_KeyHash')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_AccessKeys_KeyHash] ON [AIQ].[AccessKeys] ([KeyHash]);

    ---------------------------------------------------------------------------
    -- AIQ_ChatService: the service's login reads and writes AIQ, and nothing else.
    ---------------------------------------------------------------------------
    IF DATABASE_PRINCIPAL_ID(N'AIQ_ChatService') IS NULL
        CREATE ROLE [AIQ_ChatService] AUTHORIZATION [dbo];
    GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::[AIQ] TO [AIQ_ChatService];

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'AIQ schema for the website estimate chat: Chats, ChatMessages, ChatEvents, ChatCheckpoints, AccessKeys and the AIQ_ChatService role.',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'FAILED: ' + LEFT(@ErrorMessage, 490), 0);
    PRINT 'Migration failed: ' + @ErrorMessage;
    THROW;
END CATCH;
GO
