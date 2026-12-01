# FYF Fit-Test – standardisierter Fitting-Test

Stand: `fyf-test`, Version 1. Kein 3D, kein Video. Separate Seite **Fit-Test**
im Seitenmenü („Fit-Test"), gespeichert nur lokal in der eigenen Liste.

## 1) Datenquelle: wie kommen echte Werte herein?

- **Zielgerät: Chrome am PC der Fitting-Station.** Dort läuft Web Bluetooth.
  Die Rolle wird über das bestehende Trainer-Panel der Fitting-Sitzung verbunden
  (`F.ride.panel(session)`, FTMS). Live-Werte kommen aus `F.ride.state`:
  - `power` → Watt
  - `cad` → Trittfrequenz
  - `hr` → Puls (wenn die Rolle/Pulsgurt ihn über FTMS liefert; sonst „–")
- **iPhone/iPad (Safari): kein Web Bluetooth.** Dort läuft ausschließlich der
  **Demo-Modus** mit simulierten Werten; die Seite sagt das klar an. Es wird
  nichts vorgetäuscht.
- **Ohne Rolle** läuft ebenfalls der Demo-Modus (zum Testen des Ablaufs).
- **Noch nicht angeschlossen:** die ERG-Zielwatt werden **gespeichert und
  angezeigt**, aber noch **nicht an die Rolle gesendet** (kein FTMS-Schreibbefehl
  im Code). Die Vorgabe „ERG – gleiche Zielwatt" ist damit eine Vorgabe für den
  Test, keine Regelung der Rolle.

## 2) Ablauf

- Dauer: 5 Minuten (einstellbar 5–10), bei jeder Fahrt **gleiches Profil**.
- **Start / Pause / Abbrechen.** Abbruch verwirft die Messung (nichts gespeichert).
- **Eine Messung pro Sekunde** (Watt, Tritt, Puls).
- Nach Ablauf endet der Test automatisch und wechselt zum Speichern.

## 3) Auswertung

- **Immer ohne die erste Minute** (Aufwärmen). Bleiben weniger als 61 Sekunden,
  werden die letzten 30 Sekunden genommen.
- Kennzahlen: Ø Watt, Ø Puls, **Watt pro Puls** (ØWatt / ØPuls),
  Ø Tritt, **Schwankung** (Variationskoeffizient der Watt in %, Standardabwei-
  chung / Mittelwert).
- **Vergleich:** zwei gespeicherte Fahrten nebeneinander, Differenz in %.
  Fahrt 2 übernimmt die Vorgabe von Fahrt 1 (ERG: gleiche Zielwatt, ohne ERG:
  Ziel-Trittfrequenz); die Vorgabe wird mitgespeichert.
- **Tagesform-Hinweis:** Der Puls hängt von der Tagesform ab – die Werte sind
  eine Orientierung, keine Messung der Leistungsfähigkeit.

## 4) Gespeicherte Daten (Format v1)

Schlüssel `fyf:fittest:v1`:

```
{ version: 1, updated: ISO,
  tests: [ { id, customerId, customerName, sessionId, date, kind: 'vor'|'nach',
             minutes, durationSec, erg, targetWatt, targetCadence,
             samples: [ { t, w, c, hr } ], comfort: 1..5|null, pain } ] }
```

- `sessionId` ist **nur ein Verweis**; es wird **nichts** in die Fitting-Sitzung
  geschrieben.
- **Komfort 1–5** und **Freitext „Schmerzen wo?"** werden mitgespeichert und im
  Vergleich angezeigt.
- **Export:** JSON (alle Tests) und CSV (Semikolon, mit BOM für Excel) über die
  Knöpfe in der Liste – damit nichts verloren geht.

## 5) Grenzen

- Kein automatischer Upload, keine Cloud: alles bleibt auf dem Gerät.
- Keine Bewertung „besser/schlechter": nur Zahlen und Differenzen.
