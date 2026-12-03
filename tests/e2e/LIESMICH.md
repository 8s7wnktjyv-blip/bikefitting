# Browser-Tests

Prüfen die wichtigsten Abläufe in iPhone-Größe gegen `mock.js` (Nachbau der Datenbank, keine echten Daten):

- `t118p.js` – Pass: Zustandsbericht antippen öffnet das passende Fenster, Kettenmessung zählt
- `t118d.js` – Kalender: Termin → Kunde, Kundenakte, Woche/Liste/Monat, Abo-Link, .ics, Anfragen
- `t121.js` – Mahnwesen, Kontoauszug-Abgleich, Arbeitszeit, Leihrad
- `t123.js` – Cockpit-Vergleich (Rechnung und Ansicht)
- `t127.js` – Feste Demodaten: Dominiks Grail mit SPD, vorhandene Werte bleiben erhalten
- `t128.js` – Rollen Werkstattleitung, Verkauf, Filialleitung, Buchhaltung: Auswahl ab DB-Stand 26, Server-Filter je Rolle, nichts geht verloren
- `t129.js` – Kündigung: Plattform-Admin schließt Laden, Ex-Mitglied sieht „Zugang beendet“ und kann Daten sichern, Wieder öffnen
- `t130.js` – Werkstatt-Tafel: Spalten, Weiter, Teile sind da, Auftrag öffnen, Zurück (iPhone und großer Bildschirm)
- `t131.js` – Saison-Check: Liste nur mit Einwilligung, Nachricht, Erledigt, CSV; Pass-Knopf zum eigenen Laden; Finder übernimmt fällige Punkte
- `t133.js` – Ersatzrad: Pass-Knopf nur während der Reparatur beim eigenen Laden, Finder-Text, Hinweis mit freien Leihrädern in der Software
- `t134.js` – Bestellvorschlag zieht offene Bestellungen ab, keine Doppelbestellung, Teillieferung
- `t135.js` – Termin im Pass: freie Termine des eigenen Ladens bei fälliger Wartung, Finder wählt Termin vor, Hinweis wenn vergeben
- `t136.js` – Hol- und Bringservice: im Auftrag eintragen, Tagesliste mit Karte und Anruf, Erledigt, Tag wechseln, Zurück
- `t137.js` – Import aus altem System: Sicherung vorher, „Import rückgängig“
- `t138.js` – Käufer-Link: erstellen im Verkaufswerkzeug, Käufer-Ansicht, Zurückziehen
- `t139.js` – Pass auf Englisch (Stufe 1): Umschalten, Garage, Radseite, Service, Diebstahl, Teile, Belege ohne deutsche Reste, zurück auf Deutsch
- `t140.js` – Kalender mit Zeitraster (Desktop), freie Fläche → Termin, Schnellauswahl im Formular, Handy-Tageskarten
- `t142.js` – Pass: Wert-Schätzung und Diebstahlschutz-Check oben bei „Mein Rad“, Preis geht in „Verkaufen“
- `t144.js` – Pass: Zustand der Teile (Ampel), Schäden & Unfälle (nicht löschbar, Status-Verlauf), Tracker-Link, Umbau planen (Kosten/Gewicht)
- `t145.js` – Pass: Zustandsbericht-Urteil (Wartungsstau, Risiko, fast verkaufsbereit) und Kopf in „Verkaufen“
- `t147.js` – Software: Dashboard-Reihenfolge je Ladentyp (Werkstatt: Aufmerksamkeit zuerst), eigene Anpassung hat Vorrang
- `t148.js` – Software: Verlauf & Vergleich mit überlagerter Seitenansicht A/B und Differenzen
- `t150.js` – Pass: Jahresziel (Fortschritt aus km-Verlauf), Abzeichen, Kachel aktualisiert sich
- `t151.js` – Software: Kundenakte mit Kennzahlen-Kopf, eingeklappter Wiedervorlage, Zeitleiste mit Filter (Klick öffnet Fitting)
- `t152.js` – Pass: Rad-Karte als Bild (1080×1350, JPG), Knopf auch auf der Ziel-Seite
- `t153.js` – Software: Werkstatt-Tafel per Ziehen (nur erlaubte Schritte, Wartet auf Teile hin und zurück, kein Rücksprung)
- `t154.js` – Pass: Tour-Check (Knopf erst nach allen Haken, Eintrag gespeichert)
- `t155.js` – Software: Fitting-Bericht im neuen Stil mit Skizze vorher/nachher
- `t156.js` – Software: Live-Skizze im Fitting-Schritt „Anpassen“ aktualisiert sich bei Änderung
- `t157.js` – Pass: Wartungsplan je nach Teilen (12-fach, SRAM/Shimano-Bremse, Carbon)
- `t158.js` – Software: Rahmen-Finder-Kurzkarte im Fitting-Ergebnis, Knopf öffnet Reiter Größe & Sattel
- `t159.js` – Pass: Verkauf in 5 Schritten (Zähler und Speicherung)
- `t160.js` – Pass und Software offline (eigenes Rad ohne frühere Online-Ansicht, kein Diebstahl-Status offline)
- `t161.js` – Englisch Stufe 2/3: Händlerfinder englisch, neue Pass-Seiten englisch, Rückschalten auf Deutsch
- `t162.js` – Pass: Umbau planen mit Kompatibilitäts-Hinweisen (Fachzahl, Marke)
- `t163.js` – Pass: ein Eingang für Schäden/Unfälle, Unfall-Eintrag nur als Fehleintrag markierbar
- `t164.js` – Pass: Foto je Bauteil (gespeichert als Teilfoto-Beleg, Vorschau)
- `t167.js` – Software: Status-Chips der Werkstatt-Liste je Status eigene Farbe
- `t169.js` – Software: Seitenfenster per Wischen nach rechts schließen (nicht in Feldern)
- `t171.js` – Software: Kundenliste mit Handlungsbedarf am Namen
- `t172.js` – Pass: neue Radseite (Foto-Kopf, Cockpit mit 3 Ringen, Details eingeklappt)
- `t179.js` – Pass: dunkel als Standard, Umschalter Dunkel/Hell/Automatisch (gespeichert, Händlerfinder folgt)
- `t183.js` – Pass: Nächste Schritte (Garage + Rad), Antippen öffnet Werkzeug, Offline-Hinweis
- `t184.js` – Pass: Lebenslauf-Zeitleiste (Reihenfolge, Einklappen, Alle anzeigen)
- `t185.js` – Pass: Studio-Look für freigestellte Rad-Fotos (Lichtkegel, Spiegelung, Knopf bei normalem Foto)
- `t186.js` – Pass: Klarheit (Räder zuerst, Sicherung einmal als Nächster Schritt, Konto/Erinnerungen als Zeilen)
- `t187.js` – Pass: Zustands-Check mit 12 Fragen (Urteil, Reihenfolge der Arbeiten, Speichern), Einstieg im Kauf-Check, Fahrer-Etikett auf Garage-Karte
- `t188.js` – Pass: Prüf-Ergebnis als Urteilskarte (fremdes Rad), Fahrer-Etikett und Foto-Knopf im Rad-Foto
- `t189.js` – Pass: Ausweis-Angaben (nur lokal, im Anzeige-Blatt), Foto im Vollbild (öffnen, Doppeltippen-Zoom, Esc)
- `t190.js` – Pass: Rad-Karte Dunkel/Hell/Sticker (PNG transparent), „Wünsch dir was“ (Wunsch zählt anonym)
- `t191.js` – Pass: Helfer in der Nähe (Standort gerundet, OpenStreetMap-Abfrage simuliert, Sortierung, Filter, Route-Link)
- `t192.js` – Pass: leere Garage (Nutzen-Chips, 1-Minuten-Knopf), Vibration beim Speichern, Ring-Animation
- `t193.js` – Pass: Kurz erklärt (6 Ratgeber, E-Bike-Tipp nur bei E-Bikes)
- `t194.js` – Pass: Laufräder säubern (Hintergrund-Pinsel entfernt Himmel zwischen Speichen, Speichen/Reifen/Rahmen bleiben, Original gesichert)
- `t195.js` – Pass: Hell/Dunkel-Knopf oben rechts auf jeder Seite (umschalten, bleibt nach Neuladen, Fußzeile synchron)
- `t196.js` – Pass: Kopfbild mit freigestelltem Rad – Titel unter dem Bild, Fahrer + „Laufräder säubern“ als Zeile, Hell mit dunkler Schrift, Hell/Dunkel-Knopf scrollt mit
- `t197.js` – Pass: Nächste Schritte mit Symbolen (v.199); leere Kacheln „Zustand der Teile“/„Jahresziel“ ruhig (eine Zeile, gleich breit), Jahresziel öffnet
- `t198.js` – Werkstätten: „Panne unterwegs?“ öffnet „Helfer in der Nähe“ im Pass, auch ohne angelegtes Rad
- `t200.js` – Pass: Helfer in der Nähe mit Karte (Pins Luft/Schlauch-Automat/Laden/Krankenhaus, Notruf 112 (v.204), Filter wirkt auf Karte, Pin mit Route; v.201: hängender Dienst → nach Zeitlimit Hinweis, „Nochmal suchen“, Apple-Karten-Links)
- `t205.js` – Pass: Helfer-Daten vorab (helfer/*.json): im Gebiet keine Live-Anfrage, Umkreis/Krankenhaus 15 km, Stand angezeigt, Leaflet aus vendor/; außerhalb und in fehlenden Gebieten live; Karten-Filter mehrere Arten + gemerkt (v.210)
- `t206.js` – Werkstätten: Hell/Dunkel-Knopf oben rechts (gleiche Einstellung wie Pass), „Panne unterwegs?“ nennt Krankenhaus/Karte; Marktplatz-Leer-Zustand + Suche zurücksetzen (v.207); ohne FYF-Partner Knopf „Werkstätten auf der Karte“ (v.209)
- `t216.js` – Pass: Service – das Dringendste oben, Terminschätzung aus der Fahrleistung („≈ fällig am …“, „≈ … km bis dahin“), „Erledigt“ zurücknehmen
- `t217.js` – Paket 1 (Grundlage): `fyf-basis.css` in Pass und Software geladen, eigener Bestätigungs-Dialog (`askYes`/`fyfAsk`) gibt Ja und Abbrechen richtig zurück
- `t218.js` – Paket 2 (Seitenkopf): jedes Werkzeug im Pass zeigt unter dem Titel einen Untertitel; in der Software kein `confirmDel` mehr
- `t219.js` – Software: Service-Erinnerung per WhatsApp (Rundmail + einzeln) mit Buchungslink, Service-Intervall fürs Leasing steht im Pass-Plan
- `t220.js` – Pass: mehrere Bilder je Rad (erstes = Titelbild, Galerie mit Zuschneiden/Titelbild/Löschen), fertige Anzeige für eBay Kleinanzeigen (Titel höchstens 65 Zeichen, gespeichert), Bilder und Verkaufsunterlage als JPG (v.246)
- `t221.js` – Pass: Galerie-Bilder in IndexedDB (Übernahme aus localStorage, 8 große Bilder, nach Neuladen da, Sicherung mit Galerie unter 2,2 MB, Rad entfernen löscht Galerie)
- `t222.js` – Marktplatz: Liste ohne Bilder, Bilder je 20 Artikel nachgeladen, Marke als Chip
- `t223.js` – FYF Ride: Demo-Telemetrie, Mission starten/abschließen und strukturierter Vorher/Nachher-Bericht in den Live-Notizen (v.249)
- `t224.js` – FYF Ride als eigener Hauptmenüpunkt auf Desktop, Tablet und iPhone; Start aus dem Fitting übernimmt Sitzung und Zurücknavigation (v.250)

- `t262.js` – News: Reiter „News“ im Pass und öffentlich, **nur Beiträge** (Läden, Magazine, Influencer, Firmen), Influencer-Post mit Instagram-Link („Auf Instagram ansehen“), Angebot des Ladens mit Preis, „Anzeige“ gekennzeichnet, abgelaufene und ungeprüfte weg, **Artikel aus dem Marktplatz nicht in den News**, Posten ohne Konto („Meine Posts“, Status offen), Bereich „Newsfeed & Anzeigen“ in der Software (v.304)

Läuft automatisch bei jedem Push (GitHub → Actions → „Tests“). Lokal: `sh tests/e2e/run.sh`.

- `t227.js` – Fit-Test: Rechenwege (Auswertung ohne erste Minute, Watt pro Puls, Schwankung, Differenz in %), Speichern, Vergleich (automatisch vor/nach, Komfort, Schmerzen), Ablauf mit Start/Pause/Abbruch und klar angesagtem Demo-Modus
