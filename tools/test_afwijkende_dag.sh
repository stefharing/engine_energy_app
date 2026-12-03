#!/usr/bin/env bash
# Proef in de TESTADMINISTRATIE (RIQ_80167_3): maakt een afwijkende werkdag
# aan (of verwijdert hem), zodat je daarna in de app indirecte uren kunt
# boeken op een dag buiten je rooster.
#
#   tools/test_afwijkende_dag.sh aanmaken 2026-12-09        # woensdag, werkdag 8 uur
#   tools/test_afwijkende_dag.sh aanmaken 2026-12-09 5      # werkdag-id 5 = "Werkdag 3 uur"
#   tools/test_afwijkende_dag.sh verwijderen <id>           # id uit het antwoord van aanmaken
#
# Werkdag-id's (testadministratie): 1 = 8 uur, 5 = 3 uur, 6 = 0-Uren,
# 7 = 4 uur, 8 = 7,6 uur, 4 = Afwezig. Medewerker: EMP=14 (Stef).
set -uo pipefail
cd "$(dirname "$0")/.."
EMP="${EMP:-14}"
ACTIE="${1:?Gebruik: aanmaken <datum> [werkdag-id] | verwijderen <id>}"
KEY=$(python3 - <<'PY'
import re
s=open('lib/core/api/api_config.dart').read()
print(re.findall(r"apiKey:\s*'([^']+)'",s)[1])   # [1] = testomgeving
PY
)
V2="https://api.eciridderiq.com/Engine%20Energy%20B.V./RIQ_80167_3/v2"

case "$ACTIE" in
  aanmaken)
    DATUM="${2:?Geef een datum, bijv. 2026-12-09}"
    WERKDAG="${3:-1}"
    echo "Testadministratie: afwijkende werkdag $WERKDAG voor medewerker $EMP op $DATUM aanmaken."
    read -r -p "Doorgaan? [j/N] " ok
    [[ "$ok" == "j" || "$ok" == "J" ]] || exit 1
    curl -sS -m 30 -X POST "$V2/projects/oddworkingtimes" \
      -H "X-API-KEY: $KEY" -H "Content-Type: application/json" -H "Accept: application/json" \
      -d "{\"date\":\"${DATUM}T00:00:00\",\"employee\":{\"id\":$EMP},\"workday\":{\"id\":$WERKDAG}}" \
      -w "\n[HTTP %{http_code}]\n"
    echo "Onthoud het 'id' uit het antwoord om hem later te verwijderen."
    ;;
  verwijderen)
    ID="${2:?Geef het id van de afwijkende werkdag}"
    echo "Testadministratie: afwijkende werkdag $ID verwijderen."
    read -r -p "Doorgaan? [j/N] " ok
    [[ "$ok" == "j" || "$ok" == "J" ]] || exit 1
    curl -sS -m 30 -X DELETE "$V2/projects/oddworkingtimes/$ID" \
      -H "X-API-KEY: $KEY" -H "Accept: application/json" -w "\n[HTTP %{http_code}]\n"
    ;;
  *) echo "Onbekende actie: $ACTIE" >&2; exit 1 ;;
esac
