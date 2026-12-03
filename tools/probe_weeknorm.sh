#!/usr/bin/env bash
# Alleen lezen: hoe staat het rooster (uren per week) van een medewerker in Ridder?
#   tools/probe_weeknorm.sh <employeeId> [test|live]
set -uo pipefail
cd "$(dirname "$0")/.."
EMP="${1:?Geef je Ridder-id}"
OMG="${2:-live}"
KEY=$(python3 - "$OMG" <<'PY'
import re,sys
s=open('lib/core/api/api_config.dart').read()
k=re.findall(r"apiKey:\s*'([^']+)'",s)
print(k[0] if sys.argv[1]=="live" else k[1])
PY
)
[[ "$OMG" == live ]] && ADMIN=RIQ_80167_0 || ADMIN=RIQ_80167_3
V2="https://api.eciridderiq.com/Engine%20Energy%20B.V./$ADMIN/v2"
p() { echo; echo "=== GET $1"; curl -sS -m 30 -g -H "X-API-KEY: $KEY" -H "Accept: application/json" -w "\n[HTTP %{http_code}]\n" "$V2$1" | head -c 6000; echo; }
p "/hours/employees/$EMP"
p "/projects/timetableoffsets?page=1&size=20&filter=employee.id[eq]$EMP"
p "/projects/timetables?page=1&size=50"
p "/projects/timetableworkdays?page=1&size=200"
echo; echo "Klaar. Stuur de uitvoer naar Claude."
