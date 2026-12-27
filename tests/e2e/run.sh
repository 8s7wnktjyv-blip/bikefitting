#!/bin/sh
# Startet die Test-Server (Nachbau der Datenbank) und führt alle Browser-Tests aus (iPhone-Ansicht).
# Aufruf: sh tests/e2e/run.sh   (braucht Node 20+ und Playwright mit Chromium)
# Ablauf/Worker/Retry/Annotationen: tests/e2e/run.js (FYF_WORKERS, FYF_PORT, FYF_ONLY).
cd "$(dirname "$0")"
exec node run.js
