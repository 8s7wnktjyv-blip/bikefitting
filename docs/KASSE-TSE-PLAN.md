# Kasse, TSE und Zahlungen – was FYF kann und was nicht (Paket 1)

Stand 03.12.2026. Ohne Gewähr, keine Steuer- oder Rechtsberatung. Alle Preise und Anbieter
bitte selbst prüfen; hier steht kein Angebot und kein Vertrag.

## Die Entscheidung in einem Absatz

FYF ist **keine Kasse** und bucht **keine Barumsätze**. Eine echte TSE (technische
Sicherheitseinrichtung) bekommt man nur über einen **zertifizierten, kostenpflichtigen
Anbieter**. Der ist **nicht angebunden**, es ist kein Anbieter beauftragt und kein Schlüssel
hinterlegt. In FYF steht deshalb bei jeder Barzahlung der Satz: „Barzahlung bitte in der
Ladenkasse mit TSE buchen – FYF übernimmt nur den Vermerk.“

## Was heute in der App geht

| Schritt | In FYF | Wo |
| --- | --- | --- |
| Zahlung zur Rechnung erfassen | ja | Rechnungen → Rechnung → Zahlungen |
| Mehrere Teilzahlungen je Rechnung | ja | mehrere Zahlungen hintereinander |
| Leasing-Anteil + Eigenanteil getrennt | ja | zwei Zahlungen: „Leasing (JobRad/BusinessBike/Bikeleasing)“ und z. B. „Karte (SumUp-Terminal)“ |
| Status offen / teilweise bezahlt / bezahlt | ja | Status an der Rechnung (nur Anzeige, gespeichert bleibt der bisherige Stand) |
| Zahlung zurücknehmen | ja | Papierkorb an der Zahlung |
| Kartenzahlungen aus CSV übernehmen | ja | Rechnungen → „Kartenzahlungen aus CSV“ |
| Barzahlung | nur Vermerk | Kasse des Ladens mit TSE |

## Zahlungsimport (CSV)

Unterstützt werden Exporte von **SumUp, Zettle und myPOS** sowie ein einfacher
**Kassen-Tagesabschluss** (z. B. DSFinV-K-Export als CSV). Erkannt werden drei Spalten, die
Zuordnung schlägt die App selbst vor und lässt sie ändern:

1. **Datum** (`02.12.2026` oder `2026-12-02`)
2. **Betrag** (`69,00` oder `69.00`)
3. **Verwendungszweck / Beleg** – dort steht die Rechnungsnummer `RE-2026-0001`

Abgleich in dieser Reihenfolge:

1. Rechnungsnummer im Verwendungszweck → diese Rechnung.
2. Sonst: genau **eine** offene Rechnung mit diesem offenen Betrag → Vorschlag.
3. Sonst: kein Vorschlag, die Zeile bleibt ohne Häkchen.

Es wird **nichts ohne Häkchen gebucht**, und je Zeile steht der Satz „Diese Zahlung gehört zu
Rechnung …?“. Nach dem Buchen ist die Rechnung teilweise oder ganz bezahlt.

## TSE-Schnittstelle (nur vorbereitet)

Im Code steht ein leerer Adapter `kasseAdapter` mit Status **„nicht angebunden“**. Er tut
nichts, er bucht nichts, er speichert nichts. Damit lässt sich später ein Anbieter anschließen,
ohne die Rechnungen anzufassen.

## Anbieter (ohne Gewähr, bitte selbst prüfen)

| Anbieter | Was es ist | Stand hier |
| --- | --- | --- |
| fiskaly | TSE und Kassen-Schnittstelle als Cloud-Dienst, Abrechnung je Kasse/Monat | nicht angebunden, keine Kosten geprüft |
| Deutsche Fiskal | TSE aus der Cloud, ähnlicher Aufbau | nicht angebunden, keine Kosten geprüft |
| Kasse des Ladens | viele Ladenkassen bringen eine TSE mit | bleibt die eigentliche Kasse |

Vor jeder Entscheidung klären: Welche Kasse ist im Laden im Einsatz? Bringt sie eine TSE mit
( dann braucht FYF **keine**)? Welche Belege verlangt der Steuerberater? Was kostet die
Schnittstelle je Monat und je Kasse? Wer haftet bei Ausfall?

## Ablauf, wenn eine TSE angebunden wird (später, mit Freigabe)

1. Anbieter und Kasse auswählen, Vertrag und Kosten klären (nicht in FYF).
2. Zugang (Schlüssel) beim Anbieter anlegen – **nie** im Code, nur als Umgebungsvariable.
3. `kasseAdapter` füllen: Beleg senden, Antwort speichern, bei Fehler nichts buchen.
4. Test mit einer echten Kasse: Barverkauf, Storno, Tagesabschluss.
5. Erst danach in der App „Barzahlung mit TSE gebucht“ anzeigen.

## Grenzen

- Kein automatischer Versand, keine automatische Buchung, keine Steuerberatung.
- Die E-Rechnung (XRechnung) ist **nicht amtlich geprüft**; vor dem ersten Versand mit dem
  KoSIT-Validator prüfen: <https://github.com/itplr-kosit/validator>.
- Ohne Cloud und ohne Kasse funktioniert die App weiter wie bisher (nur im Browser gespeichert).
