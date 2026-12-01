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

## Selbst gewählte einfachste Lösungen (notiert, umkehrbar)

- **Stufe 2 baut auf Stufe 1 auf** (`redesign-2-design` von `redesign-1-navigation`, `redesign-3-eingabe` von Stufe 2):
  ein eigener Branch von `main` würde Stufe 1 verlieren. Nichts wird dabei nach `main` gemergt.
- **Module-Tabelle in „Ladentyp & Module“** statt `VIEWS.module` zu ersetzen: die Seite „Stand aller Funktionen“
  bleibt damit erhalten (nichts wird gelöscht).
- **Skala 13/16/20/28 px**: vier statt fünf Größen, weil Dominik genau diese vier vorgegeben hat.

## Stufe 1 – Branch `redesign-1-navigation`

| Paket | Inhalt | Stand |
|---|---|---|
| 1.1 | `MOD_DEFAULT.studio=['fitting']`, Migration einmalig (`modsMigrated`), Cloud-Stand mitgezogen | gebaut |
| 1.2 | `mainNav()` für Studio: Start, Kunden, Fitting, Berichte, Termine, Mehr | gebaut |
| 1.3 | Profi-Bereiche im Studio aus (`showExtra`) | gebaut |
| 1.4 | Module-Tabelle aller 38 Bereiche mit Schaltern, Knöpfe „Standard Fitting-Studio“ / „Alles zeigen“ | gebaut |
| 1.5 | `APP_VER` 2026-12-02.252, Service-Worker-Cache p153 | gebaut |
| 1.6 | Test `t228.js` | gebaut |

Testergebnis Stufe 1: noch offen (GitHub-Action „Tests“ nach dem Push).

## Stufe 2 – Branch `redesign-2-design`

Noch nicht begonnen.

## Stufe 3 – Branch `redesign-3-eingabe`

Noch nicht begonnen.

## Fit-Test im neuen Stil

Noch nicht begonnen.
