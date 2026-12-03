# Was du noch machen musst (Stand 03.12.2026, Branch `ausbau-dez`)

Alles hier ist offen. Oben steht, was heute Abend reicht; unten, was warten kann.
Nach jeder erledigten Zeile ein Häkchen setzen.

## Heute Abend (10 Minuten)

- [ ] **Tests laufen lassen:** `sh tests/e2e/run.sh` – die 6 neuen Tests heißen `t232`–`t237`.
      Wenn etwas rot ist: Fehlermeldung schicken, ich korrigiere es.
- [ ] **Sicherung ziehen:** Mehr → Deine Daten sichern (vor jedem größeren Schritt).
- [ ] **Meldung zur Aktion prüfen:** GitHub → Actions. Meldet „alles.sql ist veraltet“:
      einmal `sh tools/build-alles.sh` laufen lassen und committen.

## Diese Woche

- [ ] **Cloud-Rechte einspielen (stand 33):** GitHub → **Actions** → „Datenbank aktualisieren“
      → **Run workflow**. Voraussetzung: Secret `SUPABASE_DB_URL` ist gesetzt
      (Anleitung: `docs/DATENBANK-UPDATE.md`).
- [ ] **Rollen setzen:** Supabase → **Table editor** → `memberships` → Spalte `role`
      (z. B. `buchhaltung`, `verkauf`, `filialeitung` → richtig: `filialleitung`).
      Die App kann das noch nicht (Funktion `set_member_role` kennt die neuen Rollen nicht).
- [ ] **E-Rechnung prüfen:** eine Testrechnung durch den KoSIT-Validator schicken
      (https://github.com/itplr-kosit/validator), bevor die erste echte E-Rechnung rausgeht.
- [ ] **Branch freigeben:** `ausbau-dez` ist **nicht gemergt**. Erst nach grünen Tests mergen.

## Wenn du entschieden hast (nicht heute)

- [ ] **Kasse/TSE:** Kasse und Anbieter wählen (fiskaly oder Deutsche Fiskal), Vertrag und
      Kosten klären, Schlüssel nur auf dem Server. Ablauf: `docs/KASSE-TSE-PLAN.md`.
      Ohne das bleibt es beim Vermerk „Barzahlung bitte in der Ladenkasse mit TSE buchen“.
- [ ] **Veloconnect:** Händler-Zugang beim Lieferanten beantragen. Ablauf:
      `docs/VELOCONNECT-PLAN.md`. Bis dahin Bestellung per E-Mail/CSV.
- [ ] **Paket 2 – Teile reservieren:** soll der Bestand erst bei „fertig“ sinken und bei
      Storno frei werden? Das ändert das bisherige Buchen beim Hinzufügen – deine Entscheidung.
- [ ] **Paket 5:** Werkstatt-Last statt Fitting-Karte auf „Heute“ (für Läden ohne Fitting),
      Kundenakte als eigene Seite am PC, Auslastung je Mitarbeiter, Termine in der Woche ziehen.
- [ ] **Paket 7:** ein Wert je Bildschirm mit größerer Zahl, klarer Hinweis bei Foto-Messung und
      FTMS, Dunkelmodus-Kontrast, blauer Schleier abschaltbar.
- [ ] **Paket 8:** Polizei-/Versicherungs-PDF mit einem Tipp, Besitzerwechsel per Link/QR (48 h),
      Onboarding in höchstens 3 Bildschirmen.

## Was schon fertig ist (nur zur Erinnerung)

Paket 1 (Zahlungen, Kassen-CSV, E-Rechnung-Hinweis), Paket 3 (Bestellung je Lieferant,
Veloconnect vorbereitet), Paket 4 (stand 33 geschrieben, Cloud-Hinweis), Paket 6 (Import-Vorschau,
doppelte Kunden zusammenführen), Paket 9 („Was brauche ich?“, ROI, Demo-Skript).
Einzelheiten: `docs/AUSBAU-DEZ.md`.
