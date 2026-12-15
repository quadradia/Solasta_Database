/*******************************************************************************
 * Object Type: Table
 * Schema: SEC
 * Name: AccessLevels
 * Description: 
 * Author: 
 * Created: 2026-03-13
 ******************************************************************************/

IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'AccessLevels' AND schema_id = SCHEMA_ID('SEC'))
BEGIN
CREATE TABLE [SEC].[AccessLevels](
	[AccessLevelID] [tinyint] NOT NULL,
	[Name] [varchar](50) NOT NULL,
	[IsActive] [bit] NOT NULL CONSTRAINT [DF_AccessLevels_IsActive] DEFAULT ((1)),
	[IsDeleted] [bit] NOT NULL CONSTRAINT [DF_AccessLevels_IsDeleted] DEFAULT ((0)),
	[ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AccessLevels_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_AccessLevels_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AccessLevels_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_AccessLevels_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AccessLevels_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
	[DEX_ROW] [bigint] IDENTITY(1,1) NOT NULL,
 CONSTRAINT [PK_AccessLevels] PRIMARY KEY CLUSTERED 
(
	[AccessLevelID] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON)
)

END
GO
