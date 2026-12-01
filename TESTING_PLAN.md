# MDMS-Cy · Test plan (automatic + manual, per member)

Everyone tests **their own area** after every change, runs the **gate** before merging into `io`, and records results in
the log at the end. Deployment steps: [`deploy/DEPLOY.md`](deploy/DEPLOY.md). Code rules: [`sources/README.md`](sources/README.md).

## 1. Who owns what

From the checklist split (`PROJECT_STATUS_AND_CHECKLIST.md`, section B); change it there if the team decides otherwise.

| Member | Areas (tasks) | Pages |
|---|---|---|
| **Ioannis (I)** | B1 framework, Connect page and deploy, B3 consumer, B11 notifications | `src/`, `public/connect.php`, `public/consumer/`, `deploy/` |
| **Kostis (K)** | B2 accounts, B4 market, B7 DSO, B8 TSO, B9 map, B10 security | `public/login.php`, `register*.php`, `account/`, `market/`, `dso/`, `tso/` |
| **Eliana (E)** | B5 technician, B6 officer / admin | `public/technician/`, `public/staff/`, `account/documents.php` |

## 2. Where tests run

| Code | Environment | Database | Allowed |
|---|---|---|---|
| **L** | your PC: container of `sources/README.md` option A (`DB_PASS` in the environment, no Connect page) | **a local copy** (local SQL Server with `build_all.sql` + `import.sql`) | everything, incl. `WRITE=1` |
| **R** | server replica: `sources/dev/ucy-replica.sh` (PHP 8.0.30, user folder, PHP as another user, Connect page) | the local copy | everything; **before every deploy** |
| **S** | the department server `https://students.cs.ucy.ac.cy/~<login>/mdms/` | **SQL2025 `ichara09`: the team / demo database** | read-only suites + manual tests; small, deliberate writes only |

Rules for **S**: no `WRITE=1`, no `accounts.sh` (it creates users), no load or perf tests (27 MB data / 20 MB log cap),
`smoke.sh` at most 3 times per 15 minutes (it fails logins on purpose and trips the login lock). Every login adds one
audit row. The SQL password is typed on the Connect page and never written in a file or a command.

## 3. Automatic tests

All commands from `sources/` in Git Bash (Windows: prefix `podman ...` commands with `MSYS_NO_PATHCONV=1`).

| Test | Checks | Command | Where | Writes |
|---|---|---|---|---|
| `tests/audit_pages.php` | every page: guard, CSRF, no SQL strings, every procedure call exists with the right number of parameters, escaping, no inline script, **no bare `/...` link** | `php tests/audit_pages.php` (or in the container) | any, no DB | no |
| `tests/errors_test.php` | error mapping of the catalog 50001-50008 / 51001-51012 | `php tests/errors_test.php` | any, no DB | no |
| `tests/db_integration.php` | real database errors, Greek text, `EXECUTE AS mdms_php`; needs `tests.sql` run once | `podman exec -w /var/www/html mdms-web php tests/db_integration.php` | L | 2 audit rows |
| `tests.sql` (repo root) | the database itself (Build Spec §14), PASS/FAIL table at the end | SSMS / sqlcmd on the local copy | L | yes (re-runnable) |
| `tests/smoke.sh` | login, menus per role, 403s, CSRF, cookies, logout, open redirect | `BASE_URL=... bash tests/smoke.sh` | L R S | audit rows |
| `tests/connect.sh` | Connect page: refused logins, connect, login/logout keeps it, Disconnect, JSON 401 | `BASE_URL=... DB_FORM_PASS=... bash tests/connect.sh` | R S | audit rows |
| `tests/consumer_pages.sh` | B3 consumer pages; `WRITE=1` also the write flows (as consumer9) | `BASE_URL=... [WRITE=1] bash tests/consumer_pages.sh` | L R (S read-only) | with `WRITE=1` |
| `tests/market_dso_tso.sh` | B4 market + JSON, B7 DSO chain, B8 TSO, B9 map data, B10 throttling | `BASE_URL=... [WRITE=1] bash tests/market_dso_tso.sh` | L R (S read-only) | with `WRITE=1` |
| `tests/accounts.sh` | B2 register consumer / technician, profile, password, technician documents (uploads) | `BASE_URL=... bash tests/accounts.sh` | L R only | **always** (new users) |
| `tests/crawl_links.py` | logs in as all 8 roles, opens every reachable page, every link / form / script / redirect stays under the base path, no 404/500 | `python tests/crawl_links.py <BASE_URL>` | L R S | audit rows |
| `tests/run_all.sh` | all HTTP tests above in one go, with a summary | `BASE_URL=... [WRITE=1] [DB_FORM_PASS=...] bash tests/run_all.sh` | L R (S without `WRITE`) | as above |

`DB_FORM_PASS` (only for an instance with the Connect page) is read from the environment and never printed. Pass it
without leaving it in the shell history, e.g. `read -rs DB_FORM_PASS && export DB_FORM_PASS`.

Results on 25/11 (branch `ioannis/B12-subfolder-deploy`, merged into `io` 25/11): audit 0 errors / 15 review lines; L and R: smoke all passed, connect 23/23,
consumer 63/63, market/dso/tso 160/160, accounts all passed, crawl 162 pages, no problems, 0 PHP warnings on PHP 8.0.30.

### The gate: before merging into `io` (everyone, for their branch)

1. `php tests/audit_pages.php` -> `0 errors` (new pages must use `View::base()` / `View::url()`, README rule 10).
2. On **L**: `BASE_URL=http://localhost:8080 WRITE=1 bash tests/run_all.sh` -> every line `PASS`.
3. If `src/`, a page's links or anything deploy-related changed: on **R** (see 3.1) -> every line `PASS`.
4. Your manual tests (section 4) for the pages you changed, on **L**.
5. Write the result in the log (section 6) with the commit id.

### 3.1 Server replica (R), before every deploy (owner: Ioannis, anyone can run it)

```bash
python deploy/build_zip.py
podman build -t mdms-php80 -f sources/dev/Containerfile.php80 sources/dev          # once
DB_HOST=mdms-sql DB_NAME=<local db> DB_USER=<local login> bash sources/dev/ucy-replica.sh 8090
read -rs DB_FORM_PASS && export DB_FORM_PASS                                        # that login's password
BASE_URL=http://127.0.0.1:8090/~student/mdms WRITE=1 bash sources/tests/run_all.sh
podman rm -f mdms-ucy-replica
```

### 3.2 After a deploy (S), read-only

```bash
read -rs DB_FORM_PASS && export DB_FORM_PASS                                        # the SQL2025 password
BASE_URL=https://students.cs.ucy.ac.cy/~<login>/mdms bash tests/connect.sh
BASE_URL=https://students.cs.ucy.ac.cy/~<login>/mdms bash tests/smoke.sh
python tests/crawl_links.py https://students.cs.ucy.ac.cy/~<login>/mdms
```

## 4. Manual tests per member

Columns: **Env** = where (L local copy, S department server). On S only the read steps and the writes marked "S ok".
Demo password `Passw0rd!23`. Expected values from `REPORT.md` refer to the `import.sql` data. Each owner refines the steps
of their pages and adds a row for every new page.

### 4.1 Ioannis: framework, Connect page, deploy, consumer, notifications

| ID | Env | Account | Steps | Expected | Ref |
|---|---|---|---|---|---|
| I-01 | S | - | Open `/~<login>/mdms/`, type a wrong SQL password | "Login failed: check the login name and the password."; still on Connect | C13 |
| I-02 | S | - | Wrong database name, right password | "... cannot open the database ..." | C13 |
| I-03 | S | consumer1 | Connect, log in, Log out, log in as tso | no second Connect; tso menu only | C13 |
| I-04 | S | - | Log out, then on the login page press Disconnect (or open `connect.php` and press it) | back to the Connect page | C13 |
| I-05 | S | consumer1 | Leave the browser idle 35 minutes, then click a menu link | asked to connect / log in again | B1 |
| I-06 | S | any | Click through every menu entry | the address always stays under `/~<login>/mdms/`; no "Service problem" | C1-C11 |
| I-07 | S | consumer1 | Open `/~<login>/mdms/tso/` directly | 403 Access denied | B1 |
| I-08 | S | consumer1 | My premises, Readings for a premise | Greek addresses correct; 15-minute rows with import and export | UC-02 |
| I-09 | S | consumer1 | Totals: daily and monthly | daily totals of the imported days; monthly total of premise 1 | UC-03 |
| I-10 | L | consumer1 | Events and alerts: set the threshold of premise 1 to 10 kWh | a `THRESHOLD_EXCEEDED` event appears; the notification is recorded as SIMULATED (B11) | UC-04, B11 |
| I-11 | L | consumer1 | Past data: buy access to an older month | the older readings become visible | §1.2 |
| I-12 | L | consumer1 | Requests: submit a check request; open its History | state SUBMITTED, history listed | UC-05 |
| I-13 | L | consumer1 | Bills and payments: pay part of an open bill | `paid` / `remaining` updated | UC-06 |
| I-14 | L | consumer9 | Privacy (GDPR): submit a right-to-be-forgotten request | request listed as SUBMITTED | UC-07 |
| I-15 | S | - | `bash ~/install.sh` twice in a row | `Done` both times; uploads in `~/mdms/var` still there | deploy |

### 4.2 Kostis: accounts, market, DSO, TSO, map, security

| ID | Env | Account | Steps | Expected | Ref |
|---|---|---|---|---|---|
| K-01 | L | - | Create a consumer account (Greek name), log in with it | account works at once (no approval) | UC-01 |
| K-02 | L | - | Register as a technician | status PENDING; asked for documents; no jobs | UC-09 |
| K-03 | L | consumer1 | My profile: change the phone; Change my password, then log in with the new one | saved; old password refused | B2 |
| K-04 | L | consumer2 | Log in 5 times with a wrong password, then the right one | 6th try: "Too many failed logins" (HTTP 429); works again after 15 minutes. Not on S: it locks a demo account | B10 |
| K-05 | S | billing@eacsupply.cy | Portfolio, Day-Ahead, Intraday, "Same data as JSON" | tables; JSON opens; Intraday rows provisional | UC-18 |
| K-06 | S | billing@eacsupply.cy | Customer bills | no consumer ids shown | B4 |
| K-07 | S | desk@flexpool.cy | Market menu | no "Customer bills" (aggregator) | B4 |
| K-08 | L | dso@mdms.cy | Ingest packets: paste a valid JSON packet | MATCHED, readings inserted | UC-15 |
| K-09 | L | dso@mdms.cy | Run VEE -> Suspect readings: accept one, edit one -> Finalize a day | suspects listed; edit keeps original + corrected value | UC-16 |
| K-10 | S | dso@mdms.cy | Network reports: voltage, unbalance, losses for transformer 1 | report rows, no error | UC-19 |
| K-11 | S | tso@mdms.cy | Transformer tree; Current state; Frequency | tree indented by level; parents' import = sum of children | UC-17 |
| K-12 | L | tso@mdms.cy | Remote shedding: check, then confirm | commands created = active meters under the transformer | UC-13 |
| K-13 | S | tso@mdms.cy | Map: click a rectangle, a meter, an empty spot | coloured rectangles and points; popups with state | B9 |
| K-14 | L | - | Create a consumer account with the full name `Test <script>alert(1)</script>`, log in | the name is shown as text, no pop-up | B10 |
| K-15 | S | consumer1 | Open My profile; in another tab open `/~<login>/mdms/connect.php` and press Disconnect; then save the profile form | sent back to log in / connect; nothing saved | B10 |

### 4.3 Eliana: technician, officer / admin

| ID | Env | Account | Steps | Expected | Ref |
|---|---|---|---|---|---|
| E-01 | S | tech1@mdms.cy | Availability: view; (L: add a slot) | slots listed / saved | B5 |
| E-02 | S | tech1@mdms.cy | My jobs | jobs with location (latitude / longitude) | UC-05 |
| E-03 | L | tech1@mdms.cy | Accept a job, start it, complete it; decline another | states change; a declined request goes back to SUBMITTED | UC-05 |
| E-04 | L | tech1@mdms.cy | Register meter on an installation job; add the three certificates | meter PENDING until an officer confirms | UC-10 |
| E-05 | S ok | tech1@mdms.cy | My documents: upload a small PDF | accepted (if refused on S, see DEPLOY.md troubleshooting) | UC-09 |
| E-06 | L | officer1@mdms.cy | Technician approvals: open the PENDING technician, approve / reject a document | the document state changes; a rejected one can be resubmitted | UC-09 |
| E-07 | L | officer1@mdms.cy | Meter approvals: review a PENDING meter, download a certificate, confirm | meter ACTIVE | UC-10 |
| E-08 | S | officer1@mdms.cy | Work orders: open one, read its history | history of states | B6 |
| E-09 | L | officer1@mdms.cy | Remote commands: approve, dispatch, acknowledge a command | attempts counted, ACKNOWLEDGED, history | UC-12 |
| E-10 | L | officer1 + officer2 | GDPR review: pre-approve with officer1, approve with officer2 | the same officer cannot do both steps; request moves on | UC-07/08 |
| E-11 | L | officer1@mdms.cy | Catalogs: add a service type and an OBIS code | added without any schema change | UC-20 |
| E-12 | S | admin@mdms.cy | Accounts and organizations; Audit log; Statistics | lists open; the audit log shows the logins of the tests | B6 |
| E-13 | S | officer1@mdms.cy | Open `/~<login>/mdms/consumer/` directly | 403 Access denied | B6 |

## 5. Before the demo / oral exam

1. Gate (3) on `io`; replica run (3.1) on the zip of that commit; commit the zip.
2. Deploy (`deploy/DEPLOY.md`), then the read-only run (3.2) and I-01..I-07 on S.
3. Each member runs the S rows of their table on the deployed site.
4. Do not change demo data on S the day before; keep the SQL password at hand (typed on the Connect page).

## 6. Results log

| Date | Member | Commit | Env | Tests | Result / notes |
|---|---|---|---|---|---|
| 25/11 | I | B12 merge into `io` | L, R | `run_all.sh` (WRITE=1), audit, errors, db_integration | all passed; crawl 162 pages no problems |
| 25/11 | I | - | S | deployed, Connect + login confirmed in the browser | works |
| 27/11 | I | `5415192` | none (PHP 8.0.30 + 8.3.36) | audit, errors_test, `php -l` (91 files) | all passed; audit 0 errors / 15 review lines |
| 27/11 | I | `5415192` | L | `tests.sql`, `db_integration.php`, `run_all.sh` (WRITE=1), I-08..I-14 | all passed: tests.sql 82/82; consumer 63/63, market/dso/tso 160/160, crawl 168 pages; manual 19/19; I-10 end to end (premise 2) 7/7 |
| 27/11 | I | `5415192` | R | `run_all.sh` (WRITE=1, Connect), I-15 reinstall + connect + accounts, I-03/07/08/09, I-05 | all passed: connect 23/23, 0 PHP warnings, I-05 idle 1900 s → back to login / Connect |
| 27/11 | I | `5415192` (zip as committed) | S | connect, smoke (once), crawl, I-03/07/08/09 read-only; S vs. committed zip (6 assets + Connect HTML, all that HTTP shows) | all passed, identical; crawl 151 pages no problems. Report: `notes/testing-ioannis.md` |
| 27/11 | K | `5415192` (`testing`) | - | `audit_pages.php`, `errors_test.php` | audit 0 errors / 15 review lines; errors all passed |
| 27/11 | K | `5415192` (`testing`) | L (own db `chadji22` on SQL2025, `php -S`, PHP 8.3) | `tests.sql`, `db_integration.php`, `run_all.sh` (WRITE=1), `connect.sh` (instance without `DB_PASS`) | tests.sql 82/82; db_integration all passed; smoke all passed, consumer 63/63, market/dso/tso 160/160, accounts all passed, crawl 168 pages no problems; connect 23/23; 0 PHP warnings. R not run (no Podman on this PC); S not run (needs the team SQL2025 password) |
| 27/11 | K | `5415192` (`testing`) | L (as above) | `sql/` telemetry suite (HOW_TO_RUN_TESTS.md) | seeds ok (already present); ingest 4/4, storage 8/8, VEE range 5/5, VEE delta 9/9 (26/26); `test_vee_edit` and `test_vee_spike_preview` PASS |
| 27/11 | K | `5415192` (`testing`) | L (as above; the S rows too) | K-01–K-15 (scripted over HTTP, see below) | all 15 passed. K-13 clicks (popups) still to be checked by eye |
| 27/11 | K | zip of 25/11 | S: own deployment `https://students.cs.ucy.ac.cy/~chadji22/mdms/` (PHP 8.0.30, Connect page) on own db `chadji22` | K-01–K-15 (same script, every L step too; VEE day 2026-11-21) | all 15 passed. K-14: the department server answers 403 itself (Apache page, before PHP) to any request with `<script>` in it, so that account cannot be registered on S; the K-14 account registered on L logs in on S and its name is escaped. K-13 clicks still by eye |
| 28/11 | K | `b3cd2c6` zip (IBAN fix) | S (own deployment, own db `chadji22`) | `accounts.sh` (consumer with a plain name: the server blocks `<script>`) | technician half all passed; consumer half 31/31 after the redeploy (PHP files touched for OPcache). See `FAILED_TESTS.md` |
| 1/12 | K | `d065638` (3NF, schema v7) | S + own db `chadji22` rebuilt with v7 (Query Store cleared and off) | audit, errors_test, `db_integration.php`, `tests.sql`, `select.sql`, `sql/` telemetry, smoke, connect, consumer_pages, market_dso_tso, accounts (WRITE=1), crawl, K-01–K-15 | audit 0 errors / 15 review; errors and db_integration all passed; tests.sql 99/99; select 20 use cases; telemetry 26/26 + 2; smoke 24/24, connect 23/23, market/dso/tso 160/160, accounts 50/50, crawl 162 pages no problems; K 48/48. consumer 61/63: two date-dependent checks fail on the 1st of a month only, no defect (`FAILED_TESTS.md`). R not run (no Podman). K-13 clicks still by eye |
| 1/12 | K (for I and E) | `d065638` (3NF) | S (own deployment, own db `chadji22`) | I-05, I-08–I-14, E-01–E-13, scripted over HTTP (I-01–I-04, I-06, I-07 are covered by connect / smoke / crawl above) | all passed. I-05: 200, then 1900 s idle → 303 to `login.php`. I-08/I-09/I-11 on last month after buying it (on 1/12 the rebuilt demo data is in November: premise 1 has 29/11–30/11). I-10 on premise 2: threshold 10 kWh on the page, then `sp_CheckConsumptionThresholds` (officer, SQL, as note N3 says) → event + SIMULATED. I-13: 1.00 € of bill #2, ISSUED → PARTIALLY_PAID. I-14: request SUBMITTED, then rejected so consumer9 stays usable. E-03: two requests assigned to tech1 on the page; accept/start/complete, decline → SUBMITTED. E-04/E-07: new premise (page) + INSTALLATION job (`sp_CreateWorkOrder`, SQL: no page creates one) → meter PENDING (audit log: unchanged until the officer), 3 certificates, PDF download, ACTIVE. E-06: reject → resubmit → approve (buttons send APPROVED/REJECTED). E-09: command made with `sp_RequestRemoteCommand` as tech1 → APPROVED → SENT → ACKNOWLEDGED, attempt_count 1. E-10: same officer refused for the final approval, officer2 approves. Not run: I-15 (needs a shell on the lab machine) |
| 1/12 | K | `c1feb0a` (dark theme, `style.css` and `map.css` only) | L (`php -S` on `chadji22`) | smoke, crawl; screenshots of 7 pages in headless Edge | smoke all passed; crawl 172 pages no problems; 0 PHP warnings. No PHP changed, so the other suites are unaffected; deploy zip rebuilt (`cc60169`). Screenshots in the documents must be retaken |
| 1/12 | I | v7 SQL (`9901425` = `d065638`), zip 060e628 | S only (SQL2025 `ichara09`, live site) | page timer (564 timed), connect, smoke, crawl, consumer + market/dso/tso read-only, I-03/07/08/09; every read procedure (183 calls) and every write procedure (22 chains, rolled back, 3 passes) | all passed; pages max 0.63 s; only refusals by design; rollback check 0. Batch ingest of 95 packets ≈ 2.0 s end to end (at the limit, not caused by v7). Report: `evidence/testing-v7/README.md`; manual list: `notes/manual-tests-v7.md` |
| 25–26/11 | E | c54b11c | L, S | E-01–E-13 | All 13 manual test scenarios exercised. E-08 fixed and verified locally. See detailed results below. |

### Kostis — manual tests K-01–K-15 (27/11/2026)

Run on L (own database `chadji22`) by a script that fills in the real forms; the rows marked S were also run on L,
because S needs the team password. Results checked on the page and in the database.

| Test | Result | Notes |
|---|---|---|
| K-01 | PASS | Consumer with a Greek name created (303) and logged in at once; the name is shown intact. |
| K-02 | PASS | Technician registered with a photo: PENDING in the database and on home, three documents asked for, no jobs. |
| K-03 | PASS | Phone of consumer1 saved (then put back). Password changed on the K-01 account (not consumer1, to keep the demo password): old refused, new works. |
| K-04 | PASS | consumer2: 5 wrong passwords 401, the 6th (right password) 429 "Too many failed logins"; other users not affected. The 15-minute unlock was not waited for. |
| K-05 | PASS | Portfolio table; Day-Ahead table for 2026-10-01..2026-11-30 level 3; "Same data as JSON" opens valid JSON. Intraday 31/10 level 3: 192 rows, level 4: 96 rows, all provisional. |
| K-06 | PASS | Customer bills: no user id, email or consumer column. |
| K-07 | PASS | desk@flexpool.cy: no "Customer bills" in the menu; the page answers 403. |
| K-08 | PASS | One packet for `DEMO-NET-001` (2026-11-20 00:00): MATCHED, reading PENDING. Batch of the other 95: 95 matched, 95 readings. |
| K-09 | PASS | VEE on 2026-11-20: 93 valid, 3 suspect (SPIKE, NEGATIVE_DELTA, SPIKE). Spike accepted; the dip edited to 5070: EDITED, original value and editor kept. Day finalized: 96/96 final. |
| K-10 | PASS | Voltage and unbalance for transformer 1: rows, no error. Losses works for level-1 transformers only (9, 11, 12: rows); for transformer 1 (level 4) it answers "Level-1 transformer not found" by design, so the plan step should name a level-1 transformer. |
| K-11 | PASS | Tree of 17 transformers indented by level (depths 0-3); every parent's import and export = the sum of its children. Current state and Frequency open without error. |
| K-12 | PASS | DEMO_TX_L1 (no. 18): the check page asks for a confirmation; on confirm "1 commands were created" = 1 active meter, +1 row in REMOTE_COMMAND. |
| K-13 | PASS (data) | Map page opens, CSP allows the tiles; map data has transformers and meters; a point inside a rectangle finds a transformer, an empty spot does not. Clicking the popups is still to be checked in a browser. |
| K-14 | PASS | Consumer named `Test <script>alert(1)</script>`: shown escaped on home and profile, never as a script. |
| K-15 | PASS | Instance with the Connect page: profile open, Disconnect in the same session, then the old profile form saved: sent back to connect, phone unchanged in the database. |

Data left in `chadji22`: consumers `k01-*` / `k14-*`, technician `k02-*`, 96 final readings of `DEMO-NET-001` on 2026-11-20
and 2026-11-21, two APPROVED DISCONNECT commands for it (not dispatched), and consumer2 locked for 15 minutes.


### Eliana — Detailed manual testing results (25–26/11/2026)

| Test | Result | Notes |
|---|---|---|
| E-01 | PASS | Availability displayed on S; new slot saved on L. |
| E-02 | PASS (L) | Assigned jobs and meter coordinates displayed correctly locally. |
| E-03 | PASS with limitation | Fault repair completed successfully. Declined request returned to SUBMITTED; direct decline evidence is limited. |
| E-04 | PASS | Meter #13 registered with automatic transformer lookup and three certificates uploaded. Installation work order #15 completed. |
| E-05 | PASS | PDF uploaded successfully and document status set to PENDING. |
| E-06 | PASS with setup workarounds | Document approval, rejection, resubmission and final technician approval successful. |
| E-07 | PASS with limitation | All three certificates approved and meter activated. Premature activation did not proceed in the UI; TR04 was not independently verified. Certificate download was not explicitly verified. |
| E-08 | PASS (S) | Retested the university deployment on 27/11/2026 (`c3def5b`). The officer saw the technician's findings and six history entries, including the transition to COMPLETED. |
| E-09 | PASS | Remote command progressed from PENDING_APPROVAL to APPROVED, SENT and ACKNOWLEDGED. Attempt count and timestamps recorded. |
| E-10 | PASS | Same-officer final approval denied. Second officer successfully approved the request. Review history confirmed both actors. |
| E-11 | PASS | New service type and OBIS code added without schema changes. |
| E-12 | PASS (S) | Admin pages, audit log and statistics verified in the initial run. On 27/11/2026 (`c3def5b`), the admin verified both tables and the role and approval filters. An email search with APPROVED selected returned only `tech1@mdms.cy`. The account list fit on one page, so second-page navigation was not exercised. |
| E-13 | PASS (UI) | Officer access to the consumer page denied. HTTP 403 status was not independently checked. |

### Fix implemented

- Commit: `c54b11c`
- Branch: `eliana/setup-testing`
- File: `sources/public/staff/work-order.php`
- Added officer work order history and findings using `sp_GetWorkOrderHistory`.
- PHP syntax validation passed.
- Manual verification on the local environment passed.
- No database schema changes were required.

### Testing environment and observations

- University SQL Server build and deployment completed successfully.
- Separate local SQL Server and PHP containers configured for write tests.
- Local upload directory permissions required configuration.
- The E-06 test account required a manual password reset after a password mismatch. No application login defect was confirmed.
- Installation and remote command test data were prepared using existing stored procedures.
- Local automatic pre-merge tests completed successfully.
- Post-deployment retest on 27/11/2026 passed E-08 and E-12 for the available dataset. E-12 second-page navigation requires a larger dataset.
- On the same deployment (`c3def5b`), the photo paths for tech1–tech3 were confirmed in the `egeorg28` database. The tech1 photo opened from My profile → Show my photo.

### Automatic testing results (26/11/2026)

| Test | Result |
|---|---|
| audit_pages.php | PASS: 117 procedure calls, 0 errors, 15 review notes |
| errors_test.php | PASS: all passed with APP_DEBUG=0 |
| smoke.sh | PASS |
| consumer_pages.sh | PASS: 63 passed, 0 failed |
| market_dso_tso.sh | PASS: 160 passed, 0 failed |
| accounts.sh | PASS |
| crawl_links.py | PASS: 163 pages, 2627 URLs, no problems |

All five run_all.sh suites passed on the local environment with WRITE=1.

The initial errors_test.php failure was caused by APP_DEBUG=1.
The test passed after disabling debug mode for the test execution.
No source code changes were required.

The Connect-page suite was not applicable to this local setup.
Server replica and post-deployment verification remain pending.

## 7. Known, not bugs

* `account/photo.php` answers 404 for a demo technician if the server misses its photo file. Fixed on 27/11: do step 2b
  of `deploy/DEPLOY.md` (copy `deploy/demo-photos/`; on an older database run `sql/fix_demo_photo_paths.sql`).
  The demo technicians' *documents* still have old paths, so the officers' review page shows them without a download
  link (a note, not a bug).
* Some pagers use query-only links (`href="?page=2"`): correct in any folder (crawl note).
* After about 20-30 minutes idle the server forgets the session: Connect again.
* The login lock also blocks the right password for 15 minutes after 5 wrong ones (by design).
