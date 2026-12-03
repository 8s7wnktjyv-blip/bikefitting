# Polizei-Schnittstelle (vorbereitet, nicht angebunden)

Stand 03.12.2026. Ohne Gewähr, keine Rechtsberatung.

## Zweck

Eine Polizeidienststelle soll ein aufgefundenes Rad prüfen können: Ist es als gestohlen
gemeldet, wann und wo, gibt es ein Aktenzeichen. Der Besitzer wird benachrichtigt, ohne dass
die Dienststelle Besitzerdaten sieht. Die Besitzerdaten bleiben im Pass des Kunden.

## Was heute geht

- `polizei.html` als **Demo**: fiktive Räder, sofort ohne Anmeldung vorführbar, groß
  gekennzeichnet „Demo – fiktive Daten“. Zwei Ansichten: „Rad prüfen“ und „Liste gestohlener
  Räder“ (nur Räder mit „für Polizei sichtbar“), Filter nach PLZ-Bereich und Zeitraum, CSV.
- `pruefen.html` als **öffentliche Prüfseite**: exakte Eingabe, zeigt nie Kontaktdaten,
  höchstens 20 Abfragen je Stunde und Gerät, Deutsch/Englisch.
- Vermerk „Besitzer benachrichtigen: Rad aufgefunden“ – wird nur gespeichert, nichts versendet.

## Was fehlt (bewusst, ehrlich)

1. **Kein echter Zugang.** „polizei“ ist keine Rolle in `memberships`. Der Zugang läuft über
   `police_units` (eine Zeile je Dienststelle) – eintragen kann sie nur der Plattform-Admin.
2. **Noch keine Daten.** Die Pass-App schreibt noch nichts in `fyf_theft_reports`; ohne
   Einträge liefert `police_lookup()` immer `null`. Die Tabellen sind die Ablage dafür.
3. **Kein Fetch in der App.** Die Seiten `polizei.html` und `pruefen.html` laufen ohne Server
   (Demo). Ein echter Abruf braucht: Projekt-Adresse, öffentlicher Schlüssel, Anmeldung der
   Dienststelle und die Rolle `polizei`.
4. **Kein automatischer Versand** – auch nicht an den Besitzer.

## Datenfelder (nur diese verlassen den Server)

| Feld | Beispiel | Hinweis |
| --- | --- | --- |
| Rahmennummer | `WS-XY-123456` | exakte Eingabe, keine Teiltreffer |
| Pass-Code | `ABCD-EF23` | nur wenn eingegeben |
| ADFC-Code | `DE-2026-000123` | nur „codiert ja/nein“ auf der Prüfseite |
| Status | `gestohlen`, `gefunden`, `aktiv`, `verkauft` | genau einer je Rad |
| Marke, Modell, Farbe | `Canyon`, `Grail CF 7`, `Grau` | keine Seriennummern von Teilen öffentlich |
| Foto | ein Bild | nur wenn der Besitzer es erlaubt |
| Meldedatum, Ort | `2026-11-28`, `91054 Erlangen` | Ort wie vom Besitzer angegeben |
| Aktenzeichen | `ST-2026-4711` | nur wenn eingetragen |

**Nie** ausgegeben: Name, Adresse, Telefon, E-Mail, Geburtsdatum, Kaufpreis, Käufer.

## Datenschutz und Rechtsgrundlage (Hinweis ohne Gewähr)

- Zweck bindend: Wiederfinden und Zuordnen eines aufgefundenes Rads, Benachrichtigung des
  Besitzers. Keine Werbung, kein Tracking, keine Weitergabe an Dritte.
- Datenminimierung: nur die Felder oben, Fotos nur mit Erlaubnis, Ort nur wie angegeben.
- Jede Abfrage wird protokolliert (Dienststelle, Zeit, Suchbegriff, Treffer) – zweckgebunden,
  Aufbewahrung befristet (Vorschlag: 90 Tage, dann löschen).
- Rechtsgrundlage und Aufbewahrungsfristen **muss** eine Fachperson (Datenschutz/Justiziar)
  prüfen. Diese Datei ist keine Rechtsberatung.
- Betroffenenrechte: Auskunft, Löschung, Widerspruch – der Besitzer kann „für Polizei sichtbar“
  und „öffentlich zeigen“ jederzeit im Pass abschalten.

## Ablauf für einen Zugang (Klick für Klick, wenn es so weit ist)

1. `docs/supabase/stand34.sql` einspielen: GitHub → **Actions** → „Datenbank aktualisieren“
   → **Run workflow** (Secret `SUPABASE_DB_URL` muss gesetzt sein).
2. Dienststelle eintragen: Supabase → **Table editor** → `police_units` → *Insert row* →
   `user_id` = die UUID der Person (Supabase → Authentication → Users), `name` = Dienststelle.
3. Person meldet sich in der App mit dieser E-Mail an (E-Mail-Code).
4. Danach liefert `police_lookup()` Treffer – aber nur, wenn Räder in `fyf_theft_reports`
   stehen. Bis die Pass-App sie schreibt, bleibt die Liste leer.
5. Zugang entziehen: Zeile in `police_units` löschen (der Plattform-Admin).

## Nächste Schritte (nicht gebaut)

- Pass-App schreibt Meldung: Rahmennummer, Code, Marke/Modell/Farbe, Foto (optional),
  Häkchen „für Polizei sichtbar“ und „öffentlich zeigen“, Aktenzeichen.
- Statusverlauf je Rad (aktiv → gestohlen → gefunden) mit Datum und Wer.
- Echte Anbindung der beiden Seiten an `police_lookup()` (nur lesend, mit Anmeldung).
