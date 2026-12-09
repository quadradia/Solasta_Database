/*******************************************************************************
 * Object Type: Table
 * Schema: QAL
 * Name: BuilderPlans
 * Description: A builder's floor plan and elevation: its drawing set (DOC) and the reviewed measurement that
 *              new lots on the plan copy. Proxy prefix QLBP.
 * Author: Andres Sosa
 * Created: 2026-12-09
 * Dependencies: ACC.DealerTenants, QAL.Builders, DOC.Documents, MAC.Measurements
 * Migrations: 20261209_1900_AddQAL_Builders
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'QAL.BuilderPlans', N'U') IS NULL
BEGIN
    CREATE TABLE [QAL].[BuilderPlans]
    (
        [BuilderPlanID] [int] IDENTITY(1,1) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        [BuilderId] [int] NOT NULL,
        [Proxy] [nvarchar](100) NOT NULL,
        [PartKey] [varchar](6) NOT NULL,
        -- The plan's name, e.g. "The Aspen", and its elevation, e.g. "B" (NULL when the builder has only one).
        [Name] [nvarchar](100) NOT NULL,
        [Elevation] [nvarchar](30) NULL,
        -- The drawing set (PDF) in DOC.
        [DocumentId] [bigint] NULL,
        -- The reviewed measurement new lots on this plan copy (on any lead, usually the first lot built).
        [MeasurementId] [bigint] NULL,
        [Notes] [nvarchar](max) NULL,
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_BuilderPlans_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_BuilderPlans_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuilderPlans_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_BuilderPlans_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuilderPlans_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_BuilderPlans_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_BuilderPlans_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_BuilderPlans] PRIMARY KEY CLUSTERED ([BuilderPlanID] ASC),
        CONSTRAINT [FK_BuilderPlans_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_BuilderPlans_Builders] FOREIGN KEY ([BuilderId]) REFERENCES [QAL].[Builders] ([BuilderID]),
        CONSTRAINT [FK_BuilderPlans_Documents] FOREIGN KEY ([DocumentId]) REFERENCES [DOC].[Documents] ([DocumentID]),
        CONSTRAINT [FK_BuilderPlans_Measurements] FOREIGN KEY ([MeasurementId]) REFERENCES [MAC].[Measurements] ([MeasurementID])
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.BuilderPlans') AND [name] = N'UX_BuilderPlans_Proxy')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_BuilderPlans_Proxy] ON [QAL].[BuilderPlans] ([Proxy]);
-- Plans by builder. The API refuses a second active plan with the same name and elevation.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'QAL.BuilderPlans') AND [name] = N'IX_BuilderPlans_BuilderId')
    CREATE NONCLUSTERED INDEX [IX_BuilderPlans_BuilderId] ON [QAL].[BuilderPlans] ([BuilderId]) INCLUDE ([Name], [Elevation]);
GO
