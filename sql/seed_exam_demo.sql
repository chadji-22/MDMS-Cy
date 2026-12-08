/* ============================================================================
   EPL342 - Databases  |  MDMS-Cy  |  Group 10
   sql/seed_exam_demo.sql  -  "ready-to-demo" state for the oral exam
   Run AFTER build_all.sql + import.sql, on the database used in the exam. Run it once; see the end of this header if a run stops.

   import.sql already gives: one account per role (password Passw0rd!23), the transformer tree
   L4 -> L3 -> L2 -> L1 with meters on every L1, about 15,000 rows. This script adds the pending
   workflows that the exam brief asks for:
     1. tech1-3 available for the next 3 weeks (so jobs can be assigned live)
     2. tech4@mdms.cy registered with 3 documents, WAITING for officer approval
     3. consumer13: meter SN-2026-0103 installed, 3 certificates uploaded, WAITING for officer confirmation
        (its network id NET-0103 gives the QUARANTINED packet of the failure demo)
     4. consumer11: RIGHT_TO_BE_FORGOTTEN request at PRE_APPROVED (the final approval must come from officer2);
        the consumer has 15-min readings older than 1 month, DAY/MONTH aggregates, a bill and 2 payments,
        and one raw day yesterday (final refinement 12/2026: after the execution the old raw readings are gone,
        yesterday's stay, and consumer11 still logs in and sees the monthly totals)
     5. consumer12: meter SN-2025-0102 ACTIVE for 14 months (DAY/MONTH/YEAR aggregates, 14 monthly bills,
        13 paid) and a REPLACEMENT work order already ACCEPTED by tech2
     6. meter SN-2026-0006: one day (yesterday) of RAW readings, still PENDING, with a 2-slot gap and a spike,
        ready for sp_RunVEE
     6b. (final refinement 12/2026) two failed packets already logged: NET-9999 (no such meter, UNMATCHED) and
        NET-0103 (meter of step 3, not confirmed yet, QUARANTINED); more can be sent live in the exam

   Everything goes through the stored procedures, as in import.sql, except two documented direct writes
   (same precedent as sp_GenerateSyntheticData, procedures_12_generator.sql):
     * installed_at / activated_at of the meters of steps 4 and 5 are moved back in time;
     * the 14 months of history of step 5 are inserted as final DAY / MONTH / YEAR aggregates
       (a year of 15-min readings does not fit in the 27 MB of the course database).
   Each section is skipped when its result already exists. A section that fails half way stops the script
   (sqlcmd -b) and CANNOT be repaired by hand: users, bills and payments cannot be deleted (TR no_delete triggers)
   and final aggregates are immutable. Recovery = build_all.sql + import.sql + this script again.
   A rehearsal uses the scenarios up (approve, confirm, execute, replace, VEE); afterwards rebuild the same way.
   Run it 1-2 days before the exam: "yesterday" (raw batch) and the 21-day availability depend on the run date.
   Run:  sqlcmd -S <server> -U <login> -d <database> -C -I -b -i sql/seed_exam_demo.sql
   ============================================================================ */
SET NOCOUNT ON;
GO

/* 0. Space and prerequisites ------------------------------------------------- */
SELECT name AS [file], CAST(size * 8 / 1024.0 AS DECIMAL(9,2)) AS size_mb,
       CAST(FILEPROPERTY(name, 'SpaceUsed') * 8 / 1024.0 AS DECIMAL(9,2)) AS used_mb,
       CASE WHEN max_size < 0 THEN NULL ELSE CAST(CAST(max_size AS BIGINT) * 8 / 1024.0 AS DECIMAL(12,2)) END AS max_mb
FROM sys.database_files;
IF NOT EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer2@mdms.cy')
   OR NOT EXISTS (SELECT 1 FROM [dbo].[METER] WHERE serial_number = 'SN-2026-0006')
    RAISERROR('seed_exam_demo.sql: the import.sql data is missing - run build_all.sql and import.sql first. Nothing is done.', 16, 1);
GO

/* 1. tech1-3 available today and the next 21 days (08:00-16:00 in their district) ---------------- */
IF NOT EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer2@mdms.cy') SET NOEXEC ON;
GO
BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH;
DECLARE @today DATE = CAST(SYSUTCDATETIME() AS DATE), @day DATE, @k INT = 0, @t1 INT, @t2 INT, @t3 INT;
SELECT @t1 = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'tech1@mdms.cy';
SELECT @t2 = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'tech2@mdms.cy';
SELECT @t3 = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'tech3@mdms.cy';
WHILE @k <= 21
BEGIN
    SET @day = DATEADD(DAY, @k, @today);
    EXEC [dbo].[sp_SetAvailability] @t1, @day, '08:00', '16:00', N'Λευκωσία';
    EXEC [dbo].[sp_SetAvailability] @t2, @day, '08:00', '16:00', N'Λεμεσός';
    EXEC [dbo].[sp_SetAvailability] @t3, @day, '08:00', '16:00', N'Λάρνακα';
    SET @k = @k + 1;
END
PRINT '1. availability of tech1-3 set until ' + CONVERT(VARCHAR(10), DATEADD(DAY, 21, @today), 120);
GO
SET NOEXEC OFF;
GO

/* 2. tech4: registered, 3 documents uploaded, NOT approved   [§2.1 p.7; UC-09] ------------------- */
IF NOT EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer2@mdms.cy')
   OR EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'tech4@mdms.cy') SET NOEXEC ON;
GO
BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH;
DECLARE @pw NVARCHAR(128) = N'Passw0rd!23', @tech INT;
-- the photo re-uses demo photo 1 (deploy/demo-photos/a4c78555d496add94275d4eef635fa5d.jpg) so the review page shows an image
EXEC [dbo].[sp_RegisterTechnician] 'tech4@mdms.cy', @pw, N'Κυριάκος Ματθαίου', '99300004', '1995-07-08',
     'technician-photos/a4c78555d496add94275d4eef635fa5d.jpg', N'Ηλεκτρολόγος Β΄';
SELECT @tech = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'tech4@mdms.cy';
EXEC [dbo].[sp_AddTechnicianDocument] @tech, 'ID_CARD',           'ID-100004',  '2021-05-10', '2031-05-10', '/uploads/tech/id_4.pdf';
EXEC [dbo].[sp_AddTechnicianDocument] @tech, 'INSTALLER_LICENSE', 'LIC-200004', '2025-02-01', '2030-02-01', '/uploads/tech/licence_4.pdf';
EXEC [dbo].[sp_AddTechnicianDocument] @tech, 'TRAINING_CERT',     'TRN-300004', '2025-06-15', NULL,         '/uploads/tech/training_4.pdf';
PRINT '2. tech4@mdms.cy registered, waiting for approval';
GO
SET NOEXEC OFF;
GO

/* 3. consumer13: meter installed with 3 certificates, WAITING for the officer   [§2.3 p.7-8; UC-10] -- */
IF NOT EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer2@mdms.cy')
   OR EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'consumer13@example.cy') SET NOEXEC ON;
GO
BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH;
DECLARE @pw NVARCHAR(128) = N'Passw0rd!23', @today DATE = CAST(SYSUTCDATETIME() AS DATE);
DECLARE @off1 INT, @tech INT, @sup1 INT, @type1 INT, @c INT, @premise INT, @wo INT, @meter INT,
        @start DATETIME2(0), @finish DATETIME2(0);
SELECT @off1 = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer1@mdms.cy';
SELECT @tech = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'tech3@mdms.cy';
SELECT @sup1 = organization_id FROM [dbo].[ORGANIZATION] WHERE name = N'EAC Supply';
SELECT @type1 = meter_type_id FROM [dbo].[METER_TYPE] WHERE type_name = 'Single-Phase 1x60A';

EXEC [dbo].[sp_RegisterConsumer] 'consumer13@example.cy', @pw, N'Θεόδωρος Μαρκίδης', '99400013', 'CY81002001280000001200527612', 1, 0;
SELECT @c = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'consumer13@example.cy';
EXEC [dbo].[sp_AddPremise] @c, N'Οδός Ζήνωνος Κιτιέως 21', 34.890, 33.610, 'RESIDENTIAL',
     N'Λάρνακα', N'Λάρνακα', N'Σωτήρος', '6023', 'NONE', @sup1;
SELECT @premise = MAX(premise_id) FROM [dbo].[PREMISE] WHERE user_id = @c;

EXEC [dbo].[sp_CreateWorkOrder] @off1, 'INSTALLATION', @premise, NULL, NULL, N'Εγκατάσταση έξυπνου μετρητή (νέα παροχή)', NULL, NULL;
SELECT @wo = MAX(work_order_id) FROM [dbo].[WORK_ORDER] WHERE premise_id = @premise;
SET @start  = DATEADD(HOUR, 14, CAST(DATEADD(DAY, 1, @today) AS DATETIME2(0)));
SET @finish = DATEADD(HOUR, 1, @start);
EXEC [dbo].[sp_AssignWorkOrder] @off1, @wo, @tech, @start, @finish;
EXEC [dbo].[sp_AcceptWorkOrder] @tech, @wo;
EXEC [dbo].[sp_StartWorkOrder]  @tech, @wo;
EXEC [dbo].[sp_InstallMeter] @tech, @wo, 'SN-2026-0103', 'NET-0103', 'FW-1.0.0', 'NB_IOT', 34.890, 33.610, @type1,
     '/uploads/meters/install_103.jpg', NULL;
SELECT @meter = meter_id FROM [dbo].[METER] WHERE serial_number = 'SN-2026-0103';
EXEC [dbo].[sp_AddMeterDocument] @tech, @meter, 'CALIBRATION_CERT', 'CAL-103', '2026-11-20', '2031-11-20', '/uploads/meters/cal_103.pdf';
EXEC [dbo].[sp_AddMeterDocument] @tech, @meter, 'CE_DECLARATION',   'CE-103',  '2026-11-20', NULL,         '/uploads/meters/ce_103.pdf';
EXEC [dbo].[sp_AddMeterDocument] @tech, @meter, 'ENCRYPTION_CERT',  'ENC-103', '2026-11-20', '2028-11-20', '/uploads/meters/enc_103.pdf';
-- stops here: documents PENDING, meter PENDING, work order IN_PROGRESS
PRINT '3. meter SN-2026-0103 (NET-0103) installed, waiting for the officer';
GO
SET NOEXEC OFF;
GO

/* 4. consumer11: readings older than 1 month, aggregates, bill + payments, RTBF at PRE_APPROVED
      [§1.4 p.6-7; UC-07] ------------------------------------------------------------------------ */
IF NOT EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer2@mdms.cy')
   OR EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'consumer11@example.cy') SET NOEXEC ON;
GO
BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH;
DECLARE @pw NVARCHAR(128) = N'Passw0rd!23', @today DATE = CAST(SYSUTCDATETIME() AS DATE);
DECLARE @admin INT, @off1 INT, @off2 INT, @tech INT, @sup1 INT, @sup1_user INT, @type1 INT,
        @c INT, @premise INT, @wo INT, @meter INT, @doc INT, @start DATETIME2(0), @finish DATETIME2(0);
SELECT @admin = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'admin@mdms.cy';
SELECT @off1 = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer1@mdms.cy';
SELECT @off2 = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer2@mdms.cy';
SELECT @tech = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'tech1@mdms.cy';
SELECT @sup1 = organization_id FROM [dbo].[ORGANIZATION] WHERE name = N'EAC Supply';
SELECT @sup1_user = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'billing@eacsupply.cy';
SELECT @type1 = meter_type_id FROM [dbo].[METER_TYPE] WHERE type_name = 'Single-Phase 1x60A';

-- the two data days: the last two days of the month before last, so always older than 1 month
DECLARE @d_last DATE = EOMONTH(@today, -2);
DECLARE @d_first DATE = DATEADD(DAY, -1, @d_last);
DECLARE @t0 DATETIME2(0) = CAST(@d_first AS DATETIME2(0));
DECLARE @t_end DATETIME2(0) = DATEADD(MINUTE, -15, DATEADD(DAY, 2, @t0));

EXEC [dbo].[sp_RegisterConsumer] 'consumer11@example.cy', @pw, N'Ραφαήλ Αθανασίου', '99400011', 'CY38002001280000001200527610', 1, 1;
SELECT @c = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'consumer11@example.cy';
EXEC [dbo].[sp_AddPremise] @c, N'Οδός Μακεδονίας 17', 35.110, 33.260, 'RESIDENTIAL',
     N'Λευκωσία', N'Στρόβολος', N'Άγιος Δημήτριος', '2018', 'NONE', @sup1;
SELECT @premise = MAX(premise_id) FROM [dbo].[PREMISE] WHERE user_id = @c;

EXEC [dbo].[sp_CreateWorkOrder] @off1, 'INSTALLATION', @premise, NULL, NULL, N'Εγκατάσταση έξυπνου μετρητή', NULL, NULL;
SELECT @wo = MAX(work_order_id) FROM [dbo].[WORK_ORDER] WHERE premise_id = @premise;
SET @start  = DATEADD(HOUR, 14, CAST(DATEADD(DAY, 1, @today) AS DATETIME2(0)));
SET @finish = DATEADD(HOUR, 1, @start);
EXEC [dbo].[sp_AssignWorkOrder] @off1, @wo, @tech, @start, @finish;
EXEC [dbo].[sp_AcceptWorkOrder] @tech, @wo;
EXEC [dbo].[sp_StartWorkOrder]  @tech, @wo;
EXEC [dbo].[sp_InstallMeter] @tech, @wo, 'SN-2026-0101', 'NET-0101', 'FW-1.0.0', 'NB_IOT', 35.110, 33.260, @type1,
     '/uploads/meters/install_101.jpg', NULL;
SELECT @meter = meter_id FROM [dbo].[METER] WHERE serial_number = 'SN-2026-0101';
EXEC [dbo].[sp_AddMeterDocument] @tech, @meter, 'CALIBRATION_CERT', 'CAL-101', '2026-08-01', '2031-08-01', '/uploads/meters/cal_101.pdf';
EXEC [dbo].[sp_AddMeterDocument] @tech, @meter, 'CE_DECLARATION',   'CE-101',  '2026-08-01', NULL,         '/uploads/meters/ce_101.pdf';
EXEC [dbo].[sp_AddMeterDocument] @tech, @meter, 'ENCRYPTION_CERT',  'ENC-101', '2026-08-01', '2028-08-01', '/uploads/meters/enc_101.pdf';
WHILE EXISTS (SELECT 1 FROM [dbo].[DOCUMENT] WHERE meter_id = @meter AND approval_status = 'PENDING')
BEGIN
    SELECT TOP (1) @doc = document_id FROM [dbo].[DOCUMENT] WHERE meter_id = @meter AND approval_status = 'PENDING' ORDER BY document_id;
    EXEC [dbo].[sp_DecideDocument] @off2, @doc, 'APPROVED', NULL;
END
EXEC [dbo].[sp_ConfirmMeter] @off2, @meter, 'APPROVE', N'Τα πιστοποιητικά ελέγχθηκαν';
EXEC [dbo].[sp_CompleteWorkOrder] @tech, @wo, N'Ο μετρητής εγκαταστάθηκε και επικοινωνεί.', '/uploads/evidence/install_101.jpg', NULL;

-- DIRECT WRITE (demo set-up): the meter has been in service since the day before its first data day
EXEC [dbo].[sp__SetActor] @admin, 'DEMO_SEED';
UPDATE [dbo].[METER]
   SET installed_at = DATEADD(HOUR, 9,  CAST(DATEADD(DAY, -1, @d_first) AS DATETIME2(0))),
       activated_at = DATEADD(HOUR, 13, CAST(DATEADD(DAY, -1, @d_first) AS DATETIME2(0)))
 WHERE meter_id = @meter;
EXEC [dbo].[sp__Log] 'DEMO_BACKDATE', 'METER', @meter, NULL, NULL, N'exam demo set-up: installation moved before the first data day';
UPDATE [dbo].[WORK_ORDER]                                          -- its installation job, on the same day
   SET created_at      = DATEADD(HOUR, -48, m.installed_at),
       scheduled_start = m.installed_at,
       scheduled_end   = DATEADD(HOUR, 1, m.installed_at),
       completed_at    = DATEADD(HOUR, 2, m.installed_at)
FROM [dbo].[WORK_ORDER] AS w JOIN [dbo].[METER] AS m ON m.meter_id = w.meter_id
WHERE w.work_order_id = @wo;

-- two days of packets in the Appendix format, through the normal ingestion
DECLARE @json NVARCHAR(MAX);
WITH d AS (SELECT v FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS x(v)),
slots AS (SELECT TOP (192) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n FROM d AS a CROSS JOIN d AS b CROSS JOIN d AS e),
base AS (SELECT n, DATEADD(MINUTE, 15 * n, @t0) AS ts,
                0.18 + 0.02 * (n % 9) + CASE WHEN (n % 96) BETWEEN 72 AND 88 THEN 0.20 ELSE 0 END AS imp
         FROM slots),
reg AS (SELECT n, ts, 3000.0 + SUM(imp) OVER (ORDER BY n ROWS UNBOUNDED PRECEDING) AS r180 FROM base)
SELECT @json = N'[' + STRING_AGG(CAST(CONCAT(
           N'{"Meter_Network_ID":"NET-0101","Transmission_Timestamp":"', CONVERT(VARCHAR(19), DATEADD(MINUTE, 2, ts), 126),
           N'Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":', -85 - (n % 10),
           N',"Telemetry_Payload":[{"obis":"1.8.0","value":', CAST(r180 AS DECIMAL(18,4)), N',"unit":"kWh"}',
           N',{"obis":"32.7.0","value":', 228 + (n % 5), N',"unit":"V"}]}') AS NVARCHAR(MAX)), N',')
           WITHIN GROUP (ORDER BY n) + N']'
FROM reg;
EXEC [dbo].[sp_IngestTelemetryBatch] @off1, @json;
EXEC [dbo].[sp_RunVEE] @off1, @t0, @t_end, @meter;
EXEC [dbo].[sp_FinalizeReadings] @off1, @d_first, @meter;
EXEC [dbo].[sp_FinalizeReadings] @off1, @d_last, @meter;         -- last day of the month: the MONTH aggregate follows


-- the bill of that month (the supplier's monthly run), paid in two instalments
DECLARE @year INT = YEAR(@d_last), @month INT = MONTH(@d_last);
DECLARE @bill INT, @amount DECIMAL(12,2), @half DECIMAL(12,2), @rest DECIMAL(12,2);
EXEC [dbo].[sp_IssueMonthlyBills] @sup1_user, @year, @month, NULL;
SELECT @bill = bill_id, @amount = amount
FROM [dbo].[BILL]
WHERE premise_id = @premise AND period_start = DATEFROMPARTS(@year, @month, 1) AND status <> 'CANCELLED';
IF @bill IS NULL
    THROW 54101, 'seed_exam_demo.sql: no bill was issued for consumer11 (no final MONTH aggregate?).', 1;
SET @half = ROUND(@amount / 2, 2);
SET @rest = @amount - @half;
EXEC [dbo].[sp_PayBill] @c, @bill, @half, 'CARD',          'TXN-DEMO-0101A';
EXEC [dbo].[sp_PayBill] @c, @bill, @rest, 'BANK_TRANSFER', 'TXN-DEMO-0101B';

-- final refinement 12/2026: one raw day yesterday (inside the last month), so the purge visibly keeps it
DECLARE @y0 DATETIME2(0) = CAST(DATEADD(DAY, -1, @today) AS DATETIME2(0)), @r0 DECIMAL(18,4);
SELECT @r0 = MAX([value]) + 40 FROM [dbo].[METER_READING] WHERE meter_id = @meter AND obis_code = '1.8.0';
WITH d AS (SELECT v FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS x(v)),
slots AS (SELECT TOP (96) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n FROM d AS a CROSS JOIN d AS b),
base AS (SELECT n, DATEADD(MINUTE, 15 * n, @y0) AS ts,
                0.18 + 0.02 * (n % 9) + CASE WHEN n BETWEEN 72 AND 88 THEN 0.20 ELSE 0 END AS imp
         FROM slots),
reg AS (SELECT n, ts, @r0 + SUM(imp) OVER (ORDER BY n ROWS UNBOUNDED PRECEDING) AS r180 FROM base)
SELECT @json = N'[' + STRING_AGG(CAST(CONCAT(
           N'{"Meter_Network_ID":"NET-0101","Transmission_Timestamp":"', CONVERT(VARCHAR(19), DATEADD(MINUTE, 2, ts), 126),
           N'Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":', -85 - (n % 10),
           N',"Telemetry_Payload":[{"obis":"1.8.0","value":', CAST(r180 AS DECIMAL(18,4)), N',"unit":"kWh"}',
           N',{"obis":"32.7.0","value":', 228 + (n % 5), N',"unit":"V"}]}') AS NVARCHAR(MAX)), N',')
           WITHIN GROUP (ORDER BY n) + N']'
FROM reg;
EXEC [dbo].[sp_IngestTelemetryBatch] @off1, @json;

-- the right-to-be-forgotten request, taken to PRE_APPROVED by officer1.
-- In the exam officer2 (two-person rule) gives APPROVED and runs sp_ExecuteGdprRequest.
DECLARE @gdpr INT;
EXEC [dbo].[sp_SubmitGdprRequest] @c, 'RIGHT_TO_BE_FORGOTTEN', NULL;
SELECT @gdpr = MAX(gdpr_request_id) FROM [dbo].[GDPR_REQUEST] WHERE user_id = @c;
EXEC [dbo].[sp_AdvanceGdprRequest] @off1, @gdpr, 'UNDER_REVIEW', NULL;
EXEC [dbo].[sp_AdvanceGdprRequest] @off1, @gdpr, 'PRE_APPROVED', N'Ο λογαριασμός είναι εξοφλημένος· καμία εκκρεμής υποχρέωση';
PRINT '4. consumer11: RTBF request ' + CAST(@gdpr AS VARCHAR(12)) + ' at PRE_APPROVED; readings of '
      + CONVERT(VARCHAR(10), @d_first, 120) + ' and ' + CONVERT(VARCHAR(10), @d_last, 120);
GO
SET NOEXEC OFF;
GO

/* 5. consumer12: meter in service for 14 months, ready for replacement   [§2.3 p.8; UC-11] --------- */
IF NOT EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer2@mdms.cy')
   OR EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'consumer12@example.cy') SET NOEXEC ON;
GO
BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH;
DECLARE @pw NVARCHAR(128) = N'Passw0rd!23', @today DATE = CAST(SYSUTCDATETIME() AS DATE);
DECLARE @admin INT, @off1 INT, @off2 INT, @tech INT, @sup2 INT, @sup2_user INT, @type1 INT,
        @c INT, @premise INT, @wo INT, @meter INT, @doc INT, @start DATETIME2(0), @finish DATETIME2(0);
SELECT @admin = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'admin@mdms.cy';
SELECT @off1 = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer1@mdms.cy';
SELECT @off2 = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer2@mdms.cy';
SELECT @tech = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'tech2@mdms.cy';
SELECT @sup2 = organization_id FROM [dbo].[ORGANIZATION] WHERE name = N'GreenEnergy Supply';
SELECT @sup2_user = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'billing@greenenergy.cy';
SELECT @type1 = meter_type_id FROM [dbo].[METER_TYPE] WHERE type_name = 'Single-Phase 1x60A';
DECLARE @act DATE = DATEADD(MONTH, -14, @today);                 -- the day the meter went into service

EXEC [dbo].[sp_RegisterConsumer] 'consumer12@example.cy', @pw, N'Λουκία Σεργίου', '99400012', 'CY11002001280000001200527611', 1, 0;
SELECT @c = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'consumer12@example.cy';
EXEC [dbo].[sp_AddPremise] @c, N'Οδός Γλάδστωνος 40', 34.660, 33.020, 'RESIDENTIAL',
     N'Λεμεσός', N'Λεμεσός', N'Καθολική', '3030', 'NONE', @sup2;
SELECT @premise = MAX(premise_id) FROM [dbo].[PREMISE] WHERE user_id = @c;

EXEC [dbo].[sp_CreateWorkOrder] @off1, 'INSTALLATION', @premise, NULL, NULL, N'Εγκατάσταση έξυπνου μετρητή', NULL, NULL;
SELECT @wo = MAX(work_order_id) FROM [dbo].[WORK_ORDER] WHERE premise_id = @premise;
SET @start  = DATEADD(HOUR, 13, CAST(DATEADD(DAY, 1, @today) AS DATETIME2(0)));
SET @finish = DATEADD(HOUR, 1, @start);
EXEC [dbo].[sp_AssignWorkOrder] @off1, @wo, @tech, @start, @finish;
EXEC [dbo].[sp_AcceptWorkOrder] @tech, @wo;
EXEC [dbo].[sp_StartWorkOrder]  @tech, @wo;
EXEC [dbo].[sp_InstallMeter] @tech, @wo, 'SN-2025-0102', 'NET-0102', 'FW-0.9.4', 'NB_IOT', 34.660, 33.020, @type1,
     '/uploads/meters/install_102.jpg', NULL;
SELECT @meter = meter_id FROM [dbo].[METER] WHERE serial_number = 'SN-2025-0102';
EXEC [dbo].[sp_AddMeterDocument] @tech, @meter, 'CALIBRATION_CERT', 'CAL-102', '2025-09-01', '2030-09-01', '/uploads/meters/cal_102.pdf';
EXEC [dbo].[sp_AddMeterDocument] @tech, @meter, 'CE_DECLARATION',   'CE-102',  '2025-09-01', NULL,         '/uploads/meters/ce_102.pdf';
EXEC [dbo].[sp_AddMeterDocument] @tech, @meter, 'ENCRYPTION_CERT',  'ENC-102', '2025-09-01', '2027-09-01', '/uploads/meters/enc_102.pdf';
WHILE EXISTS (SELECT 1 FROM [dbo].[DOCUMENT] WHERE meter_id = @meter AND approval_status = 'PENDING')
BEGIN
    SELECT TOP (1) @doc = document_id FROM [dbo].[DOCUMENT] WHERE meter_id = @meter AND approval_status = 'PENDING' ORDER BY document_id;
    EXEC [dbo].[sp_DecideDocument] @off2, @doc, 'APPROVED', NULL;
END
EXEC [dbo].[sp_ConfirmMeter] @off2, @meter, 'APPROVE', N'Τα πιστοποιητικά ελέγχθηκαν';
EXEC [dbo].[sp_CompleteWorkOrder] @tech, @wo, N'Ο μετρητής εγκαταστάθηκε και επικοινωνεί.', '/uploads/evidence/install_102.jpg', NULL;

-- DIRECT WRITES (demo set-up, see the header): in service since @act, with 14 months of final aggregates
BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH;
EXEC [dbo].[sp__SetActor] @admin, 'DEMO_SEED';
UPDATE [dbo].[METER]
   SET installed_at = DATEADD(HOUR, 9,  CAST(@act AS DATETIME2(0))),
       activated_at = DATEADD(HOUR, 13, CAST(@act AS DATETIME2(0)))
 WHERE meter_id = @meter;
EXEC [dbo].[sp__Log] 'DEMO_BACKDATE', 'METER', @meter, NULL, NULL, N'exam demo set-up: in service for 14 months (aggregates loaded directly)';
UPDATE [dbo].[WORK_ORDER]                                          -- its installation job, on the same day
   SET created_at      = DATEADD(HOUR, -48, m.installed_at),
       scheduled_start = m.installed_at,
       scheduled_end   = DATEADD(HOUR, 1, m.installed_at),
       completed_at    = DATEADD(HOUR, 2, m.installed_at)
FROM [dbo].[WORK_ORDER] AS w JOIN [dbo].[METER] AS m ON m.meter_id = w.meter_id
WHERE w.work_order_id = @wo;

DECLARE @now DATETIME2(0) = SYSUTCDATETIME();
DECLARE @days INT = DATEDIFF(DAY, @act, @today) - 1;            -- the full days after activation, up to yesterday
WITH d AS (SELECT v FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS x(v)),
tally AS (SELECT TOP (@days) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n FROM d AS a CROSS JOIN d AS b CROSS JOIN d AS e),
days AS (SELECT CAST(DATEADD(DAY, n, @act) AS DATETIME2(0)) AS dd FROM tally)
INSERT INTO [dbo].[AGGREGATE] (period_type, period_start, [value], sample_count, is_final, calculated_at, meter_id, obis_code)
SELECT 'DAY', dd,
       -- about 6 - 14 kWh a day: more in summer (air conditioning), a little noise
       CAST(9.0 + 3.0 * COS(2 * PI() * (DATEPART(DAYOFYEAR, dd) - 205) / 365.0)
            + (ABS(CHECKSUM(dd, @meter)) % 200) / 100.0 AS DECIMAL(20,4)),
       96, 1,
       CASE WHEN DATEADD(MINUTE, 90, DATEADD(DAY, 1, dd)) < @now THEN DATEADD(MINUTE, 90, DATEADD(DAY, 1, dd)) ELSE @now END,
       @meter, '1.8.0'
FROM days;

INSERT INTO [dbo].[AGGREGATE] (period_type, period_start, [value], sample_count, is_final, calculated_at, meter_id, obis_code)
SELECT 'MONTH', CAST(DATEFROMPARTS(YEAR(period_start), MONTH(period_start), 1) AS DATETIME2(0)),
       SUM([value]), COUNT(*), 1, MAX(calculated_at), @meter, '1.8.0'
FROM [dbo].[AGGREGATE]
WHERE meter_id = @meter AND period_type = 'DAY' AND obis_code = '1.8.0'
  AND period_start < CAST(DATEFROMPARTS(YEAR(@today), MONTH(@today), 1) AS DATETIME2(0))
GROUP BY YEAR(period_start), MONTH(period_start);

INSERT INTO [dbo].[AGGREGATE] (period_type, period_start, [value], sample_count, is_final, calculated_at, meter_id, obis_code)
SELECT 'YEAR', CAST(DATEFROMPARTS(YEAR(period_start), 1, 1) AS DATETIME2(0)),
       SUM([value]), COUNT(*), 1, MAX(calculated_at), @meter, '1.8.0'
FROM [dbo].[AGGREGATE]
WHERE meter_id = @meter AND period_type = 'MONTH' AND obis_code = '1.8.0' AND YEAR(period_start) < YEAR(@today)
GROUP BY YEAR(period_start);

-- one bill per month through the supplier's monthly run; all paid except the latest
DECLARE @ms DATE = DATEFROMPARTS(YEAR(@act), MONTH(@act), 1);
DECLARE @cur DATE = DATEFROMPARTS(YEAR(@today), MONTH(@today), 1);
DECLARE @y INT, @m INT, @bill INT, @amount DECIMAL(12,2), @i INT = 0, @ref VARCHAR(60);
WHILE @ms < @cur
BEGIN
    BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH;
    SELECT @y = YEAR(@ms), @m = MONTH(@ms);
    EXEC [dbo].[sp_IssueMonthlyBills] @sup2_user, @y, @m, NULL;
    SET @ms = DATEADD(MONTH, 1, @ms);
END

DECLARE c_b CURSOR LOCAL FAST_FORWARD FOR
    SELECT bill_id, amount FROM [dbo].[BILL]
    WHERE premise_id = @premise AND status = 'ISSUED' AND amount > 0
      AND period_start < (SELECT MAX(period_start) FROM [dbo].[BILL] WHERE premise_id = @premise)
    ORDER BY period_start;
OPEN c_b;
FETCH NEXT FROM c_b INTO @bill, @amount;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @i = @i + 1;
    SET @ref = 'TXN-DEMO-0102-' + RIGHT('00' + CAST(@i AS VARCHAR(3)), 2);
    EXEC [dbo].[sp_PayBill] @c, @bill, @amount, 'DIRECT_DEBIT', @ref;
    FETCH NEXT FROM c_b INTO @bill, @amount;
END
CLOSE c_b; DEALLOCATE c_b;

-- the REPLACEMENT job: created by officer1, assigned to tech2 (Limassol), accepted.
-- In the exam tech2 runs sp_ReplaceMeter (SSMS: there is no web page for it), then officer2 confirms the new meter.
EXEC [dbo].[sp_CreateWorkOrder] @off1, 'REPLACEMENT', NULL, @meter, NULL,
     N'Αντικατάσταση μετρητή σε λειτουργία 14 μηνών (παλιό υλικολογισμικό FW-0.9.4)', NULL, NULL;
SELECT @wo = MAX(work_order_id) FROM [dbo].[WORK_ORDER] WHERE meter_id = @meter AND work_type = 'REPLACEMENT';
SET @start  = DATEADD(HOUR, 15, CAST(DATEADD(DAY, 1, @today) AS DATETIME2(0)));
SET @finish = DATEADD(HOUR, 1, @start);
EXEC [dbo].[sp_AssignWorkOrder] @off1, @wo, @tech, @start, @finish;
EXEC [dbo].[sp_AcceptWorkOrder] @tech, @wo;
PRINT '5. meter SN-2025-0102 in service since ' + CONVERT(VARCHAR(10), @act, 120) + '; replacement job '
      + CAST(@wo AS VARCHAR(12)) + ' accepted by tech2';
GO
SET NOEXEC OFF;
GO

/* 6. one day of RAW readings with a gap and a spike, waiting for VEE   [§3.1-3.2 p.8-9; UC-15, UC-16]
      meter SN-2026-0006 (NET-0006), yesterday: slots 40 and 41 missing (10:00, 10:15),
      slot 60 (15:00) register 25.4 kWh too high for one slot (the example of the spec) ---------------- */
IF NOT EXISTS (SELECT 1 FROM [dbo].[USER_ACCOUNT] WHERE email = 'officer2@mdms.cy')
   OR EXISTS (SELECT 1 FROM [dbo].[METER_READING] AS r JOIN [dbo].[METER] AS m ON m.meter_id = r.meter_id
              WHERE m.serial_number = 'SN-2026-0006'
                AND (r.status = 'PENDING'                 -- a raw batch is already waiting (seeded on an earlier day)
                     OR r.reading_timestamp >= CAST(DATEADD(DAY, -1, CAST(SYSUTCDATETIME() AS DATE)) AS DATETIME2(0))))
    SET NOEXEC ON;
GO
BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH;
DECLARE @dso INT, @meter INT, @base DECIMAL(18,4);
DECLARE @t0 DATETIME2(0) = CAST(DATEADD(DAY, -1, CAST(SYSUTCDATETIME() AS DATE)) AS DATETIME2(0));
SELECT @dso = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'dso@mdms.cy';
SELECT @meter = meter_id FROM [dbo].[METER] WHERE serial_number = 'SN-2026-0006';
SELECT @base = ISNULL(MAX([value]), 6000) + 12.5 FROM [dbo].[METER_READING] WHERE meter_id = @meter AND obis_code = '1.8.0';

DECLARE @json NVARCHAR(MAX);
WITH d AS (SELECT v FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS x(v)),
slots AS (SELECT TOP (96) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n FROM d AS a CROSS JOIN d AS b),
base AS (SELECT n, DATEADD(MINUTE, 15 * n, @t0) AS ts,
                0.20 + 0.02 * (n % 10) + CASE WHEN n BETWEEN 72 AND 88 THEN 0.15 ELSE 0 END AS imp
         FROM slots),
reg AS (SELECT n, ts,
               @base + SUM(imp) OVER (ORDER BY n ROWS UNBOUNDED PRECEDING)
                     + CASE WHEN n = 60 THEN 25.4 ELSE 0 END AS r180     -- the spike
        FROM base)
SELECT @json = N'[' + STRING_AGG(CAST(CONCAT(
           N'{"Meter_Network_ID":"NET-0006","Transmission_Timestamp":"', CONVERT(VARCHAR(19), DATEADD(MINUTE, 2, ts), 126),
           N'Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":', -80 - (n % 15),
           N',"Telemetry_Payload":[{"obis":"1.8.0","value":', CAST(r180 AS DECIMAL(18,4)), N',"unit":"kWh"}',
           N',{"obis":"32.7.0","value":', 227 + (n % 7), N',"unit":"V"}]}') AS NVARCHAR(MAX)), N',')
           WITHIN GROUP (ORDER BY n) + N']'
FROM reg
WHERE n NOT IN (40, 41);                                                   -- the gap
EXEC [dbo].[sp_IngestTelemetryBatch] @dso, @json;
PRINT '6. raw day ' + CONVERT(VARCHAR(10), @t0, 120) + ' of SN-2026-0006 ingested, PENDING (VEE window '
      + CONVERT(VARCHAR(16), @t0, 120) + ' - ' + CONVERT(VARCHAR(16), DATEADD(MINUTE, 1425, @t0), 120) + ' UTC)';
GO
SET NOEXEC OFF;
GO

/* 6b. Failure-logging demo: one packet for a meter that does not exist, one for the unconfirmed meter of step 3 */
IF EXISTS (SELECT 1 FROM [dbo].[TELEMETRY_PACKET] WHERE meter_network_id = 'NET-9999') SET NOEXEC ON;
GO
DECLARE @dso INT, @ts VARCHAR(19) = CONVERT(VARCHAR(19), DATEADD(MINUTE, 602, CAST(DATEADD(DAY, -1, CAST(SYSUTCDATETIME() AS DATE)) AS DATETIME2(0))), 126);
SELECT @dso = user_id FROM [dbo].[USER_ACCOUNT] WHERE email = 'dso@mdms.cy';
DECLARE @json NVARCHAR(MAX) = N'['
  + N'{"Meter_Network_ID":"NET-9999","Transmission_Timestamp":"' + @ts + N'Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-90,"Telemetry_Payload":[{"obis":"1.8.0","value":120.5,"unit":"kWh"}]},'
  + N'{"Meter_Network_ID":"NET-0103","Transmission_Timestamp":"' + @ts + N'Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-88,"Telemetry_Payload":[{"obis":"1.8.0","value":15.2,"unit":"kWh"},{"obis":"32.7.0","value":231,"unit":"V"}]}]';
EXEC [dbo].[sp_IngestTelemetryBatch] @dso, @json;
PRINT '6b. failed packets logged: NET-9999 (UNMATCHED), NET-0103 (QUARANTINED)';
GO
SET NOEXEC OFF;
GO

/* 7. What the exam needs: the ids and windows to type --------------------------------------------- */
SELECT 'pending technician' AS scenario, CAST(u.user_id AS VARCHAR(12)) AS id, u.email AS detail, u.approval_status AS state
FROM [dbo].[USER_ACCOUNT] AS u WHERE u.email = 'tech4@mdms.cy'
UNION ALL
SELECT 'meter waiting for confirmation', CAST(m.meter_id AS VARCHAR(12)), m.serial_number + ' / ' + m.network_id, m.status
FROM [dbo].[METER] AS m WHERE m.serial_number = 'SN-2026-0103'
UNION ALL
SELECT 'meter to replace', CAST(m.meter_id AS VARCHAR(12)),
       m.serial_number + ' since ' + CONVERT(VARCHAR(10), m.activated_at, 120)
       + ', DAY aggregates ' + CAST((SELECT COUNT(*) FROM [dbo].[AGGREGATE] WHERE meter_id = m.meter_id AND period_type = 'DAY') AS VARCHAR(10))
       + ', bills ' + CAST((SELECT COUNT(*) FROM [dbo].[BILL] WHERE premise_id = m.premise_id) AS VARCHAR(10)), m.status
FROM [dbo].[METER] AS m WHERE m.serial_number = 'SN-2025-0102'
UNION ALL
SELECT 'replacement work order', CAST(w.work_order_id AS VARCHAR(12)), 'old meter ' + CAST(w.meter_id AS VARCHAR(12)) + ', technician tech2', w.status
FROM [dbo].[WORK_ORDER] AS w JOIN [dbo].[METER] AS m ON m.meter_id = w.meter_id
WHERE m.serial_number = 'SN-2025-0102' AND w.work_type = 'REPLACEMENT'
UNION ALL
SELECT 'raw readings for VEE', CAST(m.meter_id AS VARCHAR(12)),
       'SN-2026-0006, ' + CONVERT(VARCHAR(16), MIN(r.reading_timestamp), 120) + ' - ' + CONVERT(VARCHAR(16), MAX(r.reading_timestamp), 120)
       + ', ' + CAST(COUNT(*) AS VARCHAR(10)) + ' readings', 'PENDING'
FROM [dbo].[METER_READING] AS r JOIN [dbo].[METER] AS m ON m.meter_id = r.meter_id
WHERE m.serial_number = 'SN-2026-0006' AND r.status = 'PENDING'
GROUP BY m.meter_id
UNION ALL
SELECT 'failed packet (failure log)', CAST(t.packet_id AS VARCHAR(12)), t.meter_network_id, t.match_status
FROM [dbo].[TELEMETRY_PACKET] AS t WHERE t.match_status IN ('UNMATCHED', 'QUARANTINED')
UNION ALL
SELECT 'GDPR right to be forgotten', CAST(g.gdpr_request_id AS VARCHAR(12)),
       'consumer11: readings older than 1 month ' + CAST((SELECT COUNT(*) FROM [dbo].[METER_READING] AS r JOIN [dbo].[METER] AS m ON m.meter_id = r.meter_id
                                                           JOIN [dbo].[PREMISE] AS p ON p.premise_id = m.premise_id
                                                           WHERE p.user_id = g.user_id AND r.reading_timestamp < DATEADD(MONTH, -1, SYSUTCDATETIME())) AS VARCHAR(10))
       + ', in the last month ' + CAST((SELECT COUNT(*) FROM [dbo].[METER_READING] AS r JOIN [dbo].[METER] AS m ON m.meter_id = r.meter_id
                                        JOIN [dbo].[PREMISE] AS p ON p.premise_id = m.premise_id
                                        WHERE p.user_id = g.user_id AND r.reading_timestamp >= DATEADD(MONTH, -1, SYSUTCDATETIME())) AS VARCHAR(10))
       + ', aggregates ' + CAST((SELECT COUNT(*) FROM [dbo].[AGGREGATE] AS a JOIN [dbo].[METER] AS m ON m.meter_id = a.meter_id
                                 JOIN [dbo].[PREMISE] AS p ON p.premise_id = m.premise_id WHERE p.user_id = g.user_id) AS VARCHAR(10))
       + ', payments ' + CAST((SELECT COUNT(*) FROM [dbo].[PAYMENT] AS y JOIN [dbo].[BILL] AS b ON b.bill_id = y.bill_id
                               WHERE b.user_id = g.user_id) AS VARCHAR(10)), g.status
FROM [dbo].[GDPR_REQUEST] AS g JOIN [dbo].[USER_ACCOUNT] AS u ON u.user_id = g.user_id
WHERE u.email = 'consumer11@example.cy' AND g.request_type = 'RIGHT_TO_BE_FORGOTTEN';

SELECT SUM(p.rows) AS total_rows_all_tables
FROM sys.tables AS t JOIN sys.partitions AS p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
WHERE t.is_ms_shipped = 0 AND t.schema_id = SCHEMA_ID('dbo')
  AND t.name NOT LIKE 'L8[_]%' AND t.name NOT IN ('DEPARTMENT', 'DEPENDENT', 'EMPLOYEE', 'PROJECT', 'sysdiagrams');   -- not the lab tables
SELECT name AS [file], CAST(FILEPROPERTY(name, 'SpaceUsed') * 8 / 1024.0 AS DECIMAL(9,2)) AS used_mb FROM sys.database_files;
PRINT 'seed_exam_demo.sql finished.';
GO
