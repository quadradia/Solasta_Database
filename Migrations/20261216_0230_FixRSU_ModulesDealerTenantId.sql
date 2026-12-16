/*
Migration: 20261216_0230_FixRSU_ModulesDealerTenantId
Author: Claude (for Andres Sosa)
Date: 2026-12-16
Description: Redeploys 16 modules that still read the old DealerId column, which was renamed to DealerTenantId
             (20260505_1800_DeprecateDealers_ReplaceWithDealerTenants), so none of them could run and
             Scripts/Tests/BrokenModules.sql listed them. Their source files in Functions/ and Procedures/ were
             already fixed but never deployed; this migration deploys those files as they are, with
             CREATE OR ALTER so permissions stay. Parameters and result column names do not change
             (aliases such as "AS dealerId" are kept).
             UTL.fxCreateGpEmployeeNumberNxN, RSU.fxGetSeasonByRecruitIdJSON, RSU.spGetMetaDataJson,
             RSU.spUserRecruitCreateFromResourceId, RSU.spUserResourceAvatarSaveJson, RSU.spUserResourceBySesonId,
             RSU.spUserResourceCoreSaveJsonInput, RSU.spUserResourceDelete_JSON,
             RSU.spUserResourceDisableEnableToggle, RSU.spUserResourceFullGetByContextDealer,
             RSU.spUserResourceFullGetByContextDealerJSON, RSU.spUserResourceFullGetByGPEmployeeId,
             RSU.spUserResourceFullGetById, RSU.spUserResourceSalesRepSummaryByMfaId, RSU.spUserResourceSearch,
             RSU.spUserResourceSearchFull.
Dependencies: none
Rollback: none needed (the old definitions cannot run).
Expected impact: 16 modules. No rows change.
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261216_0230_FixRSU_ModulesDealerTenantId';
    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    EXEC sys.sp_executesql N'CREATE OR ALTER FUNCTION [UTL].[fxCreateGpEmployeeNumberNxN]
(
	@FirstName NVARCHAR(50)
	, @LastName NVARCHAR(50)
	, @DealerId INT
	, @AlphaLength SMALLINT
	, @NumberLength SMALLINT
)
RETURNS VARCHAR(50)
AS
BEGIN
	DECLARE	@Result VARCHAR(50) = ''''
		, @IsDone BIT = ''False''
		, @PostFixNumber SMALLINT = 1
		, @Counter INT = 1;

	WHILE (@IsDone = ''False'') BEGIN
		--** Look for GpNumber
		IF (LEN(@LastName) >= @AlphaLength) BEGIN
			SET @Result = SUBSTRING(@LastName, 1, @AlphaLength);
		END ELSE IF (LEN(@LastName) + LEN(@FirstName) < @AlphaLength) BEGIN
			SET @Result = @LastName + @FirstName + [UTL].[fxGetAlphaNumericRandom](@AlphaLength - (LEN(@LastName) + LEN(@FirstName)));
		END ELSE IF (LEN(@LastName) < @AlphaLength) BEGIN
			SET @Result = @LastName + SUBSTRING(@FirstName, 1, @AlphaLength - LEN(@LastName));
		END

		SELECT @PostFixNumber = COUNT(*) + 1
		FROM [RSU].[UserResources]
		WHERE (DealerTenantId = @DealerId AND GPEmployeeId LIKE @Result + ''%'');

		SET @Result = @Result + REPLICATE(''0'', @NumberLength-LEN(CAST(@PostFixNumber AS VARCHAR))) + CAST(@PostFixNumber AS VARCHAR);

		-- ** UPPER CASE IT ALL
		SET @Result = UPPER(@Result);

		SET @IsDone = ''True'';
	END

	RETURN @Result;
END';
    PRINT 'Deployed [UTL].[fxCreateGpEmployeeNumberNxN].';

    EXEC sys.sp_executesql N'CREATE OR ALTER FUNCTION [RSU].[fxGetSeasonByRecruitIdJSON] (
	@UserRecruitId INT
)
RETURNS NVARCHAR(MAX)
AS
BEGIN
	/** LOCALS */
	DECLARE @Result NVARCHAR(MAX);

	SELECT
		@Result = (
		SELECT
			URS.SeasonId AS id
			, S.PreSeasonID AS preSeasonID
			, S.DealerTenantId AS dealerId
			, S.SeasonName AS seasonName
			, S.StartDate AS startDate
			, S.EndDate AS endDate
			, S.ShowInHiringManager AS showInHiringManager
			, S.IsCurrent AS isCurrent
			, S.IsVisibleToRecruits AS isVisibleToRecruits
			, S.IsInsideSales AS isInsideSales
			, S.IsPreseason AS isPreseason
			, S.IsSummer AS isSummer
			, S.IsExtended AS isExtended
			, S.IsYearRound AS isYearRound
			, S.IsContractor AS isContractor
			, S.IsDealer AS isDealer
			, S.ExcellentCreditScoreThreshold AS excellentCreditScoreThreshold
			, S.PassCreditScoreThreshold AS passCreditScoreThreshold
			, S.SubCreditScoreThreshold AS subCreditScoreThreshold
			, S.IsActive AS isActive
			, S.IsDeleted AS isDeleted
			, S.ModifiedDate AS modifiedDate
			, S.ModifiedById AS modifiedById
			, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](S.ModifiedById), ''$'') AS modifiedBy
			, S.CreatedDate AS createdDate
			, S.CreatedById AS createdById
			, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](S.CreatedById), ''$'') AS createdBy
		FROM
			[RSU].[UserRecruits] AS URS WITH(NOLOCK)
			INNER JOIN [RSU].[Seasons] AS S WITH(NOLOCK)
			ON
				(S.SeasonID = URS.SeasonId)
		WHERE
			(URS.UserRecruitID = @UserRecruitId)
		FOR JSON PATH, INCLUDE_NULL_VALUES);

	/** REMOVE [] */
	SET @Result = SUBSTRING(@Result, 2, LEN(@Result) - 2);

	/** Result */
	RETURN @Result;
END';
    PRINT 'Deployed [RSU].[fxGetSeasonByRecruitIdJSON].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spGetMetaDataJson.sql
**		Name: spGetMetaDataJson
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 08/30/2017
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	08/30/2017	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spGetMetaDataJson]
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** SECURITY */
	DECLARE @UserID UNIQUEIDENTIFIER, @UserGuidMasked VARCHAR(50), @DealerId INT;
	SELECT @UserID = UserID, @UserGuidMasked = UserGuidMasked, @DealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	BEGIN TRY
		-- ** STATEMENT
		WITH
		UserEmployeeTypesCTE
		AS
		(
			SELECT
				UTTT.UserEmployeeTypeID AS id
                , UTTT.UserEmployeeTypeName AS userEmployeeTypeName
                , UTTT.IsActive AS isActive
                , UTTT.IsDeleted AS isDeleted
			FROM
				[RSU].[UserEmployeeTypes] AS UTTT WITH(NOLOCK)
		)
		--SELECT * FROM UserTypeTeamTypeCTE;
		,
		UserTypesCte
		AS
		(
			SELECT
				UT.UserTypeID AS id
                , UT.UserTypeTeamTypeId AS userTypeTeamTypeId
                , UT.UserTypeGroupId AS userTypeGroupId
                , UT.UserTypeName AS userTypeName
                , UT.SecurityLevel AS securityLevel
                , UT.SpawnTypeID AS spawnTypeId
                , UT.RoleLocationID AS roleLocationId
                , UT.ReportingLevel AS reportingLevel
                , UT.IsCommissionable AS isCommissionable
                , UT.IsActive AS isActive
                , UT.IsDeleted AS isDeleted
			FROM
				[RSU].[UserTypes] AS UT
		)
		--SELECT * FROM UserTypesCte;
		,
		UserTypeGroupsCte
		AS
		(
			SELECT
				UTG.UserTypeGroupID AS id
                , UTG.UserTypeGroupName AS userTypeGroupName
                , UTG.IsActive AS isActive
                , UTG.IsDeleted AS isDeleted
			FROM
				[RSU].[UserTypeGroups] AS UTG WITH(NOLOCK)
		)
		--SELECT * FROM UserTypeGroupsCte;
		,
		UserTypeTeamTypesCte
		AS
		(
			SELECT
				UT.UserTypeTeamTypeID AS id
                , UT.UserTypeTeamTypeName AS userTypeTeamTypeName
                , UT.ParentId AS parentId
                , UT.IsActive AS isActive
                , UT.IsDeleted AS isDeleted
			FROM
				[RSU].[UserTypeTeamTypes] AS UT WITH(NOLOCK)
		)
		--SELECT * FROM UserTypeTeamTypesCte;
		,
		SeasonsCte
		AS
		(
			SELECT
				S.SeasonID AS id
                , S.PreSeasonID AS preSeasonId
                , S.SeasonName AS seasonName
                , S.StartDate AS startDate
                , S.EndDate AS endDate
                , S.ShowInHiringManager AS showInHiringManager
                , S.IsCurrent AS isCurrent
                , S.IsVisibleToRecruits AS iIsVisibleToRecruits
                , S.IsInsideSales AS isInsideSales
                , S.IsPreseason AS isPreseason
                , S.IsSummer AS isSummer
                , S.IsExtended AS isExtended
                , S.IsYearRound AS isYearRound
                , S.IsContractor AS isContractor
                , S.IsDealer AS isDealer
                , S.ExcellentCreditScoreThreshold AS excellentCreditScoreThreshold
                , S.PassCreditScoreThreshold AS passCreditScoreThreshold
                , S.SubCreditScoreThreshold AS subCreditScoreThreshold
                , S.IsActive AS isActive
			FROM
				[RSU].[Seasons] AS S WITH(NOLOCK)
			WHERE
				(S.DealerTenantId = @DealerId)
				AND (S.IsDeleted = ''False'')
		)
	SELECT
		(SELECT
			(SELECT *
			FROM UserEmployeeTypesCTE
			ORDER BY UserEmployeeTypesCTE.userEmployeeTypeName
			FOR JSON PATH) AS [userEmployeeTypes]
				, (SELECT *
			FROM UserTypesCte
			ORDER BY UserTypesCte.userTypeName
			FOR JSON PATH) AS [userTypes]
				, (SELECT *
			FROM UserTypeGroupsCte
			ORDER BY UserTypeGroupsCte.userTypeGroupName
			FOR JSON PATH) AS [userTypeGroups]
				, (SELECT *
			FROM userTypeTeamTypesCte
			ORDER BY UserTypeTeamTypesCte.userTypeTeamTypeName
			FOR JSON PATH) AS [userTypeTeamTypes]
				, (SELECT *
			FROM SeasonsCte
			ORDER BY SeasonsCte.seasonName
			FOR JSON PATH) AS [seasons]
		FOR JSON PATH) AS [JsonOutPutMethod];
	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spGetMetaDataJson].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spAutoACEUtilDropACESPROCS.sql
**		Name: spAutoACEUtilDropACESPROCS
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 05/10/2017
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	05/10/2017	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserRecruitCreateFromResourceId]
	(
	@UserResourceId INT
	,
	@SeasonId INT
	,
	@UserTypeId INT
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** DECLARATIONS */
	DECLARE @UserID UNIQUEIDENTIFIER, @UserGuidMasked VARCHAR(50), @UserDealerId INT;
	SELECT @UserID = UserID, @UserGuidMasked = UserGuidMasked, @UserDealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	/** LOCALS */
	DECLARE @UserResourceAddressId INT
		, @UserRecruitAddressId INT
		, @DealerId INT;

	/** Init */
	SELECT @DealerId = DealerTenantId, @UserResourceAddressId = UserResourceAddressId
	FROM [RSU].[UserResources]
	WHERE (UserResourceID = @UserResourceId);

	/** VALIDATE REQUEST */
	IF (@UserDealerId <> (SELECT DealerTenantId
	FROM [RSU].[UserResources]
	WHERE UserResourceID = @UserResourceId)) BEGIN
		RAISERROR(N''SECURITY VIOLATION:  Request is comming from a foreign dealer...'', 18, 1);
		RETURN;
	END

	BEGIN TRY
		-- ** EXECUTE
		-- ** ** Create UserRecruitAddress
		INSERT INTO [RSU].[UserRecruitAddresses]
		(
		[PoliticalStateId]
		,[PoliticalCountryId]
		,[PoliticalTimeZoneId]
		,[StreetAddress]
		,[StreetAddress2]
		,[City]
		,[PostalCode]
		,[PlusFour]
		,[ModifiedById]
		,[CreatedById]
		)
	SELECT
		URA.PoliticalStateId
			, URA.PoliticalCountryId
			, URA.PoliticalTimeZoneId
			, URA.StreetAddress
			, URA.StreetAddress2
			, URA.City
			, URA.PostalCode
			, URA.PlusFour
			, @UserID AS ModifiedById
			, @UserID AS CreatedById
	FROM
		[RSU].[UserResourceAddresses] AS URA WITH(NOLOCK)
	WHERE
			(URA.UserResourceAddressID = @UserResourceAddressId);
		SET @UserRecruitAddressId = SCOPE_IDENTITY();

		DECLARE @UserRecruitID INT;
		INSERT INTO [RSU].[UserRecruits]
		(
		[UserResourceId]
		,[UserTypeId]
		,[UserRecruitAddressId]
		,[DealerTenantId]
		,[SeasonId]
		,[IsRecruiter]
		,[SignatureDate]
		,[HireDate]
		,[SocialSecCardStatusID]
		,[DriversLicenseStatusID]
		,[W4StatusID]
		,[I9StatusID]
		,[W9StatusID]
		,[RentExempt]
		,[IsServiceTech]
		,[StateId]
		,[CountryId]
		,[StreetAddress]
		,[StreetAddress2]
		,[City]
		,[PostalCode]
		)
	SELECT
		@UserResourceId
			, @UserTypeId
			, URA.UserRecruitAddressID
			, @DealerId
			, @SeasonId
			, ''False'' AS IsRecruiter
			, SYSDATETIMEOFFSET() AS SignatureDate
			, SYSDATETIMEOFFSET() AS HireDate
			, 0 AS [SocialSecCardStatusID]
			, 0 AS [DriversLicenseStatusID]
			, -1 AS [W4StatusID]
			, -1 AS [I9StatusID]
			, -1 AS [W9StatusID]
			, ''False'' AS [RentExempt]
			, ''False'' AS [IsServiceTech]
			, URA.PoliticalStateId AS StateId
			, URA.PoliticalCountryId AS CountryId
			, URA.StreetAddress
			, URA.StreetAddress2
			, URA.City
			, URA.PostalCode
	FROM
		[RSU].[UserRecruitAddresses] AS URA WITH(NOLOCK)
	WHERE
			(URA.UserRecruitAddressID = @UserRecruitAddressId);
		SET @UserRecruitID = SCOPE_IDENTITY();

	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN;
	END CATCH

	/** Return result */
	SELECT
		UR.UserRecruitID AS Id
        , UR.UserResourceId
        , UR.UserTypeId
        , UR.ReportsToId
        , UR.UserRecruitAddressId
        , UR.DealerTenantId
        , UR.SeasonId
        , UR.OwnerApprovalId
        , UR.TeamId
        , UR.PayScaleId
        , UR.SchoolId
        , UR.ShackingUpId
        , UR.UserRecruitCohabbitTypeId
        , UR.AlternatePayScheduleId
        , UR.[Location]
        , UR.OwnerApprovalDate
        , UR.ManagerApprovalDate
        , UR.EmergencyName
        , UR.EmergencyPhone
        , UR.EmergencyRelationship
        , UR.IsRecruiter
        , UR.PreviousSummer
        , UR.SignatureDate
        , UR.HireDate
        , UR.GPExemptions
        , UR.GPW4Allowances
        , UR.GPW9Name
        , UR.GPW9BusinessName
        , UR.GPW9TIN
        , UR.SocialSecCardStatusID
        , UR.DriversLicenseStatusID
        , UR.W4StatusID
        , UR.I9StatusID
        , UR.W9StatusID
        , UR.SocialSecCardNotes
        , UR.DriversLicenseNotes
        , UR.W4Notes
        , UR.I9Notes
        , UR.W9Notes
        , UR.EIN
        , UR.SUTA
        , UR.WorkersComp
        , UR.FedFilingStatus
        , UR.EICFilingStatus
        , UR.TaxWitholdingState
        , UR.StateFilingStatus
        , UR.GPDependents
        , UR.CriminalOffense
        , UR.Offense
        , UR.OffenseExplanation
        , UR.Rent
        , UR.Pet
        , UR.Utilities
        , UR.Fuel
        , UR.Furniture
        , UR.CellPhoneCredit
        , UR.GasCredit
        , UR.RentExempt
        , UR.IsServiceTech
        , UR.StateId
        , UR.CountryId
        , UR.StreetAddress
        , UR.StreetAddress2
        , UR.City
        , UR.PostalCode
        , UR.CBxSocialSecCard
        , UR.CBxDriversLicense
        , UR.CBxW4
        , UR.CBxI9
        , UR.CBxW9
        , UR.PersonalMultiple
        , UR.IsActive
        , UR.IsDeleted
        , UR.CreatedById
        , UR.CreatedDate
        , UR.ModifiedById
        , UR.ModifiedDate
	FROM
		[RSU].[UserRecruits] AS UR WITH(NOLOCK)
	WHERE
		(UR.UserRecruitID = @UserRecruitID);
END';
    PRINT 'Deployed [RSU].[spUserRecruitCreateFromResourceId].';

    EXEC sys.sp_executesql N'-- Batch submitted through debugger: spUserResourceAvatarSaveJson.sql|16|0|C:\CodeBaseNVL9\Nuvol9-Services\Databases\Nuvol9.Database.Main\Nuvol9.Database.Main\Scripts\STORED_PROCEDURES\RSU\spUserResourceAvatarSaveJson.sql
/******************************************************************************
**		File: spUserResourceAvatarSaveJson.sql
**		Name: spUserResourceAvatarSaveJson
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: AndrÃ©s Sosa
**		Date: 03/29/2018
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	03/29/2018	AndrÃ©s Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceAvatarSaveJson]
	(
	@JsonInput NVARCHAR(MAX)
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** SECURITY */
	DECLARE @UserID UNIQUEIDENTIFIER, @UserGuidMasked VARCHAR(50), @DealerId INT;
	SELECT @UserID = UserID, @UserGuidMasked = UserGuidMasked, @DealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	BEGIN TRY
		/** LOCALS */
		DECLARE @UserResourceImageID INT, @UserResourceId INT, @ImageTypeId VARCHAR(20), @Size INT, @FileName NVARCHAR(500), @Image NVARCHAR(MAX), @IsActive BIT;
		SELECT
		@UserResourceImageID = RT.UserResourceImageID
			, @UserResourceId = RT.UserResourceId
			, @ImageTypeId = RT.ImageTypeId
			, @Size = RT.Size
			, @FileName = RT.FileName
			, @Image = RT.Image
			, @IsActive = RT.IsActive
	FROM
		OPENJSON(@JsonInput, ''$'')
		WITH (
			UserResourceImageID INT ''$.id''
			, UserResourceId INT ''$.userResourceId''
			, ImageTypeId VARCHAR(20) ''$.imageTypeId''
			, Size INT ''$.size''
			, [FileName] NVARCHAR(500) ''$.fileName''
			, [Image] NVARCHAR(MAX) ''$.image''
			, IsActive BIT ''$.isActive''
		) AS RT;

		/** SECURITY CHECK */
		IF (NOT EXISTS(SELECT TOP(1)
		1
	FROM [RSU].[UserResources]
	WHERE DealerTenantId = @DealerId AND UserResourceID = @UserResourceId)) BEGIN
		RAISERROR(N''[30050]:SECURITY VIOLATION:  You do not have access to these resources.'', 18, 1);
		RETURN -1;
	END

		/** CHECK IF THIS IS an UPDATE Or CREATE */
		IF (@UserResourceImageID IS NULL) BEGIN
		PRINT ''CREATING...'';
		INSERT INTO [RSU].[UserResourceImages]
			(
			[ImageTypeId]
			, [UserResourceId]
			, [Size]
			, [FileName]
			, [Image]
			, [IsActive]
			, [ModifiedById]
			, [CreatedById]
			)
		VALUES
			(
				@ImageTypeId -- varchar(20)
				, @UserResourceId -- int
				, @Size -- int
				, @FileName -- nvarchar(500)
				, @Image -- varbinary(max)
				, @IsActive
				, @UserID
				, @UserID
			);
		SET @UserResourceImageID = SCOPE_IDENTITY();
	END ELSE BEGIN
		PRINT ''UPDATING...'';
		UPDATE URI SET
				URI.ImageTypeId = @ImageTypeId -- varchar(20)
				, URI.UserResourceId = @UserResourceId -- int
				, URI.Size = @Size -- int
				, URI.FileName = @FileName -- nvarchar(500)
				, URI.Image = @Image -- varbinary(max)
				, URI.IsActive = @IsActive
				, URI.ModifiedDate = SYSDATETIMEOFFSET()
				, URI.ModifiedById = @UserID
			FROM
			[RSU].[UserResourceImages] AS URI WITH(NOLOCK)
			WHERE
				(URI.UserResourceImageID = @UserResourceImageID);
	END;

		/** Return result */
		DECLARE @Result NVARCHAR(MAX);
		SELECT @Result = (
			SELECT
			URI.UserResourceImageID AS id
				, URI.UserResourceId AS userResourceId
				, URI.ImageTypeId AS imageTypeId
				, URI.Size AS size
				, URI.[FileName] AS [fileName]
				, URI.IsActive AS isActive
				, URI.IsDeleted AS isDeleted
				, URI.ModifiedDate AS modifiedDate
				, URI.ModifiedById AS modifiedById
				, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](URI.ModifiedById), ''$'') AS modifiedBy
				, URI.CreatedDate AS createdDate
				, URI.CreatedById AS createdById
				, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](URI.CreatedById), ''$'') AS createdBy
				, URI.[Image] AS [image]
		FROM
			[RSU].[UserResourceImages] AS URI WITH(NOLOCK)
		WHERE
				(URI.UserResourceImageID = @UserResourceImageID)
		FOR JSON PATH, INCLUDE_NULL_VALUES);

		/** Fixt to object */
		SET @Result = SUBSTRING(@Result, 2, LEN(@Result) - 2);

		/** RETURN RESULT */
		SELECT @Result AS JsonOutPutMethod;

	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN -1;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceAvatarSaveJson].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spUserResourceBySesonId.sql
**		Name: spUserResourceBySesonId
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 09/01/2017
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	09/01/2017	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceBySesonId]
	(
	@SeasonId INT = NULL
	,
	@UserTypeGroupId VARCHAR(20) = NULL
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** SECURITY */
	DECLARE @UserID UNIQUEIDENTIFIER, @UserGuidMasked VARCHAR(50), @DealerId INT;
	SELECT @UserID = UserID, @UserGuidMasked = UserGuidMasked, @DealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	BEGIN TRY
		-- ** STATEMENT
		WITH
		OnBoardStatusCTE
		AS
		(
			SELECT
				UR.UserRecruitID
				, URS.UserResourceID
				, UR.SeasonId
				, UT.UserTypeName
				, UTTT.UserTypeTeamTypeName
				, UTG.UserTypeGroupName
				, UT.UserTypeGroupId
				, URS.GPEmployeeId
				, URS.FullName
			FROM
				[RSU].[UserRecruits] AS UR WITH(NOLOCK)
				INNER JOIN [RSU].[Seasons] AS S WITH(NOLOCK)
				ON
					(S.SeasonID = @SeasonId)
					AND (S.DealerTenantId = @DealerId)
					AND (S.SeasonID = UR.SeasonId)
					AND (UR.IsActive = ''True'')
					AND (UR.IsDeleted = ''False'')
				INNER JOIN [RSU].[UserResources] AS URS WITH(NOLOCK)
				ON
					(URS.UserResourceID = UR.UserResourceId)
					AND (URS.IsActive = ''True'')
					AND (URS.IsDeleted = ''False'')
				INNER JOIN [RSU].[UserTypes] AS UT WITH(NOLOCK)
				ON
					(UT.UserTypeID = UR.UserTypeId)
				INNER JOIN [RSU].[UserTypeTeamTypes] AS UTTT WITH(NOLOCK)
				ON
					(UTTT.UserTypeTeamTypeID = UT.UserTypeTeamTypeId)
				INNER JOIN [RSU].[UserTypeGroups] AS UTG WITH(NOLOCK)
				ON
					(UTG.UserTypeGroupID = UT.UserTypeGroupId)
					AND (@UserTypeGroupId IS NULL OR UT.UserTypeGroupId = @UserTypeGroupId)
		)
	SELECT (
			SELECT
			RT.UserRecruitID AS id
				, RT.UserResourceID AS userResourceId
				, RT.SeasonId AS seasonId
				, RT.UserTypeName AS userTypeName
				, RT.UserTypeTeamTypeName AS userTypeTeamTypeName
				, RT.UserTypeGroupId AS userTypeGroupId
				, RT.UserTypeGroupName AS userTypeGroupName
				, RT.GPEmployeeId AS gPEmployeeId
				, RT.FullName + '' ('' + RT.GPEmployeeId + '')'' AS fullName
		FROM OnBoardStatusCTE AS RT WITH(NOLOCK)
		ORDER BY
				RT.FullName
		FOR JSON PATH) AS JsonOutPutMethod
		;

	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceBySesonId].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spUserResourceCoreSaveJsonInput.sql
**		Name: spUserResourceCoreSaveJsonInput
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: AndrÃ©s Sosa
**		Date: 03/06/2018
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	03/06/2018	AndrÃ©s Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceCoreSaveJsonInput]
	(
	@JsonInput NVARCHAR(MAX)
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** SECURITY */
	DECLARE @UserID UNIQUEIDENTIFIER, @UserGuidMasked VARCHAR(50), @DealerId INT;
	SELECT @UserID = UserID, @UserGuidMasked = UserGuidMasked, @DealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	BEGIN TRY
		-- ** STATEMENT
		RAISERROR(N''[30400]:SPROC NOT IMPLEMENTED.  The User Resource Core SAVE has not been implemented yet...'', 18, 1);
	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN -1;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceCoreSaveJsonInput].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spUserResourceDelete_JSON.sql
**		Name: spUserResourceDelete_JSON
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: AndrÃ©s Sosa
**		Date: 04/14/2018
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	04/14/2018	AndrÃ©s Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceDelete_JSON]
	(
	@UserResourceId INT
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** SECURITY */
	DECLARE @ContextUserID UNIQUEIDENTIFIER, @DealerId INT;
	SELECT @ContextUserID = UserID, @DealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	/** VALIDATION CHECK */
	IF (NOT EXISTS(SELECT TOP(1)
		1
	FROM [RSU].[UserResources]
	WHERE DealerTenantId = @DealerId AND UserResourceID = @UserResourceId)) BEGIN
		RAISERROR(N''[30050]:SECURITY VIOLATION.  You do not have access to these resources.'', 18, 1);
		RETURN -1;
	END

	/** LOCALS */
	DECLARE @UserID UNIQUEIDENTIFIER
		, @IsActive BIT = ''False''
		, @IsDeleted BIT = ''True'';
	SELECT @UserID = UserId
	FROM [RSU].[UserResources]
	WHERE UserResourceID = @UserResourceId;

	BEGIN TRY
		-- ** STATEMENT
		UPDATE [RSU].[UserResources] SET
			IsActive = @IsActive
			, IsDeleted = @IsDeleted
			, ModifiedDate = SYSDATETIMEOFFSET()
			, ModifiedById = @ContextUserID
		WHERE
			UserResourceID = @UserResourceId;

		UPDATE [ACC].[Users] SET
			IsActive = @IsActive
			, IsDeleted = @IsDeleted
		WHERE
			UserID = @UserId;

		/** RETURN RESULT */
		DECLARE @Result NVARCHAR(MAX);
		SELECT @Result = (
			SELECT
			UR.UserResourceID AS id
				, UR.UserResourceID AS userResourceID
				, UR.DealerTenantId AS dealerId
				, UR.UserId AS userId
				, UR.UserEmployeeTypeId AS userEmployeeTypeId
				, UR.UserResourceAddressId AS userResourceAddressId
				, UR.RecruitedById AS recruitedById
				, UR.GPEmployeeId AS gPEmployeeId
				, UR.GPEmployeeId AS companyId
				, UR.RecruitedByDate AS recruitedByDate
				, UR.FullName AS fullName
				, UR.PublicFullName AS publicFullName
				, UR.SSN AS sSN
				, UR.FirstName AS firstName
				, UR.MiddleName AS middleName
				, UR.LastName AS lastName
				, UR.PreferredName AS preferredName
				, UR.CompanyName AS companyName
				, UR.MaritalStatus AS maritalStatus
				, UR.SpouseName AS spouseName
				, UR.UserName AS userName
				, UR.[Password] AS [password]
				, UR.BirthDate AS birthDate
				, UR.HomeTown AS homeTown
				, UR.BirthCity AS birthCity
				, UR.BirthState AS birthState
				, UR.BirthCountry AS birthCountry
				, UR.Sex AS sex
				, UR.ShirtSize AS shirtSize
				, UR.HatSize AS hatSize
				, UR.DLNumber AS dLNumber
				, UR.DLState AS dLState
				, UR.DLCountry AS dLCountry
				, UR.DLExpiresOn AS dLExpiresOn
				, UR.DLExpiration AS dLExpiration
				, UR.Height AS height
				, UR.[Weight] AS [weight]
				, UR.EyeColor AS eyeColor
				, UR.HairColor AS hairColor
				, UR.PhoneHome AS phoneHome
				, UR.PhoneCell AS phoneCell
				, UR.PhoneCellCarrierID AS phoneCellCarrierID
				, UR.PhoneFax AS phoneFax
				, UR.Email AS email
				, UR.CorporateEmail AS corporateEmail
				, UR.TreeLevel AS treeLevel
				, UR.HasVerifiedAddress AS hasVerifiedAddress
				, UR.RightToWorkExpirationDate AS rightToWorkExpirationDate
				, UR.RightToWorkNotes AS rightToWorkNotes
				, UR.RightToWorkStatusID AS rightToWorkStatusID
				, UR.IsLocked AS isLocked
				, UR.IsActive AS isActive
				, UR.IsDeleted AS isDeleted
				, UR.ModifiedDate AS modifiedDate
				, UR.ModifiedById AS modifiedById
				, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](UR.ModifiedById), ''$'') AS modifiedBy
				, UR.CreatedDate AS createdDate
				, UR.CreatedById AS createdById
				, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](UR.CreatedById), ''$'') AS createdBy
		FROM
			[RSU].[UserResources] AS UR WITH(NOLOCK)
		WHERE
				(UR.UserResourceID = @UserResourceId)
		FOR JSON PATH, INCLUDE_NULL_VALUES);

			/** FIX RESULT */
			SET @Result = SUBSTRING(@Result, 2, LEN(@Result) - 2);

			/** RETURN RESULT */
			SELECT @Result AS JsonOutPutMethod;

	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN -1;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceDelete_JSON].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spUserResourceDisableEnableToggle.sql
**		Name: spUserResourceDisableEnableToggle
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: AndrÃ©s Sosa
**		Date: 04/14/2018
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	04/14/2018	AndrÃ©s Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceDisableEnableToggle]
	(
	@UserResourceId INT
	,
	@IsActive BIT
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** SECURITY */
	DECLARE @ContextUserID UNIQUEIDENTIFIER, @DealerId INT;
	SELECT @ContextUserID = UserID, @DealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	/** VALIDATION CHECK */
	IF (NOT EXISTS(SELECT TOP(1)
		1
	FROM [RSU].[UserResources]
	WHERE DealerTenantId = @DealerId AND UserResourceID = @UserResourceId)) BEGIN
		RAISERROR(N''[30050]:SECURITY VIOLATION.  You do not have access to these resources.'', 18, 1);
		RETURN -1;
	END

	/** LOCALS */
	DECLARE @UserID UNIQUEIDENTIFIER;
	SELECT @UserID = UserId
	FROM [RSU].[UserResources]
	WHERE UserResourceID = @UserResourceId;

	BEGIN TRY
		-- ** STATEMENT
		UPDATE [RSU].[UserResources] SET
			IsActive = @IsActive
			, ModifiedDate = SYSDATETIMEOFFSET()
			, ModifiedById = @ContextUserID
		WHERE
			UserResourceID = @UserResourceId;

		UPDATE [ACC].[Users] SET
			IsActive = @IsActive
		WHERE
			UserID = @UserId;

		/** RETURN RESULT */
		DECLARE @Result NVARCHAR(MAX);
		SELECT @Result = (
			SELECT
			UR.UserResourceID AS id
				, UR.UserResourceID AS userResourceID
				, UR.DealerTenantId AS dealerId
				, UR.UserId AS userId
				, UR.UserEmployeeTypeId AS userEmployeeTypeId
				, UR.UserResourceAddressId AS userResourceAddressId
				, UR.RecruitedById AS recruitedById
				, UR.GPEmployeeId AS gPEmployeeId
				, UR.GPEmployeeId AS companyId
				, UR.RecruitedByDate AS recruitedByDate
				, UR.FullName AS fullName
				, UR.PublicFullName AS publicFullName
				, UR.SSN AS sSN
				, UR.FirstName AS firstName
				, UR.MiddleName AS middleName
				, UR.LastName AS lastName
				, UR.PreferredName AS preferredName
				, UR.CompanyName AS companyName
				, UR.MaritalStatus AS maritalStatus
				, UR.SpouseName AS spouseName
				, UR.UserName AS userName
				, UR.[Password] AS [password]
				, UR.BirthDate AS birthDate
				, UR.HomeTown AS homeTown
				, UR.BirthCity AS birthCity
				, UR.BirthState AS birthState
				, UR.BirthCountry AS birthCountry
				, UR.Sex AS sex
				, UR.ShirtSize AS shirtSize
				, UR.HatSize AS hatSize
				, UR.DLNumber AS dLNumber
				, UR.DLState AS dLState
				, UR.DLCountry AS dLCountry
				, UR.DLExpiresOn AS dLExpiresOn
				, UR.DLExpiration AS dLExpiration
				, UR.Height AS height
				, UR.[Weight] AS [weight]
				, UR.EyeColor AS eyeColor
				, UR.HairColor AS hairColor
				, UR.PhoneHome AS phoneHome
				, UR.PhoneCell AS phoneCell
				, UR.PhoneCellCarrierID AS phoneCellCarrierID
				, UR.PhoneFax AS phoneFax
				, UR.Email AS email
				, UR.CorporateEmail AS corporateEmail
				, UR.TreeLevel AS treeLevel
				, UR.HasVerifiedAddress AS hasVerifiedAddress
				, UR.RightToWorkExpirationDate AS rightToWorkExpirationDate
				, UR.RightToWorkNotes AS rightToWorkNotes
				, UR.RightToWorkStatusID AS rightToWorkStatusID
				, UR.IsLocked AS isLocked
				, UR.IsActive AS isActive
				, UR.IsDeleted AS isDeleted
				, UR.ModifiedDate AS modifiedDate
				, UR.ModifiedById AS modifiedById
				, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](UR.ModifiedById), ''$'') AS modifiedBy
				, UR.CreatedDate AS createdDate
				, UR.CreatedById AS createdById
				, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](UR.CreatedById), ''$'') AS createdBy
		FROM
			[RSU].[UserResources] AS UR WITH(NOLOCK)
		WHERE
				(UR.UserResourceID = @UserResourceId)
		FOR JSON PATH, INCLUDE_NULL_VALUES);

			/** FIX RESULT */
			SET @Result = SUBSTRING(@Result, 2, LEN(@Result) - 2);

			/** RETURN RESULT */
			SELECT @Result AS JsonOutPutMethod;

	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN -1;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceDisableEnableToggle].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spAutoACEUtilDropACESPROCS.sql
**		Name: spAutoACEUtilDropACESPROCS
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 02/01/2018
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	02/01/2018	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceFullGetByContextDealer]
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** DECLARATIONS */
	DECLARE @DealerId INT;
	SELECT @DealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	BEGIN TRY
		-- ** STATEMENT
		SELECT
		RU.UserResourceID AS Id
			, RU.*
	FROM
		[RSU].[UserResources] AS RU WITH(NOLOCK)
		INNER JOIN [ACC].[Users] AS ACCU WITH(NOLOCK)
		ON
				(ACCU.UserID = RU.UserId)
			AND (ACCU.IsActive = ''True'' AND ACCU.IsDeleted = ''False'')
		INNER JOIN [RSU].[UserEmployeeTypes] AS UET WITH(NOLOCK)
		ON
				(UET.UserEmployeeTypeID = RU.UserEmployeeTypeId)
	WHERE
			(RU.DealerTenantId = @DealerId)
		AND (RU.IsDeleted = ''False'')
	ORDER BY
			RU.FirstName, RU.LastName;

	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN -1;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceFullGetByContextDealer].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spAutoACEUtilDropACESPROCS.sql
**		Name: spAutoACEUtilDropACESPROCS
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 02/01/2018
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	02/01/2018	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceFullGetByContextDealerJSON]
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** DECLARATIONS */
	DECLARE @DealerId INT;
	SELECT @DealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	BEGIN TRY
		-- ** STATEMENT
		SELECT
		(SELECT
			RU.UserResourceID AS id
				, RU.DealerTenantId AS dealerId
				, RU.UserId AS userId
				, RU.UserEmployeeTypeId AS userEmployeeTypeId
				, UET.UserEmployeeTypeName AS userEmployeeTypeName
				, RU.RecruitedById AS recruitedById
				, RU.GpEmployeeId AS companyId
				, RU.GpEmployeeId AS gpEmployeeId
				, RU.RecruitedByDate AS recruitedOn
				, RU.FullName AS fullName
				, RU.PublicFullName AS publicFullName
				, RU.SSN AS sSN
				, RU.FirstName AS firstName
				, RU.MiddleName AS middleName
				, RU.LastName AS lastName
				, RU.PreferredName AS preferredName
				, RU.CompanyName AS companyName
				, RU.MaritalStatus AS maritalStatus
				, RU.SpouseName AS spouseName
				, RU.Username AS username
				, RU.[Password] AS [password]
				, RU.BirthDate AS birthDate
				, RU.HomeTown AS homeTown
				, RU.BirthCity AS birthCity
				, RU.BirthState AS birthState
				, RU.BirthCountry AS birthCountry
				, RU.Sex AS sex
				, RU.ShirtSize AS shirtSize
				, RU.HatSize AS hatSize
				, RU.DLNumber AS dLNumber
				, RU.DLState AS dLState
				, RU.DLCountry AS dLCountry
				, RU.DLExpiresOn AS dLExpiresOn
				, RU.DLExpiration AS dLExpiration
				, RU.Height AS height
				, RU.[Weight] AS [weight]
				, RU.EyeColor AS eyeColor
				, RU.HairColor AS hairColor
				, RU.PhoneHome AS phoneHome
				, RU.PhoneCell AS phoneCell
				, RU.PhoneFax AS phoneFax
				, RU.Email AS email
				, URA.StreetAddress AS streetAddress
				, URA.City AS city
				, URA.PoliticalStateId AS politicalStateId
				, URA.PostalCode AS postalCode
				, RU.CorporateEmail AS corporateEmail
				, RU.TreeLevel AS treeLevel
				, RU.HasVerifiedAddress AS hasVerifiedAddress
				, RU.RightToWorkExpirationDate AS rightToWorkExpirationDate
				, RU.RightToWorkNotes AS rightToWorkNotes
				, RU.RightToWorkStatusID AS rightToWorkStatusID
				, RU.IsLocked AS isLocked
				, RU.IsActive AS isActive
				, (SELECT
				URS.UserRecruitID AS id
						, URS.UserResourceId AS userResourceId
						, URS.UserTypeId AS userTypeId
						, (SELECT
					UT.UserTypeID AS id
								, UT.UserTypeTeamTypeId AS userTypeTeamTypeId
								, UT.UserTypeGroupId AS userTypeGroupId
								, UTG.UserTypeGroupName AS userTypeGroupName
								, UT.UserTypeName AS userTypeName
								, UT.SecurityLevel AS securityLevel
								, UT.SpawnTypeId AS spawnTypeId
								, UT.RoleLocationId AS roleLocationId
								, UT.ReportingLevel AS reportingLevel
								, UT.IsCommissionable AS isCommissionable
								, UT.IsActive AS isActive
								, UT.IsDeleted AS isDeleted
								, UT.ModifiedDate AS modifiedDate
								, UT.ModifiedById AS modifiedById
								, UT.CreatedDate AS createdDate
								, UT.CreatedById AS createdById
				FROM
					[RSU].[UserTypes] AS UT WITH(NOLOCK)
					INNER JOIN [RSU].[UserTypeGroups] AS UTG WITH(NOLOCK)
					ON
									(UTG.UserTypeGroupID = UT.UserTypeGroupId)
				WHERE
								(UT.UserTypeID = URS.UserTypeId)
				FOR JSON PATH, INCLUDE_NULL_VALUES
						) AS userType
						, URS.ReportsToId AS reportsToId
						, URS.UserRecruitAddressId AS userRecruitAddressId
						, URS.DealerTenantId AS dealerId
						, URS.SeasonId AS seasonId
						, JSON_QUERY(RSU.fxGetSeasonByRecruitIdJSON(URS.UserRecruitID), ''$'') AS season
						, URS.OwnerApprovalId AS ownerApprovalId
						, URS.TeamId AS teamId
						, URS.PayScaleId AS payScaleId
						, URS.SchoolId AS schoolId
						, URS.ShackingUpId AS shackingUpId
						, URS.UserRecruitCohabbitTypeId AS userRecruitCohabbitTypeId
						, URS.AlternatePayScheduleId AS alternatePayScheduleId
						, URS.[Location] AS [location]
						, URS.OwnerApprovalDate AS ownerApprovalDate
						, URS.ManagerApprovalDate AS managerApprovalDate
						, URS.EmergencyName AS emergencyName
						, URS.EmergencyPhone AS emergencyPhone
						, URS.EmergencyRelationship AS emergencyRelationship
						, URS.IsRecruiter AS isRecruiter
						, URS.PreviousSummer AS previousSummer
						, URS.SignatureDate AS signatureDate
						, URS.HireDate AS hireDate
						, URS.GPExemptions AS gPExemptions
						, URS.GPW4Allowances AS gPW4Allowances
						, URS.GPW9Name AS gPW9Name
						, URS.GPW9BusinessName AS gPW9BusinessName
						, URS.GPW9TIN AS gPW9TIN
						, URS.SocialSecCardStatusID AS socialSecCardStatusID
						, URS.DriversLicenseStatusID AS driversLicenseStatusID
						, URS.W4StatusID AS w4StatusID
						, URS.I9StatusID AS i9StatusID
						, URS.W9StatusID AS w9StatusID
						, URS.SocialSecCardNotes AS socialSecCardNotes
						, URS.DriversLicenseNotes AS driversLicenseNotes
						, URS.W4Notes AS w4Notes
						, URS.I9Notes AS i9Notes
						, URS.W9Notes AS w9Notes
						, URS.EIN AS eIN
						, URS.SUTA AS sUTA
						, URS.WorkersComp AS workersComp
						, URS.FedFilingStatus AS fedFilingStatus
						, URS.EICFilingStatus AS eICFilingStatus
						, URS.TaxWitholdingState AS taxWitholdingState
						, URS.StateFilingStatus AS stateFilingStatus
						, URS.GPDependents AS gPDependents
						, URS.CriminalOffense AS criminalOffense
						, URS.Offense AS offense
						, URS.OffenseExplanation AS offenseExplanation
						, URS.Rent AS rent
						, URS.Pet AS pet
						, URS.Utilities AS utilities
						, URS.Fuel AS fuel
						, URS.Furniture AS furniture
						, URS.CellPhoneCredit AS cellPhoneCredit
						, URS.GasCredit AS gasCredit
						, URS.RentExempt AS rentExempt
						, URS.IsServiceTech AS isServiceTech
						, URS.StateId AS stateId
						, URS.CountryId AS countryId
						, URS.StreetAddress AS streetAddress
						, URS.StreetAddress2 AS streetAddress2
						, URS.City AS city
						, URS.PostalCode AS postalCode
						, URS.CBxSocialSecCard AS cBxSocialSecCard
						, URS.CBxDriversLicense AS cBxDriversLicense
						, URS.CBxW4 AS cBxW4
						, URS.CBxI9 AS cBxI9
						, URS.CBxW9 AS cBxW9
						, URS.PersonalMultiple AS personalMultiple
						, URS.IsActive AS isActive
						, URS.IsDeleted AS isDeleted
						, URS.CreatedById AS createdById
						, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](URS.CreatedById), ''$'') AS createdBy
						, URS.CreatedDate AS createdDate
						, URS.ModifiedById AS modifiedById
						, JSON_QUERY([ACC].[fxGetUserInfoByUserIdJSONObject](URS.ModifiedById), ''$'') AS modifiedBy
						, URS.ModifiedDate AS modifiedDate
			FROM
				[RSU].[UserRecruits] AS URS WITH(NOLOCK)
				INNER JOIN [RSU].[Seasons] AS S WITH(NOLOCK)
				ON
							(S.SeasonID = URS.SeasonId)
				INNER JOIN [RSU].[UserTypes] AS UT WITH(NOLOCK)
				ON
							(UT.UserTypeID = URS.UserTypeId)
			WHERE
						(URS.UserResourceId = RU.UserResourceID)
				AND (URS.IsActive = ''True'' AND URS.IsDeleted = ''False'')
			FOR JSON PATH, INCLUDE_NULL_VALUES
				) AS contracts
		FROM
			[RSU].[UserResources] AS RU WITH(NOLOCK)
			INNER JOIN [ACC].[Users] AS ACCU WITH(NOLOCK)
			ON
					(ACCU.UserID = RU.UserId)
				AND (ACCU.IsActive = ''True'' AND ACCU.IsDeleted = ''False'')
			INNER JOIN [RSU].[UserEmployeeTypes] AS UET WITH(NOLOCK)
			ON
					(UET.UserEmployeeTypeID = RU.UserEmployeeTypeId)
			INNER JOIN [RSU].[UserResourceAddresses] AS URA WITH(NOLOCK)
			ON
					(URA.UserResourceAddressID = RU.UserResourceAddressId)
		WHERE
					(RU.DealerTenantId = @DealerId)
			AND ((RU.IsActive = ''True'') AND (RU.IsDeleted = ''False''))
		-- DEBUGGER				AND (RU.GPEmployeeId = ''TIP001'')
		ORDER BY
				RU.FirstName, RU.LastName
		FOR JSON PATH, INCLUDE_NULL_VALUES) AS JsonOutputMethod

	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN -1;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceFullGetByContextDealerJSON].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spAutoACEUtilDropACESPROCS.sql
**		Name: spAutoACEUtilDropACESPROCS
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 02/01/2018
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	02/01/2018	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceFullGetByGPEmployeeId]
	(
	@GPEmployeeID NVARCHAR(25)
	,
	@IgnoreDealerId BIT = ''False''
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** DECLARATIONS */
	DECLARE @DealerId INT = -1;
	IF (@IgnoreDealerId = ''False'') BEGIN
		SELECT @DealerId = DealerTenantId
		FROM [ACC].[fxGetContextUserTable]();
	END;

	PRINT ''|** DEALRE ID : '' + CAST(@DealerId AS VARCHAR(20));

	BEGIN TRY
		-- ** STATEMENT
		SELECT
		RU.UserResourceID AS Id
			, RU.*
	FROM
		[RSU].[UserResources] AS RU WITH(NOLOCK)
		INNER JOIN [RSU].[UserEmployeeTypes] AS UET WITH(NOLOCK)
		ON
				(UET.UserEmployeeTypeID = RU.UserEmployeeTypeId)
	WHERE
			(RU.GPEmployeeId = @GPEmployeeID)
		AND ((@IgnoreDealerId = ''True'') OR (RU.DealerTenantId = @DealerId))
		AND (RU.IsDeleted = ''False'');

	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN -1;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceFullGetByGPEmployeeId].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spAutoACEUtilDropACESPROCS.sql
**		Name: spAutoACEUtilDropACESPROCS
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 04/21/2017
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	04/21/2017	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceFullGetById]
    (
    @UserResourceId INT = NULL
)
AS
BEGIN
    /** SET NO COUNTING */
    SET NOCOUNT ON

    /** DECLARATIONS */
    DECLARE @UserID UNIQUEIDENTIFIER, @UserGuidMasked VARCHAR(50);
    SELECT @UserID = UserID, @UserGuidMasked = UserGuidMasked
    FROM [ACC].[fxGetContextUserTable]();

    BEGIN TRY
		-- ** STATEMENT
		SELECT
        RU.UserResourceID
            , RU.DealerTenantId
            , RU.UserId
            , RU.UserEmployeeTypeId
			, UET.UserEmployeeTypeName
            , RU.UserResourceAddressId
            , RU.RecruitedById
            , RU.GPEmployeeId
            , RU.RecruitedByDate
            , RU.FullName
            , RU.PublicFullName
            , RU.SSN
            , RU.FirstName
            , RU.MiddleName
            , RU.LastName
            , RU.PreferredName
            , RU.CompanyName
            , RU.MaritalStatus
            , RU.SpouseName
            , RU.UserName
            , RU.[Password]
            , RU.BirthDate
            , RU.HomeTown
            , RU.BirthCity
            , RU.BirthState
            , RU.BirthCountry
            , RU.Sex
            , RU.ShirtSize
            , RU.HatSize
            , RU.DLNumber
            , RU.DLState
            , RU.DLCountry
            , RU.DLExpiresOn
            , RU.DLExpiration
            , RU.Height
            , RU.[Weight]
            , RU.EyeColor
            , RU.HairColor
            , RU.PhoneHome
            , RU.PhoneCell
            , RU.PhoneCellCarrierID
            , RU.PhoneFax
            , RU.Email
            , RU.CorporateEmail
            , RU.TreeLevel
            , RU.HasVerifiedAddress
            , RU.RightToWorkExpirationDate
            , RU.RightToWorkNotes
            , RU.RightToWorkStatusID
            , RU.IsLocked
            , RU.IsActive
    FROM
        [RSU].[UserResources] AS RU WITH(NOLOCK)
        INNER JOIN [RSU].[UserEmployeeTypes] AS UET WITH(NOLOCK)
        ON
				(UET.UserEmployeeTypeID = RU.UserEmployeeTypeId)
    WHERE
			(RU.UserResourceID = @UserResourceId)
        AND (RU.IsDeleted = ''False'');

	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN -1;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceFullGetById].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spUserResourceSalesRepSummaryByMfaId.sql
**		Name: spUserResourceSalesRepSummaryByMfaId
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 08/31/2017
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	08/31/2017	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceSalesRepSummaryByMfaId]
	(
	@MasterFileAccountId VARCHAR(50)
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** SECURITY */
	DECLARE @UserID UNIQUEIDENTIFIER, @UserGuidMasked VARCHAR(50), @DealerId INT;
	SELECT @UserID = UserID, @UserGuidMasked = UserGuidMasked, @DealerId = DealerTenantId
	FROM [ACC].[fxGetContextUserTable]();

	BEGIN TRY
		-- ** STATEMENT
		WITH
		MfaRootCTE
		AS
		(
			SELECT
				MFA.*
			FROM
				[ACE].[MasterFileAccounts] AS MFA WITH(NOLOCK)
				INNER JOIN [QAL].[Leads] AS L WITH(NOLOCK)
				ON
					(L.LeadID = MFA.LeadId)
			WHERE
				(MFA.MasterFileAccountID = @MasterFileAccountId)
		)
		--SELECT * FROM MfaRootCTE;
		,
		CmeRootCte
		AS
		(
			SELECT TOP 1
				--CMA.MasAccountCommissionID
				CMA.UserResourceId AS userResourceID
				, URR.UserRecruitID AS userRecruitId
				, UR.GPEmployeeId AS gpEmployeeId
				, UR.FullName AS fullName
				, UR.PhoneCell AS phoneMobile
                --, CMA.MasAccountCommissionTypeId
                --, CMA.MasterFileId
                --, CMA.MasterFileAccountId
                --, CMA.LeadId
                --, CMA.MasAccountId
                , CMA.SeasonId AS seasonId
				, S.SeasonName AS seasonName
			--, CMA.Position
			--, CMA.Percentage
			FROM
				[CME].[MasAccountCommissions] AS CMA WITH(NOLOCK)
				INNER JOIN [RSU].[UserResources] AS UR WITH(NOLOCK)
				ON
					(UR.UserResourceID = CMA.UserResourceId)
				INNER JOIN [RSU].[UserRecruits] AS URR WITH(NOLOCK)
				ON
					(URR.UserResourceId = CMA.UserResourceId)
					AND (URR.SeasonId = CMA.SeasonId)
				INNER JOIN [RSU].[Seasons] AS S WITH(NOLOCK)
				ON
					(S.SeasonID = CMA.SeasonId)
			WHERE
				(CMA.MasterFileAccountId = @MasterFileAccountId)
				AND (CMA.Position = 1)
				AND (CMA.IsDeleted = ''False'')
		)
	SELECT
		(SELECT
			RC.*
				, (SELECT
				URR.UserRecruitID AS id
					, URR.UserTypeId AS userTypeId
					, UT.UserTypeGroupId AS userTypeGroupId
					, URR.SeasonId AS seasonId
				, URR.DealerTenantId AS dealerId
					, S.SeasonName AS seasonName
			FROM
				[RSU].[UserRecruits] AS URR WITH(NOLOCK)
				INNER JOIN [RSU].[Seasons] AS S WITH(NOLOCK)
				ON
						(S.SeasonID = URR.SeasonId)
					AND (URR.UserResourceId = RC.userResourceID)
				INNER JOIN [RSU].[UserTypes] AS UT WITH(NOLOCK)
				ON
						(UT.UserTypeID = URR.UserTypeId)
					AND (UT.UserTypeGroupId = ''SALESREPGRP'')
			FOR JSON PATH
				) AS contracts
		FROM CmeRootCte AS RC WITH(NOLOCK)
		FOR JSON PATH) AS JsonOutPutMethod
			;
	END TRY
	BEGIN CATCH
		EXEC GEN.spExceptionsThrown;
		RETURN;
	END CATCH
END';
    PRINT 'Deployed [RSU].[spUserResourceSalesRepSummaryByMfaId].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spAutoGenUtilDropGenSPROCS.sql
**		Name: spAutoGenUtilDropGenSPROCS
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 11/15/2016
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	11/15/2016	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceSearch]
	(
	@GpEmployeeId NVARCHAR(25)
	,
	@UserTypeGroupId VARCHAR(20)
	,
	@DealerId INT = 2000
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** DECLARATIONS */
	DECLARE @UserResourceID INT = (SELECT TOP(1)
		UserResourceID
	FROM [RSU].[UserResources]
	WHERE (GPEmployeeId = @GpEmployeeId) AND (DealerTenantId = @DealerId) AND (IsDeleted = ''False'')
	ORDER BY GPEmployeeId)
		, @UserGUID NVARCHAR(MAX);

	/** CHECK Dealer Scope */
	IF (NOT EXISTS(SELECT TOP(1)
		1
	FROM [UTL].[fxValidateRequestByDealerId](@DealerId))) BEGIN
		--** Check that there is a user
		SELECT @UserGUID = UserGuidIDMasked
		FROM [GEN].fxGetUserInfo();

		RAISERROR (''[50200]:Invalid DealerId on UserId "%s" request on SPROC "%s".''
           , 18 -- Severity,
           , 1 -- State,
           , @UserGUID
		   , N''RSU.spUserResourceSearch'');

		RETURN -1;
	END

	-- ** Check for Sales
	SELECT
		(SELECT TOP(1)
			RU.UserResourceID
			, RU.UserId AS userId
			, RU.GPEmployeeId AS gpEmployeeId
			, RU.FullName AS fullName
			, RU.PhoneCell AS phoneMobile
			, ISNULL(RR.UserRecruitID, 0) AS userRecruitId
			, ISNULL(RR.SeasonId, 0) AS seasonId
			, S.SeasonName
			, (SELECT DISTINCT
				SC.SeasonID AS id
				, SC.SeasonID AS seasonID
				, UTC.UserTypeGroupId
				, SC.PreSeasonID AS preSeasonID
				, SC.DealerTenantId AS dealerId
				, SC.SeasonName AS seasonName
				, SC.StartDate AS startDate
				, SC.EndDate AS endDate
				, SC.ShowInHiringManager AS showInHiringManager
				, SC.IsCurrent AS isCurrent
				, SC.IsVisibleToRecruits AS isVisibleToRecruits
				, SC.IsInsideSales AS isInsideSales
				, SC.IsPreseason AS isPreseason
				, SC.IsSummer AS isSummer
				, SC.IsExtended AS isExtended
				, SC.IsYearRound AS isYearRound
				, SC.IsContractor AS isContractor
				, SC.IsDealer AS isDealer
				, SC.ExcellentCreditScoreThreshold AS excellentCreditScoreThreshold
				, SC.PassCreditScoreThreshold AS passCreditScoreThreshold
				, SC.SubCreditScoreThreshold AS subCreditScoreThreshold
				, URC.IsActive AS isActive
				, URC.IsDeleted AS isDeleted
				, SC.ModifiedDate AS modifiedDate
				, SC.ModifiedById AS modifiedById
				, SC.CreatedDate AS createdDate
				, SC.CreatedById AS createdById
			FROM
				[RSU].[UserRecruits] AS URC WITH(NOLOCK)
				INNER JOIN [RSU].[UserTypes] AS UTC WITH (NOLOCK)
				ON
						(URC.UserResourceId = RU.UserResourceID)
					AND (UTC.UserTypeID = URC.UserTypeId)
					AND (URC.IsDeleted = ''False'')
					AND (@UserTypeGroupId IS NULL OR UTC.UserTypeGroupId = @UserTypeGroupId)
				INNER JOIN [RSU].[Seasons] AS SC WITH(NOLOCK)
				ON
						(SC.SeasonID = URC.SeasonId)
			--WHERE (S.SeasonID = RR.SeasonId)
			FOR JSON PATH) AS [contracts]
		FROM
			[RSU].[UserResources] AS RU WITH (NOLOCK)
			INNER JOIN [ACC].[Users] AS ACCU WITH(NOLOCK)
			ON
				(ACCU.UserID = RU.UserId)
				AND (ACCU.IsActive = ''True'' AND ACCU.IsDeleted = ''False'')
			INNER JOIN [RSU].[UserRecruits] AS RR WITH (NOLOCK)
			ON
				(RR.UserResourceId = RU.UserResourceID)
				AND (RU.IsActive = ''True'' AND RU.IsDeleted = ''False'')
				AND (RR.IsActive = ''True'' AND RR.IsDeleted = ''False'')
				AND (RU.DealerTenantId = @DealerId)
				AND (RU.UserResourceID = @UserResourceID)
			INNER JOIN [RSU].[UserTypes] AS UT WITH (NOLOCK)
			ON
				(UT.UserTypeID = RR.UserTypeId)
				AND (@UserTypeGroupId IS NULL OR UT.UserTypeGroupId = @UserTypeGroupId)
			LEFT OUTER JOIN [RSU].[Seasons] AS S WITH (NOLOCK)
			ON
				(S.SeasonID = RR.SeasonId)
		FOR JSON PATH) AS [JsonOutPutMethod];
END';
    PRINT 'Deployed [RSU].[spUserResourceSearch].';

    EXEC sys.sp_executesql N'/******************************************************************************
**		File: spAutoACEUtilDropACESPROCS.sql
**		Name: spAutoACEUtilDropACESPROCS
**		Desc:
**
**		This template can be customized:
**
**		Return values:
**
**		Called by:
**
**		Parameters:
**		Input							Output
**     ----------						-----------
**
**		Auth: Andres Sosa
**		Date: 03/20/2017
*******************************************************************************
**	Change History
*******************************************************************************
**	Date:		Author:			Description:
**	-----------	---------------	-----------------------------------------------
**	03/20/2017	Andres Sosa		Created By
**
*******************************************************************************/
CREATE OR ALTER PROCEDURE [RSU].[spUserResourceSearchFull]
	(
	@DealerId INT
	,
	@PhoneNumber VARCHAR(20) = NULL
	,
	@FirstName NVARCHAR(50) = NULL
	,
	@LastName NVARCHAR(50) = NULL
	,
	@Email NVARCHAR(100) = NULL
	,
	@Street NVARCHAR(50) = NULL
	,
	@UserResourceId INT = NULL
)
AS
BEGIN
	/** SET NO COUNTING */
	SET NOCOUNT ON

	/** DECLARATIONS */
	DECLARE @UserID UNIQUEIDENTIFIER = CAST(CONTEXT_INFO() AS UNIQUEIDENTIFIER)
		, @UserGuidMasked VARCHAR(50);
	SET @UserGuidMasked = (SELECT ''XXXXXXX-XXXX-XXXX-XXXX-'' + RIGHT(CAST(@UserID AS VARCHAR(50)), 12))

	/** BUILD QUERY */
	SELECT
		RSU.*
	FROM
		[RSU].[vwUserResourceFullSearchDataSet] AS RSU WITH(NOLOCK)
		LEFT OUTER JOIN [ACC].[Users] AS U WITH(NOLOCK)
		ON
			(U.UserID = RSU.UserId)
		LEFT OUTER JOIN [RSU].[UserResourceAddresses] AS URA WITH(NOLOCK)
		ON
			(URA.UserResourceAddressID = RSU.UserResourceAddressId)
	WHERE
		(RSU.DealerTenantId = @DealerId)
		AND ((@PhoneNumber IS NULL OR [UTL].[fxRemovePhoneDecorations](RSU.PhoneHome) = [UTL].[fxRemovePhoneDecorations](@PhoneNumber))
		OR (@PhoneNumber IS NULL OR [UTL].[fxRemovePhoneDecorations](RSU.PhoneCell) = [UTL].[fxRemovePhoneDecorations](@PhoneNumber))
		OR (@PhoneNumber IS NULL OR [UTL].[fxRemovePhoneDecorations](U.PhoneNumber) = [UTL].[fxRemovePhoneDecorations](@PhoneNumber)))
		AND (@FirstName IS NULL OR RSU.FirstName LIKE @FirstName + ''%'')
		AND (@LastName IS NULL OR RSU.LastName LIKE @LastName + ''%'')
		AND (@Email IS NULL OR RSU.Email LIKE @Email + ''%'')
		AND (@Street IS NULL OR URA.StreetAddress LIKE @Street +''%'')
		AND (@UserResourceId IS NULL OR RSU.Id = @UserResourceId)
		AND (/*U.IsActive = ''True'' AND */U.IsDeleted = ''False'')
;
END';
    PRINT 'Deployed [RSU].[spUserResourceSearchFull].';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'16 RSU/UTL modules read DealerTenantId instead of DealerId', 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
