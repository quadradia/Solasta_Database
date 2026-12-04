/*******************************************************************************
 * Object Type: Table
 * Schema: MAC
 * Name: QuoteLines
 * Description: The lines of a quote (MAC.Quotes): one per rail location (Front, Side-Left, ...),
 *              one per fixed cost (dormers, gables, height cost), one per add-on (DVR, ...) or camera part,
 *              and one per custom engineered rail piece (Custom, e.g. a curved roofline).
 *              Prices are copied from MAC.Products when the quote is made. Fixed lines carry only
 *              their gross: the estimate prices every fixed cost together as one "Aux - Fixed Costs" row.
 * Author: Andres Sosa
 * Created: 2026-11-17
 *              A line whose product has variants (INE.StockItems parents linked by ProductId) names
 *              the chosen variant in StockItemId and snapshots its VariantName and PriceAdder
 *              (VariantPriceAdder); UnitPrice is then the product price plus that adder. The API
 *              blocks signing while such a line has no variant chosen. VariantChosenBy/Date say who
 *              picked it: Staff in the quote builder, or the Customer on the signing page, with
 *              the signing link used (VariantChosenSignatureId) (20261120_0300).
 *              Custom lines are rail engineered for the job, priced at the quote's rail price per foot
 *              (plus the color's adder) times PriceMultiplier. When one names a Location, the API takes
 *              its feet off that location's rail row so they are not charged twice (20261202_2000).
 *              PreWire lines are new-construction pre-wire work, priced one row each like add-ons. A quote with
 *              any is a two-phase quote: pre-wire during framing, lights once the exterior is finished (20261204_0100).
 * Dependencies: MAC.Quotes, MAC.Products, INE.StockItems
 * Migrations: 20261117_2230_AddMAC_QuoteBuilder, 20261120_0100_AddINE_PartVariants,
 *             20261120_0300_AddINE_ConvertToVariantsAndQuoteColorChoice, 20261128_1500_AddMAC_CameraCategory,
 *             20261202_2000_AddMAC_QuoteLinesCustomRail, 20261204_0100_AddNewConstructionPhases
 * API mappings: Models/MAC/QuoteLine.cs is written by hand; remove it when the
 *               AutoGenerator produces an equivalent.
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'MAC.QuoteLines', N'U') IS NULL
BEGIN
    CREATE TABLE [MAC].[QuoteLines]
    (
        [QuoteLineID] [bigint] IDENTITY(1,1) NOT NULL,
        [QuoteId] [bigint] NOT NULL,
        -- Rail (one per location), Fixed (dormers, gables, height cost), AddOn (DVR, ...), Camera (camera system parts)
        -- Custom (custom engineered rail, 20261202_2000) or PreWire (new construction pre-wire, 20261204_0100).
        [LineType] [varchar](10) NOT NULL,
        [SortOrder] [int] NOT NULL CONSTRAINT [DF_QuoteLines_SortOrder] DEFAULT ((0)),
        -- Rail lines: Front, Side-Left, Side-Right, Back, Back - Low, ...
        [Location] [nvarchar](30) NULL,
        [ProductId] [int] NULL,
        -- The chosen variant (INE.StockItems child) when the product comes in colors/options.
        [StockItemId] [int] NULL,
        -- Snapshots of the variant at quote time: its name (e.g. Black) and per-unit price adder.
        [VariantName] [nvarchar](50) NULL,
        [VariantPriceAdder] [decimal](19, 4) NULL,
        -- Who chose the variant: Staff (quote builder) or Customer (signing page), when, and with which link.
        [VariantChosenBy] [varchar](10) NULL,
        [VariantChosenDate] [datetimeoffset](7) NULL,
        [VariantChosenSignatureId] [bigint] NULL,
        [Sku] [varchar](20) NOT NULL,
        [Description] [nvarchar](200) NOT NULL,
        -- Rail lines: measured feet before the allowance, when known.
        [MeasuredFeet] [decimal](9, 2) NULL,
        -- Rail lines: billable feet (measured + allowance, rounded). Others: how many.
        [Quantity] [decimal](9, 2) NOT NULL,
        [UnitPrice] [decimal](19, 4) NOT NULL,
        [Gross] [decimal](18, 2) NOT NULL,
        -- The priced row; NULL on Fixed lines (priced together as "Aux - Fixed Costs").
        [PerFootDiscount] [decimal](18, 2) NULL,
        [PercentDiscount] [decimal](18, 2) NULL,
        [SpecialDiscount] [decimal](18, 2) NULL,
        -- AddOn and Camera lines: an amount staff take off the line (e.g. to sell at cost), before the percent
        -- and special discounts (20261128_1500).
        [ItemDiscount] [decimal](18, 2) NULL,
        [Discount] [decimal](18, 2) NULL,
        [SubTotal] [decimal](18, 2) NULL,
        [Tax] [decimal](18, 2) NULL,
        [Total] [decimal](18, 2) NULL,
        -- Custom lines: the factor on the rail's price per foot (the API's default is 3); NULL on every other line.
        [PriceMultiplier] [decimal](9, 4) NULL,
        -- An excluded location is shown but left out of the totals.
        [IsIncluded] [bit] NOT NULL CONSTRAINT [DF_QuoteLines_IsIncluded] DEFAULT ((1)),
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_QuoteLines_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_QuoteLines_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuoteLines_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_QuoteLines_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuoteLines_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_QuoteLines_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuoteLines_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_QuoteLines] PRIMARY KEY CLUSTERED ([QuoteLineID] ASC),
        CONSTRAINT [FK_QuoteLines_Quotes] FOREIGN KEY ([QuoteId]) REFERENCES [MAC].[Quotes] ([QuoteID]),
        CONSTRAINT [FK_QuoteLines_Products] FOREIGN KEY ([ProductId]) REFERENCES [MAC].[Products] ([ProductID]),
        CONSTRAINT [FK_QuoteLines_StockItems] FOREIGN KEY ([StockItemId]) REFERENCES [INE].[StockItems] ([StockItemID]),
        CONSTRAINT [FK_QuoteLines_QuoteSignatures] FOREIGN KEY ([VariantChosenSignatureId]) REFERENCES [MAC].[QuoteSignatures] ([QuoteSignatureID]),
        CONSTRAINT [CK_QuoteLines_LineType] CHECK ([LineType] IN ('Rail', 'Fixed', 'AddOn', 'Camera', 'Custom', 'PreWire')),
        CONSTRAINT [CK_QuoteLines_Location] CHECK ([LineType] <> 'Rail' OR [Location] IS NOT NULL),
        CONSTRAINT [CK_QuoteLines_Quantity] CHECK ([Quantity] >= 0),
        CONSTRAINT [CK_QuoteLines_UnitPrice] CHECK ([UnitPrice] >= 0),
        CONSTRAINT [CK_QuoteLines_ItemDiscount] CHECK ([ItemDiscount] IS NULL OR ([ItemDiscount] >= 0 AND [LineType] IN ('AddOn', 'Camera', 'PreWire'))),
        CONSTRAINT [CK_QuoteLines_PriceMultiplier] CHECK (([LineType] = 'Custom' AND [PriceMultiplier] > 0) OR ([LineType] <> 'Custom' AND [PriceMultiplier] IS NULL)),
        CONSTRAINT [CK_QuoteLines_MeasuredFeet] CHECK ([MeasuredFeet] IS NULL OR [MeasuredFeet] >= 0),
        CONSTRAINT [CK_QuoteLines_VariantPriceAdder] CHECK ([VariantPriceAdder] IS NULL OR [VariantPriceAdder] >= 0),
        CONSTRAINT [CK_QuoteLines_VariantSnapshot] CHECK ([StockItemId] IS NOT NULL OR ([VariantName] IS NULL AND [VariantPriceAdder] IS NULL)),
        CONSTRAINT [CK_QuoteLines_VariantChosenBy] CHECK ([VariantChosenBy] IS NULL OR [VariantChosenBy] IN ('Staff', 'Customer'))
    );
END;

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE [object_id] = OBJECT_ID(N'MAC.QuoteLines') AND [name] = N'IX_QuoteLines_QuoteId')
    CREATE NONCLUSTERED INDEX [IX_QuoteLines_QuoteId] ON [MAC].[QuoteLines] ([QuoteId]) WHERE [IsActive] = 1;
GO
