/*******************************************************************************
 * Lists views, functions, procedures and triggers that no longer compile, for
 * example because they read a column that was renamed or dropped.
 * Each module is refreshed inside a transaction that is always rolled back, so
 * nothing changes. Run it before Deploy_20261216_ColumnOrder.ps1: the table
 * rebuild recreates triggers and schema-bound modules, and a broken one stops it.
 ******************************************************************************/
SET NOCOUNT ON;
SET XACT_ABORT OFF;
DECLARE @Broken TABLE (ObjectName nvarchar(300), TypeDesc nvarchar(60), Error nvarchar(2000));
DECLARE @Id int, @Name nvarchar(300), @Type nvarchar(60);
DECLARE m CURSOR LOCAL STATIC FOR
    SELECT o.object_id, QUOTENAME(SCHEMA_NAME(o.schema_id)) + N'.' + QUOTENAME(o.name), o.type_desc
    FROM sys.objects o JOIN sys.sql_modules sm ON sm.object_id = o.object_id
    WHERE o.is_ms_shipped = 0 AND o.type IN ('V', 'P', 'FN', 'IF', 'TF', 'TR');
OPEN m;
FETCH NEXT FROM m INTO @Id, @Name, @Type;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC sys.sp_refreshsqlmodule @name = @Name;
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @Broken VALUES (@Name, @Type, ERROR_MESSAGE());
    END CATCH;
    FETCH NEXT FROM m INTO @Id, @Name, @Type;
END;
CLOSE m; DEALLOCATE m;
-- A function used by a computed column cannot be refreshed; that is not a problem.
SELECT ObjectName, TypeDesc, Error FROM @Broken
WHERE Error NOT LIKE N'Cannot ALTER %because it is being referenced by object%'
ORDER BY TypeDesc, ObjectName;
