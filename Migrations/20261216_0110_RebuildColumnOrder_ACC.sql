/*
Migration: 20261216_0110_RebuildColumnOrder_ACC
Author: Claude (for Andres Sosa)
Date: 2026-12-16
Description: Rebuilds every [ACC] table whose columns do not follow DATABASE_CONSTITUTION.md Article V Section 4,
             with [GEN].[spTableRebuildColumnOrder]: PK, Proxy, PartKey, FKs, data (RowVersion last), then
             IsActive, IsDeleted, ModifiedDate, ModifiedById, CreatedDate, CreatedById, DEX_ROW_TS and DEX_ROW
             (bigint identity, only when the table has no other identity). Missing audit columns are added with
             the usual defaults; int/bigint CreatedById/ModifiedById become uniqueidentifier with every old value
             set to the system user E6872B58-52B2-415C-A32B-45805F95A70A; an int DEX_ROW becomes bigint.
             Rows, identity values, constraints, indexes, FKs, triggers, permissions and extended properties are
             kept with their names; rowversion values are renewed. Tables already in order are left alone, and
             the list of tables is read from the database when it runs, so live drift is covered.
             Every table it rebuilds is locked (TABLOCKX) until the migration commits. Take a backup first.
Dependencies: 20261216_0100_CreateGEN_spTableRebuildColumnOrder
Rollback: restore the backup taken before the run (the old column order is not kept anywhere else).
Expected impact: column order and audit columns of the [ACC] tables change; no data values change except the
             converted audit ids. Run the AGC (--profile solasta) afterwards.
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261216_0110_RebuildColumnOrder_ACC';
    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'[GEN].[spTableRebuildColumnOrder]', N'P') IS NULL
        THROW 50001, 'GEN.spTableRebuildColumnOrder is missing. Apply 20261216_0100_CreateGEN_spTableRebuildColumnOrder first.', 1;

    DECLARE @Table sysname, @Needs bit, @Rebuilt int = 0;
    DECLARE tables CURSOR LOCAL STATIC FOR
        SELECT [name] FROM sys.tables WHERE [schema_id] = SCHEMA_ID(N'ACC') AND [is_ms_shipped] = 0 ORDER BY [name];
    OPEN tables;
    FETCH NEXT FROM tables INTO @Table;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @Needs = NULL;
        EXEC [GEN].[spTableRebuildColumnOrder] @SchemaName = N'ACC', @TableName = @Table, @Execute = 1, @NeedsRebuild = @Needs OUTPUT;
        IF @Needs = 1 SET @Rebuilt += 1;
        FETCH NEXT FROM tables INTO @Table;
    END;
    CLOSE tables;
    DEALLOCATE tables;

    -- Every table must now follow the rule.
    DECLARE checks CURSOR LOCAL STATIC FOR
        SELECT [name] FROM sys.tables WHERE [schema_id] = SCHEMA_ID(N'ACC') AND [is_ms_shipped] = 0;
    OPEN checks;
    FETCH NEXT FROM checks INTO @Table;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @Needs = NULL;
        EXEC [GEN].[spTableRebuildColumnOrder] @SchemaName = N'ACC', @TableName = @Table, @Execute = 0, @NeedsRebuild = @Needs OUTPUT;
        IF @Needs = 1
        BEGIN
            DECLARE @Msg nvarchar(400) = N'ACC.' + @Table + N' still does not follow the column order rule after its rebuild.';
            THROW 50002, @Msg, 1;
        END;
        FETCH NEXT FROM checks INTO @Table;
    END;
    CLOSE checks;
    DEALLOCATE checks;
    PRINT 'Rebuilt ' + CAST(@Rebuilt AS nvarchar(10)) + ' [ACC] table(s).';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'ACC tables rebuilt into the constitutional column order', 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

/*
ROLLBACK SCRIPT:
-- The old column order is not kept. Restore the backup taken before this migration ran.
*/
