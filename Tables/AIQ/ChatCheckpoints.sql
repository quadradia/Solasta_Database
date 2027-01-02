/*******************************************************************************
 * Object Type: Table
 * Schema: AIQ
 * Name: ChatCheckpoints
 * Description: A reply's saved progress, so a restart never prices an address twice. Deleted once the reply is sent.
 * Author: Andres Sosa
 * Created: 2027-01-01
 * Dependencies: AIQ.Chats
 * Migrations: 20270101_2345_CreateAIQ_EstimateChat
 ******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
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
GO
