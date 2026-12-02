/*
Migration: 20261202_1830_AddMAC_QuotePictures
Author: Andres Sosa
Date: 2026-12-02
Description: Pictures on quotes, printed in the Good Faith Estimate the customer receives (photos of the house,
             labeled roofline drawings). New table:
               MAC.QuotePictures  one row per picture on a quote: the lead file that holds it (ACE.CustomerFiles,
                                  whose bytes are in DOC), an optional caption and its place in the estimate.
             Staff pick pictures from the quote's lead files or upload new ones there first, so every picture is also
             in the lead's files. Removing a picture from a quote deactivates its row (IsActive 0); the lead file stays.
             A revision copies its quote's pictures.
Dependencies:
  20261117_2230_AddMAC_QuoteBuilder (MAC.Quotes)
  20261124_0330_AddACE_CustomerFiles (ACE.CustomerFiles)
Rollback:
  DROP TABLE [MAC].[QuotePictures];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261202_1830_AddMAC_QuotePictures';
Expected impact: one new, empty table. No existing data changes.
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
    DECLARE @MigrationName NVARCHAR(255) = N'20261202_1830_AddMAC_QuotePictures';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'MAC.Quotes', N'U') IS NULL OR OBJECT_ID(N'ACE.CustomerFiles', N'U') IS NULL
        THROW 50001, 'Quote pictures require MAC.Quotes and ACE.CustomerFiles.', 1;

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
        PRINT 'Created [MAC].[QuotePictures]';
    END;

    -- A file is on a quote once.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'MAC.QuotePictures') AND [name] = N'UX_QuotePictures_QuoteId_CustomerFileId')
        CREATE UNIQUE NONCLUSTERED INDEX [UX_QuotePictures_QuoteId_CustomerFileId]
            ON [MAC].[QuotePictures] ([QuoteId], [CustomerFileId]) WHERE [IsActive] = 1;

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'MAC.QuotePictures') AND [name] = N'IX_QuotePictures_CustomerFileId')
        CREATE NONCLUSTERED INDEX [IX_QuotePictures_CustomerFileId] ON [MAC].[QuotePictures] ([CustomerFileId]);

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'Pictures on quotes for the Good Faith Estimate: MAC.QuotePictures (links MAC.Quotes to ACE.CustomerFiles)',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
