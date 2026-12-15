/*******************************************************************************
 * Object Type: Table
 * Schema: RSU
 * Name: SeasonSummerSeasonMaps
 * Description: 
 * Author: 
 * Created: 2026-03-13
 ******************************************************************************/

IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'SeasonSummerSeasonMaps' AND schema_id = SCHEMA_ID('RSU'))
BEGIN
CREATE TABLE [RSU].[SeasonSummerSeasonMaps](
	[SeasonSummerID] [int] NOT NULL,
	[SeasonID] [int] NOT NULL,
	[IsActive] [bit] NOT NULL CONSTRAINT [DF_SeasonSummerSeasonMaps_IsActive] DEFAULT ((1)),
	[IsDeleted] [bit] NOT NULL CONSTRAINT [DF_SeasonSummerSeasonMaps_IsDeleted] DEFAULT ((0)),
	[ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_SeasonSummerSeasonMaps_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_SeasonSummerSeasonMaps_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_SeasonSummerSeasonMaps_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_SeasonSummerSeasonMaps_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_SeasonSummerSeasonMaps_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
	[DEX_ROW] [bigint] IDENTITY(1,1) NOT NULL,
 CONSTRAINT [PK_SeasonSummerSeason_Map] PRIMARY KEY CLUSTERED 
(
	[SeasonSummerID] ASC,
	[SeasonID] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON)
)

END
GO

IF NOT EXISTS (SELECT * FROM sys.foreign_keys WHERE name = 'FK_SeasonSummerSeason_Map_Season')
ALTER TABLE [RSU].[SeasonSummerSeasonMaps]  WITH CHECK ADD  CONSTRAINT [FK_SeasonSummerSeason_Map_Season] FOREIGN KEY([SeasonID])
REFERENCES [RSU].[Seasons] ([SeasonID])
GO

IF NOT EXISTS (SELECT * FROM sys.foreign_keys WHERE name = 'FK_SeasonSummerSeason_Map_SeasonSummers')
ALTER TABLE [RSU].[SeasonSummerSeasonMaps]  WITH CHECK ADD  CONSTRAINT [FK_SeasonSummerSeason_Map_SeasonSummers] FOREIGN KEY([SeasonSummerID])
REFERENCES [RSU].[SeasonSummers] ([SeasonSummerID])
GO

ALTER TABLE [RSU].[SeasonSummerSeasonMaps] CHECK CONSTRAINT [FK_SeasonSummerSeason_Map_Season]
GO

ALTER TABLE [RSU].[SeasonSummerSeasonMaps] CHECK CONSTRAINT [FK_SeasonSummerSeason_Map_SeasonSummers]
GO
