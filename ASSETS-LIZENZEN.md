# FYF Ride – Assets, Quellen und Lizenzen

Stand: v.253. Nur freie Lizenzen (CC0), jede Datei mit Quelle und Lizenz.
Die 3D-Fahrt läuft **ohne** diese Dateien vollständig (alles im Code erzeugt:
Häuser, Palmen, Straße, Meer, Fahrer). Die Liste ist die Vorlage, um echte
PBR-Kulisse nachzuladen; abgelegt wird sie unter `vendor/` (wird vom
Service-Worker nicht zwischengespeichert, nur bei Bedarf geladen).

## 1) Himmel / Umgebungslicht (HDRI)

| Datei | Quelle | Lizenz | Größe | Ziel im Projekt |
|---|---|---|---|---|
| Golden-Hour-HDRI 1k (`venice_sunset_1k.hdr`) | https://polyhaven.com/a/venice_sunset | CC0 | ~1,6 MB | `vendor/env/venice_sunset_1k.hdr` |
| Alternativ kühlere Sonne (`kloofendal_48d_partly_cloudy_1k.hdr`) | https://polyhaven.com/a/kloofendal_48d_partly_cloudy | CC0 | ~1,8 MB | `vendor/env/kloofendal_1k.hdr` |

Herunterladen: auf der Seite „Download" → Auflösung **1K** → Format **HDR**.

## 2) PBR-Texturen (Asphalt, Gehweg, Sand, Beton, Fassade)

| Satz | Quelle | Lizenz | Auflösung | Ziel im Projekt |
|---|---|---|---|---|
| Asphalt mit Rissen (`Asphalt012`) | https://ambientcg.com/view?id=Asphalt012 | CC0 | 1K JPG | `vendor/tex/asphalt/` (`color`, `normal`, `rough`) |
| Gehwegplatten (`PavingStones070`) | https://ambientcg.com/view?id=PavingStones070 | CC0 | 1K JPG | `vendor/tex/paving/` |
| Sand (`Ground054`) | https://ambientcg.com/view?id=Ground054 | CC0 | 1K JPG | `vendor/tex/sand/` |
| Beton (`Concrete034`) | https://ambientcg.com/view?id=Concrete034 | CC0 | 1K JPG | `vendor/tex/concrete/` |
| Fassade / Putz (`Plaster001`) | https://ambientcg.com/view?id=Plaster001 | CC0 | 1K JPG | `vendor/tex/facade/` |

Je Satz drei Karten: `*_Color.jpg`, `*_Normal.jpg`, `*_Roughness.jpg`.
Nach dem Download auf **WebP** wandeln (Qualität 82, max. 1024 px):
`cwebp -q 82 -resize 1024 0 Datei.jpg -o Datei.webp`.

## 3) Modelle (Stadt, Fahrer, Rad)

| Paket | Quelle | Lizenz | Ziel im Projekt |
|---|---|---|---|
| City Kit (Roads) | https://kenney.nl/assets/city-kit-roads | CC0 | `vendor/models/kenney/roads/` |
| City Kit (Commercial) | https://kenney.nl/assets/city-kit-commercial | CC0 | `vendor/models/kenney/commercial/` |
| City Kit (Suburban) | https://kenney.nl/assets/city-kit-suburban | CC0 | `vendor/models/kenney/suburban/` |
| Nature Kit (Palmen, Büsche) | https://kenney.nl/assets/nature-kit | CC0 | `vendor/models/kenney/nature/` |
| Animated Humans (Fußgänger) | https://quaternius.com/packs/ultimatemodularmen.html | CC0 | `vendor/models/quaternius/humans/` |
| Bicycle (Rennrad, Low-Poly) | https://quaternius.com/packs/ultimatevehicles.html | CC0 | `vendor/models/quaternius/bike/` |

Alle Kenney- und Quaternius-Pakete liegen als **glTF (.glb)** bei – die `.glb`
direkt übernehmen, keine Konvertierung nötig.

## 4) Verkleinern (nur wenn die Dateien nachgeladen werden)

```
npx --yes @gltf-transform/cli optimize vendor/models/.../modell.glb vendor/models/.../modell.glb \
  --compress draco --texture-compress webp --texture-size 1024
```

- glTF: Draco/Meshopt, Texturen als WebP, max. 1024 px (Mittel), 2048 px (Hoch)
- HDRI: 1K genügt (2K nur, wenn die Stufe „Hoch" gewählt ist)
- Gesamtbudget: unter 12 MB für alles zusammen

## 5) Prüfung der Lizenzen

- Poly Haven: CC0, keine Namensnennung nötig (`https://polyhaven.com/license`)
- ambientCG: CC0 (`https://ambientcg.com/license`)
- Kenney: CC0 (`https://kenney.nl/assets/...` → „License: CC0")
- Quaternius: CC0 (`https://quaternius.com/packs/...` → „License: CC0")
- Nichts mit unklarer Lizenz verwenden. Keine Namen, Logos, Schriftzüge oder
  Figuren aus bestehenden Spielen – alle Läden, Marken und Bezirke in FYF Ride
  sind erfunden (SOLARA, MIRAGE, LUMA, PALM HOUSE, Sunset Pier, Solara Bridge).

## 6) Was der Code heute nutzt

- Szene, Licht, Fahrer und Rad werden im Code erzeugt (keine externen Dateien).
- Grafikstufen Niedrig/Mittel/Hoch: Pixel-Verhältnis 1,0/1,25/1,5, Schatten
  0/1024/2048, Sichtweite 430/620/800 m, ferne Häuserzeile nur ab Mittel.
- FPS werden im Code gemessen und die Stufe passt sich bei „Automatisch" an.
- Die hier gelisteten Dateien sind **noch nicht angeschlossen** – sie kommen in
  Etappe 2 (Szene und Licht) dazu, sobald sie im Projekt liegen.
