/*
Migration: 20261211_1500_SeedMAC_TaxRatesAllUtahCities
Author: Andres Sosa
Date: 2026-12-11
Description: Adds the rest of Utah to the Solasta Lighting tenant's MAC.TaxRates. The pricing
             catalog (20261117_0330) seeded only Salt Lake and Utah counties plus Park City, so
             a quote anywhere else (North Ogden, Logan, St. George, ...) fell back to the default
             rate, and LeadFacade could not tell a lead's state from its city.
             Adds 240 rows from the Utah State Tax Commission's combined rate chart in effect
             October 1, 2026 (files.tax.utah.gov/tax/salestax/rate/26q4combined.xlsx): every
             city, town and township in the other 27 counties, and each county's unincorporated
             area as "<County> County (unincorporated)". Special districts (MIDA, inland port,
             convention/fairpark, HTRZ, ULA, transit districts) are left out, like before.
             Names follow how people write the address, not the chart: Brigham City, Tooele,
             Morgan, Duchesne, Emery, Beaver, St. George, Heber City, Washington, Rocky Ridge,
             Mount Pleasant. Existing rows are never changed and Spanish Fork stays the default.
             Utah changes rates quarterly; update them with a new migration.
Dependencies:
  20261117_0330_CreateMAC_PricingCatalog
Rollback:
  DELETE FROM [MAC].[TaxRates]
  WHERE [StateCode] = 'UT' AND [EffectiveDate] = '2026-10-01'
    AND LEFT([LocationCode], 2) NOT IN ('18', '25') AND [LocationCode] <> '22-030';
  DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261211_1500_SeedMAC_TaxRatesAllUtahCities';
Expected impact: Up to 240 new MAC.TaxRates rows for the Solasta Lighting tenant; no schema change.
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261211_1500_SeedMAC_TaxRatesAllUtahCities';
    DECLARE @StartedAt DATETIME2 = SYSUTCDATETIME();
    DECLARE @SolastaProxy VARCHAR(100) = 'SOLA:3176D:198205F5-C1E1-4D80-8BFB-C7C6688BFDB6';
    DECLARE @Added INT = 0;

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'MAC.TaxRates', N'U') IS NULL
        THROW 50001, 'This migration requires MAC.TaxRates (20261117_0330_CreateMAC_PricingCatalog).', 1;

    DECLARE @TenantId INT = (SELECT [DealerTenantID] FROM [ACC].[DealerTenants] WHERE [Proxy] = @SolastaProxy);
    IF @TenantId IS NULL
        PRINT 'Solasta Lighting tenant not found; skipping the tax rate seed.';
    ELSE
    BEGIN
        INSERT INTO [MAC].[TaxRates] ([DealerTenantId], [City], [County], [StateCode], [LocationCode], [Rate], [EffectiveDate], [IsDefault])
        SELECT @TenantId, s.[City], s.[County], 'UT', s.[LocationCode], s.[Rate], '2026-10-01', 0
        FROM (VALUES
            (N'Beaver County (unincorporated)', N'Beaver', '01-000', 0.063500),
            (N'Beaver', N'Beaver', '01-002', 0.073500),
            (N'Milford', N'Beaver', '01-008', 0.063500),
            (N'Minersville', N'Beaver', '01-009', 0.063500),
            (N'Box Elder County (unincorporated)', N'Box Elder', '02-000', 0.066500),
            (N'Bear River', N'Box Elder', '02-004', 0.066500),
            (N'Brigham City', N'Box Elder', '02-017', 0.069500),
            (N'Corinne', N'Box Elder', '02-025', 0.066500),
            (N'Deweyville', N'Box Elder', '02-032', 0.066500),
            (N'Elwood', N'Box Elder', '02-035', 0.066500),
            (N'Fielding', N'Box Elder', '02-041', 0.066500),
            (N'Garland', N'Box Elder', '02-044', 0.066500),
            (N'Honeyville', N'Box Elder', '02-054', 0.066500),
            (N'Howell', N'Box Elder', '02-057', 0.066500),
            (N'Mantua', N'Box Elder', '02-069', 0.069500),
            (N'Perry', N'Box Elder', '02-086', 0.069500),
            (N'Plymouth', N'Box Elder', '02-090', 0.066500),
            (N'Portage', N'Box Elder', '02-092', 0.066500),
            (N'Snowville', N'Box Elder', '02-100', 0.076500),
            (N'Tremonton', N'Box Elder', '02-113', 0.066500),
            (N'Willard', N'Box Elder', '02-120', 0.069500),
            (N'Cache County (unincorporated)', N'Cache', '03-000', 0.070000),
            (N'Amalga', N'Cache', '03-001', 0.070000),
            (N'Clarkston', N'Cache', '03-014', 0.070000),
            (N'Cornish', N'Cache', '03-017', 0.070000),
            (N'Hyde Park', N'Cache', '03-032', 0.072500),
            (N'Hyrum', N'Cache', '03-033', 0.073000),
            (N'Lewiston', N'Cache', '03-036', 0.072500),
            (N'Logan', N'Cache', '03-038', 0.073000),
            (N'Mendon', N'Cache', '03-041', 0.070000),
            (N'Millville', N'Cache', '03-044', 0.072500),
            (N'Newton', N'Cache', '03-047', 0.070000),
            (N'North Logan', N'Cache', '03-049', 0.073000),
            (N'Paradise', N'Cache', '03-053', 0.070000),
            (N'Providence', N'Cache', '03-056', 0.073000),
            (N'Richmond', N'Cache', '03-059', 0.073000),
            (N'River Heights', N'Cache', '03-060', 0.073000),
            (N'Smithfield', N'Cache', '03-062', 0.073000),
            (N'Wellsville', N'Cache', '03-076', 0.070000),
            (N'Trenton', N'Cache', '03-081', 0.070000),
            (N'Nibley', N'Cache', '03-098', 0.073000),
            (N'Carbon County (unincorporated)', N'Carbon', '04-000', 0.063500),
            (N'Helper', N'Carbon', '04-016', 0.064500),
            (N'Price', N'Carbon', '04-035', 0.067500),
            (N'Scofield', N'Carbon', '04-040', 0.063500),
            (N'Wellington', N'Carbon', '04-053', 0.066500),
            (N'East Carbon', N'Carbon', '04-058', 0.063500),
            (N'Daggett County (unincorporated)', N'Daggett', '05-000', 0.076500),
            (N'Dutch John', N'Daggett', '05-002', 0.087500),
            (N'Manila', N'Daggett', '05-006', 0.076500),
            (N'Davis County (unincorporated)', N'Davis', '06-000', 0.071500),
            (N'Bountiful', N'Davis', '06-004', 0.072500),
            (N'Centerville', N'Davis', '06-006', 0.072500),
            (N'Clearfield', N'Davis', '06-008', 0.072500),
            (N'Fruit Heights', N'Davis', '06-010', 0.071500),
            (N'Farmington', N'Davis', '06-017', 0.072500),
            (N'Kaysville', N'Davis', '06-026', 0.072500),
            (N'Layton', N'Davis', '06-030', 0.072500),
            (N'North Salt Lake', N'Davis', '06-035', 0.072500),
            (N'South Weber', N'Davis', '06-045', 0.072500),
            (N'Sunset', N'Davis', '06-048', 0.071500),
            (N'Syracuse', N'Davis', '06-049', 0.072500),
            (N'West Point', N'Davis', '06-056', 0.071500),
            (N'Woods Cross', N'Davis', '06-057', 0.072500),
            (N'Clinton', N'Davis', '06-059', 0.072500),
            (N'West Bountiful', N'Davis', '06-061', 0.072500),
            (N'Duchesne County (unincorporated)', N'Duchesne', '07-000', 0.063500),
            (N'Altamont', N'Duchesne', '07-001', 0.063500),
            (N'Duchesne', N'Duchesne', '07-008', 0.064500),
            (N'Myton', N'Duchesne', '07-017', 0.063500),
            (N'Roosevelt', N'Duchesne', '07-019', 0.067500),
            (N'Tabiona', N'Duchesne', '07-020', 0.063500),
            (N'Emery County (unincorporated)', N'Emery', '08-000', 0.063500),
            (N'Castle Dale', N'Emery', '08-001', 0.063500),
            (N'Clawson', N'Emery', '08-003', 0.063500),
            (N'Cleveland', N'Emery', '08-004', 0.063500),
            (N'Elmo', N'Emery', '08-007', 0.063500),
            (N'Emery', N'Emery', '08-008', 0.063500),
            (N'Ferron', N'Emery', '08-009', 0.063500),
            (N'Green River', N'Emery', '08-011', 0.082500),
            (N'Huntington', N'Emery', '08-012', 0.063500),
            (N'Orangeville', N'Emery', '08-016', 0.063500),
            (N'Garfield County (unincorporated)', N'Garfield', '09-000', 0.073500),
            (N'Antimony', N'Garfield', '09-001', 0.073500),
            (N'Boulder', N'Garfield', '09-002', 0.083500),
            (N'Bryce Canyon', N'Garfield', '09-003', 0.085500),
            (N'Cannonville', N'Garfield', '09-004', 0.073500),
            (N'Escalante', N'Garfield', '09-005', 0.084500),
            (N'Hatch', N'Garfield', '09-006', 0.084500),
            (N'Henrieville', N'Garfield', '09-008', 0.073500),
            (N'Panguitch', N'Garfield', '09-011', 0.083500),
            (N'Tropic', N'Garfield', '09-015', 0.083500),
            (N'Grand County (unincorporated)', N'Grand', '10-000', 0.073500),
            (N'Castle Valley', N'Grand', '10-005', 0.073500),
            (N'Moab', N'Grand', '10-011', 0.093500),
            (N'Iron County (unincorporated)', N'Iron', '11-000', 0.066500),
            (N'Cedar City', N'Iron', '11-003', 0.067500),
            (N'Enoch', N'Iron', '11-005', 0.066500),
            (N'Kanarraville', N'Iron', '11-012', 0.066500),
            (N'Paragonah', N'Iron', '11-018', 0.066500),
            (N'Parowan', N'Iron', '11-019', 0.067500),
            (N'Brian Head', N'Iron', '11-028', 0.086500),
            (N'Juab County (unincorporated)', N'Juab', '12-000', 0.066500),
            (N'Eureka', N'Juab', '12-009', 0.069500),
            (N'Levan', N'Juab', '12-019', 0.066500),
            (N'Mona', N'Juab', '12-024', 0.070500),
            (N'Nephi', N'Juab', '12-026', 0.070500),
            (N'Rocky Ridge', N'Juab', '12-030', 0.066500),
            (N'Santaquin South', N'Juab', '12-050', 0.067500),
            (N'Kane County (unincorporated)', N'Kane', '13-000', 0.073500),
            (N'Alton', N'Kane', '13-001', 0.073500),
            (N'Glendale', N'Kane', '13-002', 0.073500),
            (N'Kanab', N'Kane', '13-004', 0.084500),
            (N'Orderville', N'Kane', '13-007', 0.083500),
            (N'Big Water', N'Kane', '13-010', 0.084500),
            (N'Millard County (unincorporated)', N'Millard', '14-000', 0.063500),
            (N'Delta', N'Millard', '14-010', 0.066500),
            (N'Fillmore', N'Millard', '14-014', 0.067500),
            (N'Hinckley', N'Millard', '14-023', 0.063500),
            (N'Holden', N'Millard', '14-024', 0.063500),
            (N'Kanosh', N'Millard', '14-026', 0.063500),
            (N'Leamington', N'Millard', '14-028', 0.063500),
            (N'Lynndyl', N'Millard', '14-030', 0.063500),
            (N'Meadow', N'Millard', '14-034', 0.063500),
            (N'Oak City', N'Millard', '14-037', 0.063500),
            (N'Scipio', N'Millard', '14-040', 0.066500),
            (N'Morgan County (unincorporated)', N'Morgan', '15-000', 0.067000),
            (N'Morgan', N'Morgan', '15-007', 0.069500),
            (N'Piute County (unincorporated)', N'Piute', '16-000', 0.063500),
            (N'Circleville', N'Piute', '16-003', 0.063500),
            (N'Junction', N'Piute', '16-005', 0.063500),
            (N'Kingston', N'Piute', '16-006', 0.063500),
            (N'Marysvale', N'Piute', '16-007', 0.063500),
            (N'Rich County (unincorporated)', N'Rich', '17-000', 0.066500),
            (N'Garden City', N'Rich', '17-001', 0.082500),
            (N'Laketown', N'Rich', '17-002', 0.066500),
            (N'Randolph', N'Rich', '17-005', 0.066500),
            (N'Woodruff', N'Rich', '17-010', 0.066500),
            (N'San Juan County (unincorporated)', N'San Juan', '19-000', 0.063500),
            (N'Blanding', N'San Juan', '19-002', 0.067500),
            (N'Bluff', N'San Juan', '19-004', 0.074500),
            (N'Monticello', N'San Juan', '19-009', 0.066500),
            (N'Sanpete County (unincorporated)', N'Sanpete', '20-000', 0.063500),
            (N'Centerfield', N'Sanpete', '20-004', 0.064500),
            (N'Ephraim', N'Sanpete', '20-008', 0.067500),
            (N'Fairview', N'Sanpete', '20-009', 0.067500),
            (N'Fayette', N'Sanpete', '20-010', 0.063500),
            (N'Fountain Green', N'Sanpete', '20-011', 0.063500),
            (N'Gunnison', N'Sanpete', '20-014', 0.067500),
            (N'Manti', N'Sanpete', '20-020', 0.066500),
            (N'Mayfield', N'Sanpete', '20-021', 0.064500),
            (N'Moroni', N'Sanpete', '20-023', 0.063500),
            (N'Mount Pleasant', N'Sanpete', '20-024', 0.067500),
            (N'Spring City', N'Sanpete', '20-031', 0.063500),
            (N'Sterling', N'Sanpete', '20-032', 0.066500),
            (N'Wales', N'Sanpete', '20-033', 0.063500),
            (N'Sevier County (unincorporated)', N'Sevier', '21-000', 0.066500),
            (N'Annabella', N'Sevier', '21-001', 0.066500),
            (N'Aurora', N'Sevier', '21-002', 0.067500),
            (N'Central Valley', N'Sevier', '21-007', 0.066500),
            (N'Elsinore', N'Sevier', '21-014', 0.066500),
            (N'Glenwood', N'Sevier', '21-018', 0.066500),
            (N'Joseph', N'Sevier', '21-025', 0.066500),
            (N'Koosharem', N'Sevier', '21-029', 0.069500),
            (N'Monroe', N'Sevier', '21-031', 0.069500),
            (N'Redmond', N'Sevier', '21-033', 0.067500),
            (N'Richfield', N'Sevier', '21-034', 0.070500),
            (N'Salina', N'Sevier', '21-035', 0.070500),
            (N'Sigurd', N'Sevier', '21-038', 0.069500),
            (N'Summit County (unincorporated)', N'Summit', '22-000', 0.087500),
            (N'Coalville', N'Summit', '22-006', 0.076500),
            (N'Francis', N'Summit', '22-013', 0.076500),
            (N'Henefer', N'Summit', '22-017', 0.076500),
            (N'Kamas', N'Summit', '22-022', 0.076500),
            (N'Oakley', N'Summit', '22-029', 0.076500),
            (N'Tooele County (unincorporated)', N'Tooele', '23-000', 0.066000),
            (N'Erda', N'Tooele', '23-018', 0.069000),
            (N'Erda City West', N'Tooele', '23-020', 0.066000),
            (N'Grantsville', N'Tooele', '23-023', 0.070000),
            (N'Lake Point', N'Tooele', '23-031', 0.069000),
            (N'Stockton', N'Tooele', '23-046', 0.076000),
            (N'Tooele', N'Tooele', '23-048', 0.070000),
            (N'Vernon', N'Tooele', '23-050', 0.066000),
            (N'Wendover', N'Tooele', '23-052', 0.066000),
            (N'Rush Valley', N'Tooele', '23-056', 0.066000),
            (N'Lincoln', N'Tooele', '23-065', 0.069000),
            (N'Stansbury Park', N'Tooele', '23-066', 0.069000),
            (N'Uintah County (unincorporated)', N'Uintah', '24-000', 0.064500),
            (N'Naples', N'Uintah', '24-014', 0.069500),
            (N'Vernal', N'Uintah', '24-024', 0.069500),
            (N'Ballard', N'Uintah', '24-028', 0.064500),
            (N'Wasatch County (unincorporated)', N'Wasatch', '26-000', 0.072500),
            (N'Charleston', N'Wasatch', '26-003', 0.072500),
            (N'Daniel', N'Wasatch', '26-005', 0.072500),
            (N'Heber City', N'Wasatch', '26-008', 0.075500),
            (N'Independence', N'Wasatch', '26-009', 0.083500),
            (N'Interlaken', N'Wasatch', '26-010', 0.072500),
            (N'Midway', N'Wasatch', '26-011', 0.086500),
            (N'Park City East', N'Wasatch', '26-013', 0.091500),
            (N'Wallsburg', N'Wasatch', '26-014', 0.072500),
            (N'Hideout', N'Wasatch', '26-020', 0.072500),
            (N'Washington County (unincorporated)', N'Washington', '27-000', 0.064500),
            (N'Apple Valley', N'Washington', '27-002', 0.064500),
            (N'Enterprise', N'Washington', '27-005', 0.064500),
            (N'Hurricane', N'Washington', '27-008', 0.070800),
            (N'Ivins', N'Washington', '27-010', 0.067500),
            (N'La Verkin', N'Washington', '27-011', 0.070800),
            (N'Leeds', N'Washington', '27-012', 0.067800),
            (N'New Harmony', N'Washington', '27-015', 0.064500),
            (N'Rockville', N'Washington', '27-019', 0.067800),
            (N'St. George', N'Washington', '27-020', 0.067500),
            (N'Santa Clara', N'Washington', '27-021', 0.067500),
            (N'Springdale', N'Washington', '27-023', 0.083800),
            (N'Toquerville', N'Washington', '27-024', 0.070800),
            (N'Virgin', N'Washington', '27-026', 0.077800),
            (N'Washington', N'Washington', '27-027', 0.070800),
            (N'Hildale', N'Washington', '27-035', 0.067800),
            (N'Wayne County (unincorporated)', N'Wayne', '28-000', 0.076500),
            (N'Bicknell', N'Wayne', '28-001', 0.079500),
            (N'Hanksville', N'Wayne', '28-005', 0.090500),
            (N'Loa', N'Wayne', '28-007', 0.079500),
            (N'Lyman', N'Wayne', '28-008', 0.076500),
            (N'Torrey', N'Wayne', '28-010', 0.090500),
            (N'Weber County (unincorporated)', N'Weber', '29-000', 0.074500),
            (N'Farr West', N'Weber', '29-012', 0.074500),
            (N'Harrisville', N'Weber', '29-016', 0.074500),
            (N'Hooper', N'Weber', '29-018', 0.074500),
            (N'Huntsville', N'Weber', '29-019', 0.084500),
            (N'Marriott-Slaterville', N'Weber', '29-022', 0.074500),
            (N'North Ogden', N'Weber', '29-026', 0.074500),
            (N'Ogden', N'Weber', '29-027', 0.074500),
            (N'Ogden Valley', N'Weber', '29-028', 0.074500),
            (N'Plain City', N'Weber', '29-030', 0.074500),
            (N'Pleasant View', N'Weber', '29-031', 0.074500),
            (N'Riverdale', N'Weber', '29-036', 0.076500),
            (N'Roy', N'Weber', '29-037', 0.074500),
            (N'South Ogden', N'Weber', '29-040', 0.074500),
            (N'Uintah', N'Weber', '29-043', 0.074500),
            (N'Washington Terrace', N'Weber', '29-049', 0.074500),
            (N'West Haven', N'Weber', '29-051', 0.074500)
        ) AS s ([City], [County], [LocationCode], [Rate])
        WHERE NOT EXISTS (SELECT 1 FROM [MAC].[TaxRates] t
                          WHERE t.[DealerTenantId] = @TenantId AND t.[StateCode] = 'UT' AND t.[City] = s.[City]);
        SET @Added = @@ROWCOUNT;
        PRINT CONCAT('Added ', @Added, ' Utah tax rates.');
    END;

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [ExecutionTimeMs], [Success])
    VALUES (@MigrationName, N'Seed MAC.TaxRates for every Utah city outside Salt Lake and Utah counties (October 1, 2026 chart)',
            DATEDIFF(MILLISECOND, @StartedAt, SYSUTCDATETIME()), 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
