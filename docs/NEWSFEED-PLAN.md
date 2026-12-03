# Newsfeed im Marktplatz – Plan

Stand 03.12.2026 · Wunsch Dominik: „Können wir in der Bike-App einen Newsfeed einbauen von neuen
Nachrichten auf dem Marktplatz – und dann können Firmen wie Rennrad News darauf ihre Anzeigen
veröffentlichen?“ · **Freigegeben (03.12.2026): beides umsetzen.** · Gebaut: v.300, Datenbank Stand 35.

## Zwei Dinge, nicht eins

Ein Newsfeed kann zwei verschiedene Sachen meinen. Beides ist gebaut, aber getrennt:

1. **„Neu im Marktplatz“** – automatisch. Die zuletzt eingestellten Artikel der Läden, ohne Zutun
   des Ladens, ohne Moderation.
2. **Beiträge und Anzeigen** – von Hand. Filialen, Marken und Redaktionen (z. B. Rennrad News)
   schreiben selbst; die Plattform gibt vorher frei, Werbung wird als „Anzeige“ gekennzeichnet.

## Wo es ist

| Was | Wo |
|---|---|
| Newsfeed im Pass | `rad.html#news` (Reiter „Neu“ und Karte „Neu im Marktplatz“ in der Garage) |
| Newsfeed für Kunden ohne App | `finder.html#news` (gleiche Inhalte, öffentliche Seite) |
| Beiträge schreiben | Software → Händlernetzwerk → **Newsfeed & Anzeigen** |
| Freigeben / ablehnen | dieselbe Seite, nur Plattform-Admins (`platform_admins`) |
| Datenbank | `docs/supabase/stand35.sql` (in `alles.sql` eingebaut) |
| Test | `docs/supabase/tests/stand35_test.sql`, `tests/e2e/t262.js` |

## Schritt 1: „Neu im Marktplatz“ (automatisch)

- Neues Feld `fyf_products.created_at`; die Sicht `public_products` gibt es mit.
- **Wichtig:** Bisher löschte der Auslöser `fyf_project()` bei jedem Speichern alle Produkte und
  legte sie neu an – „neu“ wäre also immer „gerade eben“ gewesen. Jetzt wird ergänzt und geändert
  (`on conflict do update`), der Zeitstempel bleibt stehen; gelöschte Artikel verschwinden weiter.
- `finder.html` fragt die neuesten acht Artikel mit `order=created_at.desc&limit=8`. Fehlt der
  Zeitstempel (Stand < 35), fällt die Abfrage auf die Reihenfolge nach Name zurück und die Seite sagt
  es dazu – nichts geht kaputt.
- Kein neuer Preis, keine neue Pflicht für Läden: es erscheint nur, was im Marktplatz ohnehin steht.

## Schritt 2: Beiträge und Anzeigen (von Hand)

Tabelle `market_posts`:

- `tenant_id` (Absender: Betrieb; Auftritt in `act` – Filiale oder Marke), `kind`
  (Beitrag / Kurznews / Anzeige), `title` (3–120), `body` (bis 1500), `img` (bis 300 000 Zeichen,
  auf dem Handy auf 900 px verkleinert), `link` (nur `https://`, bis 300), `ad` (Werbung),
  `from_date`/`until_date`, `status` (offen / freigegeben / abgelehnt / beendet).
- Schreiben nur über `market_post_save()`: geprüfter Laden (`my_verified_tenant`), Rolle Admin oder
  Fitter, Längen geprüft, Link nur `https`, **höchstens 5 Beiträge je Tag**. Jede Änderung setzt
  den Beitrag zurück auf „offen“ – die Plattform prüft neu.
- Lesen im Laden: `is_member(tenant_id)` oder Plattform-Admin. Öffentlich liest **nur**
  `market_feed()` (security definer): freigegeben, Laden `verified`, nicht abgelaufen, ohne
  Kontaktdaten, höchstens 20 Einträge.
- Freigeben: `market_post_set()` – nur `is_platform_admin()`; protokolliert in `fyf_audit`.

## Abwägung (bewusst so)

- Stufe 1 ist rechtlich unkritisch und bringt sofort etwas: der Feed füllt sich von allein.
- Stufe 2 braucht **Moderation**. Fremde Inhalte auf der eigenen Seite heißen Verantwortung:
  Werbung muss als „Anzeige“ erkennbar sein, der Absender muss ein Impressum haben, und ohne
  Freigabe haftet FYF mit. Deshalb: nichts ist öffentlich, bevor die Plattform es freigibt, und
  `ad` ist ein Pflicht-Häkchen im Formular.
- FYF verkauft keine Werbung und verwahrt kein Geld. Wie bei der Händlerbörse und dem Marktplatz
  läuft alles Weitere (Platz, Preis, Zeitraum) direkt zwischen Plattform und Marke – keine
  Bezahlfunktion, keine Abrechnung, kein Versand.
- „Eigenes Konto je Medium“ (eine Redaktion als eigener Betrieb) ist **nicht** neu gebaut: eine
  Redaktion läuft wie eine Marke in „Filialen & Marken“ (eigener Auftritt, `kind: marke`), also mit
  demselben Konto und derselben Prüfung. Eigene Rechte für Redaktionen wären ein eigener Schritt.

## Reihenfolge und Stand

1. ✅ SQL Stand 35 (`stand35.sql`): Zeitstempel, Sicht, Tabelle, Funktionen, Rechte.
2. ✅ Pass-App: Reiter „Neu“ im Pass selbst (`rad.html#news`, Karte in der Garage) und auf `finder.html#news` (Beiträge + „Zuletzt eingestellt“, gleiche Inhalte).
3. ✅ Software: Seite „Newsfeed & Anzeigen“ (schreiben, ändern, löschen, freigeben).
4. ✅ Tests: `stand35_test.sql` (SQL), `t262.js` (Browser, gegen den Nachbau).

## Ehrlich offen

- Gegen **echtes Supabase** noch nicht getestet (nur gegen den Nachbau in `tests/e2e`).
- Kein Bild-Upload in einen Speicher: Bilder stecken wie bei den Marktplatz-Artikeln im Datensatz
  (deshalb 900 px). Für viele Beiträge wäre ein Speicher besser (`docs/supabase/media.sql`).
- Keine Begründung beim Ablehnen gespeichert; der Laden sieht nur „abgelehnt“.
- Redaktionen als eigene Kontoart, bezahlte Platzierungen, Statistik je Beitrag: nicht gebaut.
