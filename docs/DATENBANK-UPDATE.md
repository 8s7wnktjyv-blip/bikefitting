# Datenbank aktualisieren – ohne SQL einfügen

Die komplette Datenbank steht in **`docs/supabase/alles.sql`**. Diese Datei wird aus den Einzeldateien gebaut (`tools/build-alles.sh`) und kann beliebig oft ausgeführt werden. Sie ergänzt und ersetzt nur, löscht keine Daten. Alles läuft in einem Block: Bei einem Fehler wird nichts übernommen.

Eingespielt wird sie über GitHub: **Actions → „Datenbank aktualisieren“ → Run workflow**. Die App zeigt unter Mehr → Rolle und Datenspeicherung → **Datenbank**, ob der Stand aktuell ist (Funktion `fyf_schema()`).

## Einmalig einrichten (ca. 5 Minuten, am iPhone in Safari)

1. **Datenbank-Passwort bereit haben.** Wenn du es nicht mehr weißt: Supabase → Projekt → Project Settings → Database → *Reset database password* → *Generate a password* → kopieren. Das ändert nichts an der App (die App nutzt nur den öffentlichen Schlüssel). Am besten ein Passwort nur aus Buchstaben und Ziffern.
2. **Verbindungsadresse kopieren.** Supabase → Projekt → oben **Connect** → Typ **Session pooler** → die Adresse kopieren. Sie sieht so aus:
   `postgresql://postgres.<projekt>:[YOUR-PASSWORD]@aws-0-<region>.pooler.supabase.com:5432/postgres`
   In Notizen einfügen und `[YOUR-PASSWORD]` (mit den eckigen Klammern) durch dein Passwort ersetzen.
3. **In GitHub speichern.** github.com → Repo **bikefitting** → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**.
   Name: `SUPABASE_DB_URL` · Secret: die Adresse aus Schritt 2 → **Add secret**.
   Danach die Adresse aus den Notizen löschen.
4. **Einmal ausführen.** Repo → **Actions** → **Datenbank aktualisieren** → **Run workflow** → grüner Knopf **Run workflow**. Nach ca. 1 Minute grüner Haken = fertig.
   Optional im Feld „plattform_admin_email“ deine E-Mail eintragen – dann bist du gleichzeitig Plattform-Admin.

Falls der Knopf „Run workflow“ am iPhone fehlt: in Safari über das **aA**-Menü „Desktop-Website anfordern“.

## Was nicht über die Datei geht
- Schalter **Allow anonymous sign-ins** (für „Gerät koppeln“): Supabase → Authentication → Sign In / Providers. Einmalig von Hand.

## Für Entwickler: neue Datenbank-Änderung
1. Neue Datei in `docs/supabase/` (nur `create … if not exists`, `create or replace`, `drop policy if exists` vor `create policy` usw.).
2. In `tools/build-alles.sh` an `LISTE` anhängen, `SCHEMA` um 1 erhöhen; in `index.html` `DB_SCHEMA` gleich setzen.
3. `sh tools/build-alles.sh`, committen. Die Aktion prüft, dass `alles.sql` zu den Einzeldateien passt.

## Stand 33 (Paket 4): Rechte je Rolle
- Datei `docs/supabase/stand33.sql` ergänzt die Rollen **verkauf**, **buchhaltung** und **filialleitung**
  und filtert den Datenblock je Rolle: Mitarbeiter sieht keine Rechnungen und keine Umsätze,
  Buchhaltung sieht keine Kunden-, Rad- und Fittingdaten. Es wird nichts gelöscht.
- Einspielen wie oben: **Actions → „Datenbank aktualisieren“ → Run workflow**.
- Danach je Person die Rolle setzen: Supabase → **Table editor** → `memberships` → Spalte `role`.
  Die App-Funktion `set_member_role` kennt die drei neuen Rollen noch nicht.
- Die App läuft auch ohne Stand 33 weiter (dann wie bisher: nur `mitarbeiter` eingeschränkt).


## Sicherheit
- Das Secret ist nur für die Aktion lesbar, nicht in Logs sichtbar und nicht im Code.
- Die Aktion startet nur von Hand (kein automatischer Lauf bei jedem Update).
- Getestet lokal mit Postgres 16: leere Datenbank, dreimal hintereinander, und Aufrüsten eines Stands mit Daten (Daten bleiben erhalten). Gegen das echte Supabase noch nicht gelaufen.

## Stand 34 (03.12.2026)
- `stand34.sql` (Polizei-Schnittstelle, Freigaben) ist jetzt in `alles.sql` (`tools/build-alles.sh`, SCHEMA=34). Die App erwartet Stand 34.
- Fehler behoben: `public_products` wurde in `netz.sql` mit weniger Spalten angelegt als in `stand32.sql` – ein zweiter Lauf brach mit „cannot drop columns from view“ ab. Jetzt `drop view if exists` vor dem Anlegen (eine Ansicht enthält keine Daten).
- Geprüft gegen lokales PostgreSQL 16 mit nachgebauten Supabase-Grundlagen: Update von Stand 33 → 34 und zweiter Lauf ohne Fehler, vorhandene Daten bleiben.

## Stand 37 (06.12.2026) – Community-Touren
- `stand37.sql`: Tabellen `public_routes`, `route_reports` und die Funktionen `route_publish`, `route_feed`, `route_get`, `route_mine`, `route_del`, `route_report`. Nur Neues, nichts wird geändert oder gelöscht.
- Einspielen: **Actions → „Datenbank aktualisieren“ → Run workflow**.
- Ausblenden/Einblenden einer Tour von Hand: Supabase → Table editor → `public_routes` → Spalte `hidden`.
- Geprüft lokal mit Postgres 16: `alles.sql` zweimal eingespielt, `tests/stand37_test.sql` ok.

## Stand 38 (07.12.2026) – Beiträge automatisch freigeben
- `stand38.sql`: Tabelle `platform_settings`, Funktionen `posts_auto_approve`, `posts_auto_approve_set`, Trigger auf `market_posts`. Wartende Beiträge werden beim Einspielen freigegeben.
- Ausschalten: Software → Händlernetzwerk → Newsfeed & Anzeigen → „Ausschalten“.

## Stand 39 (11.12.2026) – Alle sieben Teamrollen
- `stand39.sql`: Werkstattleitung wieder in Rollen-Prüfregel, Einladungen und Finanzfilter aufgenommen (Stand 33 hatte sie versehentlich herausgenommen). Werkstattleitung sieht Werkstatt/Lager/Einkauf, aber keine Rechnungen, Zahlungen und Umsätze; Schreibschutz dafür ergänzt. Buchhaltung bleibt ohne Kunden-/Körperdaten. Keine Daten werden gelöscht.
- Einspielen: **Actions → „Datenbank aktualisieren“ → Run workflow**. Die App erwartet Stand 39.

## Stand 40 (12.12.2026) – Serverseitige Sicherheit
- `stand40.sql`: Direkte REST-Zugriffe auf Kunden-, Spiegel-, Token- und Beitragstabellen werden entzogen; die App nutzt dafür RPCs. Rechnungsarchiv nur für Rollen mit Rechnungseinsicht, Buchhaltung ohne Kundenmedien und ohne Portal-/KVA-/Status-/Kalender-Links, Storage-Bucket nur Bilder/Videos.
- Anonyme Creator-Beiträge werden nicht mehr automatisch freigegeben, sondern bleiben zur Prüfung offen. Laden-Beiträge können bei eingeschalteter Einstellung weiter sofort erscheinen. Bild- und Linkwerte werden serverseitig validiert, globale Creator-Obergrenzen bremsen Fluten.
- Rahmennummern-Prüfung je Pass: nach 20 Fehlversuchen am Tag greift ein Rate-Limit. Geschlossene Läden liefern über Portal-/KVA-/Status-Links und Newsfeed nichts mehr.
- Einspielen wie oben: **Actions → „Datenbank aktualisieren“ → Run workflow**. Die App erwartet Stand 40. Keine Daten werden gelöscht.
