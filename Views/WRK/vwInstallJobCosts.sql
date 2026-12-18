/*******************************************************************************
 * Object Type: View
 * Schema: WRK
 * Name: vwInstallJobCosts
 * Description: One row per install job: crew count, installer pay (owed or paid, adjustments included) and other
 *              expenses (rentals, tools, subcontractors). Materials are per lead: see WRK.vwLeadInstallCosts.
 *              Filter by DealerTenantId.
 * Author: Andres Sosa
 * Created: 2026-12-18
 * Dependencies: WRK.InstallJobs, WRK.InstallJobCrew, WRK.Earnings, WRK.InstallJobExpenses
 * Migrations: 20261218_1900_CreateWRK_Workforce
 ******************************************************************************/
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [WRK].[vwInstallJobCosts]
AS
    SELECT
        J.[DealerTenantId]
        , J.[InstallJobID]
        , J.[Proxy]
        , J.[LeadId]
        , J.[QuoteId]
        , J.[Phase]
        , J.[Status]
        , J.[ScheduledStart]
        , J.[CompletedDate]
        , J.[PlannedFeet]
        , J.[InstalledFeet]
        , ISNULL(C.[CrewCount], 0) AS [CrewCount]
        -- Installer pay that is owed or paid (Pending, Approved, Paid), adjustments included.
        , ISNULL(E.[LaborCost], 0) AS [LaborCost]
        , ISNULL(E.[LaborPaid], 0) AS [LaborPaid]
        , ISNULL(X.[ExpenseCost], 0) AS [ExpenseCost]
        , ISNULL(E.[LaborCost], 0) + ISNULL(X.[ExpenseCost], 0) AS [TotalCost]
    FROM [WRK].[InstallJobs] J
    OUTER APPLY (
        SELECT COUNT(*) AS [CrewCount]
        FROM [WRK].[InstallJobCrew] JC
        WHERE JC.[InstallJobId] = J.[InstallJobID] AND JC.[IsActive] = 1
    ) C
    OUTER APPLY (
        SELECT SUM(EA.[Amount]) AS [LaborCost]
            , SUM(CASE WHEN EA.[Status] = 'Paid' THEN EA.[Amount] ELSE 0 END) AS [LaborPaid]
        FROM [WRK].[Earnings] EA
        WHERE EA.[InstallJobId] = J.[InstallJobID] AND EA.[IsActive] = 1 AND EA.[Status] <> 'Void'
          AND EA.[Kind] IN ('InstallPay', 'Adjustment')
    ) E
    OUTER APPLY (
        SELECT SUM(IX.[Amount]) AS [ExpenseCost]
        FROM [WRK].[InstallJobExpenses] IX
        WHERE IX.[InstallJobId] = J.[InstallJobID] AND IX.[IsActive] = 1
    ) X
    WHERE J.[IsActive] = 1;
GO
