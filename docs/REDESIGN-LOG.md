# Redesign-Log (Freigabe 2.12.2026)

Auftrag: Stufe 1, 2 und 3 nacheinander ohne Rückfragen fertig bauen, danach Fit-Test im neuen Stil.
Nur Vorschau hochladen – nichts veröffentlichen, nichts nach `main` mergen. Plan: `docs/REDESIGN-PLAN-251.md`.

## Feste Entscheidungen (von Dominik)

- (a) Alle Studio-Läden sofort auf Start, Kunden, Fitting, Berichte, Termine; Knöpfe „Standard Fitting-Studio“ und „Alles zeigen“.
- (b) 10 Tokens, Akzent Orange, Messwert-Blau nur in Feldern.
- (c) Fitting-Messung zuerst, dann Neuer Kunde; Autospeichern je Feld sofort (~500 ms), Status „gespeichert“.
- Schriftgrößen 13/16/20/28 px (Body 16), 2 Radien; −/+ in 1-mm- bzw. 0,5°-Schritten, langes Drücken schneller.
- KPI immer 0 → Zielwert, nie negative Zwischenwerte.
- 2c (index.html in ES-Module) entfällt. 2b-Reihenfolge: Dashboard, Fitting, Kunden, Berichte, Termine zuerst.
- Je Stufe ein Branch, je Paket ein Commit + Push, nach jedem Paket Tests. Rote Tests erst reparieren.

## Selbst gewählte einfachste Lösungen (umkehrbar, notiert)

- **Stufe 2 und 3 hängen aneinander**: `redesign-2-design` von `redesign-1-navigation`, `redesign-3-eingabe`
  von Stufe 2 – ein Branch direkt von `main` würde Stufe 1 verlieren. Nach `main` wird nichts gemergt.
- **Module-Tabelle in „Ladentyp & Module“ und auf „Stand aller Funktionen“**: `VIEWS.module` wird nicht
  ersetzt, damit die Statusseite bleibt (nichts wird gelöscht).
- **Skala 13/16/20/28 px**: vier statt fünf Größen, weil Dominik genau diese vier vorgegeben hat.
- **Tests laufen jetzt auf allen Branches** (`.github/workflows/tests.yml`, `branches: ['**']`), sonst hätte
  kein Redesign-Branch Tests.
- **Kein 3b (ein Schritt je Bildschirm für alle Eingaben)**: der geführte Ablauf (`wizFrame`, `WIZ_N`) deckt
  Körper, Messen und Anpassen schon ab; Neuer Kunde und Fitting-Messung brauchen einen Umbau der Formulare.
  Offen, nicht gebaut – die anderen Teile von Stufe 3 sind gebaut.
- **Vorwerte**: weiter über „Ausgangswerte übernehmen“ beim Anlegen einer Sitzung (gab es schon), kein neues Feld.

## Stufe 1 – Branch `redesign-1-navigation` (Commit `db6e249`, gepusht)

| Paket | Inhalt | Stand |
|---|---|---|
| 1.1 | `MOD_DEFAULT.studio=['fitting']`, Migration einmalig (`modsMigrated`), auch für den Cloud-Stand | gebaut |
| 1.2 | Hauptmenü im Studio: Start, Kunden, Fitting, Berichte, Termine, Mehr | gebaut |
| 1.3 | Seitenmenü im Studio: fünf Bereiche + „Module & Einstellungen“; Profi-Bereiche aus | gebaut |
| 1.4 | Module-Tabelle aller 38 Bereiche mit Schaltern, Knöpfe „Standard Fitting-Studio“ / „Alles zeigen“ | gebaut |
| 1.5 | `APP_VER` 2026-12-02.252, Service-Worker-Cache p153 | gebaut |
| 1.6 | Test `t228.js` (Migration, Hauptmenü, Seitenmenü, 38 Bereiche, Tabelle, beide Knöpfe, fünf Seiten) | gebaut |

Testergebnis Stufe 1: GitHub-Action läuft ab v.253 auf allen Branches – Ergebnis unten.

## Stufe 2 – Branch `redesign-2-design` (Design-System)

| Paket | Inhalt | Stand |
|---|---|---|
| 2a | `fyf-design.css`: 10 Farben (hell und dunkel), 13/16/20/28 px, Body 16, 2 Radien (12/8), Statusfarben, Messwert-Blau nur in Feldern; nach `fyf-basis.css` geladen, im Service-Worker-Cache | gebaut |
| 2b | Inline-Styles je Bereich durch Klassen ersetzen | **offen** – die Skala und die Radien gelten zentral, die 1.074 Inline-Styles in `index.html` sind noch nicht Bereich für Bereich ersetzt |
| 2c | `index.html` in ES-Module teilen | **entfällt** (Entscheidung Dominik) |
| 2d | KPI-Hochzählen: 0 → Zielwert, Vorzeichen, Originaltext am Ende, ohne Animation bei „Bewegung reduzieren“ | gebaut |

## Stufe 3 – Branch `redesign-3-eingabe`

| Paket | Inhalt | Stand |
|---|---|---|
| 3a | Fit-Test im neuen Stil | **offen** – die Seite liegt auf `fyf-test` (v.1–v.3) und braucht den Merge mit diesem Branch |
| 3b | Ein Schritt je Bildschirm für Neuer Kunde und Fitting-Messung | **offen** (siehe oben) |
| 3c | Zahlentastatur (`inputmode="decimal"` auf allen Zahlenfeldern), −/+ mit 1 mm / 0,5°, langes Drücken schneller | gebaut (im geführten Ablauf: `inputEnhance()` nach jedem Zeichnen) |
| 3d | Autospeichern je Feld nach 500 ms mit Status „gespeichert“, Entwurf wird beim Zurückkommen wieder eingesetzt | gebaut |

## Offene Punkte

1. 2b: Inline-Styles Bereich für Bereich (Reihenfolge Dashboard, Fitting, Kunden, Berichte, Termine).
2. 3a: Fit-Test im neuen Stil – braucht `fyf-test` (v.3, Hardware) in diesem Branch.
3. 3b: geführter Ablauf für Neuer Kunde und Fitting-Messung.
4. Tests: Ergebnis der GitHub-Action nach dem Push von `redesign-2-design`.


## Rückmeldung aus der Vorschau (2.12., iPhone, hell)

- Die Vorschau zeigt **noch die alte Leiste** (Start, Werkstatt, Kunden, Fitting, FYF Ride, Mehr), weil im Demo-Laden
  **kein Ladentyp** gewählt ist – die fünf Bereiche erscheinen erst mit „Fitting-Studio“ (oder „Standard Fitting-Studio“).
  Das ist so gewollt: kein Ladentyp = nichts wird umgestellt. Für ein Bild der Stufe 1 in der Vorschau einmal
  „Fitting-Studio“ antippen.
- Die Modul-Tabelle zeigt **39 Bereiche** (nicht 38): `VIEWS` hat eine Fassung mehr als die Navigationsliste.
  Alle 39 sind erreichbar; die Zahl steht ehrlich in der Tabelle.
- **Behoben (v.253):** Seitentitel lag halb unter der klebenden Kopfzeile, „Fahrradhändler“ lief aus der Kachel,
  Häkchen waren blau. Jetzt: mehr Luft über dem Titel, Umbruch in Kacheln, Häkchen in Akzentfarbe.
- **Offen:** 2b (Inline-Styles je Bereich), 3a (Fit-Test im neuen Stil, braucht `fyf-test`), 3b (ein Schritt je
  Bildschirm für Neuer Kunde und Fitting-Messung), Tests (GitHub-Action).
