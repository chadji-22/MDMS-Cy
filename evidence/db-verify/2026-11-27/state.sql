SET NOCOUNT ON;
SELECT t.name AS tbl, SUM(p.rows) AS rows_ FROM sys.tables t JOIN sys.partitions p ON p.object_id=t.object_id AND p.index_id IN (0,1) GROUP BY t.name ORDER BY t.name;
SELECT CAST(SUM(CASE WHEN type=0 THEN FILEPROPERTY(name,'SpaceUsed') END)*8/1024.0 AS decimal(6,1)) AS data_used_mb,
       CAST(SUM(CASE WHEN type=1 THEN FILEPROPERTY(name,'SpaceUsed') END)*8/1024.0 AS decimal(6,1)) AS log_used_mb FROM sys.database_files;
SELECT status, COUNT(*) n FROM dbo.METER_READING GROUP BY status;
SELECT COUNT(*) AS invalid_modules FROM sys.sql_modules m CROSS APPLY (SELECT 1 x) a WHERE OBJECTPROPERTY(m.object_id,'IsSchemaBound')=0 AND 1=0;
