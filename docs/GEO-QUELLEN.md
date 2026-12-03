# Geometrie-Datenbank – Quellenliste

Stand: 03.12.2026. Alle Werte stammen von offiziellen Herstellerseiten (Geometrie-Tabelle auf der Produktseite oder Geometrie-PDF des Herstellers). Sammelseiten (Geometry Geeks, 99spokes, bikeinsights u. ä.) wurden nicht abgerufen und nicht abgeschrieben. Fehlende Werte beim Hersteller sind als `null` eingetragen. Modelljahr ≥ 2025, type ist `Rennrad` oder `Gravel`, ein Eintrag pro Rahmenplattform.

## Eingetragene Modelle pro Marke

| Marke | Modelle | Hinweis |
|-------|---------|---------|
| Canyon | 2 | Endurace CF SLX 7 Di2 (Rennrad, 2026), Endurace AllRoad (Rennrad, 2026). Quelle: canyon.com Geometrie-PDF. |
| Trek | 3 | Madone SL Gen 8 (Rennrad, 2025), Domane SL Gen 5 (Rennrad, 2027), Checkpoint SL Gen 3 (Gravel, 2027). Quelle: trekbikes.com Geometrie-Tabelle (Werte in cm, von Hersteller übernommen, nicht umgerechnet). |
| Giant | 1 | Propel Advanced 1 (Rennrad, 2026). Quelle: giant-bicycles.com Geometrie-Tabelle. |
| Liv | 3 | Avail Advanced 2 (Rennrad, 2026), Langma Advanced 2 (Rennrad, 2026), Devote Advanced 2 (Gravel, 2026). Quelle: liv-cycling.com Geometrie-Tabelle. |
| Cervélo | 7 | Caledonia-5 (Rennrad, 2027), Caledonia (Rennrad, 2027), R5 (Rennrad, 2027), Soloist (Rennrad, 2027), S5 (Rennrad, 2027), Áspero (Gravel, 2027), Áspero-5 (Gravel, 2027). Quelle: cervelo.com Geometrie-Tabelle. |
| Focus | 3 | Izalco Max (Rennrad, 2026), Paralane 8.9 (Rennrad, 2026), Atlas 6.9 (Gravel, 2026). Quelle: focus-bikes.com Geometrie-Tabelle. |

Neue Modelle insgesamt: 19 (davon 14 Rennrad, 5 Gravel).
Zusammen mit den bestehenden Einträgen in index.html enthält die Bibliothek 42 Einträge, davon 46 mit type Rennrad/Gravel (die übrigen sind MTB/Triathlon/E-Bike/Trekking und nicht Teil dieses Auftrags).

## Fehlende Modelle und Gründe

Die folgenden Marken der Anforderungsliste konnten nicht eingetragen werden, weil die offizielle Herstellerseite keine maschinenlesbare Geometrie lieferte, nicht erreichbar war, blockiert war, nur JavaScript-seitig rendert oder das Geometrie-PDF nicht auslesen ließ. Es wurde nicht auf Sammelsites ausgewichen.

- Specialized: Produktseite lädt, Geometrie-Tabelle nicht vollständig erfassbar innerhalb des Rahmens; einzelne Werte (z. B. Tarmac SL8) bereits als bestehender Eintrag in index.html vorhanden (year:2025, Quelle specialized.com).
- Cannondale, Scott, Cube (weiter), Rose, Radon, BMC, Pinarello, Bianchi, Colnago, Orbea, Merida, Wilier, Factor, Ridley, Lapierre, Look, Time, BH, Felt, 3T, Open, Lauf, Santa Cruz (Stigmata), Bombtrack, Stevens, Storck, Rondo, Basso, De Rosa, Argon 18, Van Rysel, Ghost, Bergamont, KTM, Simplon, Kona, Salsa, Marin, Ribble, Vitus, Fuji, Enve, Parapera, Allied, Chapter2, Standert, Gazelle, Diamant: Herstellerseite lieferte keine abrufbare Geometrie-Tabelle / kein auslesbares Geometrie-PDF innerhalb dieses Auftrags, oder Seite blockiert / 404 / nur clientseitig gerendert.

Einzelne bisherige Einträge in index.html mit problematischer Quelle (bikeinsights) oder Modelljahr < 2025 (z. B. radon-spire-2015, bxt-gravel-135) bleiben bestehen, da bestehende Einträge nicht gelöscht werden dürfen; sie sind nicht Teil der neuen Einträge.

## Abruf

Alle Einträge tragen in `note` das Abrufdatum („abgerufen 03.12.2026.“) und in `src` den direkten Link zur Herstellerseite oder zum PDF.
