#!/bin/bash
# READ-ONLY check of a course database against the verified build. Needs the university VPN.
# usage (Git Bash, from this folder):  bash run_course_check.sh 'mssql.cs.ucy.ac.cy\SQL2025'   or   bash run_course_check.sh mssql.cs.ucy.ac.cy
# The password is read from the Windows user variable SQLCMDPASSWORD; it is never printed or put on the command line.
set -u
srv="${1:?server}"; here="$(cd "$(dirname "$0")" && pwd)"; tag="$(echo "$srv" | tr '\' '_')"
export SQLCMDPASSWORD="$(powershell.exe -NoProfile -Command "[Console]::Out.Write([Environment]::GetEnvironmentVariable('SQLCMDPASSWORD','User'))" | tr -d '\r\n')"
/c/Users/ioann/tools/sqlcmd/sqlcmd.exe -S "$srv" -U ichara09 -d ichara09 -C -I -b -W -h -1 \
  -i "$(cygpath -m "$here/course_db_readonly_check.sql")" > "$here/server_objects-$tag.txt" 2>&1; echo "sqlcmd exit=$?"
grep '^#' "$here/server_objects-$tag.txt"
if diff <(grep -v '^#' "$here/expected_objects.txt") <(grep -v '^#' "$here/server_objects-$tag.txt" | grep -v '^\s*$'); then
  echo "RESULT: $srv has exactly the verified MDMS-Cy code (200 objects)."
else
  echo "RESULT: differences above ('<' = expected, missing or different on the server; '>' = on the server only)."
fi
