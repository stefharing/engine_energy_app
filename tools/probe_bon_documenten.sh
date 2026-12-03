#!/usr/bin/env bash
# Proef (alleen lezen, testadministratie): kunnen we documenten ophalen die in
# Ridder aan een SERVICEBON hangen? Probeert enkele mogelijke endpoints.
#
#   tools/probe_bon_documenten.sh <jobOrderId>     # bijv. 78 (id, niet bonnummer)
set -uo pipefail
cd "$(dirname "$0")/.."
ID="${1:?Geef het id van een bon met documenten, bijv. 78}"

KEY=$(python3 - <<'PY'
import re
s=open('lib/core/api/api_config.dart').read()
print(re.findall(r"apiKey:\s*'([^']+)'",s)[1])   # [1] = testomgeving
PY
)
V2="https://api.eciridderiq.com/Engine%20Energy%20B.V./RIQ_80167_3/v2"
V1="https://api.eciridderiq.com/Engine%20Energy%20B.V./RIQ_80167_3/v1"

probe() {
  echo; echo "=== GET $1"
  curl -sS -m 30 -g -H "X-API-KEY: $KEY" -H "Accept: application/json" \
    -w "\n[HTTP %{http_code}]\n" "$2" | head -c 1500; echo
}

probe "production/joborders/$ID/documents" "$V2/production/joborders/$ID/documents?page=1&size=20"
probe "service/joborders/$ID/documents"    "$V2/service/joborders/$ID/documents?page=1&size=20"
probe "iqsystem/documents (filter op bon)" "$V2/iqsystem/documents?page=1&size=20&filter=joborder.id[eq]$ID"
probe "ServiceRemote/JobOrder/$ID (v1)"    "$V1/ServiceRemote/JobOrder/$ID"
echo; echo "Klaar. Stuur de uitvoer naar Claude."
