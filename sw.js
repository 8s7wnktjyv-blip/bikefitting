// Bikey Offline-Speicher. Immer zuerst das Netz (damit Updates sofort ankommen), ohne Netz die letzte gespeicherte Version.
// Nur Dateien dieser Seite – Anfragen an Supabase und andere Server werden nie zwischengespeichert.
const CACHE = 'fyf-app-v1-p241';
const RUNTIME = 'fyf-runtime-v1';
// Kern: App-Hüllen, Stile, Schriften, Rechtsseiten. Schwere, selten gebrauchte Bibliotheken
// (3D, QR-Scan, PDF-Bild) werden erst beim ersten Online-Gebrauch in den Runtime-Cache gelegt.
const CORE = ['./index.html', './termin.html', './manifest.webmanifest', './rad.html', './pass.webmanifest', './finder.html', './fyf-basis.css', './fyf-design.css', './design-neu.css', './fit-test.css', './fit-test.js', './ftms.js', './pass-theme.css', './pass-neu.css', './logo-tag.svg', './icon-192.png', './apple-touch-icon.png', './fonts/figtree.woff', './fonts/archivo.woff', './fonts/plexmono-400.woff', './fonts/plexmono-500.woff', './vendor/qrcode-generator-1.4.4.js', './ride.js', './ride-city.js', './ride.css', './geo-db.js', './pruefen.html', './polizei.html', './ig-embed.js', './pass-ui.js', './datenschutz.html', './impressum.html', './portal.html', './status.html', './freigabe.html', './kauf.html'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => Promise.allSettled(CORE.map(u => c.add(u)))).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE && k !== RUNTIME).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  const r = e.request; const u = new URL(r.url);
  if (r.method !== 'GET' || u.origin !== location.origin) return;
  e.respondWith(fetch(r, { cache: 'no-cache' }).then(res => {
      // Große Modell-/Bibliotheksdateien nicht in den Cache legen (iOS räumt sonst alles weg).
      const big = /\/vendor\/(mediapipe|pdfjs)\//.test(u.pathname);
      if (res.ok && res.type === 'basic' && !big) { const cp = res.clone(); caches.open(RUNTIME).then(c => c.put(r, cp)).catch(() => {}); }
      return res;
    })
    .catch(async () => {
      const m = await caches.match(r, { ignoreSearch: true });
      if (m) return m;
      if (r.mode === 'navigate') {
        const shell = /rad\.html|finder\.html/.test(u.pathname) ? './rad.html' : './index.html';
        const s = await caches.match(shell);
        if (s) return s;
      }
      return new Response('Offline', { status: 503 });
    }));
});
