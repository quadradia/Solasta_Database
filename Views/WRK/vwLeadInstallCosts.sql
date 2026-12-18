/*******************************************************************************
 * Object Type: View
 * Schema: WRK
 * Name: vwLeadInstallCosts
 * Description: What a sold lead cost against what it sold for: installer pay and expenses of its jobs (canceled
 *              jobs left out), materials moved to its JOB location less returns (INE, at the movement's unit cost),
 *              and the sales commission and bonus (chargebacks included). Margin = signed quote subtotal - total cost.
 *              One row per lead with a signed quote or an install job. Filter by DealerTenantId.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: QAL.Leads, MAC.Quotes, WRK.vwInstallJobCosts, WRK.Earnings, INE.Movements, INE.MovementLines, INE.Locations
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [WRK].[vwLeadInstallCosts]
AS
    SELECT
        L.[DealerTenantId]
        , L.[LeadID] AS [LeadId]
        , Q.[QuoteID] AS [SignedQuoteId]
        -- What the customer pays before tax (the signed quote's subtotal).
        , Q.[SubTotal] AS [SoldSubtotal]
        , ISNULL(JC.[LaborCost], 0) AS [LaborCost]
        , ISNULL(JC.[ExpenseCost], 0) AS [ExpenseCost]
        -- Materials moved to the lead's job location, less what came back, at the movement's unit cost.
        , ISNULL(M.[MaterialCost], 0) AS [MaterialCost]
        , ISNULL(S.[CommissionCost], 0) AS [CommissionCost]
        , ISNULL(S.[BonusCost], 0) AS [BonusCost]
        , ISNULL(JC.[LaborCost], 0) + ISNULL(JC.[ExpenseCost], 0) + ISNULL(M.[MaterialCost], 0)
            + ISNULL(S.[CommissionCost], 0) + ISNULL(S.[BonusCost], 0) AS [TotalCost]
        , Q.[SubTotal] - (ISNULL(JC.[LaborCost], 0) + ISNULL(JC.[ExpenseCost], 0) + ISNULL(M.[MaterialCost], 0)
            + ISNULL(S.[CommissionCost], 0) + ISNULL(S.[BonusCost], 0)) AS [Margin]
    FROM [QAL].[Leads] L
    OUTER APPLY (
        SELECT TOP (1) QQ.[QuoteID], QQ.[SubTotal]
        FROM [MAC].[Quotes] QQ
        WHERE QQ.[LeadId] = L.[LeadID] AND QQ.[Status] = N'Signed' AND QQ.[IsActive] = 1
        ORDER BY QQ.[QuoteID] DESC
    ) Q
    OUTER APPLY (
        SELECT SUM(V.[LaborCost]) AS [LaborCost], SUM(V.[ExpenseCost]) AS [ExpenseCost]
        FROM [WRK].[vwInstallJobCosts] V
        WHERE V.[LeadId] = L.[LeadID] AND V.[Status] <> 'Canceled'
    ) JC
    OUTER APPLY (
        -- The sign is worked out in the derived table: SQL Server refuses an aggregate that mixes an
        -- outer reference (L.LeadID) with inner columns (Msg 8124).
        SELECT SUM(MC.[LineCost]) AS [MaterialCost]
        FROM (
            SELECT ML.[Quantity] * ISNULL(ML.[UnitCost], 0)
                   * CASE WHEN TL.[LeadId] = L.[LeadID] THEN 1 ELSE -1 END AS [LineCost]
            FROM [INE].[Movements] MV
            JOIN [INE].[MovementLines] ML ON ML.[MovementId] = MV.[MovementID]
            LEFT JOIN [INE].[Locations] TL ON TL.[LocationID] = MV.[ToLocationId]
            LEFT JOIN [INE].[Locations] FL ON FL.[LocationID] = MV.[FromLocationId]
            WHERE (TL.[LeadId] = L.[LeadID] OR FL.[LeadId] = L.[LeadID])
              AND NOT (TL.[LeadId] = L.[LeadID] AND FL.[LeadId] = L.[LeadID])
        ) MC
    ) M
    OUTER APPLY (
        SELECT SUM(CASE WHEN EA.[Kind] IN ('CommissionDeposit', 'CommissionFinal')
                          OR (EA.[Kind] = 'Chargeback' AND R.[Kind] IN ('CommissionDeposit', 'CommissionFinal'))
                        THEN EA.[Amount] ELSE 0 END) AS [CommissionCost]
            , SUM(CASE WHEN EA.[Kind] = 'Bonus' OR (EA.[Kind] = 'Chargeback' AND R.[Kind] = 'Bonus')
                       THEN EA.[Amount] ELSE 0 END) AS [BonusCost]
        FROM [WRK].[Earnings] EA
        LEFT JOIN [WRK].[Earnings] R ON R.[EarningID] = EA.[ReversesEarningId]
        WHERE EA.[LeadId] = L.[LeadID] AND EA.[IsActive] = 1 AND EA.[Status] <> 'Void'
          AND EA.[InstallJobId] IS NULL
    ) S
    WHERE L.[IsDeleted] = 0
      AND (Q.[QuoteID] IS NOT NULL
           OR EXISTS (SELECT 1 FROM [WRK].[InstallJobs] J WHERE J.[LeadId] = L.[LeadID] AND J.[IsActive] = 1));
GO
