/*******************************************************************************
 * Object Type: Table
 * Schema: AIQ
 * Name: Chats
 * Description: One visitor's website estimate chat: a random id known to their browser, a keyed hash of their IP
               address (never the address), the work queue (Status, Round, Attempts, lease) and the estimates last
               shown.
 * Author: Andres Sosa
 * Created: 2027-01-01
 * Dependencies: none
 * Migrations: 20270101_2345_CreateAIQ_EstimateChat
 ******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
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
GO
