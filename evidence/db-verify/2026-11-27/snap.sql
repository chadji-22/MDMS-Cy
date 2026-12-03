SET NOCOUNT ON; SET ANSI_WARNINGS OFF;
SELECT 'rows' k, t.name, SUM(p.rows) n FROM sys.tables t JOIN sys.partitions p ON p.object_id=t.object_id AND p.index_id IN (0,1)
 WHERE t.name NOT IN ('AUDIT_LOG') GROUP BY t.name
UNION ALL SELECT 'reading', status, COUNT(*) FROM dbo.METER_READING GROUP BY status
UNION ALL SELECT 'agg', CONCAT(period_type,'/',is_final), COUNT(*) FROM dbo.AGGREGATE GROUP BY period_type, is_final
UNION ALL SELECT 'packet', match_status, COUNT(*) FROM dbo.TELEMETRY_PACKET GROUP BY match_status
UNION ALL SELECT 'agg_sum', 'value', CAST(SUM(CAST([value] AS decimal(38,4)))*1000 AS bigint) FROM dbo.AGGREGATE
ORDER BY 1,2;
