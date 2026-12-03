# Pass-App – Ausbau (Branch `pass-app`)

Abgezweigt vom damaligen `main` (v.281). **Nicht gemergt, nichts veröffentlicht.**
Getestet wurde in dieser Umgebung **nicht** (kein Shell-Zugriff): bitte `sh tests/e2e/run.sh`.

## Paket A – Fahrradpass

| Punkt | Stand | Was jetzt geht |
| --- | --- | --- |
| Polizei-/Versicherungs-PDF mit einem Tipp | **nicht begonnen** | Offen: alle Merkmale, Fotos, Kaufbeleg-Hinweis, Pass-Code mit QR, Datum, Drucken/PDF auf dem iPhone |
| Besitzerwechsel ohne App-Zwang (48 h) | **nicht begonnen** | Vorhanden ist der Besitzerwechsel im Pass; Link/QR mit Ablauf fehlt |
| Onboarding höchstens 3 Bildschirme | **nicht begonnen** | Offen |
| Pass vom Laden aus anlegen | **nicht begonnen** | Offen: Kundenakte „Hat das Rad einen Pass?“ mit Knopf, Foto-Upload, QR zum Scannen |

## Paket B – Lehren aus der Konkurrenz und Polizei-Ansicht

| Punkt | Stand | Was jetzt geht |
| --- | --- | --- |
| 1 Laden legt den Pass an | **nicht begonnen** | siehe Paket A (letzter Punkt) |
| 2 Händler vorschlagen | **nicht begonnen** | Vorbereitet in `stand34.sql` (`shop_suggest`, Tabelle `fyf_shop_suggestions`); Formular im Pass fehlt |
| 3 Freigabe pro Händler | **teilweise** | Tabelle `fyf_pass_consent` in `stand34.sql`; Seite „Wer darf mein Rad sehen?“ fehlt |
| 4 Status mit Verlauf | **teilweise** | Ablage in `stand34.sql` (`fyf_theft_reports` mit Status, Meldedatum, Ort, Aktenzeichen); Anzeige im Pass fehlt |
| 5 Öffentliche Prüfseite | **fertig (Demo)** | `pruefen.html`: Rahmennummer/Pass-Code/QR, nur registriert + Status + Marke/Modell/Farbe + Foto (nur mit Erlaubnis), Knopf „Besitzer kontaktieren“, Deutsch/Englisch, höchstens 20 Abfragen je Stunde und Gerät, nie Kontaktdaten |
| 6 ADFC-Codierung | **teilweise** | Auf der Prüfseite und in der Polizei-Ansicht steht „codiert ja/nein“; das Feld am Rad fehlt |
| 7 Werkstatttermin mit Bestätigung | **nicht begonnen** | Offen (Status „angefragt / bestätigt / neuer Vorschlag“) |
| 8 Vertrauens-Texte | **teilweise** | „Kein Hersteller/Versicherer/Leasinggeber“, „Daten in der EU, E-Mail-Code, keine Werbung, kein Tracking“, „ergänzt die ADFC-Codierung“ – auf den neuen Seiten verwendet; im Pass-Onboarding und in der Werbung noch nicht geprüft |
| 9 Polizei-Ansicht | **teilweise** | `polizei.html`: Demo sofort vorführbar (groß „Demo – fiktive Daten“), zwei Ansichten (Rad prüfen, Liste gestohlener Räder mit PLZ-Filter, Zeitraum, CSV), Protokoll, Deutsch/Englisch, nie Besitzerdaten. **Echter Modus nicht angebunden** (Rolle `polizei` fehlt, siehe `stand34.sql`) |
| 10 Bewusst nicht gebaut | **wie gefordert** | keine KI-Bilderkennung (Marke/Modell aus Auswahl), keine Hotspot-Karte; als späterer Punkt notiert |
| 11 News im Marktplatz | **fertig (Reiter „News“ v.303, wirkt ab Stand 36)** | Reiter „News“ im Pass (`rad.html#news`) und Karte in der Garage: „Neu im Marktplatz“ (Zeitstempel der Artikel), Beiträge von Influencern und Firmen (ohne Konto, Instagram-/Website-Link, nichts eingebettet) und Angebote der Läden mit Preis; Werbung als „Anzeige“, Angebot als „Angebot“ gekennzeichnet; öffentlich auch `finder.html#news`; schreiben und freigeben in der Software (`docs/NEWSFEED-PLAN.md`) |

## Neue Dateien

- `pruefen.html` – öffentliche Prüfseite (Glas, `pass-neu.css`), Demo-Daten fiktiv.
- `polizei.html` – Polizei-Ansicht zum Vorführen (Demo), mit Liste und CSV.
- `docs/supabase/stand34.sql` – Meldungen, Freigaben, Vorschläge, Dienststellen, Abfrage
  `police_lookup()` mit Protokoll (nur hinzufügen, nichts löschen).
- `docs/POLIZEI-SCHNITTSTELLE.md` – Zweck, Datenfelder, Datenschutz, Ablauf für den Zugang.
- `tests/e2e/t260.js` (Prüfseite), `tests/e2e/t261.js` (Polizei-Demo).

`sw.js`: beide Seiten in `CORE`, `CACHE` auf p185. `tests/e2e/mock.js`: beide Seiten als HTML.
`index.html`: `APP_VER` 2026-12-03.290 (nur Zähler, sonst nichts geändert).

## Später notiert (bewusst nicht gebaut)

- Diebstahl-Hotspot-Karte und Warnung beim Abstellen (zu wenig Daten am Anfang).
- Rad-Erkennung aus dem Foto per KI (bräuchte einen bezahlten Dienst).
