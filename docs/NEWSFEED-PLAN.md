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


## Stand 36: „News“ – Influencer und Firmen posten, Läden bieten an

Wunsch Dominik (03.12.2026): „Unten im Menü soll ein Punkt News sein und dort können Influencer oder
Firmen ihre Posts posten und diese am besten von Instagram oder ihrer Website leicht verbinden“ –
und „Läden können in den News auch Angebote posten“. Gebaut: v.303, Datenbank Stand 36.

### Reiter „News“ (unten im Menü)

- Der Reiter heißt jetzt **News** (vorher „Neu“) – im Pass (`rad.html#news`) und auf der öffentlichen
  Seite (`finder.html#news`). Karte „News“ in der Garage.
- Oben: **„＋ Beitrag posten“**. Darunter die Beiträge, dann „Zuletzt eingestellt“ (Artikel) und –
  auf dem Gerät – **„Meine Posts“** mit Status (offen / freigegeben / abgelehnt) und Löschen.

### Posten von Influencern und Firmen (ohne Konto)

- Formular: Name/Firma (Pflicht), Handle (optional, z. B. `@rennrad.max`), **Link (Pflicht)**,
  Titel (Pflicht), Text, Bild (auf 900 px verkleinert), Häkchen „Das ist Werbung“.
- **Leicht verbinden:** Der Link zum Beitrag ist der Weg – „Instagram öffnen“ und „Link einfügen“
  (Instagram → Beitrag → ⋯ → „Link kopieren“, zurück in die App, einfügen). Aus dem Link erkennt
  die Datenbank die Quelle: Instagram, YouTube, TikTok, Facebook oder eigene Website. Der Knopf im
  Beitrag heißt dann „Auf Instagram ansehen“ bzw. „Zur Website“.
- **Nichts wird eingebettet:** kein Instagram-Skript, kein fremder iframe, kein Nachladen bei
  Instagram. Der Link öffnet den Beitrag in der App des Anbieters. Das ist auch der Grund: fremde
  Skripte verraten IP-Adressen und Blockierer, und die App lädt alles von unserem Speicher.
- Höchstens 3 Posts je Gerät und Tag (Gerätekennung zufällig auf dem Gerät, `fyfpass:newsdev`, ohne
  Personenbezug). Jeder Post startet als „offen“ und erscheint erst nach der Freigabe der Plattform.

### Angebote der Läden

- Läden posten weiter in der Software (Händlernetzwerk → Newsfeed & Anzeigen) – neu mit der Art
  **„Angebot (mit Preis)“**: Titel, Text, Bild, Preis, „zeigen bis“. Ein Angebot ohne Preis wird
  abgelehnt (`FYF_BAD_PRICE`).
- In den News: Chip **„Angebot“**, der Preis groß, „bis …“, „Angebot des Ladens, ohne Gewähr“.
  Kauf und Bezahlung laufen direkt beim Laden. Creator (ohne Laden) können keine Angebote posten.
- Anzeigen bleiben als „Anzeige“ gekennzeichnet; FYF verkauft keine Werbung.

### Datenbank (Stand 36)

- `market_posts`: `tenant_id` darf leer sein; neu `creator`, `handle`, `source`, `device`, `price`;
  Art „Angebot“ erlaubt (Prüfregel ersetzt, keine Daten).
- `creator_post_save()` (anon, Gerät), `creator_posts_mine()`, `creator_post_del()` (nur eigenes
  Gerät). `market_feed()` liefert Creator, Handle, Quelle, Preis und `byShop`; Prüfregel: Laden
  geprüft **oder** Creator-Post.
- `market_post_save()` nimmt „angebot“ mit Preis; `market_post_list()` zeigt Creator und Preis.
- Tests: `docs/supabase/tests/stand36_test.sql`, `tests/e2e/t262.js`.

### Ehrlich offen

- Kein Instagram-Login und keine automatische Übernahme von Bildern aus Instagram (nur der Link;
  Vorschaubild selbst wählen oder Screenshot).
- Keine Konten für Creator: Posten je Gerät, Freigabe von Hand – wie bei „Wünsch dir was“.
- Gegen echtes Supabase noch nicht getestet (nur Nachbau).


## Korrektur v.304: News ist nur für Beiträge

Wunsch Dominik (03.12.2026): „Warum werden Sachen vom Marktplatz in den News angezeigt? News ist nur
für Posts für Läden, Magazine oder Influencer gedacht.“

- **Entfernt:** „Zuletzt eingestellt“ / „Neu im Marktplatz“ (die Artikel selbst) stand in den News im
  Pass und auf `finder.html#news`. Beides ist raus – News zeigt **nur Beiträge** von Läden, Magazinen,
  Influencern und Firmen. Artikel und Räder stehen ausschließlich im **Marktplatz** („Neu im Marktplatz“
  ist damit kein eigener Punkt mehr).
- Die Seite sagt es jetzt selbst: „News ist nur für Beiträge … Artikel und Räder stehen im Marktplatz.“
- Kein Datenverlust: `fyf_products.created_at` und die Sicht bleiben in der Datenbank (Stand 35) – sie
  werden von News nur nicht mehr abgefragt. Wer die Liste später wieder braucht, kann sie im Marktplatz
  sortieren.
- Angebote der Läden (Art „Angebot“ mit Preis) sind **Beiträge** und bleiben in den News.
- Test `t262.js` prüft jetzt das Gegenteil: keine Artikel, kein „Zuletzt eingestellt“, keine
  Marktplatz-Überschrift in den News.


## v.327: Instagram-Posts mit Bild und Text (nach Zustimmung)

Wunsch Dominik (06.12.2026): „Jeder soll seine eigenen Instagram-Posts posten können – und Bild und Text
von Instagram sollen in den News stehen.“

- **Offizielle Einbettung von Instagram** (`ig-embed.js`, genutzt von `rad.html` und `finder.html`):
  Ein öffentlicher Post (`/p/…`, `/reel/…`, `/tv/…`, auch `instagram.com/<name>/p/…`) erscheint in der
  Karte mit Bild, Bildtext und Profil – wie auf Instagram. Gespeichert wird weiter **nur der Link**;
  Datenbank unverändert (kein neuer Stand).
- **2-Klick-Lösung (DSGVO, § 25 TDDDG):** Vor der Zustimmung lädt nichts von Instagram – nur ein Platzhalter
  (eigenes Vorschaubild des Absenders, falls vorhanden) mit „Instagram-Posts anzeigen“. Erst danach lädt
  `https://www.instagram.com/embed.js`. Zustimmung gilt auf dem Gerät für alle Posts (`fyf:igembed`),
  „Ausschalten“ unter dem Feed nimmt sie zurück. Datenschutzerklärung ergänzt.
- **Posten einfacher:** Bei einem Instagram-Post-Link ist der Titel optional – automatisch
  „Instagram-Post von @handle“ (sonst Name). Bei anderen Links bleibt der Titel Pflicht.
- Profil-Links (`instagram.com/name/`) werden nicht eingebettet, nur verlinkt.
- Freigabe durch die Plattform, 3 Posts je Gerät und Tag, „Meine Posts“: unverändert.
- Test: `tests/e2e/t269.js` (Instagram im Test nachgebildet – kein Aufruf vor der Zustimmung, Einbettung
  danach, Ausschalten, Posten ohne Titel).

### Ehrlich offen

- Gegen das echte Instagram nur im Browser zu prüfen (der Test bildet `embed.js` nach).
- Private Posts lassen sich nicht einbetten – dann bleibt nur der Knopf „Auf Instagram ansehen“.
- Kein automatischer Abruf neuer Posts („Instagram verbinden“): braucht Meta-App-Prüfung und
  Unternehmensverifizierung, also erst nach der Gewerbeanmeldung.
