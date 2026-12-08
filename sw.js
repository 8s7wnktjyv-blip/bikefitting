// FYF Offline-Speicher. Immer zuerst das Netz, am Browser-Zwischenspeicher vorbei (damit Updates sofort ankommen), ohne Netz die letzte gespeicherte Version.
// Nur Dateien dieser Seite – Anfragen an Supabase und andere Server werden nie zwischengespeichert.
const CACHE = 'fyf-app-v1-p233';
const CORE = ['./', './index.html', './termin.html', './manifest.webmanifest', './rad.html', './pass.webmanifest', './finder.html', './pass-en.js', './fyf-basis.css', './fyf-design.css', './design-neu.css', './fit-test.css', './fit-test.js', './ftms.js', './pass-theme.css', './pass-neu.css', './logo-tag.svg', './icon-192.png', './icon-512.png', './apple-touch-icon.png', './vendor/html2canvas-1.4.1.min.js', './vendor/quagga2.min.js', './fonts/figtree.woff', './fonts/archivo.woff', './fonts/plexmono-400.woff', './fonts/plexmono-500.woff', './vendor/qrcode-generator-1.4.4.js', './vendor/jsQR-1.4.0.js', './ride.js', './ride-city.js', './ride.css', './vendor/three.module.js', './geo-db.js', './pruefen.html', './polizei.html', './ig-embed.js', './pass-ui.js'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(CORE)).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  const r = e.request; const u = new URL(r.url);
  if (r.method !== 'GET' || u.origin !== location.origin) return;
  e.respondWith(fetch(r, { cache: 'no-cache' }).then(res => { if (res.ok && res.type === 'basic') { const cp = res.clone(); caches.open(CACHE).then(c => c.put(r, cp)); } return res; })
    .catch(() => caches.match(r, { ignoreSearch: true }).then(m => m || (r.mode === 'navigate' ? caches.match(/rad\.html|finder\.html/.test(u.pathname) ? './rad.html' : './index.html') : undefined)).then(m => m || new Response('Offline', { status: 503 }))));
});
