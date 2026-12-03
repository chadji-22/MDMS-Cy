# Exam ready-to-demo state: test runs of 3/12/2026

Code under test: branch `demo`, commit 47977c1 (`sql/seed_exam_demo.sql`, `EXAM_DEMO.md`).
Order on each server: `build_all.sql` (includes `import.sql`) -> `sql/seed_exam_demo.sql` -> `scripts/play_demo.sql`
(every exam step, in SQL) -> `build_all.sql` -> `sql/seed_exam_demo.sql` again, so the server is left in the exam state.

| Where | Result |
|---|---|
| local (SQL Server 2022 container, db `mdmsdemo`, caps 27 MB data / 12 MB log) | build, seed and play passed |
| `mssql.cs.ucy.ac.cy\SQL2025`, db `ichara09` | all passed; lab tables, diagrams and the Lab 7 procedures are unchanged (`lab_2025_before/after.log`) |
| `mssql.cs.ucy.ac.cy` (2022), db `ichara09` | v6 -> v7 rebuild passed. `build2` failed with **9002, log full (12 MB cap) in `sp_BuildTransformerAggregates` during import**. CHECKPOINT, then `build3` passed. Then seed2 and the Lab 7 procedures (`../web/mdms_lab7.sql`). |

The same seed gives the same ids on all three: tech4 = user 22, pending meter 13 (SN-2026-0103), old meter 15
(SN-2025-0102, 425 DAY / 14 MONTH / 1 YEAR aggregates, 14 bills), replacement job 16, raw day 2026-12-02 on meter 6,
GDPR request 3 (PRE_APPROVED). 17,190 rows in the project tables.
`play` results: 2 ESTIMATED (10:00, 10:15), SPIKE 25.6 at 15:00 and NEGATIVE_DELTA at 15:15, day finalized; old meter's
aggregates kept after replacement; same-officer final approval refused; RTBF 384 readings -> 0, 3 aggregates and 2 payments kept;
NET-9999 UNMATCHED and NET-0103 QUARANTINED.
After the final build, the object lists of 2022 and SQL2025 are identical (`obj_*.log`). The only difference is the
system-generated name of the primary key of the table returned by `fn_TransformerSubtree`.
The previous v6 contents of the 2022 database (48 users, 16,127 readings, build of 22/11) were replaced.
