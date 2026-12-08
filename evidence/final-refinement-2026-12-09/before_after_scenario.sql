/* final refinement 12/2026: aggregates visible after GDPR - scenario check (run before and after the fix)
   Executes the RTBF request of consumer11 (PRE_APPROVED in the exam seed) inside a transaction that is
   ROLLED BACK, and records what consumer11 then gets. Nothing is kept. */
SET NOCOUNT ON; SET XACT_ABORT OFF;
DECLARE @r TABLE (step VARCHAR(80), outcome NVARCHAR(400));
DECLARE @off2 INT, @c INT, @prem INT, @g INT, @today DATE = CAST(SYSUTCDATETIME() AS DATE);
DECLARE @from DATETIME2(0), @to DATETIME2(0), @n INT, @tot DECIMAL(18,4);
SELECT @off2 = user_id FROM dbo.USER_ACCOUNT WHERE email = 'officer2@mdms.cy';
SELECT @c = user_id FROM dbo.USER_ACCOUNT WHERE email = 'consumer11@example.cy';
SELECT @prem = MIN(premise_id) FROM dbo.PREMISE WHERE user_id = @c;
SELECT @g = MAX(gdpr_request_id) FROM dbo.GDPR_REQUEST WHERE user_id = @c AND status = 'PRE_APPROVED';
SET @from = DATEADD(MONTH, -12, DATEFROMPARTS(YEAR(@today), MONTH(@today), 1));
SET @to = DATEADD(DAY, 1, CAST(@today AS DATETIME2(0)));
CREATE TABLE #agg (period_type VARCHAR(12), period_start DATETIME2(0), obis_code VARCHAR(20), [value] DECIMAL(18,4), sample_count INT);
CREATE TABLE #x (gdpr_request_id INT, status VARCHAR(20), readings_deleted INT);
CREATE TABLE #s (gdpr_request_id INT, status VARCHAR(20));
CREATE TABLE #login (user_id INT, role_code VARCHAR(20), full_name NVARCHAR(200), approval_status VARCHAR(20), organization_id INT);

BEGIN TRY
    INSERT INTO #agg EXEC dbo.sp_GetPremiseAggregates @c, @prem, 'MONTH', @from, @to;
    SELECT @n = COUNT(*), @tot = SUM([value]) FROM #agg;
    INSERT INTO @r VALUES ('0 before execution: MONTH totals, last 12 months', CONCAT(N'OK rows ', @n, N', total kWh ', @tot));
END TRY BEGIN CATCH INSERT INTO @r VALUES ('0 before execution: MONTH totals, last 12 months', CONCAT(N'ERROR ', ERROR_NUMBER(), N' ', ERROR_MESSAGE())); END CATCH
DELETE FROM #agg;

BEGIN TRANSACTION;
BEGIN TRY
    INSERT INTO #s EXEC dbo.sp_AdvanceGdprRequest @off2, @g, 'APPROVED', N'scenario check (rolled back)';
    INSERT INTO #x EXEC dbo.sp_ExecuteGdprRequest @off2, @g;
    INSERT INTO @r SELECT '1 request executed (officer2)', CONCAT(N'request ', gdpr_request_id, N' ', status, N', raw readings deleted ', readings_deleted) FROM #x;
END TRY BEGIN CATCH INSERT INTO @r VALUES ('1 request executed (officer2)', CONCAT(N'ERROR ', ERROR_NUMBER(), N' ', ERROR_MESSAGE())); END CATCH

IF XACT_STATE() = 1
BEGIN
    BEGIN TRY
        INSERT INTO #login EXEC dbo.sp_Login 'consumer11@example.cy', N'Passw0rd!23';
        INSERT INTO @r SELECT '2 consumer11 logs in (sp_Login)', CONCAT(N'OK user ', user_id, N' ', role_code, N' ', full_name) FROM #login;
    END TRY BEGIN CATCH INSERT INTO @r VALUES ('2 consumer11 logs in (sp_Login)', CONCAT(N'ERROR ', ERROR_NUMBER(), N' ', ERROR_MESSAGE())); END CATCH
END
IF XACT_STATE() = 1
BEGIN
    BEGIN TRY
        INSERT INTO #agg EXEC dbo.sp_GetPremiseAggregates @c, @prem, 'MONTH', @from, @to;
        SELECT @n = COUNT(*), @tot = SUM([value]) FROM #agg;
        INSERT INTO @r VALUES ('3 after execution: MONTH totals, last 12 months', CONCAT(N'OK rows ', @n, N', total kWh ', @tot));
    END TRY BEGIN CATCH INSERT INTO @r VALUES ('3 after execution: MONTH totals, last 12 months', CONCAT(N'ERROR ', ERROR_NUMBER(), N' ', ERROR_MESSAGE())); END CATCH
END
IF XACT_STATE() = 1
BEGIN
    DELETE FROM #agg;
    BEGIN TRY
        INSERT INTO #agg EXEC dbo.sp_GetPremiseAggregates @c, @prem, 'YEAR', '2022-01-01', @to;
        INSERT INTO @r SELECT '4 after execution: YEAR totals since 2022', CONCAT(N'OK rows ', COUNT(*)) FROM #agg;
    END TRY BEGIN CATCH INSERT INTO @r VALUES ('4 after execution: YEAR totals since 2022', CONCAT(N'ERROR ', ERROR_NUMBER(), N' ', ERROR_MESSAGE())); END CATCH
END
IF XACT_STATE() = 1
    INSERT INTO @r SELECT '4b after execution: raw readings of consumer11',
           CONCAT(N'older than 1 month ', SUM(CASE WHEN r.reading_timestamp < DATEADD(MONTH, -1, SYSUTCDATETIME()) THEN 1 ELSE 0 END),
                  N', in the last month ', SUM(CASE WHEN r.reading_timestamp >= DATEADD(MONTH, -1, SYSUTCDATETIME()) THEN 1 ELSE 0 END))
    FROM dbo.METER_READING AS r JOIN dbo.METER AS m ON m.meter_id = r.meter_id WHERE m.premise_id = @prem;
IF XACT_STATE() = 1
    INSERT INTO @r SELECT '5 after execution: account row', CONCAT(N'email ', email, N', is_active ', is_active, N', phone ', ISNULL(phone, N'NULL'), N', iban ', ISNULL(iban, 'NULL'), N', anonymized_at ', ISNULL(CONVERT(VARCHAR(19), anonymized_at, 120), 'NULL'))
    FROM dbo.USER_ACCOUNT WHERE user_id = @c;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
-- YEAR totals with real data: consumer12 (14 months of history, one final YEAR total), no access bought
DECLARE @c12 INT, @p12 INT;
SELECT @c12 = user_id FROM dbo.USER_ACCOUNT WHERE email = 'consumer12@example.cy';
SELECT @p12 = MIN(premise_id) FROM dbo.PREMISE WHERE user_id = @c12;
DELETE FROM #agg;
BEGIN TRY
    INSERT INTO #agg EXEC dbo.sp_GetPremiseAggregates @c12, @p12, 'YEAR', '2022-01-01', @to;
    INSERT INTO @r SELECT '7 consumer12: YEAR totals since 2022 (nothing bought)', CONCAT(N'OK rows ', COUNT(*), N', total kWh ', SUM([value])) FROM #agg;
END TRY BEGIN CATCH INSERT INTO @r VALUES ('7 consumer12: YEAR totals since 2022 (nothing bought)', CONCAT(N'ERROR ', ERROR_NUMBER(), N' ', ERROR_MESSAGE())); END CATCH
DELETE FROM #agg;
BEGIN TRY
    INSERT INTO #agg EXEC dbo.sp_GetPremiseAggregates @c12, @p12, 'MONTH', @from, @to;
    INSERT INTO @r SELECT '8 consumer12: MONTH totals, last 12 months (nothing bought)', CONCAT(N'OK rows ', COUNT(*), N', total kWh ', SUM([value])) FROM #agg;
END TRY BEGIN CATCH INSERT INTO @r VALUES ('8 consumer12: MONTH totals, last 12 months (nothing bought)', CONCAT(N'ERROR ', ERROR_NUMBER(), N' ', ERROR_MESSAGE())); END CATCH
INSERT INTO @r SELECT '6 rolled back: request status now', status FROM dbo.GDPR_REQUEST WHERE gdpr_request_id = @g;
SELECT step, outcome FROM @r ORDER BY step;
DROP TABLE #agg, #x, #s, #login;
