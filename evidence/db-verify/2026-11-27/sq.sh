#!/bin/bash
# usage: sq.sh <db> <outfile> [sqlcmd args...]  -- runs go-sqlcmd against local mdms-sql as sa
db="$1"; out="$2"; shift 2
export SQLCMDPASSWORD="$(MSYS_NO_PATHCONV=1 podman exec mdms-sql printenv MSSQL_SA_PASSWORD)"
{ echo "# sqlcmd -S 127.0.0.1,11433 -U sa -d $db -C -I -b -W $*   ($(date '+%F %T'))"; 
  /c/Users/ioann/tools/sqlcmd/sqlcmd.exe -S 127.0.0.1,11433 -U sa -d "$db" -C -I -b -W "$@" 2>&1; echo "# exit=$?"; } > "$out"
tail -1 "$out"
