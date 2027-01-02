/*
Migration: 20270102_1845_CreateMAC_BuildingOutlines
Author: Andres Sosa
Date: 2027-01-02
Description: Our own copy of building outlines, so the public AI quoting server can measure a home that
             OpenStreetMap has not drawn.
               MAC.BuildingOutlines  One building's outline from Overture Maps (OpenStreetMap, Esri Community Maps
                                     and Microsoft building footprints), filed under each 1/500-degree grid cell
                                     its bounding box touches (GridCell). The API reads the few cells around an
                                     address (GET api/public/building-outlines) and the MCP server measures the
                                     nearest outline, else asks OpenStreetMap as before.
             Not tenant data: outlines are public map data, the same for every dealer, so there is no
             DealerTenantId and no tenant guard. Rows are loaded in bulk by Scripts/BuildingOutlines
             (build.py, then Load-BuildingOutlines.ps1), never by the API. A refresh loads the new Release and
             then deletes the old one's rows.
             License: Overture's buildings are ODbL; whatever shows a measurement from them credits
             "© OpenStreetMap contributors, Overture Maps Foundation".
             After applying it, run the AGC (--profile solasta): MAC is already in the profile.
Dependencies: none
Rollback:
  DROP TABLE [MAC].[BuildingOutlines];
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20270102_1845_CreateMAC_BuildingOutlines';
Expected impact: one new, empty table. Nothing existing changes. Loading Utah adds about 1.7 million rows
  (roughly 0.5 GB).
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
    DECLARE @MigrationName NVARCHAR(255) = N'20270102_1845_CreateMAC_BuildingOutlines';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'MAC.BuildingOutlines', N'U') IS NULL
    BEGIN
        CREATE TABLE [MAC].[BuildingOutlines]
        (
            [BuildingOutlineID] [bigint] IDENTITY(1,1) NOT NULL,
            -- (floor(latitude * 500) + 45000) * 1000000 + floor(longitude * 500) + 90000. A cell is about
            -- 220 m north to south and 170 m east to west in Utah. A building is filed once in each cell its
            -- bounding box touches, so a lookup only reads the cells around the point.
            [GridCell] [bigint] NOT NULL,
            -- The building's Overture id (GERS), the same in every cell it is filed in.
            [SourceId] [varchar](64) NOT NULL,
            -- Where Overture got it: OpenStreetMap, Esri Community Maps, Microsoft ML Buildings, ...
            [Source] [varchar](50) NOT NULL,
            -- The Overture release it came from, such as 2026-12-16.0.
            [Release] [varchar](20) NOT NULL,
            -- The outer ring as JSON [[latitude, longitude], ...], first point repeated last.
            [Points] [varchar](max) NOT NULL,
            [IsActive] [bit] NOT NULL CONSTRAINT [DF_BuildingOutlines_IsActive] DEFAULT ((1)),
            [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_BuildingOutlines_IsDeleted] DEFAULT ((0)),
            [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuildingOutlines_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_BuildingOutlines_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuildingOutlines_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
            [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_BuildingOutlines_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
            [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuildingOutlines_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
            CONSTRAINT [PK_BuildingOutlines] PRIMARY KEY NONCLUSTERED ([BuildingOutlineID] ASC)
        );
        PRINT 'Created [MAC].[BuildingOutlines]';
    END;

    -- Clustered by cell, so the rows of the cells around an address are read together.
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'MAC.BuildingOutlines') AND [name] = N'UX_BuildingOutlines_Cell')
        CREATE UNIQUE CLUSTERED INDEX [UX_BuildingOutlines_Cell] ON [MAC].[BuildingOutlines] ([GridCell], [SourceId], [Release]);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'MAC.BuildingOutlines') AND [name] = N'IX_BuildingOutlines_Release')
        CREATE NONCLUSTERED INDEX [IX_BuildingOutlines_Release] ON [MAC].[BuildingOutlines] ([Release]);

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'MAC.BuildingOutlines: our own copy of Overture Maps building outlines for address estimates.',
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
