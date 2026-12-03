SET NOCOUNT ON;
DECLARE @o1 INT=(SELECT user_id FROM dbo.USER_ACCOUNT WHERE email='officer1@mdms.cy'), @o2 INT=(SELECT user_id FROM dbo.USER_ACCOUNT WHERE email='officer2@mdms.cy'),
        @dso INT=(SELECT user_id FROM dbo.USER_ACCOUNT WHERE email='dso@mdms.cy'), @tso INT=(SELECT user_id FROM dbo.USER_ACCOUNT WHERE email='tso@mdms.cy'),
        @t2 INT=(SELECT user_id FROM dbo.USER_ACCOUNT WHERE email='tech2@mdms.cy'), @t3 INT=(SELECT user_id FROM dbo.USER_ACCOUNT WHERE email='tech3@mdms.cy'),
        @t4 INT=(SELECT user_id FROM dbo.USER_ACCOUNT WHERE email='tech4@mdms.cy'), @doc INT, @m INT, @wo INT;
PRINT '== 1 tech4 approval';
WHILE EXISTS (SELECT 1 FROM dbo.DOCUMENT WHERE user_id=@t4 AND approval_status='PENDING')
BEGIN SELECT TOP 1 @doc=document_id FROM dbo.DOCUMENT WHERE user_id=@t4 AND approval_status='PENDING'; EXEC dbo.sp_DecideDocument @o1,@doc,'APPROVED',NULL; END
EXEC dbo.sp_DecideTechnician @o1,@t4,'APPROVED',N'ok';
PRINT '== 4b packets';
EXEC dbo.sp_IngestTelemetryPacket N'{"Meter_Network_ID":"NET-9999","Transmission_Timestamp":"2026-12-01T10:02:00Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-90,"Telemetry_Payload":[{"obis":"1.8.0","value":120.5,"unit":"kWh"}]}';
EXEC dbo.sp_IngestTelemetryPacket N'{"Meter_Network_ID":"NET-0103","Transmission_Timestamp":"2026-12-01T10:02:00Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-88,"Telemetry_Payload":[{"obis":"1.8.0","value":15.2,"unit":"kWh"},{"obis":"32.7.0","value":231,"unit":"V"}]}';
PRINT '== 2 confirm meter';
SELECT @m=meter_id FROM dbo.METER WHERE serial_number='SN-2026-0103';
WHILE EXISTS (SELECT 1 FROM dbo.DOCUMENT WHERE meter_id=@m AND approval_status='PENDING')
BEGIN SELECT TOP 1 @doc=document_id FROM dbo.DOCUMENT WHERE meter_id=@m AND approval_status='PENDING'; EXEC dbo.sp_DecideDocument @o2,@doc,'APPROVED',NULL; END
EXEC dbo.sp_ConfirmMeter @o2,@m,'APPROVE',NULL;
SELECT @wo=MAX(work_order_id) FROM dbo.WORK_ORDER WHERE meter_id=@m;
EXEC dbo.sp_CompleteWorkOrder @t3,@wo,N'done',NULL,NULL;
PRINT '== 4a VEE';
DECLARE @f DATETIME2(0)=CAST(DATEADD(DAY,-1,CAST(SYSUTCDATETIME() AS DATE)) AS DATETIME2(0)); DECLARE @t DATETIME2(0)=DATEADD(MINUTE,1425,@f), @d DATE=@f;
EXEC dbo.sp_RunVEE @dso,@f,@t,NULL;
SELECT reading_timestamp, status, vee_rule, delta_value FROM dbo.METER_READING WHERE status IN ('SUSPECT','ESTIMATED') AND obis_code='1.8.0' ORDER BY reading_timestamp;
DECLARE @r BIGINT, @fix DECIMAL(18,4);
SELECT @r=r.reading_id, @fix=(SELECT (p.value+n.value)/2 FROM dbo.METER_READING p, dbo.METER_READING n WHERE p.meter_id=r.meter_id AND p.obis_code=r.obis_code AND p.reading_timestamp=DATEADD(MINUTE,-15,r.reading_timestamp) AND n.meter_id=r.meter_id AND n.obis_code=r.obis_code AND n.reading_timestamp=DATEADD(MINUTE,15,r.reading_timestamp))
FROM dbo.METER_READING r WHERE r.status='SUSPECT' AND r.vee_rule='SPIKE';
EXEC dbo.sp_EditReading @dso,@r,@fix,N'spike';
WHILE EXISTS (SELECT 1 FROM dbo.METER_READING WHERE status='SUSPECT') BEGIN SELECT TOP 1 @r=reading_id FROM dbo.METER_READING WHERE status='SUSPECT'; EXEC dbo.sp_AcceptSuspectReading @o1,@r,N'ok'; END
EXEC dbo.sp_FinalizeReadings @o1,@d,NULL;
EXEC dbo.sp_BuildTransformerAggregates @dso,@d,0;
EXEC dbo.sp_RefreshTransformerState @tso,NULL;
PRINT '== 3 replacement';
DECLARE @old INT=(SELECT meter_id FROM dbo.METER WHERE serial_number='SN-2025-0102');
SELECT @wo=MAX(work_order_id) FROM dbo.WORK_ORDER WHERE meter_id=@old AND work_type='REPLACEMENT';
DECLARE @type INT=(SELECT meter_type_id FROM dbo.METER_TYPE WHERE type_name='Single-Phase 1x60A');
EXEC dbo.sp_StartWorkOrder @t2,@wo;
EXEC dbo.sp_ReplaceMeter @t2,@wo,@old,'SN-2026-0202','NET-0202','FW-1.0.0','NB_IOT',34.660,33.020,@type,NULL;
DECLARE @new INT=(SELECT meter_id FROM dbo.METER WHERE serial_number='SN-2026-0202');
EXEC dbo.sp_AddMeterDocument @t2,@new,'CALIBRATION_CERT','CAL-202','2026-12-01','2031-12-01','/uploads/meters/cal_202.pdf';
EXEC dbo.sp_AddMeterDocument @t2,@new,'CE_DECLARATION','CE-202','2026-12-01',NULL,'/uploads/meters/ce_202.pdf';
EXEC dbo.sp_AddMeterDocument @t2,@new,'ENCRYPTION_CERT','ENC-202','2026-12-01','2028-12-01','/uploads/meters/enc_202.pdf';
WHILE EXISTS (SELECT 1 FROM dbo.DOCUMENT WHERE meter_id=@new AND approval_status='PENDING')
BEGIN SELECT TOP 1 @doc=document_id FROM dbo.DOCUMENT WHERE meter_id=@new AND approval_status='PENDING'; EXEC dbo.sp_DecideDocument @o2,@doc,'APPROVED',NULL; END
EXEC dbo.sp_ConfirmMeter @o2,@new,'APPROVE',NULL;
EXEC dbo.sp_CompleteWorkOrder @t2,@wo,N'replaced',NULL,NULL;
SELECT m.serial_number, m.status, a.period_type, COUNT(a.aggregate_id) n FROM dbo.METER m LEFT JOIN dbo.AGGREGATE a ON a.meter_id=m.meter_id WHERE m.premise_id=(SELECT premise_id FROM dbo.METER WHERE meter_id=@old) GROUP BY m.serial_number,m.status,a.period_type;
PRINT '== 5 GDPR';
DECLARE @g INT=(SELECT TOP 1 gdpr_request_id FROM dbo.GDPR_REQUEST WHERE request_type='RIGHT_TO_BE_FORGOTTEN' ORDER BY gdpr_request_id DESC);
DECLARE @u INT=(SELECT user_id FROM dbo.GDPR_REQUEST WHERE gdpr_request_id=@g);
SELECT 'before' x,(SELECT email FROM dbo.USER_ACCOUNT WHERE user_id=@u) email,(SELECT COUNT(*) FROM dbo.METER_READING r JOIN dbo.METER m ON m.meter_id=r.meter_id JOIN dbo.PREMISE p ON p.premise_id=m.premise_id WHERE p.user_id=@u) readings;
BEGIN TRY EXEC dbo.sp_AdvanceGdprRequest @o1,@g,'APPROVED',NULL; PRINT 'FAIL: same officer allowed'; END TRY BEGIN CATCH PRINT 'OK two-person rule: '+ERROR_MESSAGE(); END CATCH
EXEC dbo.sp_AdvanceGdprRequest @o2,@g,'APPROVED',N'final';
EXEC dbo.sp_ExecuteGdprRequest @o2,@g;
SELECT 'after' x,(SELECT email FROM dbo.USER_ACCOUNT WHERE user_id=@u) email,(SELECT COUNT(*) FROM dbo.METER_READING r JOIN dbo.METER m ON m.meter_id=r.meter_id JOIN dbo.PREMISE p ON p.premise_id=m.premise_id WHERE p.user_id=@u) readings,
 (SELECT COUNT(*) FROM dbo.AGGREGATE a JOIN dbo.METER m ON m.meter_id=a.meter_id JOIN dbo.PREMISE p ON p.premise_id=m.premise_id WHERE p.user_id=@u) aggs,
 (SELECT COUNT(*) FROM dbo.PAYMENT y JOIN dbo.BILL b ON b.bill_id=y.bill_id WHERE b.user_id=@u) payments;
SELECT match_status, COUNT(*) FROM dbo.TELEMETRY_PACKET GROUP BY match_status;
PRINT '== done';
