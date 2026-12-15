/*******************************************************************************
 * Object Type: Table
 * Schema: GEN
 * Name: StoredProcedureReturnTypes
 * Description: 
 * Author: 
 * Created: 2026-03-13
 ******************************************************************************/

IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'StoredProcedureReturnTypes' AND schema_id = SCHEMA_ID('GEN'))
BEGIN
CREATE TABLE [GEN].[StoredProcedureReturnTypes](
	[StoredProcedureReturnTypeID] [int] IDENTITY(1,1) NOT NULL,
	[SchemaName] [varchar](50) NOT NULL,
	[SPROCName] [varchar](50) NOT NULL,
	[CSharpReturnType] [nvarchar](50) NOT NULL,
	[IsActive] [bit] NOT NULL CONSTRAINT [DF_StoredProcedureReturnTypes_IsActive] DEFAULT ((1)),
	[IsDeleted] [bit] NOT NULL CONSTRAINT [DF_StoredProcedureReturnTypes_IsDeleted] DEFAULT ((0)),
	[ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_StoredProcedureReturnTypes_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_StoredProcedureReturnTypes_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_StoredProcedureReturnTypes_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_StoredProcedureReturnTypes_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_StoredProcedureReturnTypes_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
 CONSTRAINT [PK_StoredProcedureReturnTypes] PRIMARY KEY CLUSTERED 
(
	[StoredProcedureReturnTypeID] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON)
)

END
GO
