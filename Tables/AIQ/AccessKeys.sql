/*******************************************************************************
 * Object Type: Table
 * Schema: AIQ
 * Name: AccessKeys
 * Description: SHA-256 hashes of the keys the website's Worker (website) and staff (staff) use to call the chat service.
 * Author: Andres Sosa
 * Created: 2027-01-01
 * Dependencies: none
 * Migrations: 20270101_2345_CreateAIQ_EstimateChat
 ******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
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
GO
