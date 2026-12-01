# FYF Ride – Bau-Log

Autonomer Bauauftrag v.262, Branch `fyf-ride`. Nach jedem Meilenstein: Tests,
Commit, Push, Vorschau, eine Zeile hier. `main` bleibt unberührt.

| # | Meilenstein | Stand |
|---|---|---|
| 1 | Bugs + Layout: orange Kugel entfernt (war die Sonnenkugel über der Minikarte), Beenden oben links und Karte oben links getrennt, Querformat-Vollbild per Orientation-Lock, HUD im Querformat als schmale Leiste unten | gebaut |
| 2 | Kamera: höher und weiter hinten (3,4 m / 9,5 m), zieht in der Kurve leicht nach, Fahrer etwa ein Viertel der Bildhöhe | gebaut |
| 3 | Stil: unscharfer CSS-Hintergrund der alten Szene entfernt, Himmelsverlauf, Nebel in Himmelsfarbe, abgestimmte Palette, weiche Schatten, Tageslicht, ACES | gebaut |
| 4 | Fahrer + Rad: Rahmen, Laufräder mit 12 Speichen (InstancedMesh), Lenker, Rennhaltung, Tretbewegung an Trittfrequenz, Räder drehen mit dem Tempo | gebaut |
| 5 | Straße + Tempo: Asphalt-Textur (echt, falls im Repo, sonst erzeugt), Mittelstreifen, Randsteine, Leitpfosten, Schatten, Kacheln wandern mit dem Tempo, Steigung je Kachel sichtbar | gebaut |
| 6 | Welt: Stadt / Wald / Hügel wechseln sich ab, Bäume, Zäune, Häuser in Varianten, Hügel am Horizont, Instancing für alle Wiederholungen | gebaut |
| 7 | Feinschliff: Wolken, Geschwindigkeitslinien ab hohem Tempo, weiche Kameraübergänge, Ladebildschirm | gebaut |
| 8 | Abschluss: Testlauf mit Screenshots (Hoch-/Querformat) und FPS-Messung (`t225`) | Test geschrieben, Messwerte offen (kein Browser hier) |

## Offen

- FPS-Zahlen und Screenshots müssen aus dem Testlauf kommen; hier ist kein
  Browser/keine GPU verfügbar. `tests/e2e/t225.js` schreibt Bilder nach `/tmp`
  und druckt die gemessenen FPS.
- Die Ride-Seite lädt ohne Assets (three.module.js wird als Modul geholt);
  mit den Assets aus dem Workflow kommen Texturen/HDRI dazu.
- Kurven der Strecke sind bisher nur angedeutet (Kamera zieht nach); die Straße
  selbst ist gerade.


## v.263 – Sichtprüfung iPhone 12 (Safari, Hochformat)

- **Gefundene Ursache:** Das iPhone zeigte die *alte* Szene (Text „3D-Szene lädt …"
  stammt aus v.253, oranger Klotz, flache Straße). Safari nahm also die alte
  `ride.js` / `ride-city.js` aus dem HTTP-/Service-Worker-Cache, nicht die neue.
- **Behoben:** alle Modul-Adressen mit `?v=263` (index.html → ride.js,
  ride.js → ride-city.js, ride-city.js → ride-assets.js), Service Worker mit
  `updateViaCache:'none'` + `update()`, Cache p158.
- **Fehler statt endlos laden:** bleibt die Szene 8 s aus oder wirft der Start,
  steht im Ladebildschirm die Ursache (mit Version) und die Seite lädt neu
  (`loadFail`).
- **Version klein oben** in der Ecke (`#fyf-ride-ver`, 2026-12-01.263).
- **Schnellerer Start:** erst zwei Kacheln (Straße + Fahrer), restliche Kacheln
  nach 60 ms, Wolken nach 700 ms.
- **Hochformat:** „Beenden" oben links, Karte darunter (unten 108 px), Höhenprofil
  daneben – keine Überdeckung mehr.
- **Offen:** Ladezeit und FPS aus dem Testlauf; Kurven der Strecke.


## v.264 – „3D-Szene lädt …" bleibt stehen: Ursache belegt und behoben

- **Element (Beweis):** `ride.js:103` – alter Rest
  `<div class="ride-loading" data-ride-loading><i></i><span>3D-Szene lädt …</span></div>`,
  CSS `.ride-loading` setzt ihn auf `top:50%;left:50%` (mitten ins Bild).
- **Warum nie ausgeblendet:** `ride.js:365` entfernt beim Start
  `document.querySelector('[data-ride-loading]')` – das ist **das erste** Element,
  also der neue Ladebildschirm aus `ride.js:100`. Der Rest aus Zeile 103 bleibt für
  immer stehen. `loadFail` (`ride.js:338`) schreibt ebenfalls nur in Zeile 100, daher
  kam nie eine Fehlermeldung.
- **Behoben:** Zeile 103 entfernt, Version 264 (`?v=264`, SW `p159`).
- **Beweis im Browser:** `tests/e2e/t226.js` prüft: vor dem Start ist der
  Ladehinweis da und Version 264 sichtbar; nach „Demo starten" gibt es **kein**
  Element `[data-ride-loading]`, **keinen sichtbaren** Ladehinweis, **keinen** Text
  „3D-Szene lädt" mehr, und das HUD läuft weiter.
- **Steigung falsch (+13,3 % bei flacher Straße):** `ride.js:73` `rideSlope()`
  rechnet aus `ELEVATIONS` (`rideProfile`, `ride.js:64–66`), die Straße kommt aber
  aus den Kacheln (`ride-city.js`: `tileCity` rise 0, `tileHills` rise 6,
  `riderHeight`). Zwei Höhenquellen – noch offen.


## v.267 – Kurven im letzten Ride-Paket

- Seitlicher Versatz `curveX(index, localZ)` mit Stützstellen je Kachelgrenze und
  Smoothstep dazwischen: stetig, waagrechte Steigung an jeder Grenze, kein Knick.
- **Sprint-Kachel (Index 3) gerade** (Stützstellen 0), Kachel 9 endet flach
  (Umlauf sauber); Amplitude 3,4 m, auf dem Handy 60 % (flacher).
- Straße als Band mit Versatz (Zeilen alle 5 m), Randsteine als Segmente,
  Mittelstreifen, Leitpfosten, Boden folgen der Kurve.
- Alle Objekte (Palmen, Laternen, Häuser, Boote, Bänke, Tribüne, Ziellinie)
  über einen Biege-Durchlauf nach dem Aufbau – Warnung im Log, wenn ein Objekt
  näher als 4 m an der Mittellinie steht (t229 prüft das).
- Fahrer lenkt leicht mit (Kurvenwinkel), Schatten und Kamera folgen weich.
- Minikarte zeichnet den Versatz mit.
- **Offen:** FPS vorher/nachher (t225), echtes Kurvenverhalten bei sehr hohem
  Tempo, Serpentinen bewusst nicht.
