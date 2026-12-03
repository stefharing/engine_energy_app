#!/usr/bin/env bash
# Proef (alleen lezen, testadministratie): hoe legt Ridder het rooster en
# afwijkende werkdagen vast? Geeft de ruwe antwoorden.
#
#   tools/probe_rooster.sh <employeeId>     # Ridder-id van de medewerker
#   tools/probe_rooster.sh stef@engine-energy.nl   # of je e-mailadres / naam
#   tools/probe_rooster.sh stef@engine-energy.nl live   # LIVE-administratie (alleen lezen)
set -uo pipefail
cd "$(dirname "$0")/.."
ARG="${1:?Geef je Ridder-id, e-mailadres of naam}"
OMGEVING="${2:-test}"   # test (standaard) of live; er wordt alleen gelezen
KEY=$(python3 - "$OMGEVING" <<'PY'
import re
s=open('lib/core/api/api_config.dart').read()
import sys
keys=re.findall(r"apiKey:\s*'([^']+)'",s)    # [0] = live, [1] = test
print(keys[0] if sys.argv[1]=="live" else keys[1])
PY
)
case "$OMGEVING" in
  live) ADMIN="RIQ_80167_0" ;;
  test) ADMIN="RIQ_80167_3" ;;
  *) echo "Tweede argument moet 'test' of 'live' zijn." >&2; exit 1 ;;
esac
V2="https://api.eciridderiq.com/Engine%20Energy%20B.V./$ADMIN/v2"
echo "Omgeving: $OMGEVING ($ADMIN), alleen lezen."
# Is het argument geen getal, zoek de medewerker dan op in Ridder.
if [[ "$ARG" =~ ^[0-9]+$ ]]; then
  EMP="$ARG"
else
  RAW=$(curl -sS -m 30 -w "\n[HTTP %{http_code}]" -H "X-API-KEY: $KEY" \
    -H "Accept: application/json" "$V2/hours/employees?page=1&size=200")
  EMP=$(printf '%s' "$RAW" | ARG="$ARG" python3 -c '
import json,os,re,sys
raw=sys.stdin.read()
status=re.search(r"\[HTTP (\d+)\]\s*$",raw)
body=raw[:status.start()] if status else raw
try:
    d=json.loads(body)
except Exception as e:
    print("Antwoord niet te lezen (HTTP %s): %s" % (status.group(1) if status else "?", body[:300]),file=sys.stderr); print(""); sys.exit()
l=d.get("data") or d.get("items") if isinstance(d,dict) else d
if not l:
    print("Geen medewerkers in het antwoord (HTTP %s): %s" % (status.group(1) if status else "?", body[:400]),file=sys.stderr); print(""); sys.exit()
q=os.environ["ARG"].lower()
def regel(e): return "  id %-5s %-35s %s" % (e.get("id"), e.get("recordtag") or e.get("name") or "", e.get("email") or "")
m=[e for e in l if q in json.dumps(e,ensure_ascii=False).lower()]
if len(m)==1:
    print(m[0]["id"])
else:
    print("%d medewerkers opgehaald, %d passen bij %r." % (len(l),len(m),os.environ["ARG"]),file=sys.stderr)
    for e in (m or l)[:60]: print(regel(e),file=sys.stderr)
    print("")
')
  [[ -n "$EMP" ]] || { echo "Kies het juiste id uit de lijst hierboven en draai: tools/probe_rooster.sh <id>" >&2; exit 1; }
  echo "Medewerker-id: $EMP"
fi

probe() {
  echo; echo "=== GET $1"
  curl -sS -m 30 -g -H "X-API-KEY: $KEY" -H "Accept: application/json" \
    -w "\n[HTTP %{http_code}]\n" "$V2$1" | head -c 7000; echo
}
probe "/hours/employees/$EMP"
probe "/projects/oddworkingtimes?page=1&size=10&sort=date.desc"
probe "/projects/oddworkingtimes?page=1&size=10&sort=date.desc&filter=employee.id[eq]$EMP"
probe "/projects/workdays?page=1&size=50"
probe "/projects/timetables?page=1&size=20"
probe "/projects/timetableoffsets?page=1&size=20&filter=employee.id[eq]$EMP"
echo; echo "Klaar. Stuur de uitvoer naar Claude."
