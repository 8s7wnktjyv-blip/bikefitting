#!/bin/sh
# Startet den Test-Server (Nachbau der Datenbank) und führt alle Browser-Tests aus (iPhone-13-Ansicht).
# Aufruf: sh tests/e2e/run.sh   (braucht Node 20+ und Playwright mit Chromium)
cd "$(dirname "$0")"
node mock.js > /tmp/fyf-mock.log 2>&1 &
MOCK=$!
trap 'kill $MOCK 2>/dev/null' EXIT
# Auf den Mock warten statt pauschal zu schlafen (CI kann langsamer starten).
i=0
while [ $i -lt 50 ]; do
  if node -e "fetch('http://localhost:8765/__health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))" 2>/dev/null; then break; fi
  i=$((i+1)); sleep 0.2
done
FAIL=0
FAILED=""
for t in t*.js; do
  # Jeder Test startet mit leerem Mock-Zustand, damit Reihenfolge keine Rolle spielt.
  node -e "fetch('http://localhost:8765/__reset').catch(()=>{})" 2>/dev/null
  OUT=$(node "$t" < /dev/null 2>&1); RC=$?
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
