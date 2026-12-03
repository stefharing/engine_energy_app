#!/usr/bin/env bash
# Haalt de bonnen uit Ridder, maakt de pagina en zet hem op Firebase Hosting.
# Gebruik: ./run.sh            (genereren + uploaden)
#          ./run.sh --geen-upload   (alleen genereren, om te bekijken)
set -euo pipefail
cd "$(dirname "$0")"
[ -d .venv ] || python3 -m venv .venv
.venv/bin/pip install -q -r requirements.txt
.venv/bin/python genereer.py
if [ "${1:-}" != "--geen-upload" ]; then
  firebase deploy --only hosting
fi
