/* testing-v7: after writes.sql, nothing that the rolled-back chains created may remain (read-only).
   Every count must be 0. A manual test running at the same time cannot create these markers. */
SET NOCOUNT ON;
SELECT 'users perf.%'          AS what, COUNT(*) AS n FROM dbo.USER_ACCOUNT  WHERE email LIKE 'perf.%'
UNION ALL SELECT 'premises Perf%',        COUNT(*) FROM dbo.PREMISE        WHERE address LIKE N'Perf premise%'
UNION ALL SELECT 'org Perf Supply Ltd',   COUNT(*) FROM dbo.ORGANIZATION   WHERE name = N'Perf Supply Ltd'
UNION ALL SELECT 'meters SN-PERF%',       COUNT(*) FROM dbo.METER          WHERE serial_number LIKE 'SN-PERF%'
UNION ALL SELECT 'transformer TX-L2 Perf',COUNT(*) FROM dbo.TRANSFORMER    WHERE name = N'TX-L2 Perf'
UNION ALL SELECT 'service PERF_SERVICE',  COUNT(*) FROM dbo.SERVICE_TYPE   WHERE service_name = N'PERF_SERVICE'
UNION ALL SELECT 'obis 99.8.8',           COUNT(*) FROM dbo.OBIS_CODE      WHERE obis_code = '99.8.8'
UNION ALL SELECT 'meter type PERF-1P',    COUNT(*) FROM dbo.METER_TYPE     WHERE type_name = 'PERF-1P'
UNION ALL SELECT 'tariff Perf tariff',    COUNT(*) FROM dbo.TARIFF         WHERE tariff_name = N'Perf tariff'
UNION ALL SELECT 'work orders perf:%',    COUNT(*) FROM dbo.WORK_ORDER     WHERE description LIKE N'perf:%'
UNION ALL SELECT 'notify Αστυνομία (perf)',COUNT(*) FROM dbo.WORK_ORDER_NOTIFY n JOIN dbo.WORK_ORDER w ON w.work_order_id = n.work_order_id WHERE w.description LIKE N'perf:%'
UNION ALL SELECT 'events perf:%',         COUNT(*) FROM dbo.EVENT          WHERE description LIKE N'perf:%'
UNION ALL SELECT 'readings 2026-11-26',   COUNT(*) FROM dbo.METER_READING  WHERE reading_timestamp >= '2026-11-26' AND reading_timestamp < '2026-11-27'
UNION ALL SELECT 'gdpr for meter 4',      COUNT(*) FROM dbo.GDPR_REQUEST   WHERE meter_id = 4
UNION ALL SELECT 'payments on bill 3',    COUNT(*) FROM dbo.PAYMENT        WHERE bill_id = 3
UNION ALL SELECT 'bills cancelled',       COUNT(*) FROM dbo.BILL           WHERE status = 'CANCELLED'
UNION ALL SELECT 'commands perf',         COUNT(*) FROM dbo.REMOTE_COMMAND WHERE parameters = N'FW-1.0.1' OR result LIKE N'%perf%'
UNION ALL SELECT 'postal area 2001',      COUNT(*) FROM dbo.POSTAL_AREA    WHERE postal_code = '2001';
SELECT name, CAST(FILEPROPERTY(name, 'SpaceUsed') / 128.0 AS DECIMAL(9,2)) AS used_mb FROM sys.database_files;
