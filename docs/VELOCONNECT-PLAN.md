# Veloconnect – nur vorbereitet (Paket 3)

Stand 03.12.2026. Ohne Gewähr; keine Zusage, kein Vertrag, kein Abruf.

## Was Veloconnect ist

Veloconnect ist der Bestell- und Artikelabgleich zwischen Fahrradhändlern und Lieferanten
(Bestand, Preise, Bestellungen, Wareneingang). Es braucht einen **Vertrag mit dem Lieferanten
bzw. dem Veloconnect-Betreiber** und einen **Händler-Zugang** (Nummer plus Schlüssel).

## Was in FYF steht

- Im Lager gibt es den Abschnitt **„Veloconnect (vorbereitet)“** mit dem Feld
  **„Händler-Zugang hinterlegen“** und dem Hinweis **„Abfrage folgt“**.
- Gespeichert wird nur die eingetragene Nummer und das Datum (im Gerät bzw. im Laden-Stand).
  **Kein Schlüssel, kein Passwort, kein echter Abruf.**
- Es wird nichts bestellt, nichts abgeglichen und nichts automatisch verändert.

## Was fehlt (bewusst)

1. Vertrag und Zugang beim Lieferanten klären.
2. Schlüssel **nicht** im Code und **nicht** in der App speichern – nur auf dem Server als
   Umgebungsvariable.
3. Kleine Server-Funktion bauen: Artikel und Bestand abrufen, Bestellung senden, Antwort
   protokollieren, bei Fehler nichts ändern.
4. Test mit einem echten Lieferanten und einer Testbestellung.
5. Erst danach in der App „verbunden“ anzeigen.

## Bis dahin

Bestellvorschlag je Lieferant als **CSV** oder **E-Mail-Text** (Lager → „Bestellung je
Lieferant“). Das läuft ohne fremdes System und ohne Zugangsdaten.
