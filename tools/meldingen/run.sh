#!/usr/bin/env bash
# Start de meldingen-webapp op http://127.0.0.1:8001 (maakt zo nodig een venv).
set -euo pipefail
cd "$(dirname "$0")"
[ -f .env ] || { echo "Maak eerst .env (kopieer .env.example)."; exit 1; }
[ -d .venv ] || python3 -m venv .venv
.venv/bin/pip install -q -r requirements.txt
set -a; source .env; set +a
exec .venv/bin/uvicorn app:app --reload --host 127.0.0.1 --port 8001
