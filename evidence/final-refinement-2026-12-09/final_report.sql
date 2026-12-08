/* final refinement 12/2026: state of the submitted database (read-only) */
SET NOCOUNT ON;
SELECT @@SERVERNAME AS server, DB_NAME() AS db, SYSUTCDATETIME() AS utc_now;
-- 1. demo accounts (password Passw0rd!23)
SELECT u.user_id, u.email, u.role_code, u.approval_status, u.is_active
FROM dbo.USER_ACCOUNT AS u
WHERE u.email IN ('admin@mdms.cy','officer1@mdms.cy','officer2@mdms.cy','dso@mdms.cy','tso@mdms.cy','tech1@mdms.cy','tech2@mdms.cy','tech4@mdms.cy',
                  'consumer1@example.cy','consumer2@example.cy','consumer11@example.cy','consumer12@example.cy','billing@eacsupply.cy')
   OR u.role_code IN ('SUPPLIER','AGGREGATOR')
ORDER BY u.role_code, u.user_id;
SELECT p.premise_id, u.email, p.prosumer_scheme FROM dbo.PREMISE p JOIN dbo.USER_ACCOUNT u ON u.user_id = p.user_id WHERE p.prosumer_scheme <> 'NONE';
-- 8. transformer hierarchy: transformers and meters per level
SELECT t.[level], COUNT(*) AS transformers,
       (SELECT COUNT(*) FROM dbo.METER m JOIN dbo.PREMISE p ON p.premise_id = m.premise_id
        WHERE m.transformer_id IN (SELECT transformer_id FROM dbo.TRANSFORMER WHERE [level] = t.[level])) AS meters_connected
FROM dbo.TRANSFORMER t GROUP BY t.[level] ORDER BY t.[level];
-- 9. rows per table
SELECT t.name AS [table], SUM(p.rows) AS [rows]
FROM sys.tables AS t JOIN sys.partitions AS p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
WHERE t.schema_id = SCHEMA_ID('dbo') AND t.name NOT LIKE 'L8[_]%' AND t.name NOT IN ('DEPARTMENT','DEPENDENT','EMPLOYEE','PROJECT','sysdiagrams')
GROUP BY t.name ORDER BY t.name;
SELECT SUM(p.rows) AS total_rows
FROM sys.tables AS t JOIN sys.partitions AS p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
WHERE t.schema_id = SCHEMA_ID('dbo') AND t.name NOT LIKE 'L8[_]%' AND t.name NOT IN ('DEPARTMENT','DEPENDENT','EMPLOYEE','PROJECT','sysdiagrams');
-- 6. failure-logging demo: the packet ids that are not a confirmed meter
SELECT m.network_id, m.status FROM dbo.METER m WHERE m.status <> 'ACTIVE';
SELECT name, CAST(FILEPROPERTY(name,'SpaceUsed')*8/1024.0 AS DECIMAL(9,2)) used_mb FROM sys.database_files;
