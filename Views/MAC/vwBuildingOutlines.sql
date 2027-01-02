/*******************************************************************************
 * Object Type: View
 * Schema: MAC
 * Name: vwBuildingOutlines
 * Description: The active building outlines of SOL_MAIN_DATA.GEO.BuildingOutlines (Overture Maps), so the API
 *              reads them with its SOL_MAIN connection. Public map data, not tenant data.
 * Dependencies: SOL_MAIN_DATA.GEO.BuildingOutlines (Databases/SOL_MAIN_DATA/Create_SOL_MAIN_DATA.sql)
 * Author: Andres Sosa
 * Created: 2027-01-02
 * Migrations: 20270102_1845_CreateMAC_vwBuildingOutlines
 ******************************************************************************/
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [MAC].[vwBuildingOutlines]
AS
    SELECT B.[BuildingOutlineID], B.[GridCell], B.[SourceId], B.[Source], B.[Release], B.[Points]
    FROM [SOL_MAIN_DATA].[GEO].[BuildingOutlines] AS B
    WHERE B.[IsActive] = 1 AND B.[IsDeleted] = 0;
GO
