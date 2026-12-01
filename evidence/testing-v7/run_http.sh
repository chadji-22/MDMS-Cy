#!/usr/bin/env bash
# testing-v7 (01/12/2026): every HTTP suite against the live site, READ-ONLY (no WRITE=1, no accounts.sh),
# smoke.sh once. Run from the repo root, VPN on. The SQL password comes from the Windows user variable SQLCMDPASSWORD
# and is passed to the tests as DB_FORM_PASS (never printed).
set -u
B=https://students.cs.ucy.ac.cy/~ichara09/mdms
E=evidence/testing-v7
export BASE_URL=$B DATA_LAST_DAY=2026-10-31
export DB_FORM_PASS="$(powershell.exe -NoProfile -Command "[Console]::Out.Write([Environment]::GetEnvironmentVariable('SQLCMDPASSWORD','User'))" | tr -d '\r\n')"
run() { local name="$1"; shift; local out="$E/$name.txt"
  { echo "# $* ($(date -u +%FT%TZ))"; "$@" 2>&1; echo "# exit=$?  ($(date -u +%FT%TZ))"; } > "$out"
  echo "$(date -u +%T) $name: $(tail -2 "$out" | head -1 | cut -c1-120) [$(tail -1 "$out")]"; }
run http-01-time_pages   python $E/time_pages.py "$B" $E/pages-S.csv 3
run http-02-connect      bash sources/tests/connect.sh
run http-03-smoke        bash sources/tests/smoke.sh
run http-04-crawl_links  python sources/tests/crawl_links.py "$B"
run http-05-consumer     bash -c 'cd sources && bash ../evidence/testing-v7/consumer_pages.sh'
run http-06-market_dso_tso bash -c 'cd sources && bash tests/market_dso_tso.sh'
run http-07-manual_ro    bash $E/manual_ro.sh
echo "$(date -u +%T) HTTP run done"
