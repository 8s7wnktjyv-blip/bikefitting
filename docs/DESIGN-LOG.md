# Design-Log – Teil 2 „neues Design" (Branch `design-neu`)

Auftrag: FYF im Stil der beiden Vorlagen neu bauen. Branch von `main`, **nicht** nach `main`
gemergt, **nicht** veröffentlicht – nur Vorschau. Nichts gelöscht, Datenmodell unverändert.

Vorlagen (verbindlich, unverändert abgelegt):
- `docs/design/vorlage-eingabe.html`
- `docs/design/vorlage-start-kalender.html`

## Selbst getroffene Entscheidungen (einfachste saubere Lösung)

- **Ein eigenes Stylesheet `design-neu.css`** (nach `fyf-design.css` geladen) statt `index.html`
  neu zu schreiben: die Vorlagen haben andere Tokens, aber die Funktionen sind fertig. Die alten
  Tokennamen (`--bg`, `--fg`, `--accent` …) zeigen auf die neuen Werte, damit nichts bricht.
- **Unten vier Punkte + Plus, nicht fünf Punkte:** Heute, Kalender, Kunden, Werkstatt sind die
  täglichen Wege; Fitting ist ein Ablauf und startet über „+" oder den Kunden (so steht es im
  Auftrag). Die `data-nav`-Werte bleiben (`dashboard`, `termine`, `kunden`, `werkstatt`), damit
  die Tests nur ihre Erwartung anpassen müssen – die Testdateien t224, t228, t229 sind auf fünf
  Knöpfe und die neue Reihenfolge umgestellt, keine Logik geändert.
- **Alles Weitere über den Profilkreis oben rechts** (`data-nav="mehr"`): Berichte, Module,
  Einstellungen, Lager, Rechnungen, Team usw. liegen weiter in „Alle Bereiche", nichts entfällt.
  Uhr, Demo-Chip, Burger und Mond-Knopf sind in der Kopfzeile ausgeblendet (Hell/Dunkel,
  Demo-Hinweis und Rolle sind unter Einstellungen, wie verlangt).
- **Plus als Menü, nicht als Dialog:** das runde Glas-Plus dreht sich zum ×, darunter eine Liste
  (Neues Fitting, Neuer Kunde, Termin, Werkstattauftrag), die die vorhandenen Aktionen aufruft.
- **Kein Orange und keine Markenfarbe in der Oberfläche:** Hauptknopf gefüllt in Textfarbe (hell
  schwarz, dunkel weiß). Farbe nur als Signal: Rot #FF3B30, Orange #FF9500, Grün #248A3D,
  Blau #007AFF (Fokus und Messlinie).
- **Systemschrift:** `--f-body` u. a. auf `-apple-system, SF Pro, system-ui` gesetzt; Archivo und
  Figtree werden in der Oberfläche nicht mehr verwendet (Dateien bleiben liegen, nichts gelöscht).
- **PC ab 1024 px:** Seitenleiste wird Glas-Seitenleiste links, Inhalt mittig max. 1100 px,
  Assistenten 560 px, Bericht 794 px (A4); untere Leiste entfällt am PC.
- **Kopfzeile wird beim Scrollen Glas** über eine Klasse `.on` (ab 24 px Scrollhöhe), nicht dauerhaft.

## Stand der Umsetzung

| Punkt | Stand |
|---|---|
| Vorlagen unter `docs/design/` | fertig |
| Farben, Glas, Schrift, Radien, Knöpfe, Chips, Felder | in `design-neu.css` fertig |
| Kopfzeile (Glas beim Scrollen, ohne Uhr/Demo/Burger/Mond) | fertig |
| Untere Glasleiste (Heute, Kalender, Kunden, Werkstatt, Plus) | fertig |
| Plus-Menü mit Drehung | fertig |
| Profilkreis oben rechts (Mehr) | fertig |
| PC-Breiten, Glas-Seitenleiste, Bericht A4 | fertig (CSS) |
| Animation Bildschirmwechsel, Knopf-Skalierung, reduced motion | fertig (CSS) |
| Heute-Seite wie Vorlage (gefüllte Fitting-Karte, „Dein Tag", „Zu erledigen" max. 5) | fertig (v.265) – eigene Ansicht über dem bestehenden Speicher |
| Kalender als Monat (heute rot, gewählter Tag gefüllt, Punkte, Tag → Liste, Wischen) | fertig (v.265) – Monat ist Standard, Woche über den Umschalter (alte Ansicht bleibt) |
| Eingaben (eine Frage je Bildschirm, Glasfeld, Auswahlkarten, Messwerte 64 px) | fertig im Aussehen (v.266) – Assistentenschritte, Glasfelder, große Messwerte, −/+ als runde Glas-Knöpfe, „Automatisch gespeichert"; die Formulare selbst bleiben unverändert |
| Werkstatt-Spalten (offen → in Arbeit → fertig als Umschalter am iPhone) | teilweise (v.266) – die Tafel lässt sich am iPhone als durchwischbare Spalten (offen → in Arbeit → teile → fertig) bedienen; Umschalterleiste wie im Entwurf noch offen |

## Testergebnis

- Lauf zu `bb7ef7c` (Branch `design-neu`): Browser-Tests gestartet, Ergebnis steht aus.
- Angepasste Tests (nur Selektoren, keine Logik): t224, t228, t229.
- Nicht geprüft: iPhone 390 px, iPad, PC 1440 px, hell und dunkel im neuen Aussehen (Sichtprüfung
  braucht die Vorschau).

## Offene Punkte

1. Heute-Seite und Kalender (Monat) nach den Vorlagen umbauen; Kundenakte, Werkstatt, Berichte,
   Einstellungen in gruppierten Listen.
2. Eingaben (Neuer Kunde, Rad anlegen, alle Fitting-Messungen, Nachkontrolle, Termin,
   Werkstattauftrag) als eine Frage je Bildschirm im Glas-Aussehen.
3. Sichtprüfung iPhone 390 px, iPad, PC 1440 px, hell und dunkel; danach entscheidet Dominik über
   das Mergen nach `main`.

## v.267 (Claude, 03.12.2026) – Reparatur und Fertigstellung des Aussehens

Gefundene Fehler (Ursachen, nicht geraten):
- **Startseite zeigte das alte Dashboard:** Die neuen Ansichten (Heute, Kalender, Leiste) wurden erst *nach* dem ersten Zeichnen eingehängt. Lösung: am Ende des Skripts einmal `render()`.
- **Blauer Schleier unsichtbar:** `body::after` lag hinter dem Seitenhintergrund; zusätzlich überschrieb ein alter Safe-Area-Streifen (`body::before`, Höhe 0) jede Fläche. Lösung: Schleier als `body::before` über die ganze Seite, Inhalte darüber.
- **Farbvariable kaputt:** `--bg:var(--bg)` verwies auf sich selbst und machte `--bg` ungültig. Entfernt.
- **Plus-Menü bedeckte nach jedem Wechsel den ganzen Bildschirm:** Es nutzte die Klasse `.drawer`, die immer sichtbar ist. Jetzt eigenes Glas-Blatt `.dn-sheet`, standardmäßig verborgen.
- **Fitting-Schrittleiste lag über dem Text:** `.stepbar` wurde als 4-px-Linie gestylt. Korrigiert.
- **Dunkelmodus:** alte Orange-Akzente und weiße Schrift auf weißem Knopf. Neutral überschrieben.

Neu/angepasst:
- Untere Leiste: eine Glaspille (Heute, Kalender, Kunden, Werkstatt) mit Linien-Icons, rundes Glas-Plus daneben; ausgeblendet, solange ein Fenster offen ist.
- PC: helle Glas-Seitenleiste mit denselben Punkten + Berichte, Alle Bereiche, „Neu“.
- Seitentitel ohne Punkt, 34 px; Zurück-Knopf nicht auf den Hauptseiten; Kundenliste am iPhone als schlichte Liste.
- Assistent: Knöpfe in einer Zeile, Formular ohne Kasten, Speicherstatus ausgeblendet.
- FYF-Ride-Knopf („Mission starten“) in der Fitting-Kopfzeile ausgeblendet (Modul aus).
- Daten, Funktionen und Datenmodell unverändert.

## v.268 (Claude, 03.12.2026) – Neuer Kunde wie die Vorlage
- Vollbild statt Seitenfenster, eine Frage je Bildschirm (6 Schritte): Name (Glasfeld mit Pfeil, Enter = weiter), Disziplin als Glas-Karten, Kontakt, Körpermaße, weitere Angaben, Abschluss mit Häkchen-Karten.
- Oben Zurück-Kreis, Fortschrittslinie, Schließen-Kreis; unten großer „Weiter“-Knopf, „Automatisch gespeichert“. Schleier auch im Vollbild.
- Enter legt den Kunden nicht mehr vorzeitig an, sondern geht einen Schritt weiter. Geprüft: Kunde wird mit gewählter Disziplin gespeichert.
- Menüs (untere Leiste, Seitenleiste, Plus-Menü) deckender, damit der Schleier sie nicht einfärbt.

## v.269 (Claude, 03.12.2026) – Fitting-Messung
- In der Fitting-Sitzung keine untere Leiste (volle Konzentration), Weiter-Leiste als Glaspille unten.
- Schrittleiste klebt nicht mehr und überlagert keine Knöpfe.
- Messwert-Felder groß (56 px, Systemschrift, ohne Pfeil-Spinner); Auswahllisten (Messmittel) normal groß.
- −/+ als runde Glasknöpfe; Aktionen unter Seitentiteln als Glas-Pillen.

## v.270 (Claude, 03.12.2026) – Glasfenster statt bunter Meldungen
- Hinweise/Warnungen (.notice) als Glasfenster; Farbe nur im kleinen Symbol.
- Status-Chips als Glas-Pillen mit farbigem Punkt; Kurzmeldungen als schwebende Glas-Pille oben.
- Alle Eingabefenster: iPhone = Glasblatt von unten mit Griff, PC = schwebendes Glasfenster in der Mitte; Hintergrund weichgezeichnet.
- Felder: Glas, Beschriftung klein darüber, blauer Fokus-Schein, eigener Pfeil bei Auswahllisten; Häkchen als iOS-Schalter.
- Schnellauswahl (Art, Datum, Uhrzeit, Dauer) als Glas-Pillen, gewählt = gefüllt (kein Orange mehr).

## v.271 – restliche Seiten im Glas-Stil
- Heute/Dein Tag: Zeitblöcke mit echter Dauer und Uhrzeit, darunter Tagesliste (Uhrzeit, Name, Art, Dauer).
- Werkstatt: Aktionen als wischbare Glas-Pillenreihe, Filter als Pillen, Erinnerungszeilen mit Knopf rechts, Auftragstabellen am iPhone als ruhige Listenzeilen (Nr. klein, Titel groß, Summe rechts).
- Alle Bereiche: gruppierte Glasliste wie iPhone-Einstellungen statt großer Kacheln.
- Berichte: Datum klein oben, Name, Status und Öffnen rechts.
- Kundenakte: Kennzahlen als 4 Glaskacheln ohne Großbuchstaben, Reiter wischbar, Aktionen als Pillenreihe.
- Service-Worker-Cache p173.

## v.272 – Fahrradpass im Glas-Stil, alle Tests grün
- Neue Datei `pass-neu.css` (nach `pass-theme.css` in `rad.html` und `finder.html`): neutrale Farben, Glasflächen, blauer Schleier, Symbole grau statt bunt, Status nur als Punkt, Zustandskarte gefüllt wie „Fitting läuft“, Glas-Eingaben, Glas-Tableiste; Dunkel #0B0B0C.
- Kalender: Monat ist Standard; Woche und Liste führen in die bewährten Ansichten; „Abonnieren“ im Monat. Monatstage nutzen `calDay` (Tag wählen).
- PC-Seitenmenü zeigt nur eingeschaltete Module (Werkstatt, FYF Ride); Leiste unten bleibt Heute/Kalender/Kunden/Werkstatt/Plus.
- „Mission starten“ (FYF Ride) am Fitting wieder sichtbar.
- Fit-Test-Vergleich bleibt echte Tabelle (Spalte „Differenz“ sichtbar), Minus als „−“.
- Einblenden von unten statt von rechts (kein seitliches Wackeln), `overflow-x:clip`.
- Neuer-Kunde-Assistent: Zähler „1 von 6“, Autospeichern-Anzeige „✓ gespeichert“.
- Tests an das neue Design angepasst: t160, t167, t179, t219, t227, t228, t230. Alle 80 Browser-Tests grün.

## v.273 – Heute wieder ausführlich, PC-Menü mit allen Bereichen
- Wunsch Dominik: „zu viele Elemente, die davor sinnvoll waren, verschwunden“.
- Heute: Sicherungs-/Speicher-Hinweise oben, Kennzahlen (Kunden, offene Aufträge, Fittings im Monat, Nachkontrollen, offene Rechnungen), Schnellzugriffe (Neues Fitting, Neuer Kunde, Rad annehmen, Termin, Quick-Fit, Fahrwerk, Werkstatt-Tafel, Rechnungen, Kunde suchen, Letzter Bericht, Alle Bereiche), Dein Tag, alle Aufgaben wie früher (Nachkontrollen, überfällige Aufträge, fehlende Teile, Rechnungen überfällig, Freigaben, Service fällig, Lager knapp, Wiedervorlagen, neue Anfragen, abholbereit) mit „Alle anzeigen“, Demnächst, Letzte Fittings, Einrichtung unten.
- Fitting-Karte: fehlende Messwerte als „noch nicht gemessen“ statt großer Striche.
- PC-Seitenmenü: unter den Hauptpunkten alle eingeschalteten Bereiche gruppiert.
- Neue Symbole: search, cal.

## v.274 – App auf dem Home-Bildschirm aktualisiert sich selbst
- Ursache: iOS weckt die Home-Bildschirm-App nur auf (kein Neuladen); GitHub Pages hält Dateien bis 10 Min. im Browser-Zwischenspeicher.
- sw.js holt Dateien jetzt mit `cache:'no-cache'` (immer frisch, sonst Offline-Kopie).
- index.html, rad.html, finder.html prüfen beim Start und bei jeder Rückkehr (max. 1×/Min.) die kleine sw.js; neue Versionskennung → einmal neu laden (nicht während eine Eingabe offen ist).
- Wichtig für jede Veröffentlichung: `CACHE` in sw.js hochzählen, sonst merkt die App das Update nicht.

## v.275 – Logo, Hell/Dunkel-Knopf, ohne Sicherungs-Hinweis auf Heute
- FYF-Logo (logo-tag.svg wie im Pass) oben links auf den Hauptseiten am iPhone, im PC-Seitenmenü statt Schrift.
- Hell/Dunkel-Knopf oben rechts wieder sichtbar (runder Glasknopf neben dem Profil).
- Sicherungs-Erinnerung nicht mehr auf „Heute“ (Wunsch Dominik); Sichern bleibt unter Einstellungen & Daten.
- Leere Messwerte in der Fitting-Karte klein nebeneinander. Zurück-Knopf rund.

## v.276 – Kunde ohne Maße, Erinnerung am Vortag
- Neuer Kunde: ab Schritt 2 Knopf „Jetzt anlegen – Maße später“ (für Werkstatt-Kunden und Fitting-Termine, Maße beim Fitting).
- Erinnerungen am Vortag: alle Termine von morgen (Fitting, Werkstatt-Abgabe/-Abholung, Beratung, Quick-Fit, Nachkontrolle) und geplante Fittings stehen auf „Heute“ oben in „Zu erledigen“ („Erinnern: …“). Antippen → fertiger Text per WhatsApp/SMS/E-Mail → „Erledigt“. Fitting-Text mit Hinweis auf Rad, Schuhe, Radkleidung.
- Kein automatischer Versand: braucht einen Versanddienst (z. B. E-Mail über Supabase-Funktion + Mail-Anbieter) – erst nach Zustimmung.

## v.277 – Erinnerung mit einem Tipp per WhatsApp
- Erinnerungszeile (Heute und Werkstatt „Nachricht“) antippen: hat der Kunde eine Handynummer, öffnet WhatsApp direkt mit fertigem Text und die Erinnerung wird abgehakt. Ohne Nummer: Fenster mit SMS, E-Mail, Kopieren wie bisher.
- WhatsApp-Zeichen statt Pfeil, wenn eine Nummer da ist; sonst Hinweis „keine Handynummer“.

## v.278 – Neuer Kunde ohne Körpermaße (4 Schritte)
- Wunsch Dominik: Kunde für Werkstatt- und Fitting-Termine anlegen, Maße erst beim Fitting.
- Ablauf: Name → Handynummer/E-Mail → Womit kommt er (neu: „Alltag / Werkstatt“) → Einwilligung. Körpermaße, Gewicht, Geburtsdatum nur noch im Fitting bzw. in der Kundenakte.
- t230 auf den 4-Schritte-Ablauf umgestellt.

## v.279 – Kundenakte: „+ Fahrrad“ direkt bei „Fahrräder“
- Knopf „+ Fahrrad“ rechts neben der Überschrift Fahrräder (wie „+ Termin“); Überschriften in der Kundenakte ohne Großbuchstaben.

## v.280 – Kalender: Termin anlegen, neuer Kunde direkt im Termin
- Kalender: runder „+“-Knopf oben und großer Knopf „Termin am … anlegen“ unter der Tagesliste (Tag vorausgefüllt).
- Termin-Fenster: Umschalter „Bestehender Kunde / Neuer Kunde“. Neuer Kunde = Name + Handynummer oder E-Mail; beim Speichern legt FYF den Kunden ohne Maße an.


## v.281 (03.12.2026) – Geometrie-Datenbank
- Neue Datei `geo-db.js` mit `window.FYF_GEO` und 19 neuen Rennrad-/Gravel-Einträgen (Modelljahr ≥ 2025), Werte von Herstellerseiten (Canyon, Trek, Giant, Liv, Cervélo, Focus).
- `index.html` lädt `geo-db.js` vor dem Hauptskript; neue Einträge werden an `GEO` angehängt, doppelte `id` übersprungen, bestehende Einträge haben Vorrang; Ladefehler durch try/catch abgefangen (App läuft auch ohne `geo-db.js` weiter).
- `sw.js`: `geo-db.js` in `CORE`, `CACHE` auf p184 hochgezählt.
- `tests/e2e/mock.js`: `geo-db.js` als ausgelieferte Datei (`application/javascript`) eingetragen.
- `tests/e2e/t231.js`: neuer Playwright-Test (iPhone 13, gegen `mock.js`) prüft Laden, vorhandene 23 Einträge, Validität neuer Einträge, keine doppelten `id`, Plausibilitätsbereiche und Suche nach Tarmac/Grizl/Revolt.
- `docs/GEO-QUELLEN.md`: Quellenliste mit Modellanzahl pro Marke und fehlenden Modellen mit Grund angelegt.
- `APP_VER` auf 2026-12-03.281 hochgezählt.


## v.282 (03.12.2026) – Ausbau nach Produktprüfung
- Paket 1: Rechnungsstatus offen / **teilweise bezahlt** / bezahlt (abgeleitet aus den Zahlungen), Leasing als eigene Zahlart, Bar-Hinweis mit TSE, **Karten-CSV mit Vorschau** (nichts ohne Häkchen), Kassen-Adapter ehrlich „nicht angebunden“, E-Rechnung mit Hinweis auf den KoSIT-Validator.
- Paket 2: **„Rechnung aus Auftrag erstellen“** im Werkstattauftrag, Warnung bei zu wenig Bestand beim Teil.
- Paket 3: **Bestellung je Lieferant** als E-Mail-Text und CSV, **Veloconnect nur vorbereitet** („Abfrage folgt“).
- Paket 4: Cloud-Hinweis auf „Heute“ nur bei eigenen Kunden, „Später“ wird gemerkt; `docs/supabase/stand33.sql` (Rollen verkauf/buchhaltung/filialleitung, Sicht je Rolle).
- Paket 6: Schrittleiste und **Fehler je Zeile** in der Import-Vorschau, **doppelte Kunden zusammenführen** (mit Sicherung).
- Paket 9: Seiten **„Was brauche ich?“** und **ROI-Rechner**, `docs/DEMO-SKRIPT.md`, Knopf **„Demo-Tour Werkstatt“**.
- Alles in `dn-*`-Klassen, ohne neue Farben; Design-Dateien unberührt. `CACHE` p185, `APP_VER` 2026-12-03.282.


## v.302 (03.12.2026) – Fremde Änderungen übernommen
- Auf Wunsch „drin lassen und übernehmen“: die parallel entstandenen Änderungen (stand 35 mit `stand35.sql` und `stand35_test.sql`, Newsfeed-Plan, `t262.js`, Änderungen an `finder.html`, `rad.html`, `mock.js`, `LIESMICH.md`) bleiben in `main` und sind damit fester Bestand.
- Geprüft: `tools/build-alles.sh` hat `SCHEMA=35` und `stand35.sql` in `LISTE`, `index.html` hat `DB_SCHEMA=35`, `alles.sql` ist neu gebaut (Stand 35) – Datenbank und App passen zusammen.
- Diese Änderungen stammen nicht von mir; ich habe sie im Commit `94fbdd6` versehentlich mitgenommen und sie danach bewusst als übernommen bestätigt. Nichts gelöscht.
