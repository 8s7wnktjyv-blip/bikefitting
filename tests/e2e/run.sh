#!/bin/sh
# Startet den Test-Server (Nachbau der Datenbank) und führt alle Browser-Tests aus (iPhone-13-Ansicht).
# Aufruf: sh tests/e2e/run.sh   (braucht Node 20+ und Playwright mit Chromium)
cd "$(dirname "$0")"
node mock.js > /tmp/fyf-mock.log 2>&1 &
MOCK=$!
trap 'kill $MOCK 2>/dev/null' EXIT
# Auf den Mock warten statt pauschal zu schlafen (CI kann langsamer starten).
# Kommt er nicht hoch, sofort abbrechen statt alle Tests einzeln scheitern zu lassen.
i=0; OK=0
while [ $i -lt 50 ]; do
  if node -e "fetch('http://localhost:8765/__health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))" 2>/dev/null; then OK=1; break; fi
  i=$((i+1)); sleep 0.2
done
if [ $OK -ne 1 ]; then
  echo "✗ Mock-Server nicht erreichbar (http://localhost:8765/__health) – Abbruch. Log: /tmp/fyf-mock.log"
  cat /tmp/fyf-mock.log 2>/dev/null | tail -20
  exit 1
fi
# Per-Test-Timeout, damit ein hängender Test nicht die ganze CI blockiert (portabel).
TIMEOUT=""
if command -v timeout >/dev/null 2>&1; then TIMEOUT="timeout 120";
elif command -v gtimeout >/dev/null 2>&1; then TIMEOUT="gtimeout 120"; fi
FAIL=0
FAILED=""
for t in t*.js; do
  # Jeder Test startet mit leerem Mock-Zustand, damit Reihenfolge keine Rolle spielt.
  node -e "fetch('http://localhost:8765/__reset').catch(()=>{})" 2>/dev/null
  OUT=$($TIMEOUT node "$t" < /dev/null 2>&1); RC=$?
  if [ $RC -eq 124 ]; then OUT="$OUT
TIMEOUT nach 120s"; fi
  if [ $RC -ne 0 ] || ! echo "$OUT" | grep -q "Fehler: keine" || echo "$OUT" | grep -qE "FEHLT|KEIN FENSTER|NICHT markiert"; then
    echo "✗ $t"
    echo "$OUT"
    FAIL=1
    FAILED="$FAILED $t"
  else
    echo "✓ $t"
  fi
done
if [ $FAIL -ne 0 ]; then
  echo "FAILED:$FAILED"
fi
exit $FAIL
