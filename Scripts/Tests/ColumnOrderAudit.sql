/*******************************************************************************
 * Column order audit (read-only). Run on Dev and Prod.
 * Rule: PK columns, then FK columns, then data columns, then the audit tail:
 *   IsActive, IsDeleted, ModifiedDate, ModifiedById, CreatedDate, CreatedById,
 *   DEX_ROW_TS, DEX_ROW (bigint IDENTITY, only when the table has no other identity).
 * Proxy and PartKey go right after the PK; a RowVersion column is the last data column.
 * Result 1: one row per problem. Result 2: each failing table's actual column order.
 ******************************************************************************/
SET NOCOUNT ON;

DECLARE @Audit TABLE (Name sysname PRIMARY KEY, Seq int, WantType nvarchar(40));
INSERT @Audit VALUES
 (N'IsActive',1,N'bit'),(N'IsDeleted',2,N'bit'),
 (N'ModifiedDate',3,N'datetimeoffset(7)'),(N'ModifiedById',4,N'uniqueidentifier'),
 (N'CreatedDate',5,N'datetimeoffset(7)'),(N'CreatedById',6,N'uniqueidentifier'),
 (N'DEX_ROW_TS',7,N'datetimeoffset(7)'),(N'DEX_ROW',8,N'bigint');

IF OBJECT_ID('tempdb..#Cols') IS NOT NULL DROP TABLE #Cols;
SELECT  t.object_id,
        SchemaName = s.name, TableName = t.name,
        c.column_id, ColumnName = c.name,
        TypeName = ty.name + CASE WHEN ty.name IN (N'datetimeoffset',N'datetime2',N'time') THEN N'(' + CAST(c.scale AS nvarchar(5)) + N')' ELSE N'' END,
        c.is_identity,
        IsPk = CASE WHEN pk.column_id IS NOT NULL THEN 1 ELSE 0 END,
        IsFk = CASE WHEN fk.parent_column_id IS NOT NULL THEN 1 ELSE 0 END,
        AuditSeq = a.Seq, WantType = a.WantType,
        -- Group rank: PK 10, Proxy 11, PartKey 12, FK 20, data 30, RowVersion 39, audit 41..48 in tail order.
        Rnk = CASE WHEN a.Seq IS NOT NULL THEN 40 + a.Seq
                   WHEN pk.column_id IS NOT NULL THEN 10
                   WHEN c.name = N'Proxy' THEN 11
                   WHEN c.name = N'PartKey' THEN 12
                   WHEN fk.parent_column_id IS NOT NULL THEN 20
                   WHEN c.name = N'RowVersion' THEN 39
                   ELSE 30 END
INTO    #Cols
FROM    sys.tables t
JOIN    sys.schemas s ON s.schema_id = t.schema_id
JOIN    sys.columns c ON c.object_id = t.object_id
JOIN    sys.types ty ON ty.user_type_id = c.user_type_id
LEFT JOIN (SELECT ic.object_id, ic.column_id
           FROM sys.indexes i JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
           WHERE i.is_primary_key = 1) pk ON pk.object_id = c.object_id AND pk.column_id = c.column_id
LEFT JOIN (SELECT DISTINCT parent_object_id, parent_column_id FROM sys.foreign_key_columns) fk
       ON fk.parent_object_id = c.object_id AND fk.parent_column_id = c.column_id
LEFT JOIN @Audit a ON a.Name = c.name
WHERE   t.is_ms_shipped = 0
  AND   s.name NOT IN (N'dbo');   -- SchemaVersion and friends; remove to include dbo

IF OBJECT_ID('tempdb..#Issues') IS NOT NULL DROP TABLE #Issues;
CREATE TABLE #Issues (SchemaName sysname, TableName sysname, Issue nvarchar(60), Detail nvarchar(max));

-- 1. Columns that sit after a column of a later group (e.g. an FK after data, data after audit).
INSERT #Issues
SELECT c.SchemaName, c.TableName,
       CASE WHEN c.Rnk = 10 THEN N'PK not first' WHEN c.Rnk IN (11, 12) THEN N'Proxy/PartKey not right after the PK'
            WHEN c.Rnk = 20 THEN N'FK after data/audit columns'
            WHEN c.Rnk IN (30, 39) THEN N'Data column after audit columns' ELSE N'Audit columns out of order' END,
       STRING_AGG(CAST(c.ColumnName AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY c.column_id)
FROM #Cols c
WHERE EXISTS (SELECT 1 FROM #Cols p WHERE p.object_id = c.object_id AND p.column_id < c.column_id AND p.Rnk > c.Rnk)
GROUP BY c.SchemaName, c.TableName, CASE WHEN c.Rnk IN (11, 12) THEN 11 WHEN c.Rnk IN (30, 39) THEN 30 WHEN c.Rnk > 40 THEN 41 ELSE c.Rnk END,
         CASE WHEN c.Rnk = 10 THEN N'PK not first' WHEN c.Rnk IN (11, 12) THEN N'Proxy/PartKey not right after the PK'
              WHEN c.Rnk = 20 THEN N'FK after data/audit columns'
              WHEN c.Rnk IN (30, 39) THEN N'Data column after audit columns' ELSE N'Audit columns out of order' END;

-- 2. Missing audit columns (DEX_ROW only when the table has no other identity column).
INSERT #Issues
SELECT x.SchemaName, x.TableName, N'Audit column missing',
       STRING_AGG(CAST(a.Name AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY a.Seq)
FROM (SELECT DISTINCT object_id, SchemaName, TableName FROM #Cols) x
CROSS JOIN @Audit a
WHERE NOT EXISTS (SELECT 1 FROM #Cols c WHERE c.object_id = x.object_id AND c.ColumnName = a.Name)
  AND (a.Name <> N'DEX_ROW' OR NOT EXISTS (SELECT 1 FROM #Cols c WHERE c.object_id = x.object_id AND c.is_identity = 1))
GROUP BY x.SchemaName, x.TableName;

-- 3. Audit columns with the wrong type, DEX_ROW not an identity, or DEX_ROW next to another identity.
INSERT #Issues
SELECT SchemaName, TableName, N'Audit column wrong type', ColumnName + N' is ' + TypeName + N' (want ' + WantType + N')'
FROM #Cols WHERE AuditSeq IS NOT NULL AND TypeName <> WantType;
INSERT #Issues
SELECT SchemaName, TableName, N'DEX_ROW not IDENTITY', N'' FROM #Cols WHERE ColumnName = N'DEX_ROW' AND is_identity = 0;
INSERT #Issues
SELECT c.SchemaName, c.TableName, N'DEX_ROW on a table with another identity', o.ColumnName
FROM #Cols c JOIN #Cols o ON o.object_id = c.object_id AND o.is_identity = 1 AND o.ColumnName <> N'DEX_ROW'
WHERE c.ColumnName = N'DEX_ROW';

SELECT SchemaName, TableName, Issue, Detail FROM #Issues ORDER BY SchemaName, TableName, Issue;

SELECT c.SchemaName, c.TableName,
       ActualOrder = STRING_AGG(CAST(c.ColumnName AS nvarchar(max))
                     + CASE c.Rnk WHEN 10 THEN N' (PK)' WHEN 20 THEN N' (FK)' ELSE N'' END, N', ')
                     WITHIN GROUP (ORDER BY c.column_id)
FROM #Cols c
WHERE EXISTS (SELECT 1 FROM #Issues i WHERE i.SchemaName = c.SchemaName AND i.TableName = c.TableName)
GROUP BY c.SchemaName, c.TableName
ORDER BY c.SchemaName, c.TableName;
