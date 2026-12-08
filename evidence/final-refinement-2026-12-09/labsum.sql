SET NOCOUNT ON;
DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'SELECT ' + QUOTENAME(name,'''') + N' AS t, COUNT(*) AS n, CHECKSUM_AGG(BINARY_CHECKSUM(*)) AS cs FROM dbo.' + QUOTENAME(name) + N' UNION ALL '
FROM sys.tables WHERE name LIKE 'L8[_]%' OR name IN ('DEPARTMENT','DEPENDENT','EMPLOYEE','PROJECT','sysdiagrams');
SET @sql = LEFT(@sql, LEN(@sql) - 10) + N' ORDER BY t;';
EXEC sys.sp_executesql @sql;
SELECT o.name, CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', m.definition), 2) h FROM sys.sql_modules m JOIN sys.objects o ON o.object_id=m.object_id
WHERE o.name IN ('sp_MeterStatusSummary','sp_PremisesByDistrict') OR o.name LIKE '%diagram%' ORDER BY o.name;
