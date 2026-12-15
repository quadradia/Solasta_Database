/*******************************************************************************
 * Object Type: Table
 * Schema: ACC
 * Name: UserRoles
 * Description: 
 * Author: 
 * Created: 2026-03-13
 ******************************************************************************/

IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'UserRoles' AND schema_id = SCHEMA_ID('ACC'))
BEGIN
CREATE TABLE [ACC].[UserRoles](
	[UserId] [uniqueidentifier] NOT NULL,
	[RoleId] [uniqueidentifier] NOT NULL,
	[IsActive] [bit] NOT NULL CONSTRAINT [DF_UserRoles_IsActive] DEFAULT ((1)),
	[IsDeleted] [bit] NOT NULL CONSTRAINT [DF_UserRoles_IsDeleted] DEFAULT ((0)),
	[ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_UserRoles_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_UserRoles_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_UserRoles_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
	[CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_UserRoles_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
	[DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_UserRoles_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
	[DEX_ROW] [bigint] IDENTITY(1,1) NOT NULL,
 CONSTRAINT [PK_UserRoles] PRIMARY KEY CLUSTERED 
(
	[UserId] ASC,
	[RoleId] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON)
)

END
GO

IF NOT EXISTS (SELECT * FROM sys.foreign_keys WHERE name = 'FK_UserRoles_Roles')
ALTER TABLE [ACC].[UserRoles]  WITH CHECK ADD  CONSTRAINT [FK_UserRoles_Roles] FOREIGN KEY([RoleId])
REFERENCES [ACC].[Roles] ([RoleID])
GO

IF NOT EXISTS (SELECT * FROM sys.foreign_keys WHERE name = 'FK_UserRoles_Users')
ALTER TABLE [ACC].[UserRoles]  WITH CHECK ADD  CONSTRAINT [FK_UserRoles_Users] FOREIGN KEY([UserId])
REFERENCES [ACC].[Users] ([UserID])
GO

ALTER TABLE [ACC].[UserRoles] CHECK CONSTRAINT [FK_UserRoles_Roles]
GO

ALTER TABLE [ACC].[UserRoles] CHECK CONSTRAINT [FK_UserRoles_Users]
GO
