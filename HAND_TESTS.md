# MDMS-Cy · Hand tests on the live site

Site: https://students.cs.ucy.ac.cy/~chadji22/mdms/
Connect page: database `chadji22`, login `chadji22`, your SQL password. Demo accounts: password `Passw0rd!23`.

**Before you start:** the database must be freshly built and seeded (`build_all.sql`, then `sql/seed_exam_demo.sql`).
Part A uses the exam scenarios up, and Part B changes data. When you finish, build and seed again so the exam starts fresh.

Order: Part A, then Part B, and **K-04 last** (it locks consumer2 for 15 minutes).

---

## Part A · Exam demo (EXAM_DEMO.md), in this order

### A.1 Packets that fail (scenario 4b). Do this before A.2, while meter 13 is still PENDING
- [ ] **dso** → Ingest → *One packet* → paste the packet below → **"Packet … stored: UNMATCHED, 0 readings"**
  ```json
  {"Meter_Network_ID":"NET-9999","Transmission_Timestamp":"2026-12-01T10:02:00Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-90,"Telemetry_Payload":[{"obis":"1.8.0","value":120.5,"unit":"kWh"}]}
  ```
- [ ] Same page, paste the packet below → **"QUARANTINED, 0 readings"**
  ```json
  {"Meter_Network_ID":"NET-0103","Transmission_Timestamp":"2026-12-01T10:02:00Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-88,"Telemetry_Payload":[{"obis":"1.8.0","value":15.2,"unit":"kWh"},{"obis":"32.7.0","value":231,"unit":"V"}]}
  ```
- [ ] dso → Events: both failures are listed

### A.2 Meter waiting for confirmation (scenario 2): meter 13, `SN-2026-0103`
- [ ] **officer1** → Meter approvals → meter 13 → approve the 3 certificates → confirm the meter → **ACTIVE**
- [ ] **dso** → Ingest the `NET-0103` packet again, with the timestamp changed to `2026-12-03T10:02:00Z` → now **MATCHED**, readings stored

### A.3 Technician waiting for approval (scenario 1): tech4 (user 22)
- [ ] **officer1** → Technician approvals → tech4: the *Approve* button is greyed out until the 3 documents are approved
- [ ] Approve the ID card, licence and training documents → approve the technician → **APPROVED**
- [ ] Log in as **tech4** → My jobs opens

### A.4 VEE → suspects → finalize → tree (scenario 4a): meter 6 `SN-2026-0006`, day 2026-12-02
- [ ] **dso** → Run VEE: First slot `2026-12-02 00:00`, Last slot `2026-12-02 23:45`, no meter (the page defaults to today, so change both)
      → **"1 meters processed, 0 failed. Readings: 186 valid, 2 suspect, 2 estimated"**
- [ ] dso → Suspect readings, same range → **15:00 SPIKE** and **15:15 NEGATIVE_DELTA**
- [ ] dso edits the 15:00 reading: enter a value between the 14:45 and 15:15 values (their average was 6090.73) → **EDITED**, original value kept
- [ ] **officer1** → Suspect readings → *Accept* the 15:15 reading
- [ ] **dso** → Finalize: day `2026-12-02` → *Finalize* → **"1 meters finalized, 0 skipped, 0 failed"**
- [ ] Same page → *Build aggregates* (no need to tick force) → **"384 quarter-hour, 4 day … rows written"**
- [ ] **tso** → Home → *Refresh the state* (slot empty) → **"computed for 2026-12-02 23:45 (30 rows)"**

### A.5 Replace a meter older than 1 year (scenario 3): meter 15 `SN-2025-0102`, job 16
- [ ] **tech2** → My Jobs → job 16 has a **Replace meter** link
- [ ] The form shows meter #15 `SN-2025-0102`, ACTIVE, in service since 2025-10-03, with its coordinates and type filled in
- [ ] Enter serial `SN-2026-0202`, network id `NET-0202`, firmware `FW-1.0.0` → *Replace meter*
      → **"Meter #15 removed; new meter #16 registered and pending approval"**, and the page moves to its certificates
- [ ] tech2 uploads the 3 certificates (calibration, CE, encryption; PDF)
- [ ] **officer2** → Meter approvals → meter #16 → approve the 3 certificates → activate → **ACTIVE**
- [ ] **tech2** → job 16 → *Start* → *Complete* with findings → **COMPLETED**; the Replace meter link is gone
- [ ] SSMS, the history is kept → old meter **REMOVED** with DAY 425 / MONTH 14 / YEAR 1, new meter ACTIVE, 14 bills still on the premise
  ```sql
  SELECT m.serial_number, m.status, a.period_type, COUNT(a.aggregate_id) AS aggregates
  FROM dbo.METER AS m LEFT JOIN dbo.AGGREGATE AS a ON a.meter_id = m.meter_id
  WHERE m.premise_id = (SELECT premise_id FROM dbo.METER WHERE serial_number = 'SN-2025-0102')
  GROUP BY m.serial_number, m.status, a.period_type;
  ```
  (The message `Warning: Null value is eliminated…` is harmless: the new meter has no aggregates yet.)

### A.6 GDPR right to be forgotten (scenario 5): request 3, consumer11
- [ ] Run the before/after query from EXAM_DEMO.md §5 in SSMS → before: readings **384**, aggregates 3, payments 2
- [ ] Log in as **consumer11**: it works
- [ ] **officer1** → GDPR → request 3 → *Grant final approval* → **refused** (two-person rule), still PRE_APPROVED
- [ ] **officer2** → request 3 → *Grant final approval* → **APPROVED**; a warning, an *I confirm the execution* box and *Execute request* appear
- [ ] *Execute request* **without** ticking the box → **"Confirmation required"**
- [ ] Tick the box → *Execute request* → **"GDPR request executed: 384 detailed readings deleted."**
- [ ] The before/after query again → email `forgotten_24@anon.invalid`, readings **0**, aggregates 3, payments 2
- [ ] Log in as **consumer11** → refused

### A.7 Transformer hierarchy (scenario 6)
- [ ] **tso** → Transformer tree: 15 transformers, indented by level (L4 → L3 → L2 → L1)
- [ ] tso → Map: click a rectangle, a meter, then an empty spot → coloured rectangles and points; the popups show the state; the empty spot shows nothing

---

## Part B · TESTING_PLAN.md checks by hand

### Connect and session (Ioannis, I-01 to I-07, I-15)
- [ ] I-01 Connect page, wrong SQL password → "Login failed: check the login name and the password."
- [ ] I-02 Wrong database name, right password → "… cannot open the database …"
- [ ] I-03 Log in as consumer1, log out, log in as tso → no second Connect; only the TSO menu
- [ ] I-04 Log out → press *Disconnect* on the login page → back to the Connect page
- [ ] I-05 Log in as consumer1, stay idle 35 minutes, click a menu link → asked to log in again
- [ ] I-06 Click every menu entry of every role → the address stays under `/~chadji22/mdms/`; "Service problem" never appears
- [ ] I-07 As consumer1, open `…/mdms/tso/` directly → **403 Access denied**
- [ ] I-15 On the lab machine, `bash ~/install.sh` twice in a row → `Done` both times

### Consumer: consumer1 (Ioannis, I-08 to I-14)
- [ ] I-11 Past data: buy November 2026 for premise 2 → the older readings become visible (do this before I-08 and I-09)
- [ ] I-08 My premises: the Greek addresses look right; Readings, premise 2, 30/11 → 15-minute rows
- [ ] I-09 Totals: daily and monthly for premise 2, November → tables, no error
- [ ] I-10 Events: set the threshold of premise 2 to 10 kWh → saved. No page runs the check, so in SSMS run
      `EXEC dbo.sp_CheckConsumptionThresholds 2, '2026-11-30';` (2 = officer1) → reload Events:
      "Month-to-date consumption … above the threshold", notification **SIMULATED**.
      (The check covers the month up to the given day, and the fresh database has no December readings, so use 30/11.)
- [ ] I-12 Requests: submit a check request → SUBMITTED; open its history
- [ ] I-13 Bills: pay part of an open bill → paid / remaining updated
- [ ] I-14 **consumer9** → Privacy (GDPR): right-to-be-forgotten request → listed as SUBMITTED

### Accounts, market, DSO, TSO, security (Kostis, K-01 to K-15)
- [ ] K-01 Register a consumer with a Greek name → log in at once (no approval)
- [ ] K-02 Register as a technician → PENDING, asked for documents, no jobs
- [ ] K-03 consumer1 → My profile: change the phone → saved; change the password → the new one works, the old one is refused
- [ ] K-05 **billing@eacsupply.cy** → Portfolio, Day-Ahead, Intraday, "Same data as JSON" → tables; the JSON opens; Intraday rows provisional
- [ ] K-06 billing@eacsupply.cy → Customer bills → no consumer ids shown
- [ ] K-07 **desk@flexpool.cy** → Market menu → no "Customer bills"
- [ ] K-08 / K-09 Already covered by A.1 to A.4 (ingest, VEE, suspects, edit, finalize)
- [ ] K-10 **dso** → Network reports: voltage, unbalance, losses for transformer 1 → rows, no error
- [ ] K-11 **tso** → Transformer tree, Current state, Frequency → tree indented; each parent's import = sum of its children
- [ ] K-12 tso → Remote shedding: check, then confirm → commands created = active meters under the transformer
- [ ] K-13 tso → Map (A.7)
- [ ] K-14 Register a consumer named `Test <script>alert(1)</script>` → **on the live site the department firewall answers 403 itself**.
      That is expected. Through a local copy the account is created, and the name shows as text, with no pop-up.
- [ ] K-15 consumer1 → My profile; in a second tab open `…/mdms/connect.php` → *Disconnect*; back in the first tab save the profile
      → sent to log in / connect; nothing saved

### Technician, officer, admin (Eliana, E-01 to E-13)
- [ ] E-01 **tech1** → Availability: slots listed; add one → saved
- [ ] E-02 tech1 → My jobs → jobs with latitude / longitude
- [ ] E-03 **officer1** assigns a job to tech1; tech1 accepts → starts → completes it; declines another → it goes back to SUBMITTED
- [ ] E-04 Already covered by A.2 / A.5 (meter registered, 3 certificates, PENDING until confirmed)
- [ ] E-05 tech1 → My documents: upload a small PDF → PENDING
- [ ] E-06 officer1 → Technician approvals → tech1: reject that document → tech1 resubmits it → officer1 approves it
- [ ] E-07 Already covered by A.2 (review a PENDING meter, download a certificate, confirm → ACTIVE)
- [ ] E-08 officer1 → Work orders → open one → history of states
- [ ] E-09 officer1 → Remote commands: approve, dispatch, acknowledge → attempts counted, ACKNOWLEDGED, history
- [ ] E-10 Already covered by A.6 (officer1 cannot also give the final approval)
- [ ] E-11 officer1 → Catalogs: add a service type and an OBIS code → added, no schema change
- [ ] E-12 **admin** → Accounts and organizations, Audit log, Statistics → lists open; the audit log shows your logins
- [ ] E-13 officer1 opens `…/mdms/consumer/` directly → **403 Access denied**

### Last
- [ ] K-04 **consumer2**: 5 wrong passwords, then the right one → 6th try **"Too many failed logins"** (HTTP 429).
      Another user still logs in. consumer2 works again after 15 minutes.

---

**Afterwards:** build and seed again (`build_all.sql`, then `sql/seed_exam_demo.sql`) so the demo state is fresh for the exam.
