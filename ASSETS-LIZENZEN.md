# FYF Ride – Assets, Quellen und Lizenzen

Stand: v.253. Nur freie Lizenzen (CC0), jede Datei mit Quelle und Lizenz.
Die 3D-Fahrt läuft **ohne** diese Dateien vollständig (alles im Code erzeugt:
Häuser, Palmen, Straße, Meer, Fahrer). Die Liste ist die Vorlage, um echte
PBR-Kulisse nachzuladen; abgelegt wird sie unter `vendor/` (wird vom
Service-Worker nicht zwischengespeichert, nur bei Bedarf geladen).

## 0) Alles automatisch laden – Workflow am iPhone starten

Der Workflow läuft **von selbst**, sobald auf `fyf-ride` diese Datei oder
`.github/workflows/assets.yml` gepusht wird. Ein Knopf ist nicht nötig
(`workflow_dispatch` bleibt zusätzlich drin, erscheint aber nur, wenn der
Workflow auf dem Standard-Branch liegt).

Der Workflow ist [`.github/workflows/assets.yml`](.github/workflows/assets.yml).
Er holt die three.js-Module r170 (GLTFLoader, DRACOLoader, RGBELoader,
EffectComposer, RenderPass, UnrealBloomPass, SMAAPass, GTAOPass, OutputPass),
die ambientCG-Texturen, das Poly-Haven-HDRI und versucht Kenney/Quaternius-Modelle,
verkleinert (WebP 1024, Draco) und committet alles.

1. GitHub-App öffnen → Repository **8s7wnktjyv-blip/bikefitting**
2. Reiter **Actions** → Workflow **„Assets laden"** antippen
3. **Run workflow** → Branch **fyf-ride** wählen → **Run workflow**
4. Nach 5–10 Minuten: im Lauf unten der Bericht `ASSETS-BERICHT.md`
   (was geladen wurde und was übersprungen wurde)

Ohne GitHub-App geht es auch am iPhone im Browser:
`https://github.com/8s7wnktjyv-blip/bikefitting/actions/workflows/assets.yml`
→ **Run workflow** → Branch `fyf-ride` → **Run workflow**.

Der Workflow schlägt nicht fehl, wenn eine Quelle nicht erreichbar ist: er
überspringt sie und schreibt es in den Bericht. Die App läuft ohne diese Dateien
weiter mit der im Code erzeugten Grafik.

## 1) Himmel / Umgebungslicht (HDRI)

| Datei | Quelle | Lizenz | Größe | Ziel im Projekt |
|---|---|---|---|---|
| Golden-Hour-HDRI 1k (`venice_sunset_1k.hdr`) | https://polyhaven.com/a/venice_sunset | CC0 | ~1,6 MB | `vendor/env/venice_sunset_1k.hdr` |
| Alternativ kühlere Sonne (`kloofendal_48d_partly_cloudy_1k.hdr`) | https://polyhaven.com/a/kloofendal_48d_partly_cloudy | CC0 | ~1,8 MB | `vendor/env/kloofendal_1k.hdr` |

Herunterladen: auf der Seite „Download" → Auflösung **1K** → Format **HDR**.

## 2) PBR-Texturen – genau diese 6 Dateien (nur diese werden gelesen)

Der Lader (`ride-assets.js`) sucht genau diese Namen, WebP zuerst, dann JPG.
Fehlt eine Datei, bleibt dort die im Code erzeugte Textur – nichts bricht.

| Datei im Repo | Download (eine Datei) | Lizenz |
|---|---|---|
| `vendor/tex/asphalt/asphalt_color.webp` | https://ambientcg.com/get?file=Asphalt012_1K-JPG.zip → daraus `Asphalt012_1K-JPG_Color.jpg` | CC0 |
| `vendor/tex/asphalt/asphalt_normal.webp` | aus demselben Zip: `Asphalt012_1K-JPG_NormalGL.jpg` | CC0 |
| `vendor/tex/asphalt/asphalt_rough.webp` | aus demselben Zip: `Asphalt012_1K-JPG_Roughness.jpg` | CC0 |
| `vendor/tex/paving/paving_color.webp` | https://ambientcg.com/get?file=PavingStones070_1K-JPG.zip → `..._Color.jpg` | CC0 |
| `vendor/tex/sand/sand_color.webp` | https://ambientcg.com/get?file=Ground054_1K-JPG.zip → `..._Color.jpg` | CC0 |
| `vendor/tex/concrete/concrete_color.webp` | https://ambientcg.com/get?file=Concrete034_1K-JPG.zip → `..._Color.jpg` | CC0 |

So geht es: Datei herunterladen, entpacken, die genannte JPG in den Zielordner
legen (Namen **genau** wie links), dann umwandeln:

```
cwebp -q 82 -resize 1024 0 Asphalt012_1K-JPG_Color.jpg -o vendor/tex/asphalt/asphalt_color.webp
```

Ohne `cwebp` funktioniert auch die JPG direkt: sie als
`vendor/tex/asphalt/asphalt_color.jpg` ablegen (der Lader liest beide Endungen).
Alternativ die Rohdateien einfach in `vendor/tex/...` hochladen – das Verkleinern
(WebP 1024, Normal/Roughness dazu) übernehme ich, sobald die Rohdateien im Repo sind.

## 2b) HDRI und Modelle – vorbereitet, noch nicht angeschlossen

- HDRI `vendor/env/venice_sunset_1k.hdr` (https://polyhaven.com/a/venice_sunset, CC0):
  Das Umgebungslicht entsteht zurzeit aus dem Himmelsverlauf (PMREM, ohne Datei).
  Eine `.hdr`-Datei wird noch **nicht** gelesen (eigener Loader fehlt).
- glTF-Modelle (Kenney, Quaternius): brauchen `GLTFLoader` aus three/examples
  und eine Import-Map; bewusst noch nicht eingebaut, damit nichts bricht.
  Der Fahrer samt Rennrad ist deshalb weiterhin im Code gebaut (Laufräder, Rahmen,
  Lenker, Tretbewegung an der Trittfrequenz).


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
  Anzeige: `…/index.html?dev=1` öffnen (oder `#dev=1`), dann steht oben rechts
  im Vollbild „… FPS".
- Angeschlossen: die 6 Texturen aus Abschnitt 2 (Asphalt, Gehweg, Sand, Beton).
- Noch offen: HDRI (Abschnitt 2b) und glTF-Modelle.
