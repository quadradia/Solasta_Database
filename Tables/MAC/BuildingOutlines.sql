/*******************************************************************************
 * Object Type: Table
 * Schema: MAC
 * Name: BuildingOutlines
 * Description: Our own copy of Overture Maps building outlines (public map data, not tenant data), filed
               under each 1/500-degree grid cell a building's box touches. Read by the API for the public
               AI quoting server; loaded by Scripts/BuildingOutlines.
 * Author: Andres Sosa
 * Created: 2027-01-02
 * Dependencies: none
 * Migrations: 20270102_1845_CreateMAC_BuildingOutlines
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'MAC.BuildingOutlines', N'U') IS NULL
BEGIN
    CREATE TABLE [MAC].[BuildingOutlines]
    (
        [BuildingOutlineID] [bigint] IDENTITY(1,1) NOT NULL,
        -- (floor(latitude * 500) + 45000) * 1000000 + floor(longitude * 500) + 90000
        [GridCell] [bigint] NOT NULL,
        -- The building's Overture id (GERS)
        [SourceId] [varchar](64) NOT NULL,
        -- OpenStreetMap, Esri Community Maps, Microsoft ML Buildings, ...
        [Source] [varchar](50) NOT NULL,
        -- Overture release, such as 2026-12-16.0
        [Release] [varchar](20) NOT NULL,
        -- Outer ring as JSON [[latitude, longitude], ...]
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

    CREATE UNIQUE CLUSTERED INDEX [UX_BuildingOutlines_Cell] ON [MAC].[BuildingOutlines] ([GridCell], [SourceId], [Release]);
    CREATE NONCLUSTERED INDEX [IX_BuildingOutlines_Release] ON [MAC].[BuildingOutlines] ([Release]);
END;
GO
