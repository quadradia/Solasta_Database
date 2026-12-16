/*
Migration: 20261216_0100_CreateGEN_spTableRebuildColumnOrder
Author: Claude (for Andres Sosa)
Date: 2026-12-16
Description: Creates [GEN].[spTableRebuildColumnOrder], which rebuilds one table so its columns follow
             DATABASE_CONSTITUTION.md Article V Section 4 (PK, Proxy, PartKey, FKs, data with RowVersion last,
             IsActive, IsDeleted, ModifiedDate, ModifiedById, CreatedDate, CreatedById, DEX_ROW_TS, DEX_ROW).
             It copies the table into a new one in the right order and puts back every constraint, index, FK
             (both directions), trigger, permission, extended property and schema-bound module with the same
             names. The RebuildColumnOrder_<SCHEMA> migrations that follow call it. Source:
             Procedures/GEN/spTableRebuildColumnOrder.sql.
Dependencies: none
Rollback: DROP PROCEDURE [GEN].[spTableRebuildColumnOrder]; and delete the SchemaVersion row.
Expected impact: one new procedure. No table or row changes.
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261216_0100_CreateGEN_spTableRebuildColumnOrder';
    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE [GEN].[spTableRebuildColumnOrder]
	@SchemaName sysname,
	@TableName sysname,
	@Execute bit = 0,
	@AuditUserId uniqueidentifier = ''E6872B58-52B2-415C-A32B-45805F95A70A'',
	@NeedsRebuild bit = NULL OUTPUT
AS
BEGIN
	SET NOCOUNT ON;
	SET XACT_ABORT ON;

	DECLARE @ObjectId int = OBJECT_ID(QUOTENAME(@SchemaName) + N''.'' + QUOTENAME(@TableName), N''U'');
	IF @ObjectId IS NULL
	BEGIN
		RAISERROR(N''Table %s.%s does not exist.'', 16, 1, @SchemaName, @TableName);
		RETURN;
	END;
	IF @Execute = 1 AND @@TRANCOUNT = 0
	BEGIN
		RAISERROR(N''Run GEN.spTableRebuildColumnOrder with @Execute = 1 inside a transaction.'', 16, 1);
		RETURN;
	END;
	IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = @ObjectId AND type NOT IN (0, 1, 2))
	BEGIN
		RAISERROR(N''%s.%s has an index type this procedure does not rebuild (columnstore, XML or spatial).'', 16, 1, @SchemaName, @TableName);
		RETURN;
	END;
	IF EXISTS (SELECT 1 FROM sys.tables WHERE object_id = @ObjectId AND (temporal_type <> 0 OR is_memory_optimized = 1))
	BEGIN
		RAISERROR(N''%s.%s is temporal or memory-optimized; rebuild it by hand.'', 16, 1, @SchemaName, @TableName);
		RETURN;
	END;

	DECLARE @Q nvarchar(300) = QUOTENAME(@SchemaName) + N''.'' + QUOTENAME(@TableName);
	DECLARE @NewName sysname = LEFT(@TableName, 110) + N''__Rebuild'';
	DECLARE @QNew nvarchar(300) = QUOTENAME(@SchemaName) + N''.'' + QUOTENAME(@NewName);
	DECLARE @Guid nvarchar(60) = N'''''''' + CONVERT(nvarchar(36), @AuditUserId) + N'''''''';

	DECLARE @Audit TABLE (Name sysname PRIMARY KEY, Seq int, TypeSql nvarchar(60), DefaultSql nvarchar(100));
	INSERT @Audit VALUES
		(N''IsActive'', 1, N''[bit]'', N''((1))''),
		(N''IsDeleted'', 2, N''[bit]'', N''((0))''),
		(N''ModifiedDate'', 3, N''[datetimeoffset](7)'', N''(sysdatetimeoffset())''),
		(N''ModifiedById'', 4, N''[uniqueidentifier]'', N''('' + @Guid + N'')''),
		(N''CreatedDate'', 5, N''[datetimeoffset](7)'', N''(sysdatetimeoffset())''),
		(N''CreatedById'', 6, N''[uniqueidentifier]'', N''('' + @Guid + N'')''),
		(N''DEX_ROW_TS'', 7, N''[datetimeoffset](7)'', N''(sysdatetimeoffset())''),
		(N''DEX_ROW'', 8, N''[bigint]'', NULL);

	-- Current columns, with the definition each will have in the new table.
	DECLARE @Cols TABLE (
		ColumnId int NULL, Name sysname, TypeSql nvarchar(300), IsNullable bit, IsIdentity bit,
		IdentitySeed sql_variant NULL, IdentityIncr sql_variant NULL, IsComputed bit, ComputedSql nvarchar(max) NULL,
		IsPersisted bit, IsRowVersion bit, CollationSql nvarchar(200) NULL, SelectSql nvarchar(max) NULL,
		Rnk int, NewDefaultName sysname NULL, NewDefaultSql nvarchar(200) NULL, Changed nvarchar(100) NULL, NewOrd int NULL);

	INSERT @Cols (ColumnId, Name, TypeSql, IsNullable, IsIdentity, IdentitySeed, IdentityIncr, IsComputed, ComputedSql,
	              IsPersisted, IsRowVersion, CollationSql, SelectSql, Rnk)
	SELECT c.column_id, c.name,
	       CASE WHEN t.is_user_defined = 1 THEN QUOTENAME(SCHEMA_NAME(t.schema_id)) + N''.'' + QUOTENAME(t.name)
	            WHEN t.name = N''timestamp'' THEN N''[rowversion]''
	            ELSE QUOTENAME(t.name) +
	                 CASE WHEN t.name IN (N''varchar'', N''char'', N''varbinary'', N''binary'')
	                           THEN N''('' + CASE WHEN c.max_length = -1 THEN N''max'' ELSE CAST(c.max_length AS nvarchar(10)) END + N'')''
	                      WHEN t.name IN (N''nvarchar'', N''nchar'')
	                           THEN N''('' + CASE WHEN c.max_length = -1 THEN N''max'' ELSE CAST(c.max_length / 2 AS nvarchar(10)) END + N'')''
	                      WHEN t.name IN (N''decimal'', N''numeric'')
	                           THEN N''('' + CAST(c.precision AS nvarchar(5)) + N'', '' + CAST(c.scale AS nvarchar(5)) + N'')''
	                      WHEN t.name IN (N''datetime2'', N''datetimeoffset'', N''time'')
	                           THEN N''('' + CAST(c.scale AS nvarchar(5)) + N'')''
	                      ELSE N'''' END
	       END,
	       c.is_nullable, c.is_identity, ic.seed_value, ic.increment_value,
	       c.is_computed, cc.definition, ISNULL(cc.is_persisted, 0),
	       CASE WHEN t.name = N''timestamp'' THEN 1 ELSE 0 END,
	       CASE WHEN c.collation_name IS NOT NULL
	                 AND c.collation_name <> CAST(DATABASEPROPERTYEX(DB_NAME(), ''Collation'') AS sysname)
	            THEN N'' COLLATE '' + c.collation_name END,
	       QUOTENAME(c.name),
	       CASE WHEN a.Seq IS NOT NULL THEN 40 + a.Seq
	            WHEN pk.column_id IS NOT NULL THEN 10
	            WHEN c.name = N''Proxy'' THEN 11
	            WHEN c.name = N''PartKey'' THEN 12
	            WHEN fk.parent_column_id IS NOT NULL THEN 20
	            WHEN c.name = N''RowVersion'' THEN 39
	            ELSE 30 END
	FROM sys.columns c
	JOIN sys.types t ON t.user_type_id = c.user_type_id
	LEFT JOIN sys.identity_columns ic ON ic.object_id = c.object_id AND ic.column_id = c.column_id
	LEFT JOIN sys.computed_columns cc ON cc.object_id = c.object_id AND cc.column_id = c.column_id
	LEFT JOIN (SELECT ixc.column_id FROM sys.indexes ix
	           JOIN sys.index_columns ixc ON ixc.object_id = ix.object_id AND ixc.index_id = ix.index_id
	           WHERE ix.object_id = @ObjectId AND ix.is_primary_key = 1) pk ON pk.column_id = c.column_id
	LEFT JOIN (SELECT DISTINCT parent_column_id FROM sys.foreign_key_columns WHERE parent_object_id = @ObjectId) fk
	       ON fk.parent_column_id = c.column_id
	LEFT JOIN @Audit a ON a.Name = c.name
	WHERE c.object_id = @ObjectId;

	-- Type fixes.
	UPDATE @Cols SET TypeSql = N''[uniqueidentifier]'', IsNullable = 0, SelectSql = @Guid, Changed = Name + N'' -> uniqueidentifier''
	WHERE Name IN (N''CreatedById'', N''ModifiedById'') AND TypeSql IN (N''[int]'', N''[bigint]'', N''[smallint]'');
	UPDATE @Cols SET TypeSql = N''[bigint]'', Changed = N''DEX_ROW -> bigint''
	WHERE Name = N''DEX_ROW'' AND TypeSql IN (N''[int]'', N''[smallint]'');

	-- Missing audit columns.
	DECLARE @HasOtherIdentity bit = CASE WHEN EXISTS (SELECT 1 FROM @Cols WHERE IsIdentity = 1 AND Name <> N''DEX_ROW'') THEN 1 ELSE 0 END;
	INSERT @Cols (ColumnId, Name, TypeSql, IsNullable, IsIdentity, IdentitySeed, IdentityIncr, IsComputed, IsPersisted,
	              IsRowVersion, SelectSql, Rnk, NewDefaultName, NewDefaultSql, Changed)
	SELECT NULL, a.Name, a.TypeSql, 0, CASE WHEN a.Name = N''DEX_ROW'' THEN 1 ELSE 0 END, 1, 1, 0, 0, 0,
	       CASE a.Name WHEN N''IsActive'' THEN N''1'' WHEN N''IsDeleted'' THEN N''0''
	                   WHEN N''ModifiedById'' THEN @Guid WHEN N''CreatedById'' THEN @Guid
	                   WHEN N''DEX_ROW'' THEN NULL ELSE N''SYSDATETIMEOFFSET()'' END,
	       40 + a.Seq,
	       CASE WHEN a.DefaultSql IS NOT NULL THEN N''DF_'' + @TableName + N''_'' + a.Name END,
	       a.DefaultSql, N''add '' + a.Name
	FROM @Audit a
	WHERE NOT EXISTS (SELECT 1 FROM @Cols c WHERE c.Name = a.Name)
	  AND (a.Name <> N''DEX_ROW'' OR @HasOtherIdentity = 0);

	-- New position: by group, then by current position (added audit columns have none).
	;WITH o AS (SELECT NewOrd, ROW_NUMBER() OVER (ORDER BY Rnk, ISNULL(ColumnId, 100000)) AS n FROM @Cols)
	UPDATE o SET NewOrd = n;

	-- Already in order with nothing to change?
	IF NOT EXISTS (SELECT 1 FROM @Cols WHERE Changed IS NOT NULL)
	   AND NOT EXISTS (SELECT 1 FROM @Cols c WHERE EXISTS (SELECT 1 FROM @Cols p WHERE p.ColumnId < c.ColumnId AND p.Rnk > c.Rnk))
	BEGIN
		SET @NeedsRebuild = 0;
		PRINT N''-- '' + @Q + N'' already follows the column order rule.'';
		RETURN;
	END;
	SET @NeedsRebuild = 1;

	DECLARE @Pre nvarchar(max) = N'''', @Create nvarchar(max), @Copy nvarchar(max), @Post nvarchar(max) = N'''',
	        @Modules nvarchar(max) = N'''', @Sql nvarchar(max);

	------------------------------------------------------------------ new table
	SELECT @Create = N''CREATE TABLE '' + @QNew + N'' ('' + CHAR(10) + STRING_AGG(CAST(
	           N''    '' + QUOTENAME(Name) + N'' '' +
	           CASE WHEN IsComputed = 1 THEN N''AS '' + ComputedSql + CASE WHEN IsPersisted = 1 THEN N'' PERSISTED'' ELSE N'''' END
	                ELSE TypeSql + ISNULL(CollationSql, N'''') +
	                     CASE WHEN IsIdentity = 1 THEN N'' IDENTITY('' + CAST(IdentitySeed AS nvarchar(30)) + N'', '' + CAST(IdentityIncr AS nvarchar(30)) + N'')'' ELSE N'''' END +
	                     CASE WHEN IsNullable = 1 THEN N'' NULL'' ELSE N'' NOT NULL'' END END
	       AS nvarchar(max)), N'','' + CHAR(10)) WITHIN GROUP (ORDER BY NewOrd)
	       + CHAR(10) + N'');''
	FROM @Cols;

	DECLARE @Identity sysname = (SELECT Name FROM @Cols WHERE IsIdentity = 1 AND ColumnId IS NOT NULL);
	SELECT @Copy =
	       CASE WHEN @Identity IS NOT NULL THEN N''SET IDENTITY_INSERT '' + @QNew + N'' ON;'' + CHAR(10) ELSE N'''' END +
	       N''INSERT INTO '' + @QNew + N'' ('' + STRING_AGG(CAST(QUOTENAME(Name) AS nvarchar(max)), N'', '') WITHIN GROUP (ORDER BY NewOrd) + N'')'' + CHAR(10) +
	       N''SELECT '' + STRING_AGG(CAST(SelectSql AS nvarchar(max)), N'', '') WITHIN GROUP (ORDER BY NewOrd) +
	       N'' FROM '' + @Q + N'' WITH (TABLOCKX);'' + CHAR(10) +
	       CASE WHEN @Identity IS NOT NULL THEN N''SET IDENTITY_INSERT '' + @QNew + N'' OFF;'' + CHAR(10) ELSE N'''' END
	FROM @Cols
	WHERE IsComputed = 0 AND IsRowVersion = 0 AND SelectSql IS NOT NULL;

	-- Keep the identity where it was, even past deleted rows. A table that has never had a row keeps its seed.
	DECLARE @LastIdentity sql_variant = (SELECT last_value FROM sys.identity_columns WHERE object_id = @ObjectId AND name = @Identity);
	DECLARE @IdentityIncrement sql_variant = (SELECT increment_value FROM sys.identity_columns WHERE object_id = @ObjectId AND name = @Identity);
	IF @LastIdentity IS NOT NULL
		SET @Copy += N''IF NOT EXISTS (SELECT 1 FROM '' + @QNew + N'')'' + CHAR(10) +
		             N''    DBCC CHECKIDENT('''''' + REPLACE(@QNew, N'''''''', N'''''''''''') + N'''''', RESEED, '' +
		             CAST(CAST(@LastIdentity AS decimal(38, 0)) + CAST(@IdentityIncrement AS decimal(38, 0)) AS nvarchar(40)) + N'') WITH NO_INFOMSGS;'' + CHAR(10) +
		             N''ELSE IF IDENT_CURRENT('''''' + REPLACE(@QNew, N'''''''', N'''''''''''') + N'''''') < '' + CAST(CAST(@LastIdentity AS decimal(38, 0)) AS nvarchar(40)) + CHAR(10) +
		             N''    DBCC CHECKIDENT('''''' + REPLACE(@QNew, N'''''''', N'''''''''''') + N'''''', RESEED, '' + CAST(CAST(@LastIdentity AS decimal(38, 0)) AS nvarchar(40)) + N'') WITH NO_INFOMSGS;'' + CHAR(10);

	------------------------------------------------------------------ FKs
	-- Every FK that touches the table, from either side (a self-reference once).
	DECLARE @Fks TABLE (Name sysname, ParentQ nvarchar(300), DropSql nvarchar(max), AddSql nvarchar(max));
	INSERT @Fks
	SELECT fk.name,
	       QUOTENAME(OBJECT_SCHEMA_NAME(fk.parent_object_id)) + N''.'' + QUOTENAME(OBJECT_NAME(fk.parent_object_id)),
	       N''ALTER TABLE '' + QUOTENAME(OBJECT_SCHEMA_NAME(fk.parent_object_id)) + N''.'' + QUOTENAME(OBJECT_NAME(fk.parent_object_id)) +
	       N'' DROP CONSTRAINT '' + QUOTENAME(fk.name) + N'';'',
	       N''ALTER TABLE '' + QUOTENAME(OBJECT_SCHEMA_NAME(fk.parent_object_id)) + N''.'' + QUOTENAME(OBJECT_NAME(fk.parent_object_id)) +
	       CASE WHEN fk.is_not_trusted = 1 THEN N'' WITH NOCHECK'' ELSE N'' WITH CHECK'' END +
	       N'' ADD CONSTRAINT '' + QUOTENAME(fk.name) + N'' FOREIGN KEY ('' +
	       (SELECT STRING_AGG(QUOTENAME(COL_NAME(k.parent_object_id, k.parent_column_id)), N'', '') WITHIN GROUP (ORDER BY k.constraint_column_id)
	        FROM sys.foreign_key_columns k WHERE k.constraint_object_id = fk.object_id) +
	       N'') REFERENCES '' + QUOTENAME(OBJECT_SCHEMA_NAME(fk.referenced_object_id)) + N''.'' + QUOTENAME(OBJECT_NAME(fk.referenced_object_id)) + N'' ('' +
	       (SELECT STRING_AGG(QUOTENAME(COL_NAME(k.referenced_object_id, k.referenced_column_id)), N'', '') WITHIN GROUP (ORDER BY k.constraint_column_id)
	        FROM sys.foreign_key_columns k WHERE k.constraint_object_id = fk.object_id) + N'')'' +
	       N'' ON DELETE '' + REPLACE(fk.delete_referential_action_desc, N''_'', N'' '') +
	       N'' ON UPDATE '' + REPLACE(fk.update_referential_action_desc, N''_'', N'' '') +
	       CASE WHEN fk.is_not_for_replication = 1 THEN N'' NOT FOR REPLICATION'' ELSE N'''' END + N'';'' +
	       CASE WHEN fk.is_disabled = 1
	            THEN CHAR(10) + N''ALTER TABLE '' + QUOTENAME(OBJECT_SCHEMA_NAME(fk.parent_object_id)) + N''.'' + QUOTENAME(OBJECT_NAME(fk.parent_object_id)) +
	                 N'' NOCHECK CONSTRAINT '' + QUOTENAME(fk.name) + N'';''
	            ELSE N'''' END
	FROM sys.foreign_keys fk
	WHERE fk.parent_object_id = @ObjectId OR fk.referenced_object_id = @ObjectId;

	-- Inbound FKs block the drop; outbound ones go with the table. All are added again at the end.
	SET @Pre += ISNULL((SELECT STRING_AGG(CAST(DropSql + CHAR(10) AS nvarchar(max)), N'''')
	FROM @Fks WHERE ParentQ <> @Q), N'''');

	------------------------------------------------------------------ schema-bound modules
	DECLARE @Bound TABLE (ObjectId int PRIMARY KEY, Lvl int, Definition nvarchar(max), TypeDesc nvarchar(60));
	-- Walk the schema-bound references level by level; a module''s level is the deepest one it is found at.
	DECLARE @Walk TABLE (ObjectId int PRIMARY KEY, Lvl int);
	DECLARE @Lvl int = 1;
	INSERT @Walk SELECT DISTINCT sed.referencing_id, 1
	FROM sys.sql_expression_dependencies sed
	JOIN sys.objects o ON o.object_id = sed.referencing_id
	WHERE sed.referenced_id = @ObjectId AND sed.is_schema_bound_reference = 1 AND o.parent_object_id = 0;
	WHILE @@ROWCOUNT > 0 AND @Lvl < 50
	BEGIN
		SET @Lvl += 1;
		MERGE @Walk AS w
		USING (SELECT DISTINCT sed.referencing_id AS ObjectId
		       FROM sys.sql_expression_dependencies sed
		       JOIN @Walk p ON p.ObjectId = sed.referenced_id AND p.Lvl = @Lvl - 1
		       JOIN sys.objects o ON o.object_id = sed.referencing_id
		       WHERE sed.is_schema_bound_reference = 1 AND o.parent_object_id = 0) AS n
		ON w.ObjectId = n.ObjectId
		WHEN MATCHED THEN UPDATE SET Lvl = @Lvl
		WHEN NOT MATCHED THEN INSERT (ObjectId, Lvl) VALUES (n.ObjectId, @Lvl);
	END;
	INSERT @Bound
	SELECT w.ObjectId, w.Lvl, m.definition, o.type_desc
	FROM @Walk w JOIN sys.sql_modules m ON m.object_id = w.ObjectId JOIN sys.objects o ON o.object_id = w.ObjectId;

	SET @Pre += ISNULL((SELECT STRING_AGG(CAST(N''DROP '' + CASE WHEN TypeDesc = N''VIEW'' THEN N''VIEW '' ELSE N''FUNCTION '' END +
	               QUOTENAME(OBJECT_SCHEMA_NAME(ObjectId)) + N''.'' + QUOTENAME(OBJECT_NAME(ObjectId)) + N'';'' + CHAR(10) AS nvarchar(max)), N'''') WITHIN GROUP (ORDER BY Lvl DESC)
	FROM @Bound), N'''');

	------------------------------------------------------------------ constraints and indexes
	-- Defaults (existing ones keep their names; new audit columns get DF_<Table>_<Column>).
	SET @Post += ISNULL((SELECT STRING_AGG(CAST(N''ALTER TABLE '' + @Q + N'' ADD CONSTRAINT '' + QUOTENAME(dc.name) + N'' DEFAULT '' +
	                CASE WHEN c.name IN (N''CreatedById'', N''ModifiedById'') AND x.Changed IS NOT NULL THEN N''('' + @Guid + N'')'' ELSE dc.definition END +
	                N'' FOR '' + QUOTENAME(c.name) + N'';'' + CHAR(10) AS nvarchar(max)), N'''')
	FROM sys.default_constraints dc
	JOIN sys.columns c ON c.object_id = dc.parent_object_id AND c.column_id = dc.parent_column_id
	JOIN @Cols x ON x.ColumnId = c.column_id
	WHERE dc.parent_object_id = @ObjectId), N'''');
	SET @Post += ISNULL((SELECT STRING_AGG(CAST(N''ALTER TABLE '' + @Q + N'' ADD CONSTRAINT '' + QUOTENAME(NewDefaultName) + N'' DEFAULT '' + NewDefaultSql +
	                N'' FOR '' + QUOTENAME(Name) + N'';'' + CHAR(10) AS nvarchar(max)), N'''')
	FROM @Cols WHERE NewDefaultName IS NOT NULL), N'''');

	-- Checks.
	SET @Post += ISNULL((SELECT STRING_AGG(CAST(N''ALTER TABLE '' + @Q + CASE WHEN cc.is_not_trusted = 1 THEN N'' WITH NOCHECK'' ELSE N'' WITH CHECK'' END +
	                N'' ADD CONSTRAINT '' + QUOTENAME(cc.name) + N'' CHECK '' +
	                CASE WHEN cc.is_not_for_replication = 1 THEN N''NOT FOR REPLICATION '' ELSE N'''' END + cc.definition + N'';'' + CHAR(10) +
	                CASE WHEN cc.is_disabled = 1 THEN N''ALTER TABLE '' + @Q + N'' NOCHECK CONSTRAINT '' + QUOTENAME(cc.name) + N'';'' + CHAR(10) ELSE N'''' END AS nvarchar(max)), N'''')
	FROM sys.check_constraints cc WHERE cc.parent_object_id = @ObjectId), N'''');

	-- PK, unique constraints and indexes (clustered first).
	SET @Post += ISNULL((SELECT STRING_AGG(CAST(
	       CASE WHEN i.is_primary_key = 1 OR i.is_unique_constraint = 1
	            THEN N''ALTER TABLE '' + @Q + N'' ADD CONSTRAINT '' + QUOTENAME(i.name) +
	                 CASE WHEN i.is_primary_key = 1 THEN N'' PRIMARY KEY '' ELSE N'' UNIQUE '' END + i.type_desc COLLATE DATABASE_DEFAULT
	            ELSE N''CREATE '' + CASE WHEN i.is_unique = 1 THEN N''UNIQUE '' ELSE N'''' END + i.type_desc COLLATE DATABASE_DEFAULT +
	                 N'' INDEX '' + QUOTENAME(i.name) + N'' ON '' + @Q END +
	       N'' ('' + k.Keys + N'')'' +
	       CASE WHEN inc.Cols IS NOT NULL THEN N'' INCLUDE ('' + inc.Cols + N'')'' ELSE N'''' END +
	       CASE WHEN i.has_filter = 1 THEN N'' WHERE '' + i.filter_definition ELSE N'''' END +
	       N'' WITH ('' +
	       CASE WHEN i.fill_factor > 0 THEN N''FILLFACTOR = '' + CAST(i.fill_factor AS nvarchar(5)) + N'', '' ELSE N'''' END +
	       N''PAD_INDEX = '' + CASE WHEN i.is_padded = 1 THEN N''ON'' ELSE N''OFF'' END +
	       N'', IGNORE_DUP_KEY = '' + CASE WHEN i.ignore_dup_key = 1 THEN N''ON'' ELSE N''OFF'' END +
	       N'', ALLOW_ROW_LOCKS = '' + CASE WHEN i.allow_row_locks = 1 THEN N''ON'' ELSE N''OFF'' END +
	       N'', ALLOW_PAGE_LOCKS = '' + CASE WHEN i.allow_page_locks = 1 THEN N''ON'' ELSE N''OFF'' END + N'')'' +
	       N'' ON '' + QUOTENAME(ds.name) + N'';'' + CHAR(10) +
	       CASE WHEN i.is_disabled = 1 THEN N''ALTER INDEX '' + QUOTENAME(i.name) + N'' ON '' + @Q + N'' DISABLE;'' + CHAR(10) ELSE N'''' END
	       AS nvarchar(max)), N'''') WITHIN GROUP (ORDER BY i.type, i.index_id)
	FROM sys.indexes i
	JOIN sys.data_spaces ds ON ds.data_space_id = i.data_space_id
	CROSS APPLY (SELECT STRING_AGG(CAST(QUOTENAME(c.name) + CASE WHEN ic.is_descending_key = 1 THEN N'' DESC'' ELSE N'' ASC'' END AS nvarchar(max)), N'', '')
	                    WITHIN GROUP (ORDER BY ic.key_ordinal) AS Keys
	             FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
	             WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal > 0) k
	CROSS APPLY (SELECT STRING_AGG(CAST(QUOTENAME(c.name) AS nvarchar(max)), N'', '') WITHIN GROUP (ORDER BY ic.index_column_id) AS Cols
	             FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
	             WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 1) inc
	WHERE i.object_id = @ObjectId AND i.type IN (1, 2)), N'''');

	-- FKs in both directions.
	SET @Post += ISNULL((SELECT STRING_AGG(CAST(AddSql + CHAR(10) AS nvarchar(max)), N'''')
	FROM @Fks), N'''');

	-- Permissions on the table and its columns.
	SET @Post += ISNULL((SELECT STRING_AGG(CAST(CASE WHEN p.state = ''D'' THEN N''DENY '' WHEN p.state = ''R'' THEN N''REVOKE '' ELSE N''GRANT '' END +
	                p.permission_name COLLATE DATABASE_DEFAULT + N'' ON '' + @Q +
	                CASE WHEN p.minor_id > 0 THEN N'' ('' + QUOTENAME(COL_NAME(p.major_id, p.minor_id)) + N'')'' ELSE N'''' END +
	                N'' TO '' + QUOTENAME(dp.name) + CASE WHEN p.state = ''W'' THEN N'' WITH GRANT OPTION'' ELSE N'''' END + N'';'' + CHAR(10) AS nvarchar(max)), N'''')
	FROM sys.database_permissions p JOIN sys.database_principals dp ON dp.principal_id = p.grantee_principal_id
	WHERE p.class = 1 AND p.major_id = @ObjectId), N'''');

	-- Extended properties on the table and its columns.
	SET @Post += ISNULL((SELECT STRING_AGG(CAST(N''EXEC sys.sp_addextendedproperty @name = N'''''' + REPLACE(ep.name, N'''''''', N'''''''''''') + N'''''', @value = N'''''' +
	                REPLACE(CAST(ep.value AS nvarchar(max)), N'''''''', N'''''''''''') + N'''''', @level0type = N''''SCHEMA'''', @level0name = N'''''' +
	                REPLACE(@SchemaName, N'''''''', N'''''''''''') + N'''''', @level1type = N''''TABLE'''', @level1name = N'''''' + REPLACE(@TableName, N'''''''', N'''''''''''') + N'''''''' +
	                CASE WHEN ep.minor_id > 0 THEN N'', @level2type = N''''COLUMN'''', @level2name = N'''''' + REPLACE(COL_NAME(ep.major_id, ep.minor_id), N'''''''', N'''''''''''') + N'''''''' ELSE N'''' END +
	                N'';'' + CHAR(10) AS nvarchar(max)), N'''')
	FROM sys.extended_properties ep WHERE ep.class = 1 AND ep.major_id = @ObjectId), N'''');

	------------------------------------------------------------------ triggers (each its own batch)
	DECLARE @Triggers TABLE (Seq int IDENTITY, Definition nvarchar(max), Disable nvarchar(max) NULL);
	INSERT @Triggers (Definition, Disable)
	SELECT m.definition,
	       CASE WHEN tr.is_disabled = 1 THEN N''DISABLE TRIGGER '' + QUOTENAME(@SchemaName) + N''.'' + QUOTENAME(tr.name) + N'' ON '' + @Q + N'';'' END
	FROM sys.triggers tr JOIN sys.sql_modules m ON m.object_id = tr.object_id
	WHERE tr.parent_id = @ObjectId
	ORDER BY tr.object_id;

	-- Views that read the table (not schema-bound) are refreshed afterwards.
	DECLARE @Refresh nvarchar(max) = N'''';
	SET @Refresh += ISNULL((SELECT STRING_AGG(CAST(N''EXEC sys.sp_refreshview N'''''' + REPLACE(QUOTENAME(OBJECT_SCHEMA_NAME(o.object_id)) + N''.'' + QUOTENAME(o.name), N'''''''', N'''''''''''') + N'''''';'' + CHAR(10) AS nvarchar(max)), N'''')
	FROM (SELECT DISTINCT sed.referencing_id FROM sys.sql_expression_dependencies sed
	      WHERE sed.referenced_id = @ObjectId AND sed.is_schema_bound_reference = 0) r
	JOIN sys.objects o ON o.object_id = r.referencing_id
	WHERE o.type = ''V'' AND NOT EXISTS (SELECT 1 FROM @Bound b WHERE b.ObjectId = o.object_id)), N'''');

	------------------------------------------------------------------ run or print
	DECLARE @Swap nvarchar(max) =
		N''DROP TABLE '' + @Q + N'';'' + CHAR(10) +
		N''EXEC sys.sp_rename N'''''' + REPLACE(@QNew, N'''''''', N'''''''''''') + N'''''', N'''''' + REPLACE(@TableName, N'''''''', N'''''''''''') + N'''''', N''''OBJECT'''';'' + CHAR(10);

	DECLARE @Summary nvarchar(max) = (SELECT STRING_AGG(Changed, N'', '') FROM @Cols WHERE Changed IS NOT NULL);
	IF EXISTS (SELECT 1 FROM @Cols c WHERE EXISTS (SELECT 1 FROM @Cols p WHERE p.ColumnId < c.ColumnId AND p.Rnk > c.Rnk))
		SET @Summary = ISNULL(@Summary + N'', '', N'''') + N''reorder'';
	PRINT N''-- Rebuilding '' + @Q + N'': '' + @Summary;

	IF @Execute = 0
	BEGIN
		SET @Sql = @Pre + @Create + CHAR(10) + @Copy + @Swap + @Post;
		DECLARE @i int = 1, @n int = LEN(@Sql);
		WHILE @i <= @n BEGIN PRINT SUBSTRING(@Sql, @i, 4000); SET @i += 4000; END;
		SELECT @Sql = STRING_AGG(CAST(N''GO'' + CHAR(10) + Definition + CHAR(10) + N''GO'' + CHAR(10) + ISNULL(Disable, N'''') AS nvarchar(max)), CHAR(10)) FROM @Triggers;
		IF @Sql IS NOT NULL PRINT @Sql;
		SELECT @Sql = STRING_AGG(CAST(N''GO'' + CHAR(10) + Definition AS nvarchar(max)), CHAR(10)) WITHIN GROUP (ORDER BY Lvl) FROM @Bound;
		IF @Sql IS NOT NULL PRINT @Sql;
		IF @Refresh <> N'''' PRINT @Refresh;
		RETURN;
	END;

	-- Save what has to be put back before anything is dropped.
	DECLARE @BoundPerms nvarchar(max) = N'''';
	SET @BoundPerms += ISNULL((SELECT STRING_AGG(CAST(CASE WHEN p.state = ''D'' THEN N''DENY '' ELSE N''GRANT '' END + p.permission_name COLLATE DATABASE_DEFAULT +
	                      N'' ON '' + QUOTENAME(OBJECT_SCHEMA_NAME(p.major_id)) + N''.'' + QUOTENAME(OBJECT_NAME(p.major_id)) +
	                      N'' TO '' + QUOTENAME(dp.name) + CASE WHEN p.state = ''W'' THEN N'' WITH GRANT OPTION'' ELSE N'''' END + N'';'' + CHAR(10) AS nvarchar(max)), N'''')
	FROM sys.database_permissions p JOIN sys.database_principals dp ON dp.principal_id = p.grantee_principal_id
	JOIN @Bound b ON b.ObjectId = p.major_id WHERE p.class = 1), N'''');

	IF @Pre <> N'''' EXEC sys.sp_executesql @Pre;
	EXEC sys.sp_executesql @Create;
	EXEC sys.sp_executesql @Copy;
	EXEC sys.sp_executesql @Swap;
	EXEC sys.sp_executesql @Post;

	DECLARE @t int = 1, @tn int = (SELECT COUNT(*) FROM @Triggers), @Def nvarchar(max), @Dis nvarchar(max);
	WHILE @t <= @tn
	BEGIN
		SELECT @Def = Definition, @Dis = Disable FROM @Triggers WHERE Seq = @t;
		EXEC sys.sp_executesql @Def;
		IF @Dis IS NOT NULL EXEC sys.sp_executesql @Dis;
		SET @t += 1;
	END;

	DECLARE bound CURSOR LOCAL FAST_FORWARD FOR SELECT Definition FROM @Bound ORDER BY Lvl;
	OPEN bound;
	FETCH NEXT FROM bound INTO @Def;
	WHILE @@FETCH_STATUS = 0
	BEGIN
		EXEC sys.sp_executesql @Def;
		FETCH NEXT FROM bound INTO @Def;
	END;
	CLOSE bound; DEALLOCATE bound;
	IF @BoundPerms <> N'''' EXEC sys.sp_executesql @BoundPerms;
	IF @Refresh <> N'''' EXEC sys.sp_executesql @Refresh;
END;';
    PRINT 'Created GEN.spTableRebuildColumnOrder.';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'GEN.spTableRebuildColumnOrder: rebuilds a table into the constitutional column order', 1);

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
-- DROP PROCEDURE [GEN].[spTableRebuildColumnOrder];
-- DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261216_0100_CreateGEN_spTableRebuildColumnOrder';
*/
