#!/usr/bin/env bash
# 3NF (schema v7, 30/11/2026) on the course server SQL2025, database ichara09.
# Follows evidence/C6-sql2025/run_on_sql2025.sh and adds a same-server before / after performance run:
#   0. guard (server, database, committed code), lab inventory, Query Store
#   1. v6 baseline: fresh build of the last v6 commit, then perf.sql           (before)
#   2. v7 build #1, then perf.sql                                              (after)
#   3. v7 build #2 (re-runnable on a populated database)
#   4. tests.sql, the sql/ seeds and telemetry / VEE tests, select.sql
#   5. NF_proof_do_not_split.sql on the demo data
#   6. final clean build (the database keeps the import.sql demo data), Lab 7 procedures of ../web/mdms_lab7.sql
#   7. lab inventory again (must be identical), Query Store, space
# Run from the repo root, on the UCY VPN:  V6DIR=<empty folder> bash evidence/3NF-2026-11-30/run_on_sql2025.sh
# The password is read from the user environment variable SQLCMDPASSWORD. Stops at the first failure;
# build_all.sql is re-runnable, so a failed run is repaired by running the script (or build_all.sql) again.
set -u -o pipefail
E=evidence/3NF-2026-11-30/sql2025
V6REF=568446b                       # last commit with schema v6 (parent of the 3NF commit)
LAB7=../web/mdms_lab7.sql           # Lab 7 procedures (not part of the build; they read PREMISE / METER)
fail0() { echo "STOPPED: $1"; exit 1; }
[ -f build_all.sql ] || fail0 "not in the repo root (the :r paths are relative)"
git diff --quiet HEAD -- '*.sql' || fail0 "uncommitted SQL changes"
[ -n "${V6DIR:-}" ] && [ -d "$V6DIR" ] && [ -z "$(ls -A "$V6DIR")" ] || fail0 "set V6DIR to an existing empty folder"
[ -f "$LAB7" ] || fail0 "$LAB7 not found"
mkdir -p $E
echo "code under test: $(git rev-parse --short HEAD) on $(git branch --show-current); v6 baseline: $V6REF" | tee $E/commit.txt

export SQLCMDPASSWORD="$(powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('SQLCMDPASSWORD','User')" | tr -d '\r\n')"
Q() { /c/Users/ioann/tools/sqlcmd/sqlcmd.exe -S 'mssql.cs.ucy.ac.cy\SQL2025' -U ichara09 -d ichara09 -C -I -b -W -l 30 "$@"; }
SPACE="SET NOCOUNT ON; SELECT CAST(FILEPROPERTY('ichara09_Data','SpaceUsed')*8/1024.0 AS decimal(9,2))"
step() { echo "$(date +%H:%M:%S) $1"; }
fail() { step "STOPPED: $1"; exit 1; }
counts() { tail -12 "$1" | tr '\n' ' ' | grep -oE '(tables|triggers|procedures) [0-9]+|indexes[^0-9]*[0-9]+' | tr '\n' ' '; }
perfline() { grep -E '^ALL ' "$1" | head -1; }

# 0. right server and database; lab tables as on 25/11
Q -h -1 -Q "IF @@SERVERNAME <> N'ntheva\SQL2025' OR DB_NAME() <> N'ichara09' THROW 50000, 'Wrong server or database', 1; SELECT 'target ok: '+@@SERVERNAME+' / '+DB_NAME()" || fail "guard"
Q -h -1 -i $E/lab_inventory_v7.sql | grep -E '^(TABLE|FK)\|' > $E/lab_inventory_start.txt
diff -q --strip-trailing-cr evidence/C6-sql2025/lab_inventory_before_25-11.txt $E/lab_inventory_start.txt >/dev/null || fail "lab tables changed since the 25/11 inventory (see lab_inventory_start.txt)"
step "lab inventory unchanged since 25/11; data $(Q -h -1 -Q "$SPACE" | head -1) MB; query store $(Q -h -1 -Q 'SET NOCOUNT ON; SELECT actual_state_desc FROM sys.database_query_store_options' | head -1)"
Q -Q "CHECKPOINT" > /dev/null || fail "CHECKPOINT"

# 1. before: the v6 code, freshly built, then perf.sql
git archive $V6REF | tar -x -C "$V6DIR" || fail "git archive $V6REF"
(cd "$V6DIR" && Q -i build_all.sql) > $E/01-v6-build_all.txt 2>&1 || fail "v6 build (see $E/01-v6-build_all.txt)"
step "v6 build OK: $(counts $E/01-v6-build_all.txt)data $(Q -h -1 -Q "$SPACE" | head -1) MB"
(cd "$V6DIR" && Q -i perf.sql) > $E/02-v6-perf_sql.txt 2>&1 || fail "v6 perf.sql (see $E/02-v6-perf_sql.txt)"
step "v6 perf: $(perfline $E/02-v6-perf_sql.txt)"

# 2-3. after: the v7 code, built twice; perf.sql on the fresh build
Q -i build_all.sql > $E/03-v7-build_all-run1.txt 2>&1 || fail "v7 build 1 (see $E/03-v7-build_all-run1.txt)"
step "v7 build 1 OK: $(counts $E/03-v7-build_all-run1.txt)data $(Q -h -1 -Q "$SPACE" | head -1) MB"
Q -i perf.sql > $E/04-v7-perf_sql.txt 2>&1 || fail "v7 perf.sql (see $E/04-v7-perf_sql.txt)"
step "v7 perf: $(perfline $E/04-v7-perf_sql.txt)"
Q -i build_all.sql > $E/05-v7-build_all-run2.txt 2>&1 || fail "v7 build 2 (see $E/05-v7-build_all-run2.txt)"
step "v7 build 2 OK: $(counts $E/05-v7-build_all-run2.txt)data $(Q -h -1 -Q "$SPACE" | head -1) MB"

# 4. tests
Q -i tests.sql > $E/06-tests_sql.txt 2>&1 || fail "tests.sql"
grep -qE "tests.sql: [0-9]+ tests, 0 not passed" $E/06-tests_sql.txt || fail "tests.sql has tests that did not pass (see $E/06-tests_sql.txt)"
step "$(grep -E 'tests.sql: [0-9]+ tests' $E/06-tests_sql.txt)"
n=10
for f in seed_grid seed_telemetry_demo test_telemetry_parsing test_telemetry_ingest test_telemetry_storage test_vee_range test_vee_delta test_vee_edit test_vee_spike_preview; do
  Q -i sql/$f.sql > $E/$n-sql-$f.txt 2>&1 || fail "sql/$f.sql"
  grep -qE '(^|[[:space:]])FAIL([[:space:]:]|$)' $E/$n-sql-$f.txt && fail "sql/$f.sql has a FAIL"
  n=$((n + 1))
done
step "telemetry / VEE: $(cat $E/1[3-6]-sql-*.txt | grep -E '^PASS [0-9]+$' | awk '{s += $2} END {print s}') tests passed (expect 26); vee_edit and spike_preview: $(grep -ch '^PASS:' $E/17-sql-*.txt $E/18-sql-*.txt | awk '{s += $1} END {print s}') of 2 PASS"
Q -i select.sql > $E/20-select_sql.txt 2>&1 || fail "select.sql"
step "select.sql OK, use cases: $(grep -oE '=== UC-[0-9]+' $E/20-select_sql.txt | sort -u | wc -l) headers; data $(Q -h -1 -Q "$SPACE" | head -1) MB"

# 5. NF proof (read-only, tempdb tables) on the demo data
Q -i evidence/NF_proof_do_not_split.sql > $E/21-NF_proof_output.txt 2>&1 || fail "NF proof"
step "NF proof OK"

# 6. final clean build; Lab 7 procedures on the v7 schema (import.sql already writes the corrected demo photo paths
#    of sql/fix_demo_photo_paths.sql, so that fix is kept by the rebuild)
Q -i build_all.sql > $E/22-final-build_all.txt 2>&1 || fail "final build"
step "final build OK: $(counts $E/22-final-build_all.txt)data $(Q -h -1 -Q "$SPACE" | head -1) MB"
Q -i "$LAB7" > $E/23-lab7.txt 2>&1 || fail "Lab 7 procedures"
Q -Q "EXEC dbo.sp_MeterStatusSummary; EXEC dbo.sp_PremisesByDistrict @district = N'Λευκωσία';" >> $E/23-lab7.txt 2>&1 || fail "Lab 7 smoke test"
step "Lab 7 procedures updated and answer"

# 7. lab tables unchanged, Query Store still off
Q -h -1 -i $E/lab_inventory_v7.sql | grep -E '^(TABLE|FK)\|' > $E/lab_inventory_after.txt
diff -q --strip-trailing-cr $E/lab_inventory_start.txt $E/lab_inventory_after.txt >/dev/null && step "lab inventory identical after the run" || fail "lab inventory differs (see lab_inventory_after.txt)"
step "query store: $(Q -h -1 -Q 'SET NOCOUNT ON; SELECT actual_state_desc FROM sys.database_query_store_options' | head -1); data $(Q -h -1 -Q "$SPACE" | head -1) MB"
step "ALL DONE"
