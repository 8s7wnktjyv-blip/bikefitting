# Plan: Redesign der Werkstatt-Software nach v.251 (2.12.2026)

Ergänzt `docs/SOFTWARE-DESIGN-KONZEPT.md` (Konzept „Präzision“ ab v.143), ersetzt ihn nicht.
Nur ein Plan: an der App ist für die Stufen noch nichts geändert, die Karte in der Oberfläche ist wieder entfernt.

## Ausgangslage: Branch und Version (geprüft am 2.12.2026)

| Branch | Stand | Inhalt |
|---|---|---|
| `main` | **v.251** (`236b9cd`) | **Grundlage für Stufe 1** |
| `fyf-ride` | **v.267** (`bb95b49`) | +16 Commits (v.252–v.267), nur FYF Ride: 3D-Fahrt, Assets, Kamera, Kurven – **nicht** Grundlage, danach zusammenführen |
| `fyf-test` | **v.3** (`cd72ae2`) | Fit-Test, auf `main` aufgesetzt (+4 Zeilen in `index.html`, `fit-test.js`, `fit-test.css`, `ftms.js`, `tests/t227.js`) – Stil erst nach Stufe 2 |
| `master-auftrag` | in `main` übernommen | Marktplatz-Ausbau (Punkt 28) |
| `v59-cloud` | alt | Cloud-Start |
| `plattform-neu` | 15.11. | Neubau in `app/` – siehe Bewertung unten |

**Warum die App „v.247“ zeigt:** `APP_VER` in `index.html` steht auf `2026-11-29.247` und wurde seit v.247
nicht hochgezählt. Geprüft: der Unterschied `main` → `fyf-test` in `index.html` sind 4 Zeilen (Fit-Test-Link,
Menüpunkt, Skript) – **keine** `APP_VER`-Zeile. `main` v.251 trägt also denselben Stempel wie v.247; es ist
kein dritter Code-Stand, nur ein alter Versionsstempel. Stufe 1 zählt auf v.252 hoch.

## Bewertung `plattform-neu` (15.11.): verwerfen, nicht darauf aufbauen

- Es ist ein **zweiter Neubau**: eigene App in `app/` (TypeScript/React, Build mit esbuild) statt einer
  Aufteilung von `index.html`. Zwei Neubauten parallel widersprechen diesem Plan.
- Übertragen sind nur **Cockpit und Kunden** (2 von 10 Modulen), der Rest verlinkt in die alte App.
- Es liest den Stand **nur aus der Cloud** (`tenant_state`), die Werkstatt-Software arbeitet aber offline-first
  (localStorage, `sw.js`, iPhone/iPad ohne Netz).
- Es bringt eine **zweite Datenbank-Migration** (relationaler Kern, Entwurf) neben `docs/supabase/stand32`
  und `save_state` – ein zweites Datenmodell.
- Es ist **2,5 Wochen alt** und enthält v.226–v.251 nicht (Werkstatt-Tafel, Kundenakte, Fahrradpass,
  Stand 32, FYF Ride).
- **Brauchbar daraus:** die Kundenliste mit Filter Privat/Firma und die Ansprechpartner-Karte
  (`app/src/modules/Kunden.tsx`) als Vorbild für die Kundenakte in Stufe 1 – reine Anregung, kein Code.
- Vorschlag: Branch **archivieren** (nicht löschen), in `FORTSCHRITT.md` als verworfen vermerken.

## Stand `fyf-test` (kurz)

- **v.1:** eigene Seite **Fit-Test** (`fit-test.js` 356 Z., `fit-test.css`, Menüpunkt, Test `t227`):
  Messung vorher/nachher, ein Wert je Sekunde, Auswertung ohne die erste Minute, Vergleich zweier Fahrten
  in Prozent, Komfort 1–5 und Schmerztext, Export als JSON/CSV; Speicher `fyf:fittest:v1` nur auf dem Gerät,
  nichts wird in eine Fitting-Sitzung geschrieben; auf iPhone/iPad klarer Demo-Modus.
- **v.2:** GitHub-Action „Tests“ läuft auch auf diesem Branch.
- **v.3:** echte Hardware: Wahoo KICKR ROLLR über FTMS, Pulsgurt getrennt, ERG-Zielwatt über den
  Control Point, Powermeter-Quelle und Reifendruck je Fahrt, Verbindungsabbruch pausiert die Fahrt
  (`docs/FIT-TEST.md`, Abschnitt Hardware).
- **Offen:** Stil (wartet auf Stufe 2), Hardware nur am PC mit Chrome geprüft, nicht am iPhone (kein Web Bluetooth).

## Befund, in v.251 nachgeprüft

| Punkt | Befund | Gemessen |
|---|---|---|
| Bereiche | 39 × `VIEWS.x =` → **38** Bereiche, `VIEWS.module` steht **zweimal** (6177 und 6973): die erste Fassung ist toter Code | 9.910 Zeilen |
| Navigation | `NAV_AREAS0` (2317) gruppiert in 6 Gruppen; `mainNav()` (2311), `moreNav()` (2316), `EXTRA_ROUTES`/`showExtra()` (5700) | — |
| Module | `SHOP_TYPES` (2344), `MODS` (2345), `MOD_DEFAULT` (2346), `ROUTE_MOD` (2347), `modsOn()` (2348) | Fitting-Studio heute mit **4** Modulen an |
| Felder | 358 `<input`, 133 `<select`, 21 `<textarea>` = 512 Felder | 99 `type="number"`, **53** mit `inputmode="decimal/numeric"` → 46 ohne |
| CSS | 3 `<style>`-Blöcke in `index.html` (19–26 Schriften, 27–745 Layout, 746–849 „design-praezision“) + `ride.css`, `fit-test.css`, `fyf-basis.css` | `fyf-basis.css` 62 Z., `fit-test.css` 50 Z. |
| Inline-Styles | 1.074 `style="…"` in `index.html`; 285 Hex-Farben, 739 `font-size:`, 189 `border-radius:` | — |
| KPI-Zahlen | `index.html:2437`: Animation prüft `^\d{1,5}$` und setzt den Text auf `'0'` – gebaut fürs Aufwärtszählen, negative Werte (−18 Kunden / −7 Fittings) werden nicht animiert bzw. springen von 0 | `.kpi` dreimal definiert (107, 377, 2654) |

Abweichungen zum Befund in der Anfrage: Eingabefelder 512 (nicht 582), Zahlfelder 99 (nicht 112),
Inline-Styles 1.074 in `index.html` (1.801 wohl inklusive `rad.html`/`finder.html`). Die Größenordnung
bleibt; die Aufwände unten rechnen mit den gemessenen Zahlen.

## Regeln für alle Stufen

- Nichts wird gelöscht: jeder der 38 Bereiche bleibt erreichbar, hell und dunkel gleichwertig.
- Datenmodell, Speicher und Cloud-Schema (`S`, `version:3`, Supabase) bleiben unverändert.
- Nichts umbenennen, was Tests, `data-act`, `data-nav`, `#ids` oder Links benutzen.
- Je Stufe ein eigener Branch von `main` (`redesign-1-…`, `redesign-2-…`, `redesign-3-…`),
  je Paket ein Commit, nach jedem Paket `sh tests/e2e/run.sh` und die GitHub-Action „Tests“.
- Stufe 2 setzt Stufe 1 voraus, Stufe 3 setzt Stufe 2 voraus. Stufe 1 setzt auf `main` v.251 auf.

## Stufe 1 – Weglassen (Branch `redesign-1-navigation`, von `main`)

Ziel: Fitting-Studio zeigt **Start, Kunden, Fitting, Berichte, Termine**. Alles andere liegt unter
„Module“ und ist standardmäßig **aus**. Keine Funktion verschwindet.

1. `MOD_DEFAULT.studio` auf `['fitting']` (heute `fitting, quickfit, verkauf, fahrwerk`); `MODS` bleibt
   die volle Liste; `ROUTE_MOD` ordnet jeden Bereich einem Modul zu, damit „Module“ vollständig ist.
2. `mainNav()` für `studio` auf die fünf Punkte; `Bikefitting`-Hub (Fitting, Verlauf, Nachkontrollen)
   zeigt nur, was eingeschaltet ist; `EXTRA_ROUTES` (`portal`, `hardware`, `ki`, `qualitaet`) im Studio aus.
3. `VIEWS.module` einmal (nur die Fassung 6973): Tabelle aller 38 Bereiche mit Schalter, Gruppe und
   Kurzbeschreibung, dazu „Standard Fitting-Studio“ (setzt genau die fünf Punkte) und „Alles zeigen“.
4. Bestehende Einstellungen nicht überschreiben: wer schon Module gewählt hat, behält sie; der neue
   Standard gilt nur, solange nichts gewählt wurde. Migration über `modsOn()` (2348), kein Datenfeld neu.
5. Test `t228.js`: Studio → 5 Navigationspunkte, jeder der 38 Bereiche über Module erreichbar,
   keine leere Seite, Zurück führt zurück; `t219`/`t224` an die neue Navigation anpassen.
6. `APP_VER` auf v.252 hochzählen, damit die App nicht weiter „v.247“ zeigt.

Aufwand: **6–8 h** (1 Branch, 3–4 Commits, 1 neuer Test, 2 Tests angepasst).

## Stufe 2 – Design-System (Branch `redesign-2-design`)

Ziel: eine zentrale CSS-Datei, 10 Farben, 5 Schriftgrößen (Body 16 px), 2 Radien, Statusfarben.
Inline-Styles bereichsweise ersetzen, kein Big-Bang.

- **2a Tokens (3–4 h):** `fyf-design.css` mit 10 Farben (Grund, Fläche, Linie, Text, gedämpft,
  Akzent, Akzent-Weiß, OK, Achtung, Problem) als helle und dunkle Werte, 5 Größen (12/13/15/16/20 px),
  2 Radien (12 Karten, 8 Felder/Knöpfe); in `index.html` vor den Blöcken 19 und 27 laden, `:root`
  (29–50) und `<style id="design-praezision">` (746–849) darauf umstellen; `fyf-basis.css` bleibt.
- **2b Bereiche (12–14 h):** 1.074 Inline-Styles je Bereich durch Klassen ersetzen, drei Bereiche je
  Durchgang, nach jedem Durchgang iPhone-13-Rundgang hell/dunkel; Reihenfolge nach Häufigkeit
  (Dashboard, Kunden, Fitting, Werkstatt, Rechnungen, dann die übrigen).
- **2c Module (8–10 h):** `index.html` in ES-Module teilen (`store`, `nav`, `views/*`, `actions`),
  ohne `window.__fitframe`, `sw.js`-Cache und Tests zu brechen; Ladeverhalten im Vorschau-Link prüfen.
- **2d KPI (1–1,5 h):** eine Kachel-Definition statt drei (107, 377, 2654); Hochzählen mit Vorzeichen
  und Startwert (0 → −18), bei `prefers-reduced-motion` ohne Animation.

Aufwand: **24–30 h** (1 Branch, 6–10 Commits, Tests je Paket).

## Stufe 3 – Eingabe (Branch `redesign-3-eingabe`)

Ziel: geführte Abläufe – ein Schritt pro Bildschirm, Skizze je Messwert, −/+ mit Zahlentastatur,
Vorwerte, Plausibilität am Feld, Autospeichern. Zuerst **Fitting-Messung** und **Neuer Kunde**.
Der Fit-Test (`fit-test.js` aus `fyf-test`) wird erst hier in den neuen Stil gebracht.

- **3a Fit-Test (2–3 h):** `fit-test.js`/`fit-test.css` (Seite aus `fyf-test` v.1–v.3) im neuen Stil,
  Test `t227` bleibt grün.
- **3b Ein Schritt je Bildschirm (6–8 h):** `wizFrame` (3217) und `WIZ_N` (3222) auf alle Eingaben
  ausdehnen: Neuer Kunde, Fitting-Messung, Anpassung; Fortschrittsbalken, „Zurück“/„Weiter“/„Fertig“,
  „Überspringen“ wie heute.
- **3c Skizze und Zahlentastatur (5–6 h):** die 46 Zahlfelder ohne `inputmode` bekommen
  `inputmode="decimal"`; je Messwert die Skizze `IL(k)`, dazu −/+-Knopf in 5-mm- bzw. 1°-Schritten.
- **3d Vorwerte, Plausibilität, Autospeichern (4–5 h):** Vorschlag aus letzter Sitzung und Startwert
  (Schrittlänge × 0,883), Hinweis am Feld (`rangeFor`/`rangeHint` gibt es schon), Speichern je Feld
  mit Status statt nur am Ende.

Aufwand: **17–22 h** (1 Branch, 4–6 Commits, neuer Test `t229`).

## Aufwand zusammen

| Stufe | Inhalt | Aufwand | Branches/Commits |
|---|---|---|---|
| 1 | Weglassen, Module standardmäßig aus | 6–8 h | 1 / 3–4 |
| 2 | Design-System, Inline-Styles, Module, KPI | 24–30 h | 1 / 6–10 |
| 3 | Eingabe: Abläufe, Skizze, Tastatur, Autosave | 17–22 h | 1 / 4–6 |
| **gesamt** | | **47–60 h** (6–8 Arbeitstage) | 3 Branches |

## Was ich von dir brauche

1. **Stufe 1:** Neue Einstellungen bei bestehenden Studio-Läden lassen (nur der Knopf „Standard
   Fitting-Studio“ stellt um) – oder alle Studio-Läden sofort auf die fünf Punkte setzen?
   Vorschlag: lassen, nichts überschreiben.
2. **Stufe 2:** 10 Tokens mit Akzent orange und Messwert-Blau nur in Feldern (wie im Konzept ab v.143)?
3. **Stufe 3:** Reihenfolge Fitting-Messung, dann Neuer Kunde – und Autospeichern je Feld sofort
   schreiben (jede Eingabe speichert), oder erst beim Verlassen des Schritts?

## Wie prüfen

- Nach jedem Paket: `sh tests/e2e/run.sh` (GitHub-Action „Tests“), Rundgang auf iPhone-13-Größe über
  alle 38 Bereiche, hell und dunkel, kein JS-Fehler, kein Querscrollen.
- Am Ende: `fyf-test` mit `main` zusammenführen und den Fit-Test im neuen Stil nachziehen.
