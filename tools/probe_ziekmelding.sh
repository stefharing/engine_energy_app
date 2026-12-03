#!/usr/bin/env bash
# Alleen lezen: hoe staan ziekmeldingen in Ridder? (voorbeelden + velden)
#   tools/probe_ziekmelding.sh [live|test]
set -uo pipefail
cd "$(dirname "$0")/.."
OMG="${1:-live}"
KEY=$(python3 - "$OMG" <<'PY'
import re,sys
s=open('lib/core/api/api_config.dart').read()
k=re.findall(r"apiKey:\s*'([^']+)'",s)
print(k[0] if sys.argv[1]=="live" else k[1])
PY
)
[[ "$OMG" == live ]] && ADMIN=RIQ_80167_0 || ADMIN=RIQ_80167_3
V2="https://api.eciridderiq.com/Engine%20Energy%20B.V./$ADMIN/v2"
p() { echo; echo "=== GET $1"; curl -sS -m 30 -g -H "X-API-KEY: $KEY" -H "Accept: application/json" -w "\n[HTTP %{http_code}]\n" "$V2$1" | head -c 5000; echo; }
p "/hours/illnessregistrations?page=1&size=20&sort=date.desc"
p "/hours/illnessregistrations/getdefaults"
p "/hours/illnessregistrations/getavailableworkflowevents"
p "/hours/illnessregistrations/stateflow"
p "/projects/workdays?page=1&size=50"
echo; echo "Klaar. Stuur de uitvoer naar Claude."
