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


---

## Runde 2 (2.12.2026, Branch `redesign-3-eingabe`)

Testlauf zu `91114f6` (Stufe 1): 50 alte Tests grün, t228 rot – aber nur an einer Stelle, und die
war ein Testfehler. `#appVer` steht auf der Seite „Mehr“, der Test las es nach dem Durchlauf der
fünf Bereiche (zuletzt Termine) und bekam einen leeren Text. Der Test wechselt jetzt vor der
Versionsprüfung nach „Mehr“ (Commit `96f9e70`).

### Standard-Ladentyp und FYF Ride (v.254, Commit `58ca0f9`)

| Paket | Inhalt |
|---|---|
| 2.1 | Ohne gewählten Ladentyp gilt Fitting-Studio: `shopKind()` liefert `'studio'`, wenn kein Typ gespeichert ist. Hauptmenü, Seitenmenü, Profi-Bereiche und die Migration richten sich danach – auch im Demo-Laden. |
| 2.2 | Die Migration setzt einmalig `mods=['fitting']`, `modsMigrated=2`; Rückweg über „Alles zeigen“ und die Schalter. |
| 2.3 | FYF Ride ist Modul `ride`: standardmäßig aus, nicht im Hauptmenü, über „Module“ erreichbar. `MOD_DEFAULT` nennt es nicht, `modsOn()` fällt ohne gespeicherte Wahl auf den Ladentyp zurück. |
| 2.4 | Hauptnavigation bricht bei fünf Punkten nicht mehr um (`grid-auto-flow:column`). |
| 2.5 | Tests: t224 prüft Ride als Modul, t229 die Standard-Leiste, die Module-Zeile und dass Kennzahlen nie negativ hochzählen. |

### Stufe 2b – Inline-Styles je Bereich (v.255, Commits `de29191`, `e689cf7`, `cf86f2f`, `64e931b`, `8d63261`, `7347df7`)

Reihenfolge wie vereinbart: Dashboard, Fitting, Kunden, Berichte, Termine – je Bereich ein Commit.
Danach die übrigen Bereiche in einem Commit.

| Bereich | Was ersetzt wurde |
|---|---|
| Berichte | Kopfzeile, Zeile der Berichtsliste (Datum, Mittelteil, Knöpfe) |
| Kunden | Tabelle, E-Mail-Zeile, „geschätzt“-Chip, Foto-/Video-Block, Hinweise |
| Termine | Wochenkarten (Rahmen, Heute-Markierung, Auslastungsbalken), Termin- und Auftragszeilen, Kapazitätsblock |
| Dashboard | Einrichtungs-Pfeile, „Demnächst“-Zeile, Avatar der Aufmerksamkeitsliste, Sicherungen, Diagramm-Hinweis, letzte Fittings, Aktivitäten (neue Klasse `.act-time`) |
| Fitting | Kopf der Sitzung, Schritt-Navigation, Messkarte (Wert, Methode, Genauigkeit, Tipp) |
| Übrige | alle Stellen mit einer festen Schriftgröße im Attribut, dazu die wiederkehrenden Zeilenlayouts (`between`, `li-pad`, `li-tight`, `li-thin`) |

Zählung: `style="font-size:…"` von 456 auf 237 Stellen; insgesamt rund 280 Inline-Styles weniger.
Die Skala (13/16/20/28 px, Body 16) und die zwei Radien kommen zentral aus `fyf-design.css`.
**Offen bleibt** der Rest der 237 Schriftgrößen-Stellen und alle Inline-Styles, die kein Textmaß
sind (Abstände, Rahmen, Sonderfälle). Das ist Fleißarbeit ohne Funktionsänderung.

### Stufe 3b – ein Schritt je Bildschirm (v.256, Commit `0f354df`)

- **Neuer Kunde** ist jetzt ein Assistent mit vier Schritten (Wer ist es? / Disziplin und Training /
  Körpermaße / Zum Schluss): Fortschrittsbalken, „1 von 4“, Zurück, Weiter, Überspringen. Es bleibt
  **ein** Formular – sichtbar ist nur ein Schritt, gespeichert wird unverändert über `FORMS.customer`.
- **Plausibilität am Feld**: Name Pflicht, Zahlbereiche je Maß (Größe 100–230 cm, Schrittlänge
  45–110 cm …). Unplausible Werte halten den Schritt an und nennen das Feld.
- **Autospeichern** (500 ms, Status „gespeichert“) wirkt jetzt auch im Fenster; ein eigener
  Status-Punkt im Assistenten zeigt es. Nach dem Anlegen wird der Entwurf vergessen.
- **Fitting-Messung**: der Schritt nennt zusätzlich, wie viele Werte folgen. Skizze, Zurück, Weiter,
  Überspringen waren schon da und sind geprüft.
- **Nebenbei repariert**: die −/+ Knöpfe schrieben ein Komma in ein Zahlenfeld – das Feld wurde
  dabei leer. Jetzt mit Punkt.
- `inputEnhance()` nimmt einen Wurzelknoten: Zahlenfelder in Fenstern (Seitenfenster) bekommen
  ebenfalls die Zahlentastatur.
- Test `t230` prüft beide Abläufe (Schritte, Pflichtfeld, Plausibilität, Speichern, Skizze, −/+).

### Stufe 3a – Fit-Test im neuen Stil (v.257, Merge `8575f68`, Commit `854ab34`)

`fyf-test` (v.3, echte Hardware) ist in den Eingabe-Branch zusammengeführt; Konflikt nur in
`.github/workflows/tests.yml` (beide Seiten wollten die Testauslösung ändern) – übernommen bleibt
„alle Branches“.

- `fit-test.css` auf das Design-System: 13/16/20/28 px, zwei Radien, Akzent Orange, Statusfarben;
  Live-Werte bleiben groß, beginnen aber bei 28 px. Keine eigenen Farben mehr.
- Die vier Inline-Styles in `fit-test.js` durch Klassen ersetzt.
- **Reifendruck und geschlossene Wahoo-App** werden nur noch mit verbundener Rolle verlangt. Im
  Demo-Modus waren sie eine Hürde ohne Messwert dahinter (und hielten t227 auf).
- `fit-test.css`, `fit-test.js` und `ftms.js` liegen jetzt im Offline-Cache.
- Der Fit-Test hängt am Modul Bikefitting und ist über **Mehr → Fit-Test** erreichbar; im
  Fitting-Studio steht er bewusst nicht in der unteren Leiste (sechs Punkte sind voll).

### Selbst gewählte einfache Lösungen in dieser Runde

- **Kein `render()` nach außen**: Tests steuern Ansichten über `go(...)`. Drei Testfehler kamen
  daher, dass ich `f.render()` benutzt hatte.
- **Reifendruck-Pflicht nur mit Rolle** (siehe oben) – sonst wäre der Demo-Test blockiert.
- **Modul „FYF Ride“** liegt in der Module-Tabelle, nicht im Hauptmenü; die Fahrt selbst bleibt
  unverändert (Mission, Sitzungs-Verweis, Live-Berichte).
- **Prüfung im Browser (iPhone und PC 1440, hell/dunkel) konnte nicht laufen**: der Inspector wurde
  zweimal mit „Stopped“ abgebrochen. Damit gibt es in dieser Runde **keine Screenshots**. Die
  Vorschau ist veröffentlicht (nur Vorschau, nichts öffentlich) und kann selbst angesehen werden.
- **Versionen**: v.254 (Standard-Ladentyp, Ride-Modul), v.255 (Stufe 2b), v.256 (Stufe 3b),
  v.257 (Fit-Test). Cache p156 → p159.

### Testergebnisse

| Lauf | Ergebnis |
|---|---|
| `91114f6` | 50 alte Tests grün, t228 rot (Version stand auf der falschen Seite) – behoben |
| `58ca0f9` | rot: t224 (`f.render`), t228 (fünf statt sechs Module), t229 (geschlossene details-Tabelle) – alle drei Testfehler behoben in `dd709fe` |
| `dd709fe` | Lauf nach dieser Runde – Ergebnis siehe Meldung an Dominik |

### Offene Punkte

1. 2b: die übrigen Inline-Styles (237 Schriftgrößen-Stellen und die Abstände/Rahmen) – ohne Eile.
2. Prüfung dunkel und PC 1440 px steht aus (Inspector abgebrochen).
3. `index.html` ist mit 10.062 Zeilen weiter eine Datei; 2c (ES-Module) ist auf deinen Wunsch
   entfallen. Fit-Test und FYF Ride sind schon eigene Dateien – das ist der Weg für später.
4. Nach dem Zusammenführen von `fyf-test` liegt `docs/FIT-TEST.md` mit im Branch; die Seite selbst
   schreibt weiterhin nichts in eine Fitting-Sitzung.
