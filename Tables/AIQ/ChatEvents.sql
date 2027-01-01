/*******************************************************************************
 * Object Type: Table
 * Schema: AIQ
 * Name: ChatEvents
 * Description: What each step of a reply did and the AI tokens it used. Rows are only ever added.
 * Author: Andres Sosa
 * Created: 2027-01-01
 * Dependencies: AIQ.Chats
 * Migrations: 20270101_2345_CreateAIQ_EstimateChat
 ******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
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
GO
