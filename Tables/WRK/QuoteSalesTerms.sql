/*******************************************************************************
 * Object Type: Table
 * Schema: WRK
 * Name: QuoteSalesTerms
 * Description: A quote's figures for the sales bonus, copied when it is priced so catalog changes never move a bonus:
 *              the floor subtotal (from WRK.ProductFloorPrices, or set by staff for this quote), the retail subtotal (the
 *              catalog price before discounts) and the sold pre-tax subtotal. Bonus = BonusPercent x (min(sold, retail) -
 *              floor) + AboveRetailPercent x (sold - retail, when above). A sale below the floor needs staff approval.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: MAC.Quotes, ACC.Users
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'WRK.QuoteSalesTerms', N'U') IS NULL
BEGIN
    CREATE TABLE [WRK].[QuoteSalesTerms]
    (
        [QuoteSalesTermID] [bigint] IDENTITY(1,1) NOT NULL,
        [DealerTenantId] [int] NOT NULL,
        [QuoteId] [bigint] NOT NULL,
        [BelowFloorApprovedById] [uniqueidentifier] NULL,
        [FloorSubtotal] [decimal](18, 2) NULL,
        [RetailSubtotal] [decimal](18, 2) NULL,
        [SoldSubtotal] [decimal](18, 2) NULL,
        -- Staff set the floor for this quote instead of taking it from the products.
        [IsFloorOverride] [bit] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_IsFloorOverride] DEFAULT ((0)),
        [BelowFloorApprovedDate] [datetimeoffset](7) NULL,
        [Notes] [nvarchar](1000) NULL,
        [IsActive] [bit] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_IsActive] DEFAULT ((1)),
        [IsDeleted] [bit] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_IsDeleted] DEFAULT ((0)),
        [ModifiedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuoteSalesTerms_ModifiedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [ModifiedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_ModifiedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [CreatedDate] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuoteSalesTerms_CreatedDate] DEFAULT (SYSDATETIMEOFFSET()),
        [CreatedById] [uniqueidentifier] NOT NULL CONSTRAINT [DF_QuoteSalesTerms_CreatedById] DEFAULT ('E6872B58-52B2-415C-A32B-45805F95A70A'),
        [DEX_ROW_TS] [datetimeoffset](7) NOT NULL CONSTRAINT [DF_QuoteSalesTerms_DEX_ROW_TS] DEFAULT (SYSDATETIMEOFFSET()),
        CONSTRAINT [PK_QuoteSalesTerms] PRIMARY KEY CLUSTERED ([QuoteSalesTermID] ASC),
        CONSTRAINT [FK_QuoteSalesTerms_DealerTenants] FOREIGN KEY ([DealerTenantId]) REFERENCES [ACC].[DealerTenants] ([DealerTenantID]),
        CONSTRAINT [FK_QuoteSalesTerms_Quotes] FOREIGN KEY ([QuoteId]) REFERENCES [MAC].[Quotes] ([QuoteID]),
        CONSTRAINT [FK_QuoteSalesTerms_ApprovedBy] FOREIGN KEY ([BelowFloorApprovedById]) REFERENCES [ACC].[Users] ([UserID]),
        CONSTRAINT [CK_QuoteSalesTerms_Amounts] CHECK (([FloorSubtotal] IS NULL OR [FloorSubtotal] >= 0) AND ([RetailSubtotal] IS NULL OR [RetailSubtotal] >= 0) AND ([SoldSubtotal] IS NULL OR [SoldSubtotal] >= 0))
    );
    PRINT 'Created [WRK].[QuoteSalesTerms]';
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [object_id] = OBJECT_ID(N'WRK.QuoteSalesTerms') AND [name] = N'UX_QuoteSalesTerms_QuoteId')
    CREATE UNIQUE NONCLUSTERED INDEX [UX_QuoteSalesTerms_QuoteId] ON [WRK].[QuoteSalesTerms] ([QuoteId]) WHERE [IsActive] = 1;
GO
