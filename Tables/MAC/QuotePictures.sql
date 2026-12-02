/*******************************************************************************
 * Object Type: Table
 * Schema: MAC
 * Name: QuotePictures
 * Description: Pictures on quotes, printed on the Good Faith Estimate after the estimate pages: one row per picture,
 *              pointing at a file on the quote's lead (ACE.CustomerFiles, bytes in DOC), with an optional caption
 *              and its order. Removing a picture deactivates its row; the lead file stays. A file is on a quote once.
 * Author: Andres Sosa
 * Created: 2026-12-02
 * Dependencies: ACC.DealerTenants, MAC.Quotes, ACE.CustomerFiles
 * Migrations: 20261202_1830_AddMAC_QuotePictures
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'MAC.QuotePictures', N'U') IS NULL
BEGIN
    CREATE TABLE [MAC].[QuotePictures]
    (
        [QuotePictureID] [bigint] IDENTITY(1,1) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        [QuoteId] [bigint] NOT NULL,
        -- The picture: a file on the quote's lead (its bytes and name are in DOC.Documents).
        [CustomerFileId] [bigint] NOT NULL,
        -- Printed under the picture, e.g. "Roofline lighting options". NULL prints the file's title.
        [Caption] [nvarchar](200) NULL,
        -- Order in the estimate, from 1.
        [SortOrder] [int] NOT NULL CONSTRAINT [DF_QuotePictures_SortOrder] DEFAULT ((0)),
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_QuotePictures_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_QuotePictures_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuotePictures_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_QuotePictures_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuotePictures_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_QuotePictures_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuotePictures_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_QuotePictures] PRIMARY KEY CLUSTERED ([QuotePictureID] ASC),
        CONSTRAINT [FK_QuotePictures_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_QuotePictures_Quotes] FOREIGN KEY ([QuoteId]) REFERENCES [MAC].[Quotes] ([QuoteID]),
        CONSTRAINT [FK_QuotePictures_CustomerFiles] FOREIGN KEY ([CustomerFileId]) REFERENCES [ACE].[CustomerFiles] ([CustomerFileID]),
        CONSTRAINT [CK_QuotePictures_SortOrder] CHECK ([SortOrder] >= 0)
    );
END;
GO

-- A file is on a quote once.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'MAC.QuotePictures') AND [name] = N'UX_QuotePictures_QuoteId_CustomerFileId')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_QuotePictures_QuoteId_CustomerFileId]
        ON [MAC].[QuotePictures] ([QuoteId], [CustomerFileId]) WHERE [IsActive] = 1;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'MAC.QuotePictures') AND [name] = N'IX_QuotePictures_CustomerFileId')
    CREATE NONCLUSTERED INDEX [IX_QuotePictures_CustomerFileId] ON [MAC].[QuotePictures] ([CustomerFileId]);
GO
