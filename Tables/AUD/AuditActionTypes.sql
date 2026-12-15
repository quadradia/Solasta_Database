/*******************************************************************************
 * Object Type: Table
 * Schema: AUD
 * Name: AuditActionTypes
 * Description: 
 * Author: 
 * Created: 2026-03-13
 ******************************************************************************/

IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'AuditActionTypes' AND schema_id = SCHEMA_ID('AUD'))
BEGIN
CREATE TABLE [AUD].[AuditActionTypes](
	[AuditActionTypeID] [varchar](20) NOT NULL,
	[AuditActionTypeName] [varchar](50) NOT NULL,
	[IsActive] [bit] NOT NULL CONSTRAINT [DF_AuditActionTypes_IsActive] DEFAULT ((1)),
	[IsDeleted] [bit] NOT NULL CONSTRAINT [DF_AuditActionTypes_IsDeleted] DEFAULT ((0)),
	[ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AuditActionTypes_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_AuditActionTypes_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AuditActionTypes_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_AuditActionTypes_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_AuditActionTypes_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
	[DEX_ROW] [bigint] IDENTITY(1,1) NOT NULL,
 CONSTRAINT [PK_AuditActionTypes] PRIMARY KEY CLUSTERED 
(
	[AuditActionTypeID] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON)
)

END
GO
