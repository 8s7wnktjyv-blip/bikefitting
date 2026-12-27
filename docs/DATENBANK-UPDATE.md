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

## Stand 41 – Token-Hashing, Eigentums-Streit, Rahmen-HMAC, Kundenlöschung, Besitzer-Sperre
- `stand41.sql`: Alle Link-Token (Kundenportal, KVA, Werkstatt-Status, Kalender-Abo,
  Portal-Feedback, Geräte-Kopplung) werden nur noch als SHA-256-Hash gespeichert.
  Alte Links bleiben gültig (Klartext wird beim Einspielen gehasht und genullt).
  Token gibt es nur noch einmal bei der Erzeugung: Status-Link erneuern über
  `wo_status_rotate`, Kalender-Token bei Erstanlage/`renew` (Status über
  `cal_feed_status`), KVA-Antworten liest der Laden über `kva_status` statt direkt
  aus der Tabelle. Abgelaufene KVA-Links liefern keinen Inhalt mehr.
- Eigentums-Streit: Ein verifizierter Laden kann mit Kaufbeleg/Ausweis/Polizei eine
  Eigentumsprüfung einleiten (`pass_dispute_start`). Nach 14 Tagen ohne Einspruch
  des bisherigen Besitzers (`pass_dispute_object`) darf der Laden einem selbst
  registrierten, nie verifizierten Pass stattgeben (`pass_dispute_decide`);
  sonst entscheidet nur der Plattform-Admin. Während eines offenen Streits sind
  Diebstahl-Meldung, Übergaben und Code-Neuausstellung blockiert (`FYF_DISPUTE`).
- Besitzer-Sperre: Ab 5 falschen Teil-II-Codes sperrt der Pass progressiv
  (1, 2, 4, … max. 60 Minuten, Fehler `FYF_RATE` mit `retry_after`).
  Ein verifizierter Laden kann vor Ort entsperren (`pass_owner_unlock`).
- Kundenlöschung: `customer_delete` (nur Admin) löscht serverseitig Kunde, Räder,
  Fittings, Aufträge, Termine, Nachrichten, Medien-Einträge, Links und Feedback,
  zieht die Fahrradpässe zurück und scrubbt auch den Verlauf
  (`tenant_state_history`). Rechnungen bleiben mit Nummer und Betrag erhalten,
  Käufer wird anonymisiert. Das Rechnungsarchiv (`invoice_archive`, GoBD/Hash-Kette)
  wird **nicht** verändert – dort gilt die gesetzliche Aufbewahrung.
  Storage-Dateien löscht der Client nach `media_delete_pending`/`media_delete_done`.
- **Reihenfolge beim Ausrollen: erst der neue Client, dann die Datenbank.**
  Der neue Client kommt mit alter Datenbank zurecht (er speichert Link-Token
  selbst und fragt Status/Kalender defensiv ab); die neue Datenbank gibt
  bestehende Token dagegen nicht mehr heraus, ein alter Client würde seine
  Status-/Kalender-Links verlieren. Also: App-Update veröffentlichen, kurz
  warten, dann **Actions → „Datenbank aktualisieren“ → Run workflow**.
  Die App erwartet danach Stand 41.

### Optional, empfohlen: Rahmen-Pepper im Vault (Betreiber, einmalig)
Rahmennummern liegen bisher als einfacher SHA-256-Hash in der Datenbank
(`frame_hash_v = 1`). Mit einem geheimen „Pepper“ im Supabase Vault werden sie
zu HMAC-Werten (`frame_hash_v = 2`), die man bei einem Datenbank-Leak nicht
offline durchprobieren kann. Ohne Pepper läuft alles wie bisher weiter.

1. Supabase → Projekt → **SQL Editor** → neuen Query:
   ```sql
   select vault.create_secret('<HIER-EIN-LANGES-ZUFALLSGEHEIMNIS>', 'frame_pepper_v2');
   ```
   Das Geheimnis: mindestens 32, besser 48+ zufällige Zeichen (Passwort-Generator),
   nur Buchstaben/Ziffern. Kürzer als 16 Zeichen wird ignoriert.
2. Das Geheimnis zusätzlich im eigenen Passwort-Manager sichern. **Nie ändern
   oder löschen:** Alle v2-Pässe hängen daran; ohne Pepper passen
   Rahmennummern-Prüfungen nicht mehr und neue Pässe fallen auf v1 zurück.
3. Danach **Actions → „Datenbank aktualisieren“ → Run workflow** erneut ausführen.
   Dabei werden alle v1-Rahmen-Hashes einmalig auf v2 migriert
   (Prüfung im SQL Editor: `select frame_hash_v, count(*) from bike_passes group by 1;`
   – danach sollte nur noch `2` auftauchen, Pässe ohne Rahmennummer ausgenommen).
4. Der Pepper steht danach nur im Vault, nicht im Code und nicht in der App.
   Die Datenbank-Funktion `fyf_frame_hmac` ist für `anon`/`authenticated`
   gesperrt und wird nur intern benutzt.
