# MDMS-Cy · Hand tests on the live site

A checklist to test the live site by hand: first the exam demo (Part A), then the manual tests of TESTING_PLAN.md (Part B).
Tick each box as you go. Next to anything that does not match the **expected** result, note what you saw.

---

## 0. How to do the tests

### 0.1 What you need

- A browser. Use two at once (for example Edge and Chrome) for the steps where two roles take turns (officer1 / officer2,
  dso / officer1). Each browser keeps its own login.
- **SSMS**, only for the few steps marked *SSMS*. It needs the **VPN** on. The website itself works without the VPN.
- About 45 minutes for Part A and 1.5 hours for Part B (plus a 35-minute wait for I-05; do other tests meanwhile).

### 0.2 Start from a fresh database

The steps expect the exact state of the exam seed (meter 13, tech4, job 16, GDPR request 3, …). Before you start, build and seed
`chadji22`. In a terminal, in the repo folder (VPN on):

```
sqlcmd -S "mssql.cs.ucy.ac.cy\SQL2025" -U chadji22 -d chadji22 -C -I -b -i build_all.sql
sqlcmd -S "mssql.cs.ucy.ac.cy\SQL2025" -U chadji22 -d chadji22 -C -I -b -i sql/seed_exam_demo.sql
```

Both ask for your SQL password. The first takes about 1 minute, the second about 1 minute. The seed ends with a table of the
scenarios (ids 22, 13, 15, 16, 6, 3). **Warning:** this wipes all the project data in `chadji22`.

### 0.3 Open the site and connect

1. Open https://students.cs.ucy.ac.cy/~chadji22/mdms/ (with `/mdms/` at the end).
2. **Connect** page: database `chadji22`, login `chadji22` (both filled in), type your **SQL password** → *Connect*.
   The password stays in the session on the web server only; it is never saved in a file.
3. **Log in** page: one of the accounts below, password **`Passw0rd!23`** for all.

| Role           | Account                                                                                      | Menu you should see                                                                                                              |
| -------------- | -------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Consumer       | `consumer1@example.cy`, `consumer2@example.cy` (prosumer), `consumer9`, `consumer11` | My premises, Readings, Totals, Past data, Events and alerts, Requests, Bills and payments, Privacy (GDPR)                        |
| Technician     | `tech1@mdms.cy`, `tech2@mdms.cy`, `tech4@mdms.cy` (pending)                            | My jobs, Availability, My documents                                                                                              |
| System officer | `officer1@mdms.cy`, `officer2@mdms.cy`                                                   | Administration, Meter approvals, Technician approvals, Work orders, Remote commands, GDPR review, Catalogs, … and the DSO pages |
| DSO            | `dso@mdms.cy`                                                                              | Telemetry and VEE, Ingest packets, Run VEE, Suspect readings, Finalize a day, Network reports, Events                            |
| TSO            | `tso@mdms.cy`                                                                              | Grid, Transformer tree, Current state, Frequency, Remote shedding, Map                                                           |
| Supplier       | `billing@eacsupply.cy`                                                                     | Portfolio, Day-Ahead, Intraday, Customer bills, Data for other systems                                                           |
| Aggregator     | `desk@flexpool.cy`                                                                         | the same without Customer bills                                                                                                  |
| Administrator  | `admin@mdms.cy`                                                                            | Administration, Work orders, Accounts and organizations, Audit log, Statistics                                                   |

Every role also has **My profile**.

### 0.4 Switching accounts

- **Log out** keeps the database connection: you go straight to the login page and log in as the next role (no new Connect).
- **Disconnect** (on the login page) forgets the connection: you must type the SQL password again.
- After about 30 minutes without a click you are asked to log in (and maybe connect) again. That is test I-05, not a fault.

### 0.5 SSMS (only for the steps marked SSMS)

1. VPN on. SSMS → *Connect*: server `mssql.cs.ucy.ac.cy\SQL2025`, *SQL Server Authentication*, login `chadji22`, your password.
   Under *Options* (or *Connection Properties*) tick **Trust server certificate**.
2. *New Query* and choose the database **chadji22** in the drop-down (or run `USE chadji22;` first).
3. Paste the query from the step and press **F5**. Results appear below, messages in the *Messages* tab.

### 0.6 Reading the result

- After every action a coloured message appears at the top of the page: **green** = done, **red** = refused with the reason.
  Compare it with the **bold** expected text of the step. The numbers in it (ids, counts) should match too.
- An error page with a number in brackets (e.g. `[MDMS a1b2c3d4]`) means a server problem: write down the number, the time
  and the page address.
- All times on the site are **UTC** (Cyprus time minus 2 hours). Date/time fields: type the date and the time; slots are 15 minutes.

### 0.7 If something goes wrong

| You see                                                       | Why                                                      | What to do                              |
| ------------------------------------------------------------- | -------------------------------------------------------- | --------------------------------------- |
| "Too many failed logins" (429)                                | 5 wrong passwords for that account                       | wait 15 minutes, or use another account |
| a plain grey **403 Forbidden** page from the department | the department firewall blocks `<script>` in a request | expected only in K-14                   |
| "403 Access denied" in the site's own style                   | the role may not open that page                          | expected in I-07 / E-13                 |
| the site without colours, or Log out goes to a 404            | `~/mdms/src/config.local.php` was lost on the server   | redo the deploy (see the deploy notes)  |
| a scenario id is missing or already done                      | the database is not freshly seeded                       | do 0.2 again                            |

---

## Part A · Exam demo (EXAM_DEMO.md), in this order

### A.1 Packets that fail (scenario 4b). Do this before A.2, while meter 13 is still PENDING

- [X] **dso** → *Ingest packets* → choose **One packet** → paste the packet below → *Ingest*
  → **"Packet … stored: UNMATCHED, 0 readings"**
  ```json
  {"Meter_Network_ID":"NET-9999","Transmission_Timestamp":"2026-12-01T10:02:00Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-90,"Telemetry_Payload":[{"obis":"1.8.0","value":120.5,"unit":"kWh"}]}
  ```
- [X] Same page, paste the packet below → **"Packet … stored: QUARANTINED, 0 readings"**
  ```json
  {"Meter_Network_ID":"NET-0103","Transmission_Timestamp":"2026-12-01T10:02:00Z","Network_Type":"NB-IoT","Cell_Signal_Strength_dBm":-88,"Telemetry_Payload":[{"obis":"1.8.0","value":15.2,"unit":"kWh"},{"obis":"32.7.0","value":231,"unit":"V"}]}
  ```
- [X] dso → *Events*: both failed packets are listed

### A.2 Meter waiting for confirmation (scenario 2): meter 13, `SN-2026-0103`

- [X] **officer1** → *Meter approvals* → open meter 13 → it shows 3 certificates (you can download one)
- [X] Approve each certificate → then confirm the meter → **meter ACTIVE**
- [X] **dso** → *Ingest packets* → paste the `NET-0103` packet again with the timestamp changed to `2026-12-03T10:02:00Z`
  → now **MATCHED**, readings stored

### A.3 Technician waiting for approval (scenario 1): tech4 (user 22)

- [ ] **officer1** → *Technician approvals* → open tech4 → 3 documents; the *Approve* button of the technician is greyed out
- [ ] Approve the ID card, the licence and the training document → approve the technician → **APPROVED**
- [ ] Log out, log in as **tech4** → *My jobs* opens

### A.4 VEE → suspects → finalize → grid (scenario 4a): meter 6 `SN-2026-0006`, day 2026-12-02

- [ ] **dso** → *Run VEE*: First slot `2026-12-02 00:00`, Last slot `2026-12-02 23:45`, leave the meter empty → *Run VEE*
  (the page starts on today, so change both)
  → **"1 meters processed, 0 failed. Readings: 186 valid, 2 suspect, 2 estimated"**
- [ ] dso → *Suspect readings*, same From/To → **two rows: 15:00 SPIKE and 15:15 NEGATIVE_DELTA**
- [ ] On the **15:00** row: type a new value between the 14:45 and 15:15 values (their average was 6090.73), a note → *Edit*
  → **status EDITED**; the original value is still shown
- [ ] **officer1** (second browser) → *Suspect readings*, same range → on the **15:15** row → *Accept* → it leaves the list
- [ ] **dso** → *Finalize a day*: box 1, day `2026-12-02`, meter empty → *Finalize* → **"1 meters finalized, 0 skipped, 0 failed"**
- [ ] Box 2, same day, **don't** tick force → *Build aggregates* → **"384 quarter-hour, 4 day … rows written"**
- [ ] **tso** → *Grid* → leave *Compute slot* empty → *Refresh the state* → **"computed for 2026-12-02 23:45 (30 rows)"**

### A.5 Replace a meter older than 1 year (scenario 3): meter 15 `SN-2025-0102`, job 16

- [ ] **tech2** → *My jobs* → job 16 (REPLACEMENT, ACCEPTED) has a **Replace meter** link
- [ ] The page shows meter #15 `SN-2025-0102`, ACTIVE, in service since 2025-10-03; coordinates, type and communication filled in
- [ ] Serial `SN-2026-0202`, network id `NET-0202`, firmware `FW-1.0.0` → *Replace meter*
  → **"Meter #15 removed; new meter #16 registered and pending approval. Upload its 3 certificates."**
- [ ] On the certificates page, upload 3 PDF files (calibration, CE, encryption; any small PDF), each with a code and dates
- [ ] **officer2** → *Meter approvals* → meter #16 → approve the 3 certificates → confirm the meter → **ACTIVE**
- [ ] **tech2** → *My jobs* → job 16 → *Start* → *Complete* (write findings) → **COMPLETED**; the Replace meter link is gone
- [ ] *SSMS*, the history is kept → old meter **REMOVED** with DAY 425 / MONTH 14 / YEAR 1; new meter ACTIVE
  ```sql
  SELECT m.serial_number, m.status, a.period_type, COUNT(a.aggregate_id) AS aggregates
  FROM dbo.METER AS m LEFT JOIN dbo.AGGREGATE AS a ON a.meter_id = m.meter_id
  WHERE m.premise_id = (SELECT premise_id FROM dbo.METER WHERE serial_number = 'SN-2025-0102')
  GROUP BY m.serial_number, m.status, a.period_type;
  ```

  (*Warning: Null value is eliminated…* in Messages is harmless: the new meter has no aggregates yet.)

### A.6 GDPR right to be forgotten (scenario 5): request 3, consumer11

- [ ] *SSMS* before → email `consumer11@example.cy`, readings **384**, aggregates 3, payments 2
  ```sql
  DECLARE @u INT = (SELECT TOP (1) user_id FROM dbo.GDPR_REQUEST WHERE request_type = 'RIGHT_TO_BE_FORGOTTEN' ORDER BY gdpr_request_id DESC);
  SELECT (SELECT email FROM dbo.USER_ACCOUNT WHERE user_id = @u) AS email,
         (SELECT COUNT(*) FROM dbo.METER_READING r JOIN dbo.METER m ON m.meter_id = r.meter_id JOIN dbo.PREMISE p ON p.premise_id = m.premise_id WHERE p.user_id = @u) AS readings,
         (SELECT COUNT(*) FROM dbo.AGGREGATE a JOIN dbo.METER m ON m.meter_id = a.meter_id JOIN dbo.PREMISE p ON p.premise_id = m.premise_id WHERE p.user_id = @u) AS aggregates,
         (SELECT COUNT(*) FROM dbo.PAYMENT y JOIN dbo.BILL b ON b.bill_id = y.bill_id WHERE b.user_id = @u) AS payments;
  ```
- [ ] Log in as **consumer11** → works; log out
- [ ] **officer1** → *GDPR review* → request 3 (PRE_APPROVED) → *Grant final approval* → **refused** (the same officer pre-approved it); still PRE_APPROVED
- [ ] **officer2** → *GDPR review* → request 3 → *Grant final approval* → **APPROVED**; a warning, an *I confirm the execution* box and *Execute request* appear
- [ ] *Execute request* **without** ticking the box → **"Confirmation required"**
- [ ] Back, tick the box → *Execute request* → **"GDPR request executed: 384 detailed readings deleted."**
- [ ] *SSMS*, the same query → email `forgotten_24@anon.invalid`, readings **0**, aggregates 3, payments 2
- [ ] Log in as **consumer11** → **refused**

### A.7 Transformer hierarchy (scenario 6)

- [ ] **tso** → *Transformer tree* → 15 transformers, indented by level (L4 Cyprus → L3 → L2 → L1); each parent's import = sum of its children
- [ ] tso → *Map* → coloured rectangles (transformer areas) and points (meters). Click a rectangle → popup with its state;
  click a meter → popup with the meter; click an empty spot (e.g. the sea) → nothing

---

## Part B · TESTING_PLAN.md tests by hand

Start I-05 first (it needs 35 idle minutes) and do the rest meanwhile in another browser.

### Connect and session (Ioannis, I-01 to I-07, I-15)

- [ ] I-05 In one browser log in as **consumer1**, leave it alone 35 minutes, then click a menu link → **asked to log in / connect again**
- [ ] I-01 Disconnect (or open `…/mdms/connect.php`), type a **wrong SQL password** → **"Login failed: check the login name and the password."**, still on Connect
- [ ] I-02 Right password, **wrong database name** (e.g. `chadji99`) → **"… cannot open the database …"**
- [ ] I-03 Connect, log in as consumer1, *Log out*, log in as tso → no second Connect; only the TSO menu
- [ ] I-04 *Log out* → on the login page press *Disconnect* → back to the Connect page
- [ ] I-06 For every role, click every menu entry → the address always stays under `/~chadji22/mdms/`; no "Service problem"
- [ ] I-07 As consumer1, type `…/mdms/tso/` in the address bar → **403 Access denied**
- [ ] I-15 On the lab machine terminal: `bash ~/install.sh`, then again → **`Done`** both times

### Consumer: consumer1 (Ioannis, I-08 to I-14)

- [ ] I-11 *Past data* → premise 2, from `2026-11` to `2026-11` → *Get the price* → *Pay by* card → *Buy access* → the November readings become visible
  (do this first: older months are hidden until they are bought)
- [ ] I-08 *My premises* → Greek addresses look right. *Readings* → premise 2, from/to `2026-11-30` → **15-minute rows** (import 1.8.0)
- [ ] I-09 *Totals* → premise 2, DAY, `2026-11-01` to `2026-11-30` → daily totals; MONTH → the November total
- [ ] I-10 *Events and alerts* → premise 2 → threshold `10` kWh → *Save threshold* → saved (saving alone raises no alert).
  *SSMS*: `EXEC dbo.sp_CheckConsumptionThresholds 2, '2026-11-30';` (2 = officer1; 30/11 because the fresh database
  has no December readings) → reload the page → **"Month-to-date consumption … above the threshold"** and notifications
  marked **SIMULATED**. Then *Remove* the threshold.
- [ ] I-12 *Requests* → submit a check request → **SUBMITTED**; open its history
- [ ] I-13 *Bills and payments* → pay part of an open bill → **paid / remaining** change
- [ ] I-14 **consumer9** → *Privacy (GDPR)* → right to be forgotten, tick the confirmation → submit → **listed as SUBMITTED**

### Accounts, market, DSO, TSO, security (Kostis, K-01 to K-15)

- [ ] K-01 Log out → on the login page *Create a consumer account* → a consumer with a Greek name, your own test email, the IBAN `CY17002001280000001200527600`
  → log in with it at once (no approval)
- [ ] K-02 On the login page, *register as a technician* (with 3 documents) → status **PENDING**; asked for documents; *My jobs* empty
- [ ] K-03 consumer1 → *My profile*: change the phone → saved. Change the password → log out → the new one works, the old one
  is refused. (Change it back to `Passw0rd!23` afterwards, the demo uses it.)
- [ ] K-05 **billing@eacsupply.cy** → *Portfolio*, *Day-Ahead*, *Intraday*, then "Same data as JSON" → tables; JSON opens; Intraday rows **provisional**
- [ ] K-06 billing@eacsupply.cy → *Customer bills* → **no consumer ids**
- [ ] K-07 **desk@flexpool.cy** → menu has **no Customer bills**
- [ ] K-08 / K-09 covered by A.1 – A.4 (ingest, VEE, suspects, edit keeps the original, finalize)
- [ ] K-10 **dso** → *Network reports* → transformer 1: voltage, unbalance, losses → rows, no error
- [ ] K-11 **tso** → *Transformer tree*, *Current state*, *Frequency* → all open; tree indented
- [ ] K-12 tso → *Remote shedding* → choose a transformer → *Check what is affected* (shows how many meters) → *Create the commands* → **commands created = active meters under it**
- [ ] K-13 covered by A.7 (map clicks)
- [ ] K-14 Register a consumer named `Test <script>alert(1)</script>` → on the live site the **department firewall** answers with its
  own grey 403. That is expected: the request never reaches MDMS. (Tested through a local copy: the name shows as text, no pop-up.)
- [ ] K-15 consumer1 → *My profile* (leave it open). New tab → `…/mdms/connect.php` → *Disconnect*. Back to the first tab → change
  the phone → *Save* → **sent to log in / connect; nothing saved** (the phone is unchanged after you log in again)

### Technician, officer, admin (Eliana, E-01 to E-13)

- [ ] E-01 **tech1** → *Availability* → slots listed; add one (a future date and time) → saved
- [ ] E-02 tech1 → *My jobs* → jobs with **latitude / longitude**
- [ ] E-03 **officer1** → *Work orders* → open a SUBMITTED job → choose date, time and tech1 → *Assign*. Do it for two jobs.
  **tech1** → *My jobs* → first job: *Accept* → *Start* → *Complete* (findings); second job: *Decline* → it goes back to **SUBMITTED**
- [ ] E-04 covered by A.2 / A.5 (meter registered with 3 certificates, PENDING until an officer confirms)
- [ ] E-05 tech1 → *My documents* → upload a small PDF → **PENDING**
- [ ] E-06 **officer1** → *Technician approvals* → tech1 → *Reject* that document (comment) → **tech1** resubmits it → officer1 *Approve*
- [ ] E-07 covered by A.2 (review a PENDING meter, download a certificate, confirm → ACTIVE)
- [ ] E-08 officer1 → *Work orders* → open one → **history of its states**
- [ ] E-09 officer1 → *Remote commands* (K-12 created some) → open one → *Approve* (if it waits for approval) → *Dispatch* → *Simulate ACK* → attempts counted, **ACKNOWLEDGED**, history
- [ ] E-10 covered by A.6 (officer1 cannot also give the final approval)
- [ ] E-11 officer1 → *Catalogs* → add a service type and an OBIS code → added (no schema change)
- [ ] E-12 **admin** → *Accounts and organizations*, *Audit log*, *Statistics* → lists open; the audit log shows your logins
- [ ] E-13 officer1 → type `…/mdms/consumer/` → **403 Access denied**

### Last (it locks consumer2 for 15 minutes)

- [ ] K-04 Log out → **consumer2** with a wrong password 5 times (each "Login failed.") → then the right password
  → **"Too many failed logins"** (HTTP 429). Another account still logs in. consumer2 works again after 15 minutes.

---

**Afterwards:** build and seed again (0.2) so the demo state is fresh for the exam.
