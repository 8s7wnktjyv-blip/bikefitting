// Bikey Offline-Speicher. HTML immer zuerst aus dem Netz (Updates kommen sofort an), ohne Netz die letzte gespeicherte Version.
// Assets (CSS/JS/Fonts/Bilder) kommen aus dem Versions-Cache und werden im Hintergrund aufgefrischt (SWR) bzw. cache-first bedient.
// Nur Dateien dieser Seite – Anfragen an Supabase und andere Server werden nie zwischengespeichert.
const CACHE = 'fyf-app-v1-p242';
const RUNTIME = 'fyf-runtime-v1';
// Kern: App-Hüllen, Stile, Schriften, Rechtsseiten. Schwere, selten gebrauchte Bibliotheken
// (3D, QR-Scan, PDF-Bild) werden erst beim ersten Online-Gebrauch gecacht (Assets in CACHE, Rest in RUNTIME).
const CORE = ['./index.html', './termin.html', './manifest.webmanifest', './rad.html', './pass.webmanifest', './finder.html', './fyf-basis.css', './fyf-design.css', './design-neu.css', './fit-test.css', './fit-test.js', './ftms.js', './pass-theme.css', './pass-neu.css', './logo-tag.svg', './icon-192.png', './apple-touch-icon.png', './fonts/figtree.woff', './fonts/archivo.woff', './fonts/plexmono-400.woff', './fonts/plexmono-500.woff', './vendor/qrcode-generator-1.4.4.js', './ride.js', './ride-city.js', './ride.css', './geo-db.js', './pruefen.html', './polizei.html', './ig-embed.js', './pass-ui.js', './datenschutz.html', './impressum.html', './portal.html', './status.html', './freigabe.html', './kauf.html'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => Promise.allSettled(CORE.map(u => c.add(u)))).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE && k !== RUNTIME).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  const r = e.request; const u = new URL(r.url);
  if (r.method !== 'GET' || u.origin !== location.origin) return;
  // Große Modell-/Bibliotheksdateien nicht in den Cache legen (iOS räumt sonst alles weg).
  const big = /\/vendor\/(mediapipe|pdfjs)\//.test(u.pathname);
  const isHtml = r.mode === 'navigate' || /\.html$/i.test(u.pathname) || u.pathname.endsWith('/');
  const isAsset = !isHtml && /\.(css|js|woff2?|ttf|png|jpe?g|svg|webp|gif|ico|webmanifest)$/i.test(u.pathname);
  // Updates landen im selben Cache wie der Precache (CACHE). Früher schrieb das Netz-Update in
  // RUNTIME, caches.match() fand aber zuerst den alten Precache – offline kam die alte HTML-Version.
  // RUNTIME wird beim Lesen erst nach CACHE geprüft und nur noch für Nicht-HTML/Nicht-Assets beschrieben.
  const put = (req, res, name) => { if (!res || res.status !== 200 || res.type !== 'basic' || big) return;
    const cp = res.clone(); const done = caches.open(name || CACHE).then(c => c.put(req, cp)).catch(() => {});
    try { e.waitUntil(done); } catch (err) { /* Event schon beendet: Schreiben läuft trotzdem weiter */ } };
  const fromCache = async (req, opts) => (await (await caches.open(CACHE)).match(req, opts)) || (await (await caches.open(RUNTIME)).match(req, opts));
  if (isHtml) {
    // HTML: network-first, Update in den Precache schreiben, offline letzte Version.
    e.respondWith(fetch(r, { cache: 'no-cache' }).then(res => { put(r, res); return res; })
      .catch(async () => {
        const m = await fromCache(r, { ignoreSearch: true });
        if (m) return m;
        if (r.mode === 'navigate') {
          const shell = /rad\.html|finder\.html/.test(u.pathname) ? './rad.html' : './index.html';
          const sh = await fromCache(shell);
          if (sh) return sh;
        }
        return new Response('Offline', { status: 503 });
      }));
    return;
  }
  if (isAsset && !big) {
    // Assets: Cache-first aus dem Versions-Cache. CSS/JS zusätzlich SWR (im Hintergrund
    // auffrischen, damit ein Update ohne Cache-Nummernwechsel spätestens beim nächsten
    // Laden da ist); Fonts/Bilder/Manifest nur cache-first (ändern sich nur mit Version).
    const swr = /\.(css|js)$/i.test(u.pathname);
    e.respondWith((async () => {
      const hit = await fromCache(r);
      if (hit) {
        if (swr) { const upd = fetch(r, { cache: 'no-cache' }).then(res => put(r, res)).catch(() => {});
          try { e.waitUntil(upd); } catch (err) {} }
        return hit;
      }
      try { const res = await fetch(r, { cache: 'no-cache' }); put(r, res); return res; }
      catch (err) { return new Response('Offline', { status: 503 }); }
    })());
    return;
  }
  // Rest (z. B. JSON-Kacheln): network-first wie bisher, in den Runtime-Cache (überlebt Versionswechsel,
  // wird beim Lesen aber erst nach CACHE geprüft). Große Vendor-Dateien werden nie gecacht.
  e.respondWith(fetch(r, { cache: 'no-cache' }).then(res => { if (!big) put(r, res, RUNTIME); return res; })
    .catch(async () => (await fromCache(r, { ignoreSearch: true })) || new Response('Offline', { status: 503 })));
});
