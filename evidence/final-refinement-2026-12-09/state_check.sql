SET NOCOUNT ON;
SELECT @@SERVERNAME AS server, DB_NAME() AS db, SYSUTCDATETIME() AS utc_now;
SELECT g.gdpr_request_id, g.request_type, g.status, COALESCE(g.user_id, p.user_id) AS user_id
FROM dbo.GDPR_REQUEST g LEFT JOIN dbo.METER m ON m.meter_id = g.meter_id LEFT JOIN dbo.PREMISE p ON p.premise_id = m.premise_id
ORDER BY g.gdpr_request_id;
SELECT user_id, email, full_name, is_active, anonymized_at FROM dbo.USER_ACCOUNT
WHERE email IN ('consumer9@example.cy','consumer10@example.cy','consumer11@example.cy') OR anonymized_at IS NOT NULL;
SELECT name, CAST(size*8/1024.0 AS DECIMAL(9,2)) size_mb, CAST(FILEPROPERTY(name,'SpaceUsed')*8/1024.0 AS DECIMAL(9,2)) used_mb,
       CASE WHEN max_size<0 THEN NULL ELSE CAST(CAST(max_size AS BIGINT)*8/1024.0 AS DECIMAL(9,2)) END max_mb FROM sys.database_files;
