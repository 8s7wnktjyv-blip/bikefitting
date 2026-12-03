/* Bikey Fit-Test – standardisierter Fitting-Test vorher/nachher (v.1).
   Kein 3D, kein Video. Werte groß, fester Ablauf, Speichern, Vergleich.
   Echte Werte: nur mit verbundener Rolle (Chrome am PC, Web Bluetooth).
   iPhone/Safari: Demo-Modus (klar angesagt), kein Web Bluetooth. */
import { ftms, ftmsSupported, connectTrainer, connectStrap, setErg } from './ftms.js';
const F = window.__fitframe;
const FT_KEY = 'fyf:fittest:v1';
const FT_WARMUP = 60;          /* erste Minute = Aufwärmen, zählt nicht in die Auswertung */
const ft = {
  stage: 'setup', running: false, paused: false, startAt: 0, elapsed: 0, lastSample: 0,
  samples: [], list: [], message: '',
  custId: '', sessionId: '', kind: 'vor', minutes: 5, erg: true, targetWatt: 200, targetCadence: 85,
  comfort: 0, pain: '', compareA: '', compareB: '', ticker: null,
  tirePressure: '', wahooClosed: false, powerSource: 'rollr', hardware: ''
};
const ftNum = v => v == null || !Number.isFinite(Number(v)) ? null : Number(v);
const ftFmt = v => v == null || !Number.isFinite(Number(v)) ? '–' : String(Math.round(Number(v)));
const ftEsc = v => String(v == null ? '' : v).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const ftPct = v => v == null || !Number.isFinite(Number(v)) ? '–' : `${v > 0 ? '+' : v < 0 ? '−' : ''}${Math.abs(v).toFixed(1).replace('.', ',')} %`;
const ftDate = iso => { try { return new Date(iso).toLocaleDateString('de-DE', { day: '2-digit', month: '2-digit', year: '2-digit' }); } catch (e) { return String(iso || ''); } };
const ftIsIOS = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

function ftLoad() {
  try { const raw = JSON.parse(localStorage.getItem(FT_KEY) || 'null'); if (raw && Array.isArray(raw.tests)) ft.list = raw.tests; } catch (e) { ft.list = []; }
}
function ftStore() {
  try { localStorage.setItem(FT_KEY, JSON.stringify({ version: 1, updated: new Date().toISOString(), tests: ft.list })); return true; }
  catch (e) { ft.message = 'Speicher voll – Test nicht gesichert.'; return false; }
}
function ftCustomers() { const S = F.S(); return Array.isArray(S.customers) ? S.customers : []; }
function ftSessions(cid) { const S = F.S(); return (Array.isArray(S.sessions) ? S.sessions : []).filter(s => !cid || s.customerId === cid); }
function ftSelectedCustomer() { return ftCustomers().find(c => c.id === ft.custId) || null; }

/* ---------- Messwerte ---------- */
function ftLive() {
  const R = F.ride, kr = R && R.state ? R.state : {};
  if (ft.demo) {
    const t = ft.elapsed;
    return { w: Math.round(148 + Math.sin(t / 9) * 18 + Math.sin(t / 2.7) * 5), c: Math.round(84 + Math.sin(t / 11) * 6), hr: Math.round(132 + Math.sin(t / 7) * 8) };
  }
  if (ftms.state.on) return { w: ftms.state.power, c: ftms.state.cadence, hr: ftms.state.hr };
  return { w: ftNum(kr.power), c: ftNum(kr.cad), hr: ftNum(kr.hr) };
}
function ftDemoMode() { return !ftms.state.on; }

function ftTick() {
  if (!ft.running) return;
  const now = Date.now(), sec = Math.floor((now - ft.startAt) / 1000 + (ft.pausedAt || 0));
  ft.elapsed = sec;
  while (ft.samples.length < sec) { const m = ftLive(); ft.samples.push({ t: ft.samples.length + 1, w: m.w, c: m.c, hr: m.hr }); }
  ftPaint();
  if (sec >= (ft.minutes || 5) * 60) ftFinish();
}
function ftStart() {
  if (!ft.custId) { ft.message = 'Bitte zuerst einen Kunden wählen.'; ftRerender(); return; }
  /* Reifendruck und geschlossene Wahoo-App zählen nur mit verbundener Rolle.
     Im Demo-Modus ohne Trainer wären es Hürden ohne Messwert dahinter. */
  if (ftms.state.on) {
    if (!/^\d+([.,]\d+)?$/.test(String(ft.tirePressure || '').replace(',', '.'))) { ft.message = 'Bitte den Reifendruck eintragen – bei Fahrt 1 und 2 gleich.'; ftRerender(); return; }
    if (!ft.wahooClosed) { ft.message = 'Bitte die Wahoo-App schließen – sonst ist die Rolle belegt.'; ftRerender(); return; }
  }
  ft.samples = []; ft.elapsed = 0; ft.pausedAt = 0; ft.startAt = Date.now();
  ft.running = true; ft.paused = false; ft.stage = 'live'; ft.message = '';
  ft.demo = ftDemoMode();
  /* Gleiches Profil: ERG-Zielwatt aus Fahrt 1 an die Rolle schreiben (nur mit Verbindung). */
  if (ftms.state.on && ft.erg) setErg(Number(ft.targetWatt) || 200).then(ok => { if (!ok) { ft.message = ftms.error || 'ERG-Zielwatt nicht gesetzt.'; ftRerender(); } });
  if (ft.ticker) clearInterval(ft.ticker);
  ft.ticker = setInterval(ftTick, 250);
  ftRerender();
}
function ftPause() {
  if (!ft.running) return;
  if (!ft.paused) { ft.pausedAt = (Date.now() - ft.startAt) / 1000; ft.paused = true; }
  else { ft.startAt = Date.now() - ft.pausedAt * 1000; ft.paused = false; }
  ftRerender();
}
function ftAbort() {
  ft.running = false; ft.paused = false; if (ft.ticker) { clearInterval(ft.ticker); ft.ticker = null; }
  ft.stage = 'setup'; ft.samples = []; ft.elapsed = 0; ft.message = 'Abgebrochen – nichts gespeichert.';
  ftRerender();
}
function ftFinish() {
  if (!ft.running) return;
  ft.running = false; ft.paused = false;
  if (ft.ticker) { clearInterval(ft.ticker); ft.ticker = null; }
  ft.stage = 'save';
  ft.ergSaved = ft.erg; ft.wattSaved = ft.targetWatt; ft.cadSaved = ft.targetCadence;
  ftRerender();
}
function ftRerender() { try { F.go('fitTest', { noPush: true }); } catch (e) { try { F.VIEWS.fitTest(); } catch (x) {} } }

/* ---------- Auswertung (ohne erste Minute) ---------- */
function ftUsable(test) {
  const all = (test.samples || []).filter(s => s && s.w != null);
  const warm = all.filter(s => s.t > FT_WARMUP);
  if (warm.length) return warm;
  return all.slice(-Math.min(30, all.length));
}
function ftStats(test) {
  const ss = ftUsable(test);
  const avg = key => { const v = ss.map(s => s[key]).filter(x => x != null && Number.isFinite(Number(x))).map(Number); return v.length ? v.reduce((a, b) => a + b, 0) / v.length : null; };
  const avgW = avg('w'), avgC = avg('c'), avgHr = avg('hr');
  const ws = ss.map(s => s.w).filter(x => x != null).map(Number);
  let cv = null;
  if (ws.length > 1 && avgW) { const sd = Math.sqrt(ws.reduce((a, x) => a + (x - avgW) * (x - avgW), 0) / ws.length); cv = sd / avgW * 100; }
  return { avgW, avgC, avgHr, wp: avgW != null && avgHr ? avgW / avgHr : null, cv, seconds: ss.length, warmSkipped: ss.length && ss[0].t > FT_WARMUP };
}
const ftDiff = (a, b) => a == null || !Number.isFinite(Number(a)) || Number(a) === 0 || b == null || !Number.isFinite(Number(b)) ? null : (Number(b) - Number(a)) / Number(a) * 100;
function ftLabel(t) {
  const c = ftCustomers().find(x => x.id === t.customerId);
  return `${t.kind === 'nach' ? 'nach Fitting' : 'vor Fitting'} · ${c ? c.name : (t.customerName || 'Kunde')} · ${ftDate(t.date)}`;
}

/* ---------- Speichern ---------- */
function ftSaveTest() {
  if (!ft.custId) { ft.message = 'Bitte einen Kunden wählen.'; ftRerender(); return; }
  if (!ft.samples.length) { ft.message = 'Keine Messwerte – bitte den Test starten.'; ftRerender(); return; }
  const c = ftSelectedCustomer();
  const test = {
    id: 'ft' + Date.now().toString(36),
    customerId: ft.custId, customerName: c ? c.name : '',
    sessionId: ft.sessionId || '',            /* nur Verweis, kein Schreiben in Sitzungsdaten */
    date: new Date().toISOString().slice(0, 10),
    kind: ft.kind, minutes: ft.minutes, durationSec: ft.samples.length,
    erg: !!ft.erg, targetWatt: ft.erg ? Number(ft.targetWatt) || null : null,
    targetCadence: ft.erg ? null : Number(ft.targetCadence) || null,
    samples: ft.samples.map(s => ({ t: s.t, w: s.w, c: s.c, hr: s.hr })),
    comfort: Number(ft.comfort) || null, pain: String(ft.pain || '').slice(0, 300),
    tirePressure: String(ft.tirePressure || ''), powerSource: ft.powerSource, wahooClosed: !!ft.wahooClosed
  };
  ft.list.push(test);
  if (!ftStore()) { ft.list.pop(); ftRerender(); return; }
  ft.stage = 'list'; ft.message = 'Gespeichert. Nächster Schritt: Vergleich.'; ft.compareB = ft.compareB || test.id;
  ft.samples = []; ft.elapsed = 0;
  ftRerender();
}

/* ---------- Export ---------- */
function ftDownload(name, type, text) {
  try {
    const blob = new Blob([text], { type }), url = URL.createObjectURL(blob), a = document.createElement('a');
    a.href = url; a.download = name; document.body.appendChild(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 4000);
    ft.message = name + ' erstellt.';
  } catch (e) { ft.message = 'Export nicht möglich.'; }
  ftRerender();
}
function ftExportJson() {
  const payload = { format: 'Bikey-FitTest', version: 1, at: new Date().toISOString(), tests: ft.list };
  ftDownload('Bikey-FitTest-' + new Date().toISOString().slice(0, 10) + '.json', 'application/json', JSON.stringify(payload, null, 1));
}
function ftExportCsv() {
  const rows = [['Kunde', 'Datum', 'Art', 'Minuten', 'Sitzung', 'ERG', 'Ziel-Watt', 'Ziel-Tritt', 'Sekunden', 'ØWatt', 'ØPuls', 'W/Puls', 'ØTritt', 'Schwankung %', 'Komfort', 'Schmerzen']];
  ft.list.forEach(t => {
    const s = ftStats(t), c = ftCustomers().find(x => x.id === t.customerId);
    rows.push([c ? c.name : (t.customerName || ''), t.date, t.kind, t.minutes, t.sessionId || '', t.erg ? 'ja' : 'nein',
      t.targetWatt == null ? '' : t.targetWatt, t.targetCadence == null ? '' : t.targetCadence, t.samples.length,
      s.avgW == null ? '' : Math.round(s.avgW), s.avgHr == null ? '' : Math.round(s.avgHr), s.wp == null ? '' : s.wp.toFixed(2),
      s.avgC == null ? '' : Math.round(s.avgC), s.cv == null ? '' : s.cv.toFixed(1), t.comfort || '', t.pain || '']);
  });
  const csv = rows.map(r => r.map(v => '"' + String(v).replace(/"/g, '""') + '"').join(';')).join('\n');
  ftDownload('Bikey-FitTest-' + new Date().toISOString().slice(0, 10) + '.csv', 'text/csv;charset=utf-8', '\ufeff' + csv);
}

/* ---------- Ansichten ---------- */
function ftSetupHtml() {
  const custs = ftCustomers(), sessions = ftSessions(ft.custId);
  return `<div class="ft-panel">
    <div class="ft-head"><div><span class="eyebrow">Fitting-Test</span><h1>Messung vorher / nachher</h1></div><button class="btn sm" data-ft-act="goList">Gespeicherte Tests</button></div>
    ${ft.message ? `<div class="notice info">${ftEsc(ft.message)}</div>` : ''}
    <div class="ft-grid">
      <div class="field"><label for="ft-cust">Kunde</label><select class="input" id="ft-cust" data-ft-change>${'<option value="">– wählen –</option>'}${custs.map(c => `<option value="${ftEsc(c.id)}" ${c.id === ft.custId ? 'selected' : ''}>${ftEsc(c.name)}</option>`).join('')}</select></div>
      <div class="field"><label for="ft-kind">Zeitpunkt</label><select class="input" id="ft-kind" data-ft-change><option value="vor" ${ft.kind === 'vor' ? 'selected' : ''}>vor Fitting</option><option value="nach" ${ft.kind === 'nach' ? 'selected' : ''}>nach Fitting</option></select></div>
      <div class="field"><label for="ft-session">Fitting-Sitzung (Verweis)</label><select class="input" id="ft-session" data-ft-change><option value="">ohne Verweis</option>${sessions.map(s => `<option value="${ftEsc(s.id)}" ${s.id === ft.sessionId ? 'selected' : ''}>${ftEsc([s.date, s.type || 'Fitting'].filter(Boolean).join(' · '))}</option>`).join('')}</select></div>
      <div class="field"><label for="ft-minutes">Dauer (Minuten)</label><select class="input" id="ft-minutes" data-ft-change>${[5, 6, 7, 8, 9, 10].map(n => `<option value="${n}" ${n === Number(ft.minutes) ? 'selected' : ''}>${n} min</option>`).join('')}</select></div>
      <div class="field"><label for="ft-erg">Vorgabe</label><select class="input" id="ft-erg" data-ft-change><option value="erg" ${ft.erg ? 'selected' : ''}>ERG – gleiche Zielwatt</option><option value="cad" ${!ft.erg ? 'selected' : ''}>ohne ERG – Ziel-Trittfrequenz</option></select></div>
      <div class="field"><label for="ft-target">${ft.erg ? 'Ziel-Watt' : 'Ziel-Trittfrequenz'}</label>${ft.erg
        ? `<select class="input" id="ft-target" data-ft-change>${[120, 140, 160, 180, 200, 225, 250, 275, 300].map(n => `<option value="${n}" ${n === Number(ft.targetWatt) ? 'selected' : ''}>${n} W</option>`).join('')}</select>`
        : `<select class="input" id="ft-target" data-ft-change>${[70, 75, 80, 85, 90, 95, 100].map(n => `<option value="${n}" ${n === Number(ft.targetCadence) ? 'selected' : ''}>${n} U/min</option>`).join('')}</select>`}</div>
    </div>
    <p class="muted small">Fahrt 2 übernimmt die Vorgabe von Fahrt 1: ${ft.erg ? 'gleiche Zielwatt über ERG' : 'gleiche Ziel-Trittfrequenz ohne ERG'}. Die Vorgabe wird mitgespeichert.</p>
    <div class="ft-check">
      <h3>Vor der Fahrt</h3>
      <div class="ft-grid">
        <div class="field"><label for="ft-tire">Reifendruck (bar)</label><input class="input" id="ft-tire" data-ft-change inputmode="decimal" value="${ftEsc(ft.tirePressure)}" placeholder="z. B. 4,5"></div>
        <div class="field"><label for="ft-src">Powermeter-Quelle</label><select class="input" id="ft-src" data-ft-change><option value="rollr" ${ft.powerSource === 'rollr' ? 'selected' : ''}>ROLLR onboard</option><option value="kunde" ${ft.powerSource === 'kunde' ? 'selected' : ''}>Kunden-Powermeter</option></select></div>
      </div>
      <label class="row ft-check"><input type="checkbox" id="ft-wahoo" data-ft-change ${ft.wahooClosed ? 'checked' : ''}><span>Wahoo-App ist geschlossen (Rolle frei)<br><span class="faint13">Powermeter-Quelle bei Fahrt 1 und 2 gleich · ROLLR reicht das ANT+-Powermeter durch</span></span></label>
      <div class="ft-actions ft-mt8">
        <button class="btn sm" data-ft-act="ftms">${ftms.state.on ? 'Rolle verbunden' : 'ROLLR verbinden'}</button>
        <button class="btn sm ghost" data-ft-act="strap">${ftms.hrChar ? 'Pulsgurt verbunden' : 'Pulsgurt koppeln'}</button>
      </div>
      <p class="faint13 ft-mt6">${ftmsSupported() ? 'Web Bluetooth: Chrome am PC der Fitting-Station. Kein eigener Powermeter-Code – gelesen wird immer der ROLLR.' : 'Dieses Gerät kann kein Web Bluetooth (iPhone/Safari) – nur Demo-Modus.'}</p>
    </div>
    <div class="ft-trainer">
      <h3>Werte</h3>
      ${ftIsIOS ? `<p class="notice warn">${'iPhone/iPad: Safari kann kein Web Bluetooth – hier läuft der Demo-Modus mit erfundenen Werten. Echte Werte nur in Chrome am PC der Fitting-Station.'}</p>` : `<p class="muted small">Rolle verbinden (FTMS). Ohne Rolle läuft der Demo-Modus mit erfundenen Werten – jederzeit testbar.</p>`}
      <div class="ft-panel-slot">${ftTrainerPanel()}</div>
    </div>
    <div class="ft-actions"><button class="btn primary" data-ft-act="start">Test starten</button><button class="btn" data-ft-act="goList">Gespeicherte Tests</button></div>
  </div>`;
}
function ftTrainerPanel() {
  try {
    if (!F.ride || typeof F.ride.panel !== 'function') return '';
    const s = F.S().sessions.find(x => x.id === ft.sessionId) || null;
    if (!s) return '<p class="muted small">Für das Trainer-Panel zuerst eine Fitting-Sitzung als Verweis wählen (oder Demo nutzen).</p>';
    return F.ride.panel(s);
  } catch (e) { return '<p class="muted small">Trainer-Panel nicht verfügbar – Demo-Modus nutzen.</p>'; }
}

function ftLiveHtml() {
  const m = ftLive(), left = Math.max(0, (ft.minutes || 5) * 60 - ft.elapsed), pct = Math.max(0, Math.min(100, ft.elapsed / ((ft.minutes || 5) * 60) * 100));
  return `<div class="ft-panel ft-live${ft.paused ? ' paused' : ''}" data-ft-live>
    <div class="ft-live-head"><div><span class="eyebrow">${ftEsc(ft.kind === 'nach' ? 'nach Fitting' : 'vor Fitting')} · ${ftEsc(ftDemoMode() ? 'DEMO' : 'LIVE')}</span><h1>${ftEsc((ftSelectedCustomer() || {}).name || 'Kunde')}</h1></div><span class="ft-time" id="ft-time">${Math.floor(left / 60)}:${String(Math.floor(left % 60)).padStart(2, '0')}</span></div>
    <div class="ft-values">
      <div class="ft-v"><span>WATT</span><b id="ft-watt">${ftFmt(m.w)}</b></div>
      <div class="ft-v"><span>TRITT</span><b id="ft-tritt">${ftFmt(m.c)}</b></div>
      <div class="ft-v"><span>PULS</span><b id="ft-puls">${ftFmt(m.hr)}</b></div>
      <div class="ft-v"><span>RESTZEIT</span><b id="ft-left">${Math.floor(left / 60)}:${String(Math.floor(left % 60)).padStart(2, '0')}</b></div>
    </div>
    <div class="ft-bar"><i id="ft-bar" style="width:${pct}%"></i></div>
    <div class="ft-strip" aria-hidden="true"><i></i></div>
    <p class="muted small">${ftDemoMode() ? 'Demo-Werte (simuliert) – kein Trainer nötig.' : 'Echte Werte von der Rolle.'} Die erste Minute ist Aufwärmen und zählt nicht in die Auswertung.</p>
    <div class="ft-actions"><button class="btn" data-ft-act="pause">${ft.paused ? 'Weiter' : 'Pause'}</button><button class="btn ghost" data-ft-act="abort">Abbrechen</button></div>
  </div>`;
}
function ftPaint() {
  const m = ftLive(), left = Math.max(0, (ft.minutes || 5) * 60 - ft.elapsed), pct = Math.max(0, Math.min(100, ft.elapsed / ((ft.minutes || 5) * 60) * 100));
  const set = (id, v) => { const el = document.getElementById(id); if (el) el.textContent = v; };
  set('ft-watt', ftFmt(m.w)); set('ft-tritt', ftFmt(m.c)); set('ft-puls', ftFmt(m.hr));
  set('ft-left', `${Math.floor(left / 60)}:${String(Math.floor(left % 60)).padStart(2, '0')}`);
  set('ft-time', `${Math.floor(left / 60)}:${String(Math.floor(left % 60)).padStart(2, '0')}`);
  const bar = document.getElementById('ft-bar'); if (bar) bar.style.width = pct + '%';
}

function ftSaveHtml() {
  const custs = ftCustomers();
  return `<div class="ft-panel">
    <div class="ft-head"><div><span class="eyebrow">Test beendet</span><h1>${ftEsc((ftSelectedCustomer() || {}).name || 'Kunde')} sichern</h1></div></div>
    ${ft.message ? `<div class="notice info">${ftEsc(ft.message)}</div>` : ''}
    <div class="ft-grid">
      <div class="field"><label for="ft-cust2">Kunde</label><select class="input" id="ft-cust2" data-ft-change>${'<option value="">– wählen –</option>'}${custs.map(c => `<option value="${ftEsc(c.id)}" ${c.id === ft.custId ? 'selected' : ''}>${ftEsc(c.name)}</option>`).join('')}</select></div>
      <div class="field"><label for="ft-kind2">Zeitpunkt</label><select class="input" id="ft-kind2" data-ft-change><option value="vor" ${ft.kind === 'vor' ? 'selected' : ''}>vor Fitting</option><option value="nach" ${ft.kind === 'nach' ? 'selected' : ''}>nach Fitting</option></select></div>
      <div class="field"><label for="ft-comfort">Komfort (1–5)</label><select class="input" id="ft-comfort" data-ft-change>${[1, 2, 3, 4, 5].map(n => `<option value="${n}" ${n === Number(ft.comfort) ? 'selected' : ''}>${n} – ${['sehr schlecht', 'schlecht', 'okay', 'gut', 'sehr gut'][n - 1]}</option>`).join('')}</select></div>
      <div class="field"><label for="ft-pain">Schmerzen wo?</label><input class="input" id="ft-pain" data-ft-change value="${ftEsc(ft.pain)}" placeholder="z. B. linkes Knie vorn, Nacken, Hände"></div>
    </div>
    <p class="muted small">${ftEsc([ft.minutes ? ft.minutes + ' min' : '', ft.erg ? `ERG ${ft.targetWatt} W` : `Tritt ${ft.targetCadence} U/min`, ft.sessionId ? 'Sitzungs-Verweis gespeichert' : 'ohne Sitzungs-Verweis'].filter(Boolean).join(' · '))} · ${ft.samples.length} Sekundenwerte</p>
    <div class="ft-actions"><button class="btn primary" data-ft-act="save">Test speichern</button><button class="btn ghost" data-ft-act="setup">Verwerfen</button></div>
  </div>`;
}

function ftListHtml() {
  const tests = ft.list.slice().reverse();
  return `<div class="ft-panel">
    <div class="ft-head"><div><span class="eyebrow">Gespeicherte Tests</span><h1>Messungen</h1></div><button class="btn sm primary" data-ft-act="setup">Neuer Test</button></div>
    ${ft.message ? `<div class="notice info">${ftEsc(ft.message)}</div>` : ''}
    <div class="ft-actions"><button class="btn" data-ft-act="compare">Zwei Fahrten vergleichen</button><button class="btn" data-ft-act="exportJson">Als JSON sichern</button><button class="btn" data-ft-act="exportCsv">Als CSV sichern</button></div>
    ${tests.length ? `<table class="ft-table"><thead><tr><th>Kunde</th><th>Datum</th><th>Art</th><th>Profil</th><th>Ø Watt</th><th>Ø Puls</th><th>W/Puls</th><th>Ø Tritt</th><th>Schwankung</th><th>Komfort</th></tr></thead><tbody>
      ${tests.map(t => { const s = ftStats(t), c = ftCustomers().find(x => x.id === t.customerId); return `<tr><td>${ftEsc(c ? c.name : (t.customerName || '–'))}</td><td>${ftEsc(ftDate(t.date))}</td><td>${t.kind === 'nach' ? 'nach' : 'vor'}</td><td>${ftEsc(t.erg ? `ERG ${t.targetWatt} W` : `Tritt ${t.targetCadence} U/min`)}</td><td>${ftFmt(s.avgW)}</td><td>${ftFmt(s.avgHr)}</td><td>${s.wp == null ? '–' : s.wp.toFixed(2).replace('.', ',')}</td><td>${ftFmt(s.avgC)}</td><td>${s.cv == null ? '–' : s.cv.toFixed(1).replace('.', ',') + ' %'}</td><td>${t.comfort || '–'}${t.pain ? ' · ' + ftEsc(t.pain) : ''}</td></tr>`; }).join('')}
      </tbody></table><p class="muted small">Auswertung immer ohne die erste Minute (Aufwärmen).</p>` : `<div class="empty">Noch kein Test gespeichert.</div>`}
  </div>`;
}

function ftCompareHtml() {
  const opts = sel => ft.list.map(t => `<option value="${ftEsc(t.id)}" ${t.id === sel ? 'selected' : ''}>${ftEsc(ftLabel(t))}</option>`).join('');
  const a = ft.list.find(t => t.id === ft.compareA), b = ft.list.find(t => t.id === ft.compareB);
  const sa = a ? ftStats(a) : null, sb = b ? ftStats(b) : null;
  const row = (label, va, vb, d, fmt) => `<tr><th>${label}</th><td>${va}</td><td>${vb}</td><td class="${d == null ? '' : d > 0 ? 'up' : 'down'}">${ftPct(d)}</td></tr>`;
  return `<div class="ft-panel">
    <div class="ft-head"><div><span class="eyebrow">Vergleich</span><h1>Vorher / Nachher</h1></div><div class="ft-actions"><button class="btn sm" data-ft-act="goList">Liste</button><button class="btn sm primary" data-ft-act="setup">Neuer Test</button></div></div>
    ${ft.message ? `<div class="notice info">${ftEsc(ft.message)}</div>` : ''}
    <div class="ft-grid two">
      <div class="field"><label for="ft-ca">Fahrt 1 (vor Fitting)</label><select class="input" id="ft-ca" data-ft-change><option value="">– wählen –</option>${opts(ft.compareA)}</select></div>
      <div class="field"><label for="ft-cb">Fahrt 2 (nach Fitting)</label><select class="input" id="ft-cb" data-ft-change><option value="">– wählen –</option>${opts(ft.compareB)}</select></div>
    </div>
    ${a && b && sa && sb ? `<table class="ft-table ft-compare"><thead><tr><th>Wert</th><th>Fahrt 1</th><th>Fahrt 2</th><th>Differenz</th></tr></thead><tbody>
      ${row('Ø Watt', ftFmt(sa.avgW), ftFmt(sb.avgW), ftDiff(sa.avgW, sb.avgW))}
      ${row('Ø Puls', ftFmt(sa.avgHr), ftFmt(sb.avgHr), ftDiff(sa.avgHr, sb.avgHr))}
      ${row('Watt pro Puls', sa.wp == null ? '–' : sa.wp.toFixed(2).replace('.', ','), sb.wp == null ? '–' : sb.wp.toFixed(2).replace('.', ','), ftDiff(sa.wp, sb.wp))}
      ${row('Ø Tritt', ftFmt(sa.avgC), ftFmt(sb.avgC), ftDiff(sa.avgC, sb.avgC))}
      ${row('Schwankung', sa.cv == null ? '–' : sa.cv.toFixed(1).replace('.', ',') + ' %', sb.cv == null ? '–' : sb.cv.toFixed(1).replace('.', ',') + ' %', ftDiff(sa.cv, sb.cv))}
      ${row('Komfort (1–5)', a.comfort || '–', b.comfort || '–', ftDiff(a.comfort, b.comfort))}
      </tbody></table>
      <div class="ft-note"><span class="eyebrow">Schmerzen</span><p>${ftEsc(a.kind === 'nach' ? 'nach' : 'vor')}: ${ftEsc(a.pain || 'keine Angabe')}<br>${ftEsc(b.kind === 'nach' ? 'nach' : 'vor')}: ${ftEsc(b.pain || 'keine Angabe')}</p></div>
      <p class="muted small">Auswertung ohne die erste Minute (Aufwärmen). Profil: Fahrt 2 übernimmt die Vorgabe von Fahrt 1.</p>` : `<div class="empty">Zwei gespeicherte Fahrten wählen.</div>`}
    <p class="notice warn ft-mt12">${'Hinweis: Die Tagesform beeinflusst den Puls. Die Werte sind eine Orientierung, keine Messung der Leistungsfähigkeit.'}</p>
    <p class="muted small">Powermeter-Quelle: ${ftEsc(a.powerSource === 'kunde' ? 'Kunden-Powermeter' : 'ROLLR onboard')} · Reifendruck: ${ftEsc(a.tirePressure || '–')} bar${a.powerSource !== b.powerSource ? ' · <b>Quelle unterschiedlich – Vergleich nur mit Vorsicht.</b>' : ''}</p>
  </div>`;
}

function ftView() {
  ftLoad();
  if (ft.stage === 'live') return ftLiveHtml();
  if (ft.stage === 'save') return ftSaveHtml();
  if (ft.stage === 'list') return ftListHtml();
  if (ft.stage === 'compare') return ftCompareHtml();
  return ftSetupHtml();
}

/* ---------- Bedienung ---------- */
function ftOnClick(event) {
  const el = event.target.closest('[data-ft-act]');
  if (!el) return;
  const act = el.dataset.ftAct;
  if (act === 'start') ftStart();
  else if (act === 'pause') ftPause();
  else if (act === 'abort') ftAbort();
  else if (act === 'save') ftSaveTest();
  else if (act === 'setup') { ft.stage = 'setup'; ft.message = ''; ftRerender(); }
  else if (act === 'goList') { ft.stage = 'list'; ft.message = ''; ftRerender(); }
  else if (act === 'compare') { ft.stage = 'compare'; ft.message = ''; ftAutoCompare(); ftRerender(); }
  else if (act === 'exportJson') ftExportJson();
  else if (act === 'exportCsv') ftExportCsv();
  else if (act === 'ftms') { connectTrainer().then(ok => { ft.message = ok ? 'Rolle verbunden – Werte kommen live.' : (ftms.error || 'Nicht verbunden.'); ftRerender(); }); }
  else if (act === 'strap') { connectStrap().then(ok => { ft.message = ok ? 'Pulsgurt verbunden.' : (ftms.error || 'Nicht verbunden.'); ftRerender(); }); }
}
function ftAutoCompare() {
  if (ft.compareA && ft.compareB) return;
  const same = ft.list.slice().reverse();
  ft.compareB = ft.compareB || (same.find(t => t.kind === 'nach') || {}).id || '';
  const cust = (ft.list.find(t => t.id === ft.compareB) || {}).customerId;
  ft.compareA = ft.compareA || (same.find(t => t.kind === 'vor' && t.customerId === cust) || same.find(t => t.kind === 'vor') || {}).id || '';
}
function ftOnChange(event) {
  const el = event.target.closest('[data-ft-change]');
  if (!el) return;
  const id = el.id;
  if (id === 'ft-cust' || id === 'ft-cust2') { ft.custId = el.value; if (id === 'ft-cust') ft.sessionId = ''; }
  else if (id === 'ft-kind' || id === 'ft-kind2') ft.kind = el.value === 'nach' ? 'nach' : 'vor';
  else if (id === 'ft-session') ft.sessionId = el.value;
  else if (id === 'ft-minutes') ft.minutes = Math.max(1, Math.min(10, Number(el.value) || 5));
  else if (id === 'ft-erg') ft.erg = el.value === 'erg';
  else if (id === 'ft-target') { if (ft.erg) ft.targetWatt = Number(el.value) || 200; else ft.targetCadence = Number(el.value) || 85; }
  else if (id === 'ft-tire') { ft.tirePressure = el.value; return; }
  else if (id === 'ft-src') { ft.powerSource = el.value === 'kunde' ? 'kunde' : 'rollr'; ftRerender(); return; }
  else if (id === 'ft-wahoo') { ft.wahooClosed = !!el.checked; ftRerender(); return; }
  else if (id === 'ft-comfort') ft.comfort = Number(el.value) || 0;
  else if (id === 'ft-pain') { ft.pain = el.value; return; }
  else if (id === 'ft-ca') ft.compareA = el.value;
  else if (id === 'ft-cb') ft.compareB = el.value;
  else return;
  if (ft.stage !== 'live') ftRerender();
}

/* Verbindungsabbruch: Fahrt pausieren und Hinweis zeigen – nicht still weiterlaufen. */
ftms.onDrop = () => {
  if (ft.running && !ft.paused) { ft.pausedAt = (Date.now() - ft.startAt) / 1000; ft.paused = true; }
  ft.message = 'Verbindung abgebrochen – Fahrt pausiert. Bitte die Rolle neu verbinden, dann „Weiter".';
  ftRerender();
};
if (F && F.VIEWS) {
  F.VIEWS.fitTest = ftView;
  document.addEventListener('click', ftOnClick);
  document.addEventListener('change', ftOnChange);
  document.addEventListener('input', ftOnChange);
  ftLoad();
  /* Für die Tests: Rechenwege prüfbar machen (reine Funktionen, kein DOM). */
  try { window.__fitTest = { stats: ftStats, diff: ftDiff, list: () => ft.list, warmup: FT_WARMUP, usable: ftUsable }; } catch (e) {}
}
