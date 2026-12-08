# Oral exam: ready-to-demo state

Prepare once, before the exam, on the database the exam uses:

1. `build_all.sql`, then `import.sql`. This loads the base data set: about 15,000 rows, every role, and the transformer tree L4 → L3 → L2 → L1.
2. `sql/seed_exam_demo.sql`. This adds the pending workflows below. It prints the ids at the end (section 7).

```
sqlcmd -S "mssql.cs.ucy.ac.cy\SQL2025" -U <login> -d <database> -C -I -b -i sql/seed_exam_demo.sql
```

All times are UTC. Both course databases (SQL2025 and 2022) were rebuilt and seeded again on **8/12/2026 (UTC)** for the
2nd submission (final refinement: monthly totals stay visible after GDPR); the dates below are from that run.
Row count after the seed: **17,483** on both servers.
The state is valid until **29/12**, when the technicians' availability ends. The ids are the same on both servers.
If you seed **your own** database on another day, the ids stay the same but the dates move: use the dates the seed prints at the end (section 7), not the ones below.

**Do not rehearse on the exam database.** Approving, confirming,
executing, replacing or running VEE uses a scenario up, and the seed will not recreate it. If that happens, or if the
seed stops half way, the only way back is a full rebuild: `build_all.sql`, then `import.sql`, then the seed. Deleting the
rows by hand is blocked by the no-delete triggers and the immutable aggregates.

## Demo accounts (password `Passw0rd!23` for all)

| Role | Login | Notes |
|---|---|---|
| Consumer (simple) | `consumer1@example.cy` | 2 premises, bills and payments |
| Consumer (prosumer) | `consumer2@example.cy` | premise with NET_METERING (export 2.8.0) |
| Field technician | `tech1@mdms.cy` (Nicosia), `tech2@mdms.cy` (Limassol), `tech3@mdms.cy` (Larnaca) | approved, available for the next 3 weeks |
| System officer (ΛΣ) | `officer1@mdms.cy`, `officer2@mdms.cy` | GDPR final approval needs the *other* officer |
| DSO | `dso@mdms.cy` | |
| TSO | `tso@mdms.cy` | |
| Supplier | `billing@eacsupply.cy`, `billing@greenenergy.cy` | |
| Aggregator | `desk@flexpool.cy` | |
| Administrator | `admin@mdms.cy` | |

| Consumer after GDPR | `consumer11@example.cy` | RTBF request 3 waiting for the final approval (section 5); can still log in after it |

Do not demo as `consumer9` (retention reduced) or `consumer10` (already forgotten; it can still log in and see its totals).

## Pending workflows

### 1. Technician waiting for approval: `tech4@mdms.cy` (user 22)
Log in as officer1 and open the technician review page. Approve the 3 documents (ID card, licence, training), then the technician.

### 2. Meter waiting for confirmation: `SN-2026-0103` (meter 13) (network id `NET-0103`, consumer13, Larnaca)
Show the failure log **first**, while the meter is still PENDING (see 4b). Then, as officer, open the meter review page, approve the 3 certificates and confirm the meter. It becomes ACTIVE and telemetry is accepted.

### 3. Meter older than 1 year to replace: `SN-2025-0102` (meter 15, in service since 2025-10-08; work order 16)
The meter has been in service for 14 months, with DAY/MONTH/YEAR aggregates and 14 monthly bills (13 paid). A REPLACEMENT job is already ACCEPTED by tech2.
1. **tech2** → My Jobs → job 16 → **Replace meter**. The form shows the old meter, with its coordinates and type prefilled. Enter serial `SN-2026-0202`, network id `NET-0202`, firmware `FW-1.0.0`, then **Replace meter**. The old meter becomes REMOVED and the new one PENDING, and the page moves on to its certificates.
2. **tech2** uploads the 3 certificates (calibration, CE, encryption; PDF files).
3. **officer2** → meter review of the new meter → approve the 3 certificates → **Activate meter**.
4. **tech2** → My Jobs → Start (if not started) → Complete job 16 with findings.

The history is kept: the old meter's aggregates and bills stay on the premise. Show it with:
```sql
SELECT m.serial_number, m.status, a.period_type, COUNT(a.aggregate_id) AS aggregates
FROM dbo.METER AS m LEFT JOIN dbo.AGGREGATE AS a ON a.meter_id = m.meter_id
WHERE m.premise_id = (SELECT premise_id FROM dbo.METER WHERE serial_number = 'SN-2025-0102')
GROUP BY m.serial_number, m.status, a.period_type;
```
SSMS fallback for step 1 (the same procedure the page calls):
```sql
DECLARE @t2 INT  = (SELECT user_id FROM dbo.USER_ACCOUNT WHERE email = 'tech2@mdms.cy');
DECLARE @type INT = (SELECT meter_type_id FROM dbo.METER_TYPE WHERE type_name = 'Single-Phase 1x60A');
EXEC dbo.sp_ReplaceMeter @t2, 16, 15, 'SN-2026-0202', 'NET-0202', 'FW-1.0.0', 'NB_IOT', 34.660, 33.020, @type, NULL;
```

### 4a. Raw batch with a gap and a spike, ready for VEE: meter `SN-2026-0006` (id 6), day 2026-12-07
- 94 packets were ingested, giving 188 readings (1.8.0 and 32.7.0) that are still PENDING. Slots 10:00 and 10:15 are missing (the gap). The 15:00 register is 25.4 kWh too high (the spike).
- Log in as DSO or officer and open the VEE page. Use **First slot = 2026-12-07 00:00** and **Last slot = 2026-12-07 23:45**. The page defaults to *today*, so change both.
- Expected result: 2 ESTIMATED (linear interpolation), 2 SUSPECT (SPIKE at 15:00, and NEGATIVE_DELTA at 15:15 because the register comes back down), the rest VALID.
- Then, on the suspects page: the DSO edits the spike, and the officer accepts the 15:15 reading. On the finalize page, finalize the day and build the transformer aggregates. Finally the TSO refreshes the state of the tree on the TSO home page.

### 4b. Packets that fail: already logged, and more can be sent on the ingest page (DSO/officer, "One packet")
The seed already stored one of each (packets 2688 NET-9999 UNMATCHED and 2689 NET-0103 QUARANTINED; import.sql adds
2304 NET-UNKNOWN-999), so the failure log is not empty. To show it live, send these again:

Unknown meter, stored as UNMATCHED:
```json
{"Meter_Network_ID":"NET-9999","Transmission_Timestamp":"2026-12-01T10:02:00Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-90,"Telemetry_Payload":[{"obis":"1.8.0","value":120.5,"unit":"kWh"}]}
```
Meter not yet confirmed (the PENDING meter of step 2), stored as QUARANTINED with no readings:
```json
{"Meter_Network_ID":"NET-0103","Transmission_Timestamp":"2026-12-01T10:02:00Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-88,"Telemetry_Payload":[{"obis":"1.8.0","value":15.2,"unit":"kWh"},{"obis":"32.7.0","value":231,"unit":"V"}]}
```
Both stay in TELEMETRY_PACKET and raise an event (`tr_TELEMETRY_PACKET_failure_event`).

### 5. GDPR right to be forgotten at final approval: request 3, consumer11 (`consumer11@example.cy`, readings of 2026-10-30/31 and 2026-12-07)
- officer1 already took the request to PRE_APPROVED.
- The consumer has 15-min readings from the last 2 days of the month before last (384, older than 1 month), one raw day yesterday (192, inside the last month), DAY and MONTH aggregates (October 2026: 56.36 kWh), a bill, and 2 payments.
- **Before**, as consumer11: **Totals → Monthly** shows October 2026 (monthly totals are always free).
- Log in as **officer2** (two-person rule), open the GDPR page → request 3 → **Grant final approval**. (If officer1 tries, the page refuses.)
- Still as officer2, the request is now APPROVED: tick **I confirm the execution** → **Execute request**. The page reports how many readings were deleted.
- SSMS fallback for the execution:
  ```sql
  DECLARE @o2 INT = (SELECT user_id FROM dbo.USER_ACCOUNT WHERE email = 'officer2@mdms.cy');
  DECLARE @g INT  = (SELECT TOP (1) gdpr_request_id FROM dbo.GDPR_REQUEST WHERE request_type = 'RIGHT_TO_BE_FORGOTTEN' AND status = 'APPROVED' ORDER BY gdpr_request_id DESC);
  EXEC dbo.sp_ExecuteGdprRequest @o2, @g;
  ```
- Result: the 384 old raw readings are deleted, the 192 of the last month stay; name, phone, IBAN, alerts and thresholds are erased; the aggregates, bill and payments are kept.
- **After**, log in again as **consumer11** (same e-mail and password): **Totals → Monthly** still shows October 2026 with 56.36 kWh, **Bills and payments** still lists the bill. **Readings** for 2026-10-30 is refused (raw data older than 1 month is gone, error 50008).
- Checked on both servers on 8/12 inside a rolled-back transaction (`evidence/final-refinement-2026-12-09/after_scenario_*.log`).

Before/after query:
```sql
-- the newest right-to-be-forgotten request is consumer11's (consumer10's comes from import.sql)
DECLARE @u INT = (SELECT TOP (1) user_id FROM dbo.GDPR_REQUEST WHERE request_type = 'RIGHT_TO_BE_FORGOTTEN' ORDER BY gdpr_request_id DESC);
SELECT (SELECT email FROM dbo.USER_ACCOUNT WHERE user_id = @u) AS email, (SELECT is_active FROM dbo.USER_ACCOUNT WHERE user_id = @u) AS can_log_in,
       (SELECT COUNT(*) FROM dbo.METER_READING r JOIN dbo.METER m ON m.meter_id = r.meter_id JOIN dbo.PREMISE p ON p.premise_id = m.premise_id WHERE p.user_id = @u) AS readings,
       (SELECT COUNT(*) FROM dbo.AGGREGATE a JOIN dbo.METER m ON m.meter_id = a.meter_id JOIN dbo.PREMISE p ON p.premise_id = m.premise_id WHERE p.user_id = @u) AS aggregates,
       (SELECT COUNT(*) FROM dbo.PAYMENT y JOIN dbo.BILL b ON b.bill_id = y.bill_id WHERE b.user_id = @u) AS payments;
```

### 6. Transformer hierarchy
There are 15 transformers on 4 levels (L4 Cyprus → L3 Nicosia/South → 4 × L2 → 8 × L1), with a geofence rectangle each and meters on every L1. As TSO, use the grid map/tree page, or run `EXEC dbo.sp_RefreshTransformerState <tso_id>, NULL;`.

## What the seed script writes directly (not through a procedure)
- `installed_at` / `activated_at` of `SN-2026-0101` and `SN-2025-0102`, moved back in time. Each change is logged as `DEMO_BACKDATE` in AUDIT_LOG.
- 14 months of final DAY/MONTH/YEAR aggregates for `SN-2025-0102`. A year of 15-min readings does not fit in the 27 MB course quota. `sp_GenerateSyntheticData` sets the precedent for this.

Everything else goes through the stored procedures (users, premises, work orders, installation, ingestion, VEE, finalization, bills, payments, GDPR stages).
