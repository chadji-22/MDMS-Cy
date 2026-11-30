/* ============================================================================
   EPL342 - Databases  |  MDMS-Cy  |  Group 10
   NF_proof_do_not_split.sql  -  Empirical Proof for Keeping Performance-Critical Tables Unsplit

   PURPOSE:
     Read-only T-SQL benchmark (uses only SELECT + tempdb #sim_* tables; never mutates
     production tables) that empirically proves why 5 high-frequency / OLAP-bridge tables
     MUST NOT be decomposed or stripped of precomputed/merged columns during 3NF refactoring:
       PROOF 1 : METER_READING          - keeping delta_value + VEE columns inline (IX1/IX2)
       PROOF 2 : TRANSFORMER_CURRENT_STATE - keeping materialized hierarchy state vs live rollup
       PROOF 3 : AGGREGATE              - keeping materialized DAY/MONTH/YEAR sums vs raw scan
       PROOF 4 : USER_ACCOUNT           - single-table EER mapping vs 5-table subtype split
       PROOF 5 : TELEMETRY_PACKET       - keeping atomic raw_payload vs per-OBIS child table writes

   HOW TO RUN:
     Run on the large synthetic dataset (after import.sql + c1_large_set.sql) in SSMS or sqlcmd.
     Turn on "Include Actual Execution Plan" (Ctrl+M) in SSMS to inspect Scan vs Seek & Joins.
     Read the printed SET STATISTICS IO, TIME output and the summary #proof_results table.
   ============================================================================ */
SET NOCOUNT ON;
GO

IF OBJECT_ID('tempdb..#proof_results') IS NOT NULL DROP TABLE #proof_results;
CREATE TABLE #proof_results (
    proof_id      VARCHAR(10)   NOT NULL,
    table_name    VARCHAR(40)   NOT NULL,
    variant       VARCHAR(60)   NOT NULL,
    elapsed_ms    DECIMAL(12,3) NOT NULL,
    result_rows   INT           NOT NULL,
    notes         NVARCHAR(200) NOT NULL
);
GO

/* ============================================================================
   PROOF 1: METER_READING — Why delta_value and VEE columns MUST stay inline
   Compare:
     (1A) CURRENT: Uses covering index IX_METER_READING_obis_slot (delta_value + status inline)
     (1B) IF delta_value WERE REMOVED: Must recompute delta via LAG() over cumulative [value]
     (1C) IF VEE (status/is_final) WERE SPLIT into #sim_vee_result: Forces join on every slot query
   ============================================================================ */
PRINT '=== PROOF 1: METER_READING (inline delta_value & VEE vs split/recomputed) ===';

DECLARE @ref DATETIME2(0) = (
    SELECT MAX(reading_timestamp)
    FROM [dbo].[METER_READING]
    WHERE obis_code = '1.8.0' AND status IN ('VALID', 'ESTIMATED', 'EDITED')
);
DECLARE @from6h DATETIME2(0) = DATEADD(HOUR, -6, @ref);
DECLARE @t0 DATETIME2(7), @n INT;

-- Build simulated split VEE table in tempdb (1:1 copy of VEE columns)
IF OBJECT_ID('tempdb..#sim_vee') IS NOT NULL DROP TABLE #sim_vee;
SELECT reading_id, status, original_value, vee_rule, is_final, finalized_at
INTO #sim_vee
FROM [dbo].[METER_READING];
ALTER TABLE #sim_vee ADD CONSTRAINT PK_sim_vee PRIMARY KEY CLUSTERED (reading_id);

-- Warm buffer cache
SELECT @n = COUNT(*) FROM [dbo].[METER_READING];

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

-- (1A) Current schema: covering Index Seek on IX_METER_READING_obis_slot (no key lookup, no LAG)
PRINT '--- 1A: CURRENT METER_READING (covering IX1, delta_value + status inline) ---';
SET @t0 = SYSDATETIME();
SELECT r.reading_timestamp, m.transformer_id,
       SUM(ISNULL(r.delta_value, 0)) AS kwh,
       COUNT(DISTINCT r.meter_id) AS meter_count
INTO #p1a
FROM [dbo].[METER_READING] AS r
JOIN [dbo].[METER] AS m ON m.meter_id = r.meter_id
WHERE r.obis_code IN ('1.8.0', '2.8.0')
  AND r.reading_timestamp >= @from6h AND r.reading_timestamp < @ref
  AND r.status <> 'SUSPECT'
GROUP BY r.reading_timestamp, m.transformer_id
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT INTO #proof_results VALUES ('1A', 'METER_READING', 'CURRENT (inline delta_value + status, IX1)',
    DATEDIFF(MICROSECOND, @t0, SYSDATETIME()) / 1000.0, @n, N'Single covering Index Seek; 0 key lookups');

-- (1B) Simulated removal of derived delta_value: requires LAG() over preceding slot + table/PK read of [value]
PRINT '--- 1B: WITHOUT delta_value (must compute value - LAG(value) over window) ---';
SET @t0 = SYSDATETIME();
WITH ordered AS (
    SELECT r.meter_id, r.obis_code, r.reading_timestamp, r.status,
           r.[value] - LAG(r.[value]) OVER (PARTITION BY r.meter_id, r.obis_code ORDER BY r.reading_timestamp) AS calc_delta
    FROM [dbo].[METER_READING] AS r
    WHERE r.obis_code IN ('1.8.0', '2.8.0')
      AND r.reading_timestamp >= DATEADD(MINUTE, -15, @from6h) AND r.reading_timestamp < @ref
)
SELECT o.reading_timestamp, m.transformer_id,
       SUM(ISNULL(o.calc_delta, 0)) AS kwh,
       COUNT(DISTINCT o.meter_id) AS meter_count
INTO #p1b
FROM ordered AS o
JOIN [dbo].[METER] AS m ON m.meter_id = o.meter_id
WHERE o.reading_timestamp >= @from6h AND o.status <> 'SUSPECT'
GROUP BY o.reading_timestamp, m.transformer_id
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT INTO #proof_results VALUES ('1B', 'METER_READING', 'WITHOUT delta_value (LAG window + Sort)',
    DATEDIFF(MICROSECOND, @t0, SYSDATETIME()) / 1000.0, @n, N'Breaks IX1 covering; adds Sort + Window Spool + key lookups');

-- (1C) Simulated VEE split: must JOIN METER_READING with #sim_vee on reading_id
PRINT '--- 1C: WITH VEE SPLIT into separate table (#sim_vee JOIN) ---';
SET @t0 = SYSDATETIME();
SELECT r.reading_timestamp, m.transformer_id,
       SUM(ISNULL(r.delta_value, 0)) AS kwh,
       COUNT(DISTINCT r.meter_id) AS meter_count
INTO #p1c
FROM [dbo].[METER_READING] AS r
JOIN #sim_vee AS v ON v.reading_id = r.reading_id
JOIN [dbo].[METER] AS m ON m.meter_id = r.meter_id
WHERE r.obis_code IN ('1.8.0', '2.8.0')
  AND r.reading_timestamp >= @from6h AND r.reading_timestamp < @ref
  AND v.status <> 'SUSPECT'
GROUP BY r.reading_timestamp, m.transformer_id
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT INTO #proof_results VALUES ('1C', 'METER_READING', 'SPLIT VEE table (extra JOIN on reading_id)',
    DATEDIFF(MICROSECOND, @t0, SYSDATETIME()) / 1000.0, @n, N'Breaks IX2 filtered index (WHERE is_final=0); adds join per reading');

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DROP TABLE #p1a, #p1b, #p1c, #sim_vee;
GO

/* ============================================================================
   PROOF 2: TRANSFORMER_CURRENT_STATE — Materialized state vs live recursive tree rollup
   Compare:
     (2A) CURRENT: Direct read from TRANSFORMER_CURRENT_STATE (what sp_GetTransformerState uses)
     (2B) IF REMOVED: Live recursive CTE over TRANSFORMER + join to METER + METER_READING
   ============================================================================ */
PRINT '=== PROOF 2: TRANSFORMER_CURRENT_STATE (materialized vs live rollup) ===';

DECLARE @t0 DATETIME2(7), @n INT;
DECLARE @ref DATETIME2(0) = (SELECT MAX(reference_15_min) FROM [dbo].[TRANSFORMER_CURRENT_STATE]);

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

PRINT '--- 2A: CURRENT TRANSFORMER_CURRENT_STATE (direct lookup) ---';
SET @t0 = SYSDATETIME();
SELECT t.transformer_id, t.name, t.[level], s.obis_code, s.sum_value, s.meter_count
INTO #p2a
FROM [dbo].[TRANSFORMER] AS t
JOIN [dbo].[TRANSFORMER_CURRENT_STATE] AS s ON s.transformer_id = t.transformer_id
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT INTO #proof_results VALUES ('2A', 'TRANSFORMER_CURRENT_STATE', 'CURRENT (precomputed state table)',
    DATEDIFF(MICROSECOND, @t0, SYSDATETIME()) / 1000.0, @n, N'O(transformers) read; zero contention with ingestion');

PRINT '--- 2B: WITHOUT TRANSFORMER_CURRENT_STATE (live recursive CTE + METER_READING scan) ---';
SET @t0 = SYSDATETIME();
WITH tree AS (
    SELECT transformer_id AS ancestor_id, transformer_id AS leaf_id
    FROM [dbo].[TRANSFORMER]
    UNION ALL
    SELECT tr.ancestor_id, c.transformer_id
    FROM tree AS tr
    JOIN [dbo].[TRANSFORMER] AS c ON c.parent_transformer_id = tr.leaf_id
)
SELECT tr.ancestor_id AS transformer_id, r.obis_code,
       SUM(ISNULL(r.delta_value, 0)) AS sum_value,
       COUNT(DISTINCT r.meter_id) AS meter_count
INTO #p2b
FROM tree AS tr
JOIN [dbo].[METER] AS m ON m.transformer_id = tr.leaf_id
JOIN [dbo].[METER_READING] AS r ON r.meter_id = m.meter_id
WHERE r.obis_code IN ('1.8.0', '2.8.0')
  AND r.reading_timestamp = @ref
  AND r.status IN ('VALID', 'ESTIMATED', 'EDITED')
GROUP BY tr.ancestor_id, r.obis_code
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT INTO #proof_results VALUES ('2B', 'TRANSFORMER_CURRENT_STATE', 'WITHOUT table (live recursive CTE rollup)',
    DATEDIFF(MICROSECOND, @t0, SYSDATETIME()) / 1000.0, @n, N'Scales with 400k meters on every dashboard refresh + contention');

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DROP TABLE #p2a, #p2b;
GO

/* ============================================================================
   PROOF 3: AGGREGATE — Materialized DAY totals vs live aggregation over METER_READING
   ============================================================================ */
PRINT '=== PROOF 3: AGGREGATE (materialized DAY sums vs live METER_READING GROUP BY) ===';

DECLARE @t0 DATETIME2(7), @n INT;
DECLARE @from DATETIME2(0), @to DATETIME2(0);
SELECT @from = CAST(MIN(reading_timestamp) AS DATE), @to = DATEADD(DAY, 1, CAST(MAX(reading_timestamp) AS DATE))
FROM [dbo].[METER_READING];

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

PRINT '--- 3A: CURRENT AGGREGATE (precomputed DAY rows) ---';
SET @t0 = SYSDATETIME();
SELECT a.meter_id, a.period_start, a.obis_code, a.[value], a.sample_count
INTO #p3a
FROM [dbo].[AGGREGATE] AS a
WHERE a.meter_id IS NOT NULL AND a.period_type = 'DAY' AND a.is_final = 1
  AND a.period_start >= @from AND a.period_start < @to
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT INTO #proof_results VALUES ('3A', 'AGGREGATE', 'CURRENT (materialized DAY aggregates)',
    DATEDIFF(MICROSECOND, @t0, SYSDATETIME()) / 1000.0, @n, N'96x fewer rows than 15-min readings; survives 3-year GDPR purge');

PRINT '--- 3B: WITHOUT AGGREGATE (live GROUP BY over METER_READING) ---';
SET @t0 = SYSDATETIME();
SELECT r.meter_id, CAST(CAST(r.reading_timestamp AS DATE) AS DATETIME2(0)) AS period_start,
       r.obis_code, SUM(ISNULL(r.delta_value, 0)) AS [value], COUNT(*) AS sample_count
INTO #p3b
FROM [dbo].[METER_READING] AS r
WHERE r.is_final = 1 AND r.obis_code IN ('1.8.0', '2.8.0')
  AND r.reading_timestamp >= @from AND r.reading_timestamp < @to
GROUP BY r.meter_id, CAST(r.reading_timestamp AS DATE), r.obis_code
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT INTO #proof_results VALUES ('3B', 'AGGREGATE', 'WITHOUT table (live scan of METER_READING)',
    DATEDIFF(MICROSECOND, @t0, SYSDATETIME()) / 1000.0, @n, N'Scans entire raw table; impossible after 3-year/1-month purge');

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DROP TABLE #p3a, #p3b;
GO

/* ============================================================================
   PROOF 4: USER_ACCOUNT — Single-table EER mapping vs 4-subtype split
   Compare:
     (4A) CURRENT: 1 seek on USER_ACCOUNT (used by sp_Login + all 118 sp__AssertRole calls)
     (4B) IF SPLIT into #sim_base + #sim_consumer + #sim_technician + #sim_org_user:
          Full profile lookup / login requires LEFT JOIN across subtype tables
   ============================================================================ */
PRINT '=== PROOF 4: USER_ACCOUNT (single-table EER vs subtype split) ===';

IF OBJECT_ID('tempdb..#sim_user') IS NOT NULL DROP TABLE #sim_user;
IF OBJECT_ID('tempdb..#sim_cons') IS NOT NULL DROP TABLE #sim_cons;
IF OBJECT_ID('tempdb..#sim_tech') IS NOT NULL DROP TABLE #sim_tech;
IF OBJECT_ID('tempdb..#sim_orgu') IS NOT NULL DROP TABLE #sim_orgu;

SELECT user_id, email, full_name, phone, role_code, approval_status, is_active INTO #sim_user FROM [dbo].[USER_ACCOUNT];
SELECT user_id, iban, notify_email, notify_sms INTO #sim_cons FROM [dbo].[USER_ACCOUNT] WHERE role_code = 'CONSUMER';
SELECT user_id, birth_date, photo_path, specialty INTO #sim_tech FROM [dbo].[USER_ACCOUNT] WHERE role_code = 'TECHNICIAN';
SELECT user_id, organization_id INTO #sim_orgu FROM [dbo].[USER_ACCOUNT] WHERE role_code IN ('SUPPLIER', 'AGGREGATOR');

ALTER TABLE #sim_user ADD CONSTRAINT PK_su PRIMARY KEY (user_id);
ALTER TABLE #sim_cons ADD CONSTRAINT PK_sc PRIMARY KEY (user_id);
ALTER TABLE #sim_tech ADD CONSTRAINT PK_st PRIMARY KEY (user_id);
ALTER TABLE #sim_orgu ADD CONSTRAINT PK_so PRIMARY KEY (user_id);

DECLARE @t0 DATETIME2(7), @n INT;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

PRINT '--- 4A: CURRENT USER_ACCOUNT (single table, 0 joins) ---';
SET @t0 = SYSDATETIME();
SELECT user_id, email, full_name, role_code, organization_id, iban, specialty
INTO #p4a
FROM [dbo].[USER_ACCOUNT]
WHERE is_active = 1
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT INTO #proof_results VALUES ('4A', 'USER_ACCOUNT', 'CURRENT (single-table EER, 0 joins)',
    DATEDIFF(MICROSECOND, @t0, SYSDATETIME()) / 1000.0, @n, N'1 table access; instructor-approved 09/11; already 3NF');

PRINT '--- 4B: SPLIT USER_ACCOUNT (3 LEFT JOINs to reconstruct user profile) ---';
SET @t0 = SYSDATETIME();
SELECT u.user_id, u.email, u.full_name, u.role_code, o.organization_id, c.iban, t.specialty
INTO #p4b
FROM #sim_user AS u
LEFT JOIN #sim_cons AS c ON c.user_id = u.user_id
LEFT JOIN #sim_tech AS t ON t.user_id = u.user_id
LEFT JOIN #sim_orgu AS o ON o.user_id = u.user_id
WHERE u.is_active = 1
OPTION (RECOMPILE);
SET @n = @@ROWCOUNT;
INSERT INTO #proof_results VALUES ('4B', 'USER_ACCOUNT', 'SPLIT into 4 subtype tables (3 LEFT JOINs)',
    DATEDIFF(MICROSECOND, @t0, SYSDATETIME()) / 1000.0, @n, N'Violates Lecture 21 Informal Guideline: avoid excessive joins');

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
DROP TABLE #p4a, #p4b, #sim_user, #sim_cons, #sim_tech, #sim_orgu;
GO

/* ============================================================================
   PROOF 5: TELEMETRY_PACKET — Storage & write amplification if raw_payload were split
   ============================================================================ */
PRINT '=== PROOF 5: TELEMETRY_PACKET (storage amplification calculation) ===';
INSERT INTO #proof_results (proof_id, table_name, variant, elapsed_ms, result_rows, notes)
SELECT '5A', 'TELEMETRY_PACKET', 'CURRENT (atomic raw_payload + METER_READING)',
       0, COUNT(*),
       N'1 write/packet; matched OBIS pairs already 1NF/3NF in METER_READING; COMM_ERROR unparseable'
FROM [dbo].[TELEMETRY_PACKET];

INSERT INTO #proof_results (proof_id, table_name, variant, elapsed_ms, result_rows, notes)
SELECT '5B', 'TELEMETRY_PACKET', 'IF SPLIT into PACKET_ITEM child table',
       0, (SELECT COUNT(*) FROM [dbo].[METER_READING] WHERE packet_id IS NOT NULL),
       N'Duplicates every reading row (2x writes + 2x last-page contention + exceeds 27 MB UCY cap)'
FROM (SELECT 1 AS x) AS d;
GO

/* ============================================================================
   SUMMARY TABLE
   ============================================================================ */
SELECT proof_id, table_name, variant, elapsed_ms, result_rows, notes
FROM #proof_results
ORDER BY proof_id;
GO
