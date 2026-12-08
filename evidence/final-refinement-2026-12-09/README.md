# Final refinement 12/2026: monthly totals stay visible after an approved GDPR request

Requested by the instructor after the oral exam: after a GDPR request is executed, the raw 15-minute readings older
than 1 month are deleted, but the consumer can still log in and see the monthly (and yearly) totals.
Runs of 8/12/2026 UTC (9/12 local time). Code: branch `final-refinement`, commits fc5048f and ab656c9 (+ docs commit).

## What changed

- `fn_CanViewAggregates` (new): MONTH / YEAR totals of the consumer's own meters always visible; DAY totals keep the
  paid-access rule, without the retention cut. `sp_GetPremiseAggregates` uses it. `fn_CanViewReadings` and
  `sp_GetPremiseReadings` (raw readings) are unchanged.
- Right to be forgotten (`sp_ExecuteGdprRequest`): erases full name (-> FORGOTTEN USER), phone, IBAN, notify flags,
  thresholds, notification recipients; purges raw readings to 1 month. Keeps e-mail + password (the e-mail is the login)
  and `is_active = 1`. `anonymized_at` still records the execution (TR10 logs ANONYMIZE).
  Follow-ups: `CK_USER_ACCOUNT_anonymized` is now `anonymized_at IS NULL OR role_code = 'CONSUMER'`; `sp_Login` and
  `fn_UserHasRole` no longer refuse a forgotten account; `sp_SetUserActive` no longer refuses to re-activate one;
  TR10 keeps auditing the later password / profile changes of a forgotten consumer.
- Pages: consumer Totals / Past data / Privacy texts, staff GDPR execute text, staff accounts status column;
  Monthly view defaults to the last 12 months.
- `import.sql`: CHECKPOINT before each finalize / transformer step (12 MB log of the 2022 instance). No data change.
- `seed_exam_demo.sql`: consumer11 also gets one raw day yesterday; two failed packets (UNMATCHED, QUARANTINED) stored.

## Files

| File | What it shows |
|---|---|
| `before_state_2025.log`, `before_state_2022.log` | state before anything was changed: request 3 PRE_APPROVED on both |
| `before_scenario_sql2025.log` | **before the fix** (rolled back): old MONTH totals 50008 even before GDPR; after RTBF login 50006, totals 50002 |
| `after_scenario_sql2025.log`, `after_scenario_sql2022.log` | **after the fix** (rolled back): login OK, MONTH total 56.36 kWh before = after, raw 384 -> 0 old, 192 last month kept, phone/IBAN NULL; consumer12 sees 12 MONTH + 1 YEAR totals without buying |
| `sql2025_tests.log` | `tests.sql`: **115 / 115 PASS** (99 earlier tests, E5 and I1 rewritten for the new rule, + 16 new O0-O8) |
| `sql2025_tests_run1.log` | first run: O0 counted bill payments wrongly, O8 read @@TRANCOUNT inside an INSERT (test bugs, fixed) |
| `sql2025_build1.log`, `sql2025_build2.log`, `sql2025_seed.log` | intermediate SQL2025 builds (tests, seed trial) |
| `sql2025_build_final.log`, `sql2025_seed_final.log` | final SQL2025 build + seed (the submitted state) |
| `sql2022_build_try1_logfull.log`, `sql2022_build_try2_logfull.log` | 2022 builds that hit 9002 (log full, 12 MB cap) before the import.sql CHECKPOINTs |
| `sql2022_build_final.log`, `sql2022_seed_final.log` | final 2022 build + seed |
| `final_report_sql2025.log`, `final_report_sql2022.log` | accounts, prosumers, transformer levels, rows per table (**17,483** on both, identical) |
| `sql2025_lab_before.log`, `sql2025_lab_after.log` | lab tables and Lab 7 / diagram procedures on SQL2025: unchanged |
| `*.sql` | the scripts used (`before_after_scenario.sql` rolls back everything it does) |

## Not done here

- Screenshots of the consumer Monthly totals page (no browser in this session). The web check needs the PHP redeploy
  and a real (not rolled-back) execution; afterwards the database must be rebuilt and re-seeded.
- `data/*.dat` keep the 30/11 snapshot (bcp only in the local container). They still load: the new CHECK accepts
  the old forgotten row (consumer10, inactive). On a database reloaded from them, test I1 fails (it expects the
  forgotten consumer to be active); build_all.sql + import.sql gives the new state.
