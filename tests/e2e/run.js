// Browser-Test-Runner: startet je Worker einen eigenen Mock-Server (eigener Port),
// verteilt alle t*.js auf die Worker und führt sie aus (iPhone-Ansicht, keine echten Daten).
// - Jeder Test startet mit leerem Mock-Zustand (/__reset), Reihenfolge egal.
// - Per-Test-Timeout 120 s, damit ein Hänger nicht die ganze CI blockiert.
// - Ein fehlgeschlagener Test wird genau einmal wiederholt (Flaky-Schutz gegen
//   feste Wartezeiten auf langsamen CI-Runnern). Die Prüfung selbst bleibt gleich:
//   bestanden ist nur, wer einmal komplett mit „Fehler: keine“ durchläuft.
//   Beide Ausgaben werden gezeigt, Wiederholungen als „flaky“ gemeldet.
// - Auf GitHub Actions (GITHUB_ACTIONS=true) wird jeder endgültige Fehlschlag
//   zusätzlich als ::error::-Annotation ausgegeben, damit die Ursache auch ohne
//   Log-Zugriff sichtbar ist; flaky Tests bekommen eine ::warning::-Annotation.
// Aufruf: sh tests/e2e/run.sh   (FYF_WORKERS, FYF_PORT, FYF_ONLY=t171.js,t198.js)
const {spawn} = require('child_process');
const fs = require('fs');
const path = require('path');

const DIR = __dirname;
const BASE_PORT = Number(process.env.FYF_PORT || 8765);
const WORKERS = Math.max(1, Math.min(8, Number(process.env.FYF_WORKERS || (process.env.GITHUB_ACTIONS ? 3 : 1))));
const TIMEOUT_MS = 120000;
const only = (process.env.FYF_ONLY || '').split(',').map(s => s.trim()).filter(Boolean);
let tests = fs.readdirSync(DIR).filter(f => /^t.*\.js$/.test(f)).sort();
if (only.length) tests = tests.filter(t => only.includes(t));
if (!tests.length) { console.error('Keine Tests gefunden.'); process.exit(1); }

const gh = !!process.env.GITHUB_ACTIONS;
const esc = s => s.replace(/%/g, '%25').replace(/\r/g, '%0D').replace(/\n/g, '%0A');
function annotate(level, title, msg) {
  if (!gh) return;
  console.log(`::${level} title=${esc(title)}::${esc(msg.slice(0, 1800))}`);
}
const sleep = ms => new Promise(r => setTimeout(r, ms));

async function waitHealth(port, mock) {
  for (let i = 0; i < 75; i++) {
    if (mock.exitCode !== null) return false;
    try {
      const r = await fetch(`http://localhost:${port}/__health`);
      if (r.ok) return true;
    } catch (e) { /* noch nicht oben */ }
    await sleep(200);
  }
  return false;
}

function runOnce(test, port) {
  return new Promise(async resolve => {
    try { await fetch(`http://localhost:${port}/__reset`); } catch (e) { /* Test meldet es dann selbst */ }
    const t0 = Date.now();
    const child = spawn(process.execPath, [path.join(DIR, test)], {
      cwd: DIR,
      env: {...process.env, FYF_BASE: `http://localhost:${port}`},
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    let out = '';
    child.stdout.on('data', d => { out += d; });
    child.stderr.on('data', d => { out += d; });
    let timedOut = false;
    const timer = setTimeout(() => { timedOut = true; child.kill('SIGKILL'); }, TIMEOUT_MS);
    child.on('error', e => { clearTimeout(timer); resolve({ok: false, out: out + '\nStartfehler: ' + e.message, ms: Date.now() - t0}); });
    child.on('close', code => {
      clearTimeout(timer);
      if (timedOut) out += `\nTIMEOUT nach ${TIMEOUT_MS / 1000}s`;
      const ok = code === 0 && out.includes('Fehler: keine') && !/FEHLT|KEIN FENSTER|NICHT markiert/.test(out);
      resolve({ok, out, ms: Date.now() - t0});
    });
  });
}

(async () => {
  const mocks = [];
  for (let w = 0; w < WORKERS; w++) {
    const port = BASE_PORT + w;
    const mock = spawn(process.execPath, [path.join(DIR, 'mock.js')], {
      cwd: DIR,
      env: {...process.env, FYF_PORT: String(port)},
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    let log = '';
    mock.stdout.on('data', d => { log += d; });
    mock.stderr.on('data', d => { log += d; });
    mock._log = () => log;
    mocks.push({port, mock});
  }
  for (const {port, mock} of mocks) {
    if (!await waitHealth(port, mock)) {
      console.error(`✗ Mock-Server nicht erreichbar (http://localhost:${port}/__health) – Abbruch. Log:`);
      console.error(mock._log().split('\n').slice(-20).join('\n'));
      mocks.forEach(m => m.mock.kill());
      process.exit(1);
    }
  }
  console.log(`${tests.length} Tests, ${WORKERS} Worker (Ports ${BASE_PORT}–${BASE_PORT + WORKERS - 1})`);
  const queue = [...tests];
  const failed = [], flaky = [];
  let passed = 0;
  async function worker(port) {
    while (queue.length) {
      const test = queue.shift();
      let r = await runOnce(test, port);
      if (!r.ok) {
        console.log(`↻ ${test} fehlgeschlagen (${(r.ms / 1000).toFixed(1)}s), eine Wiederholung …`);
        console.log(r.out.trimEnd());
        const r2 = await runOnce(test, port);
        if (r2.ok) {
          flaky.push(test);
          passed++;
          console.log(`✓ ${test} (erst in Wiederholung, ${(r2.ms / 1000).toFixed(1)}s)`);
          annotate('warning', `Flaky: ${test}`, 'Erster Lauf fehlgeschlagen, Wiederholung grün. Erster Lauf:\n' + r.out);
          continue;
        }
        r = r2;
        failed.push(test);
        console.log(`✗ ${test} (${(r.ms / 1000).toFixed(1)}s)`);
        console.log(r.out.trimEnd());
        const key = r.out.split('\n').filter(l => /FEHLT|KEIN FENSTER|NICHT markiert|TIMEOUT|Error|error/.test(l)).join('\n');
        annotate('error', `Test fehlgeschlagen: ${test}`, (key ? key + '\n---\n' : '') + r.out);
      } else {
        passed++;
        console.log(`✓ ${test} (${(r.ms / 1000).toFixed(1)}s)`);
      }
    }
  }
  const t0 = Date.now();
  await Promise.all(mocks.map(m => worker(m.port)));
  mocks.forEach(m => m.mock.kill());
  console.log(`Ergebnis: ${passed}/${tests.length} bestanden in ${((Date.now() - t0) / 1000).toFixed(0)}s` +
    (flaky.length ? `, davon flaky (Wiederholung): ${flaky.join(' ')}` : ''));
  if (failed.length) console.log('FAILED:' + failed.map(t => ' ' + t).join(''));
  process.exit(failed.length ? 1 : 0);
})();
