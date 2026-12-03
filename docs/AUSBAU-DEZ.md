# Ausbau nach Produktprüfung – Stand auf diesem Branch

Branch `ausbau-dez`, abgezweigt vom damaligen `main` (v.281). **Nicht gemergt, nicht
veröffentlicht.** Stand hier: v.282 (Arbeitsstand).

Getestet wurden die neuen Browser-Tests in dieser Umgebung **nicht** (kein Shell-Zugriff). Sie
sind im Stil der vorhandenen Tests geschrieben; bitte `sh tests/e2e/run.sh` laufen lassen.

## Paket 1 – Rechnung, Zahlung, E-Rechnung: **fertig**

- Status je Rechnung jetzt **offen / teilweise bezahlt / bezahlt** (abgeleitet aus den erfassten
  Zahlungen; gespeichert bleibt weiterhin der bisherige Stand, nichts wird umbenannt).
- Zahlarten erweitert: Leasing (JobRad, BusinessBike, Bikeleasing), Dienstrad-Leasing,
  SumUp/Zettle/myPOS einzeln, Gutschein-Einlösung. Leasing-Anteil und Eigenanteil werden als
  zwei Zahlungen erfasst.
- Bei „Bar“ steht der feste Hinweis: „Barzahlung bitte in der Ladenkasse mit TSE buchen –
  FYF übernimmt nur den Vermerk.“
- **Zahlungsimport per CSV** (SumUp, Zettle, myPOS, Kassen-Tagesabschluss): Datei wählen,
  Spalten zuordnen (Vorschlag automatisch), Vorschau mit „Diese Zahlung gehört zu Rechnung …?“,
  **nichts wird ohne Häkchen gebucht**. Abgleich: Rechnungsnummer im Verwendungszweck, sonst
  genau eine offene Rechnung mit dem offenen Betrag.
- Kassen-/TSE-Adapter `kasseAdapter` mit Status **„nicht angebunden“**; Abschnitt
  „Kasse, Zahlungen & TSE“ auf der Rechnungsseite; Ablauf und Anbieter in
  `docs/KASSE-TSE-PLAN.md`.
- E-Rechnung: Pflichtfelder werden vor dem Erzeugen geprüft und klar benannt (Blockieren nur
  als Hinweis, kein stiller Abbruch) und im Rechnungsfenster steht der ehrliche Satz
  „nicht amtlich geprüft – vor dem ersten Versand mit dem KoSIT-Validator prüfen“ mit Link.
- Neuer Test: `tests/e2e/t232.js`.

## Paket 2 – Werkstatt-Ablauf: **teilweise**

- Neu: **„Rechnung aus Auftrag erstellen“** im Werkstattauftrag – übernimmt Positionen und
  Arbeitszeit, Pflichtangaben werden vorher geprüft.
- Neu: Hinweis beim Erfassen eines Teils, wenn der Bestand nicht reicht
  („nur … im Lager – bitte beim Lieferanten bestellen“).
- Schon vorhanden und geprüft: Arbeitszeit Start/Stopp mit Stundensatz, Annahme mit
  Unterschrift, Kundenfreigabe, „Kunde benachrichtigen“ per WhatsApp/SMS/Mail, Werkstatt-Tafel
  mit Ziehen und Filtern.
- Offen: echte **Reservierung** (Bestand sinkt erst bei „fertig“, frei bei Storno) – das würde
  das bisherige Buchen beim Hinzufügen ändern; dafür braucht es eine eigene Entscheidung.
- Neuer Test: `tests/e2e/t233.js`.

## Paket 3 – Lager, Mindestbestand, Bestellvorschlag: **fertig**

- Schon vorhanden: Bestand mit Mindestbestand, Bestellvorschlag (zieht offene Bestellungen ab,
  Teillieferung), Wareneingang, Inventur, CSV-Import für Artikel.
- Neu: **Bestellung je Lieferant** als **E-Mail-Text** (Mail-App mit fertigem Text) und als
  **CSV**; ehrlicher Hinweis, wenn beim Lieferanten keine E-Mail hinterlegt ist.
- Neu: **Veloconnect nur vorbereitet** – Feld „Händler-Zugang hinterlegen“ mit „Abfrage folgt“,
  keine Zugangsdaten, kein Abruf; Ablauf in `docs/VELOCONNECT-PLAN.md`.
- Neuer Test: `tests/e2e/t234.js`.

## Paket 4 – Cloud und mehrere Benutzer: **teilweise**

- **Kein Zwang:** Ohne Cloud läuft die Demo weiter lokal. Auf „Heute“ erscheint einmal ein
  ruhiger Hinweis „Für mehrere Geräte und Mitarbeiter: Cloud einrichten“, nur wenn eigene
  Kunden da sind und keine Cloud eingerichtet ist; „Später“ merkt sich die Entscheidung.
- Konflikte beim gleichzeitigen Arbeiten gab es schon (Vergleich der Stände, Fenster
  „Geändert von …“) – unverändert übernommen.
- Neu: `docs/supabase/stand33.sql` – Rollen **verkauf**, **buchhaltung**, **filialleitung**
  (nur ergänzt), Sicht je Rolle (Mitarbeiter ohne Rechnungen/Umsätze, Buchhaltung ohne
  Kunden-/Körperdaten), Einladungen mit den neuen Rollen.
- **Was Dominik selbst tun muss** (Klick für Klick in `docs/DATENBANK-UPDATE.md`): Datei über
  GitHub → Actions → „Datenbank aktualisieren“ einspielen; Rolle je Person danach in Supabase
  unter *Table editor → memberships → role* setzen (die App-Funktion `set_member_role` kennt
  die neuen Rollen noch nicht).
- Neuer Test: `tests/e2e/t235.js`.

## Paket 5 – Ladentyp, Navigation, Kundenakte, Kalender: **nicht begonnen**

- Vorhanden: Ladentyp und Module, Seitenleiste ab 1024 px, untere Leiste darunter,
  Kalender-Monat mit Termin anlegen, Kapazität am Tag, Werkstatt-Tafel.
- Offen: Werkstatt-Last statt Fitting-Karte auf „Heute“ für Werkstatt/Händler/E-Bike ohne
  Fitting-Modul, Kundenakte als eigene Seite am PC (Route `kunde`), Auslastung je Mitarbeiter
  im Monat, Termine in der Woche per Ziehen.

## Paket 6 – Geführter Import: **teilweise**

- Schon vorhanden: Import mit Art, Datei, Spaltenzuordnung, Vorschau, Sicherung vorher und
  „Import rückgängig“.
- Neu: **Schrittleiste** im Import und **Vorschau der ersten 20 Zeilen mit Fehlern je Zeile**
  (fehlender Name, fehlende Artikelnummer/EAN, unlesbarer Preis).
- Neu: **Doppelte Kunden finden und zusammenführen** (gleiche E-Mail, Handynummer oder Name):
  Fenster mit Bestätigung, Sicherung vorher, Räder/Fittings/Aufträge/Käufe werden umgehängt,
  leere Angaben gefüllt; nichts wird still überschrieben.
- Offen: XLSX (dafür bräuchte es eine Bibliothek in `vendor/`), Fehlerzeilen vor dem Import
  korrigieren, Zusammenführen von Artikeln.
- Neuer Test: `tests/e2e/t236.js`.

## Paket 7 – Fitting-Ablauf und Design-Feinschliff: **nicht begonnen**

- Offen: ein Wert je Bildschirm mit größerer Zahl, deutlicherer Hinweis bei Foto-Messung und
  FTMS-Rolle, Dunkelmodus-Kontrast prüfen, blauer Schleier abschaltbar, Englisch nur im Pass.
- In diesem Lauf nichts geändert – Design-Dateien (`design-neu.css`, `pass-neu.css`,
  `fyf-design.css`) blieben unberührt.

## Paket 8 – Fahrradpass: **nicht begonnen**

- Offen: Polizei-/Versicherungs-PDF mit einem Tipp, Besitzerwechsel per Link/QR mit 48 Stunden,
  Onboarding in höchstens 3 Bildschirmen, Pass vom Laden aus anlegen.

## Paket 9 – Verkaufsvorbereitung: **teilweise**

- Neu: Seite **„Was brauche ich?“** (4 Fragen: Ladentyp, Mitarbeiter, Fitting ja/nein,
  Standorte) mit empfohlenen Modulen und Preis: 99 € je Standort und Monat, mit Fitting 149 €,
  Einrichtung 99 €, Schulung 49 € je Mitarbeiter, alle Preise zzgl. MwSt.
- Neu: **ROI-Rechner** mit sichtbaren, änderbaren Annahmen (Aufträge/Woche, Minuten je Auftrag,
  Stundensatz, Abholungen) und ehrlichem Hinweis „Schätzung, keine Zusage“.
- Neu: `docs/DEMO-SKRIPT.md` (2-Minuten-Demo mit Klickfolge und Sprechtext) und der Knopf
  **„Demo-Tour Werkstatt“** in der Werkstatt, der die Klickfolge startet.
- Offen: Video (bewusst keins), echte Preisliste im Angebot.

## Was nur vorbereitet ist (und was Dominik selbst tun muss)

| Thema | Zustand | Was Dominik tun muss |
| --- | --- | --- |
| TSE / Kasse | Adapter „nicht angebunden“, kein Anbieter | Kasse und Anbieter wählen (docs/KASSE-TSE-PLAN.md), Vertrag, Schlüssel auf dem Server |
| Veloconnect | Feld „Händler-Zugang hinterlegen“, „Abfrage folgt“ | Vertrag und Zugang beim Lieferanten, Serverschlüssel, kleine Abfrage bauen |
| Cloud-Rechte (stand33) | SQL-Datei fertig, App läuft ohne sie | `docs/DATENBANK-UPDATE.md` → Actions → „Datenbank aktualisieren“; Rollen in Supabase setzen |
| E-Rechnung | Erzeugung und Prüfung in der App | vor dem ersten Versand mit dem KoSIT-Validator prüfen |
| Doppelte Artikel | nur Kunden werden zusammengeführt | Artikel-Zusammenführen später (eigene Entscheidung) |
