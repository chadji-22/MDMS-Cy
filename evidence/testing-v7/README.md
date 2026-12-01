# Automatic tests after the 3NF change (schema v7), 01/12/2026

**Question asked:** does every function work correctly from SQL Server 2025 through the PHP site, in under 2 s?
**Target:** <https://students.cs.ucy.ac.cy/~ichara09/mdms> and `mssql.cs.ucy.ac.cy\SQL2025`, database `ichara09`.

* The database holds schema v7, built on 30/11 from commit `9901425`. Its SQL is identical to `testing` at `d065638`.
  It also holds the `import.sql` demo data, imported on 30/11: readings of 30–31/10/2026.
* No local database was used.
* Ioannis was running the manual tests (`notes/manual-tests-v7.md`) on the same site at the same time.

**Answer.**

* Every page, every read procedure and every write procedure works. The only errors are the refusals the tests
  expect.
* Every page answers in under 0.63 s.
* Every function is under 2 s end to end **except one, which sits on the limit: ingesting one meter-day as a
  batch** (95 packets) takes about 1.96–2.02 s. See "Limits".

## Results

| Test | What | Result | File |
|---|---|---|---|
| Page timer (`time_pages.py`) | Connect, then 9 accounts (all 8 roles). Every reachable page, plus heavier variants (31-day readings, whole-grid reports, market levels, map data, JSON). Each URL 3 times, from this PC over the VPN | **190 requests, 564 timed: max 0.629 s**, 0 over 1 s, 0 over 2 s | `http-01-time_pages.txt`, `pages-S.csv` |
| `connect.sh` | Connect page: wrong logins, connect, login/logout, Disconnect, JSON 401 | **23/23** | `http-02-connect.txt` |
| `smoke.sh` (once) | login, menus per role, 403s, CSRF, cookies, logout, open redirect | **all passed** | `http-03-smoke.txt` |
| `crawl_links.py` | all 8 roles, every reachable page, links stay under the base path, no 404/500 | **151 pages, 2,435 URLs, no problems** (3 known notes) | `http-04-crawl_links.txt` |
| `consumer_pages.sh` (read-only) | consumer pages, guards, access to past data, the 50008 / 50004 messages | **53/53** | `http-05-consumer.txt` |
| `market_dso_tso.sh` (read-only) | market + JSON, DSO, TSO, map data, throttling | **152/152** | `http-06-market_dso_tso.txt` |
| `manual_ro.sh` | manual tests I-03, I-07, I-08, I-09, scripted, read-only | **14/14** | `http-07-manual_ro.txt` |
| Read procedures (`reads.sql`) | all 61 read calls, 3 times each, run as the web user (`EXECUTE AS mdms_php`), timed on the server | **183 calls**: median 5.4 ms, **max 345 ms** (first call, plan compile). One error, by design: 50008 for unbought past data | `sql-reads-raw.txt` |
| Write procedures (`writes.sql`) | 22 chains covering every write procedure (130 calls), each **one transaction, always rolled back**; 3 passes | **0 unexpected errors.** Only the 3 refusals by design: wrong password 50006, admin exists 50003, postal-code rule 50004. Median 13.1 ms | `sql-writes-raw.txt` |
| Rollback check | 18 markers of the rows the chains create (perf users, premises, meters, jobs, events, payments, bills, postal area …) | **all 0** before, after passes 1–2, and after pass 3 | `leftover-before.txt`, `leftover-after.txt` |
| Deployed code | static files on S against `deploy/mdms-app.zip` (060e628) | 6/6 identical (2 CSS files differ only in line endings). PHP source cannot be read over HTTP | `S-deployed-vs-zip.txt` |

The write chains ran from 12:42:53 to 12:43:14 UTC, plus a third pass a few minutes later. They had
`DEADLOCK_PRIORITY LOW`, so a manual test running at the same time would always win a lock conflict.

**The 3NF parts, seen working on SQL2025:**

* the anti-tamper job stored **2** separate recipients (`WORK_ORDER_NOTIFY`), and its history and the district
  filter answer;
* a retention request by consumer2 stores only the meter, and the officer's list shows the consumer;
* the payment list shows the bought access (`HISTORICAL_ACCESS`);
* `sp_AddPremise` with a known postal code and another parish is refused with *"postal code 2018 is Άγιος
  Δημήτριος, Στρόβολος, Λευκωσία."*;
* events show the severity of their type (CRITICAL filter).

## The slowest functions, end to end

Method of 27/11 (`evidence/performance-sql2025`): a page costs about **0.30 s** before its procedure runs (TLS,
login, `EXECUTE AS`, VPN), and each commit costs **2.6 ms**. The SQL figures below are today's maxima over 3 passes.

| Function (page) | SQL max | Commits | Result page | User waits about |
|---|---|---|---|---|
| Ingest a batch of 95 packets, one meter-day (`dso/ingest.php`) | 1.42 s (median 1.37) | 96 → 0.25 s | 0.05 s | **≈ 2.0 s (1.96–2.02)** |
| Run VEE for a meter-day (`dso/vee.php`) | 0.62 s | 1 | 0.05 s | 0.97 s |
| Build transformer totals for a day (`dso/finalize.php`) | 0.56 s | few | 0.05 s | 0.92 s |
| Finalize a day (`dso/finalize.php`) | 0.45 s | 1 | 0.05 s | 0.80 s |
| Refresh transformer state (`tso/`) | 0.36 s | 1 | ≈ 0.35 s | 1.0 s |
| Slowest read page measured (`dso/` as officer) | in the page | – | – | 0.63 s |

`sp_PurgeExpiredReadings` (1.30 s) is a SQL-only job, not a web function. It is slower than on 27/11 (0.37 s)
because the readings of 30–31/10 are now more than a month old, so the purge of the GDPR meter (retention 1 month)
really deletes rows.

## Limits: read before relying on these numbers

* **Batch ingest is at the 2 s limit.** Each packet costs about 14 ms of SQL on SQL2025 today, against 12–13 ms on
  27/11. **The 3NF change is not the cause.** On 30/11, on the same server and data, `perf.sql` measured 1,000 single
  ingestions at a mean of 14.76 ms with v6 and 14.00 ms with v7 (`evidence/3NF-2026-11-30/sql2025`). A batch of 95
  packets multiplies the per-packet cost, so batches above roughly 90 packets now pass 2 s. The fixes listed on 27/11
  still apply, and none is applied:
  1. limit the page to about 80 packets per batch;
  2. run the batch in one transaction, which saves about 0.25 s of commits;
  3. make the ingest set-based.
* **Data volume.** The demo data has 12 meters and 7,550 readings. The 27 MB cap does not allow the large set.
* **Not rerun today, on purpose.** `tests.sql` and the `sql/` telemetry/VEE suites leave test rows in the database.
  They passed on SQL2025 on 30/11 with the same SQL: 99/99 and 26/26 + 2
  (`evidence/3NF-2026-11-30/sql2025/run_log.txt`).
  `accounts.sh` and the `WRITE=1` parts of the HTTP suites write too (TESTING_PLAN §2: never on S).
* **Static PHP audit** (`audit_pages.php`, `errors_test.php`, `php -l`): not run, because there is no PHP on this PC
  and no local containers were to be used. No PHP file changed since it passed on 27/11. The procedure parameters
  were proved unchanged on 30/11 (`evidence/3NF-2026-11-30/local/08-api-v6-vs-v7-diff.txt`).
* **Dates.** The data was imported on 30/11, so "last month" is now November, which has no data. The suites were run
  with `DATA_LAST_DAY=2026-10-31` (testing-v7 copies of `consumer_pages.sh`, `time_pages.py` and `manual_ro.sh`).
  **Rebuild `ichara09` shortly before the demo**, so the imported days fall in the previous month again.

## Files and re-run

* `make_sql.py`: generates `reads.sql`, `writes.sql` and `pilot.sql`. It is the v7 copy of
  `evidence/performance-sql2025/make_sql.py`; its header lists the changes.
* `leftover_check.sql`: the rollback check.
* `run_http.sh`: all HTTP suites, read-only.

Re-run from the repo root, with the VPN on:

```bash
bash evidence/testing-v7/run_http.sh
python evidence/testing-v7/make_sql.py <scratch>
# then run reads.sql, pilot.sql and writes.sql with sqlcmd, and leftover_check.sql before and after
```
