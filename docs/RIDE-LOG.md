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
