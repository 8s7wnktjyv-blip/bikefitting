#!/bin/sh
# Baut docs/supabase/alles.sql aus den einzelnen Schritten. Aufruf: sh tools/build-alles.sh
# Neue Datenbank-Änderung: neue Datei in docs/supabase anlegen, hier in LISTE ergänzen, SCHEMA um 1 erhöhen.
set -e
cd "$(dirname "$0")/../docs/supabase"
SCHEMA=41
LISTE="start.sql media.sql team.sql netz.sql freigabe.sql pair.sql ausbau.sql feedback.sql werkstatt.sql pass.sql passport.sql funde.sql besitz.sql plattform.sql plattform2.sql stand18.sql stand19.sql stand20.sql stand21.sql stand22.sql stand23.sql stand24.sql stand25.sql station.sql stand26.sql stand27.sql stand28.sql stand29.sql stand30.sql stand31.sql stand32.sql stand33.sql stand34.sql stand35.sql stand36.sql stand37.sql stand38.sql stand39.sql stand40.sql stand41.sql"
{
  echo "-- FYF – Fit your Frame · KOMPLETTE Datenbank (Stand $SCHEMA). Automatisch erzeugt aus: $LISTE"
  echo "-- Nicht von Hand ändern – stattdessen die Einzeldatei ändern und tools/build-alles.sh ausführen."
  echo "-- Mehrfach ausführen schadet nicht: es wird nur ergänzt und ersetzt, keine Daten gelöscht."
  echo "-- Normal läuft das über GitHub → Actions → „Datenbank aktualisieren“ → Run workflow."
  for f in $LISTE; do
    echo; echo "-- ===================== $f ====================="
    cat "$f"
  done
  echo
  echo "-- ===================== Stand der Datenbank (für die Prüfung in der App) ====================="
  echo "create or replace function fyf_schema() returns int language sql immutable as \$\$ select $SCHEMA \$\$;"
  echo "grant execute on function fyf_schema() to anon, authenticated;"
} > alles.sql
echo "alles.sql gebaut (Stand $SCHEMA)"
