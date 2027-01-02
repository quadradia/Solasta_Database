/*******************************************************************************
 * Object Type: Table
 * Schema: AIQ
 * Name: ChatMessages
 * Description: What the visitor and the assistant wrote in a chat, in order.
 * Author: Andres Sosa
 * Created: 2027-01-01
 * Dependencies: AIQ.Chats
 * Migrations: 20270101_2345_CreateAIQ_EstimateChat
 ******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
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
GO
