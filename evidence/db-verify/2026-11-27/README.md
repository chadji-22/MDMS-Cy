# MDMS-Cy database verification, 27/11/2026

Code: MDMS-Cy-io working tree, branch `ioannis/testing-evidence` (b9ded2d). The SQL is identical to `origin/testing`
(057f758) and to `5415192`; between `30ebc4f` (the SQL2025 deploy of 25/11) and today the only `.sql` change is
`evidence/D9/least_privilege.sql`, which is not part of the build.
Server: local container `mdms-sql`, SQL Server 2022, login `sa`. Fresh databases with the course settings: SIMPLE recovery,
RCSI on, data MAXSIZE 27 MB, log MAXSIZE 20 MB (`mdms_verify`, `mdms_verify_bulk`) or 12 MB (`mdms_verify12`).

| Check | Result | Output |
|---|---|---|
| `build_all.sql` x3 (20 MB log; fresh, fresh, populated) | exit 0, 0 `Msg`; 25 tables / 8 views / 8 + 2 functions / 24 triggers / 118 procedures / 15 indexes, as expected | 01-*, 30-build3-mdms_verify |
| `build_all.sql` x3 (12 MB log; fresh, fresh, populated) | exit 0, 0 `Msg`, same counts; data identical to the 20 MB build (row counts, statuses, aggregate totals) | 21-*, 30-build3-mdms_verify12, 31-snap-* |
| `tests.sql` | 82 tests, 0 not passed (both databases) | 03, 22 |
| `select.sql` | exit 0, 0 errors, UC-01 to UC-20 present | 04 |
| `sql/` seeds + 4 telemetry/VEE tests | 4 + 8 + 5 + 9 = 26, 0 not passed; each cleans up after itself | 10-16 |
| `sql/test_vee_edit.sql`, `test_vee_spike_preview.sql` | PASS, PASS | 17, 18 |
| `bulk_import.sql` (24 `.dat` files, fresh DB, no import.sql) | exit 0, 0 errors; data identical to the import.sql build | 40-43 |
| App ↔ DB: every `sp_`/`fn_` name used in `sources/` (93) exists | 0 missing | 50, app_calls.txt |
| Module fingerprint (all MDMS-Cy proc/function/view/trigger text) | 229391377 on all 3 fresh builds and on `mdms2` (the DB the 27/11 web gate used) | 60, 61 |
| Course servers (SQL2025, 2022) | NOT CHECKED: VPN down. Run `run_course_check.sh` (read-only, see below) | — |
| Per-object SHA-256 list (`expected_objects.txt`: 25 U, 8 V, 8 FN, 2 TF, 24 TR, 118 P, 15 IX) | identical on `mdms_verify`, `mdms_verify12`, `mdms_verify_bulk`, `mdms2` | objects-*.txt |

Other checks: tests.sql, import.sql and the `sql/` tests take their dates from `SYSUTCDATETIME()` ("previous month") or use
fixed slots on the demo meter, so they do not assume that "now" is November.

## Checking a course server (read-only, VPN on)

    bash run_course_check.sh 'mssql.cs.ucy.ac.cy\SQL2025'     # the database in use since 25/11
    bash run_course_check.sh mssql.cs.ucy.ac.cy               # the 2022 instance

`course_db_readonly_check.sql` only runs SELECTs. It lists every object that the MDMS-Cy build creates, with a SHA-256 of
its definition (CR and TAB removed, so line endings do not matter; HASHBYTES does not depend on the collation). Lab objects
are not listed. `diff` prints nothing when the server has exactly the verified code.

## Local leftovers

Databases `mdms_verify`, `mdms_verify12`, `mdms_verify_bulk` and folder `/var/opt/mssql/import_verify` in container `mdms-sql`.
`mdms2` and `mdms` were only read. To remove the leftovers:

    MSYS_NO_PATHCONV=1 podman exec -u 0 mdms-sql rm -rf /var/opt/mssql/import_verify
    # in sqlcmd as sa on 127.0.0.1,11433:  DROP DATABASE mdms_verify; DROP DATABASE mdms_verify12; DROP DATABASE mdms_verify_bulk;
