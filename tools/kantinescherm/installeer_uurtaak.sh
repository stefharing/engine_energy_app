#!/usr/bin/env bash
# Zet ./run.sh elk uur in een launchd-taak op deze Mac.
#   ./installeer_uurtaak.sh          installeren (of opnieuw instellen)
#   ./installeer_uurtaak.sh --weg    weer verwijderen
# Log: logs/uurtaak.log. De Mac moet aan en wakker zijn om te draaien.
set -euo pipefail
cd "$(dirname "$0")"
DIR="$(pwd)"
LABEL="nl.engineenergy.kantinescherm"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMEIN="gui/$(id -u)"

if [ "${1:-}" = "--weg" ]; then
  launchctl bootout "$DOMEIN/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"
  echo "Uurtaak verwijderd."
  exit 0
fi

FB="$(command -v firebase || true)"
NODE="$(command -v node || true)"
if [ -z "$FB" ] || [ -z "$NODE" ]; then
  echo "firebase of node niet gevonden. Installeer eerst: npm install -g firebase-tools" >&2
  exit 1
fi
PADEN="$(dirname "$FB"):$(dirname "$NODE"):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

mkdir -p "$HOME/Library/LaunchAgents" "$DIR/logs"
cat > "$PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$DIR/run.sh</string></array>
  <key>WorkingDirectory</key><string>$DIR</string>
  <key>StartInterval</key><integer>3600</integer>
  <key>RunAtLoad</key><true/>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>$PADEN</string></dict>
  <key>StandardOutPath</key><string>$DIR/logs/uurtaak.log</string>
  <key>StandardErrorPath</key><string>$DIR/logs/uurtaak.log</string>
</dict>
</plist>
PLISTEOF

launchctl bootout "$DOMEIN/$LABEL" 2>/dev/null || true
launchctl bootstrap "$DOMEIN" "$PLIST"
echo "Klaar: ./run.sh draait nu elk uur (en meteen één keer). Log: $DIR/logs/uurtaak.log"
