/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: ProductFloorPrices
 * Description: The lowest price per unit (per foot for rail) a sales rep may sell a product at. Dated, so a change never
 *              moves the floor of a quote already priced. WRK.QuoteSalesTerms keeps each quote's floor.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: ACC.DealerTenants, MAC.Products
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'WRK.ProductFloorPrices', N'U') IS NULL
BEGIN
    CREATE TABLE [WRK].[ProductFloorPrices]
    (
        [ProductFloorPriceID] [int] IDENTITY(1,1) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        [ProductId] [int] NOT NULL,
        [FloorPricePerUnit] [decimal](19, 4) NOT NULL,
        [EffectiveFrom] [date] NOT NULL,
        [EffectiveTo] [date] NULL,
        [Notes] [nvarchar](500) NULL,
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_ProductFloorPrices_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_ProductFloorPrices_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ProductFloorPrices_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ProductFloorPrices_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ProductFloorPrices_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_ProductFloorPrices_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_ProductFloorPrices_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_ProductFloorPrices] PRIMARY KEY CLUSTERED ([ProductFloorPriceID] ASC),
        CONSTRAINT [FK_ProductFloorPrices_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_ProductFloorPrices_Products] FOREIGN KEY ([ProductId]) REFERENCES [MAC].[Products] ([ProductID]),
        CONSTRAINT [CK_ProductFloorPrices_Price] CHECK ([FloorPricePerUnit] >= 0),
        CONSTRAINT [CK_ProductFloorPrices_Dates] CHECK ([EffectiveTo] IS NULL OR [EffectiveTo] >= [EffectiveFrom])
    );
    PRINT 'Created [WRK].[ProductFloorPrices]';
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.ProductFloorPrices') AND [name] = N'IX_ProductFloorPrices_Product')
    CREATE NONCLUSTERED INDEX [IX_ProductFloorPrices_Product] ON [WRK].[ProductFloorPrices] ([ProductId], [EffectiveFrom] DESC) INCLUDE ([FloorPricePerUnit], [EffectiveTo]) WHERE [IsActive] = 1;
GO
