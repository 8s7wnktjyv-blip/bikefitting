const F = window.__fitframe;
const R = F && F.ride;
const rideState = { selectedId: null, demoOn: false, demoStarted: 0, demoElapsed: 0, demoDistance: 0, lastTick: 0, notice: '' };
const rideEscape = value => String(value == null ? '' : value).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const rideFmt = value => value == null || !Number.isFinite(Number(value)) ? '–' : String(Math.round(Number(value)));
const rideClock = seconds => `${Math.floor(seconds / 60)}:${String(Math.max(0, Math.floor(seconds % 60))).padStart(2, '0')}`;

function rideSessions() {
  return R && Array.isArray(R.sessions()) ? R.sessions() : [];
}
function selectedRideSession() {
  const sessions = rideSessions();
  if (!rideState.selectedId || !sessions.some(s => s.id === rideState.selectedId)) {
    const preferred = F.ui && sessions.find(s => s.id === F.ui.sess);
    rideState.selectedId = (preferred || sessions.find(s => s.status === 'in Arbeit') || sessions[0] || {}).id || null;
  }
  return rideState.selectedId ? R.session(rideState.selectedId) : null;
}
function rideMetrics() {
  const kr = R.state;
  if (rideState.demoOn) {
    const elapsed = Math.max(0, (Date.now() - rideState.demoStarted) / 1000 + rideState.demoElapsed);
    const cadence = Math.round(82 + Math.sin(elapsed / 9) * 7 + Math.sin(elapsed / 2.8) * 2);
    const power = Math.round(142 + Math.sin(elapsed / 11) * 22 + Math.sin(elapsed / 3.4) * 6);
    const speed = Math.max(18, 27 + Math.sin(elapsed / 13) * 3 + Math.sin(elapsed / 4) * 0.8);
    return { cadence, power, speed, elapsed, demo: true };
  }
  const cadence = kr.cad == null ? null : Number(kr.cad);
  const speed = kr.speed == null ? (cadence == null ? null : cadence * 0.32) : Number(kr.speed);
  return { cadence, power: kr.power, speed, elapsed: kr.prog ? kr.t : 0, demo: false };
}
function rideView() {
  const session = selectedRideSession();
  const metrics = rideMetrics();
  const sessions = rideSessions();
  return `<div class="ride-root">
    <header class="ride-head">
      <div class="ride-brand"><span class="ride-mark">FYF</span><span>RIDE / CITY SERIES</span></div>
      <div class="ride-headline"><div class="ride-eyebrow">COASTLINE TRAINING CLUB · 01</div><h1>Die Stadt gehört<br><i>dir.</i></h1><p>Indoor-Ride trifft sonnige Küstenmetropole. Steig ein, finde deinen Rhythmus und fahr los.</p></div>
      <div class="ride-scene" aria-label="Illustration einer Küstenfahrt bei Sonnenuntergang">
        <div class="ride-sun"></div><div class="ride-horizon"></div><div class="ride-sea"></div><div class="ride-road"></div>
        <div class="ride-skyline"><i></i><i></i><i></i><i></i><i></i></div><div class="ride-palm palm-a"><b></b></div><div class="ride-palm palm-b"><b></b></div>
        <div class="ride-rider"><i></i><b></b><em></em></div>
        <div class="ride-scene-label"><span>FYF CITY</span><b>PALM COAST · GOLDEN HOUR</b></div>
      </div>
      <div class="ride-toolbar">
        <div class="ride-session field"><label for="fyf-ride-session">Fitting-Sitzung für Messbericht</label><select class="input" id="fyf-ride-session" ${sessions.length ? '' : 'disabled'}>${sessions.length ? sessions.map(s => `<option value="${rideEscape(s.id)}" ${session && s.id === session.id ? 'selected' : ''}>${rideEscape([s.date, s.type || 'Fitting', s.status].filter(Boolean).join(' · '))}</option>`).join('') : '<option>Keine Sitzung vorhanden</option>'}</select></div>
        <div class="ride-mode"><span class="ride-dot ${R.state.on ? 'on' : rideState.demoOn ? 'demo' : ''}"></span><span>${R.state.on ? 'LIVE · ROLLE VERBUNDEN' : rideState.demoOn ? 'DEMO · LIVE-SIMULATION' : 'BEREIT ZUM START'}</span></div>
      </div>
    </header>
    <section class="ride-live" aria-label="Fahrwerte">
      <div class="ride-live-head"><div><span class="ride-eyebrow">LIVE TELEMETRIE</span><h2>Dein Ride</h2></div><span class="ride-live-note">${rideState.demoOn ? 'Simulation · keine Rolle erforderlich' : R.state.on ? 'FTMS · Werte der verbundenen Rolle' : 'Demo oder Bluetooth-Rolle auswählen'}</span></div>
      <div class="ride-stats">
        <div class="ride-stat"><span>GESCHWINDIGKEIT</span><b id="fyf-ride-speed">${metrics.speed == null ? '–' : Number(metrics.speed).toFixed(1).replace('.', ',')}</b><small>km/h</small></div>
        <div class="ride-stat"><span>LEISTUNG</span><b id="fyf-ride-power">${rideFmt(metrics.power)}</b><small>Watt</small></div>
        <div class="ride-stat"><span>TRITTFREQUENZ</span><b id="fyf-ride-cadence">${rideFmt(metrics.cadence)}</b><small>U/min</small></div>
        <div class="ride-stat"><span>FAHRZEIT</span><b id="fyf-ride-time">${rideClock(metrics.elapsed)}</b><small>min : sek</small></div>
      </div>
      <div class="ride-actions"><button class="ride-cta" type="button" data-ride-action="demo">${rideState.demoOn ? 'Demo beenden' : 'Demo-Ride starten'} <span>→</span></button><span class="ride-status" id="fyf-ride-notice">${rideEscape(rideState.notice || (session ? `Bericht wird an ${session.type || 'diese Sitzung'} angehängt.` : 'Ohne Sitzung kannst du die Demo trotzdem ausprobieren.'))}</span></div>
    </section>
    <section class="ride-bridge"><div><span class="ride-eyebrow">ERG TRAINING · FTMS</span><h2>Dein Trainer. Deine Watt.</h2><p>Die bestehende FYF-Rollensteuerung regelt die Last und speichert Messstufen direkt in den Live-Notizen des ausgewählten Fittings.</p></div></section>
    ${session ? `<section class="ride-trainer">${R.panel(session)}</section>` : '<section class="ride-trainer ride-empty"><b>Für eine Live-Messung zuerst ein Fitting anlegen.</b><span>Die Demo-Fahrt ist davon unabhängig. Live-ERG und Messbericht nutzen bewusst die bestehende Fitting-Sitzung.</span></section>'}
    <footer class="ride-foot"><span>FYF RIDE · FICTIONAL WORLDS, REAL WATTS</span><span>Keine Trainings- oder medizinische Diagnose.</span></footer>
  </div>`;
}

function renderRide() {
  if (F.ui && F.ui.route === 'fyfRide') F.go('fyfRide', { noPush: true });
}
function tickRide() {
  const root = document.querySelector('.ride-root');
  if (!root) return;
  const m = rideMetrics();
  const speed = document.getElementById('fyf-ride-speed');
  const power = document.getElementById('fyf-ride-power');
  const cadence = document.getElementById('fyf-ride-cadence');
  const timer = document.getElementById('fyf-ride-time');
  const note = document.getElementById('fyf-ride-notice');
  if (speed) speed.textContent = m.speed == null ? '–' : Number(m.speed).toFixed(1).replace('.', ',');
  if (power) power.textContent = rideFmt(m.power);
  if (cadence) cadence.textContent = rideFmt(m.cadence);
  if (timer) timer.textContent = rideClock(m.elapsed);
  if (note && rideState.notice) note.textContent = rideState.notice;
  const mode = root.querySelector('.ride-mode');
  if (mode) {
    mode.innerHTML = `<span class="ride-dot ${R.state.on ? 'on' : rideState.demoOn ? 'demo' : ''}"></span><span>${R.state.on ? 'LIVE · ROLLE VERBUNDEN' : rideState.demoOn ? 'DEMO · LIVE-SIMULATION' : 'BEREIT ZUM START'}</span>`;
  }
}
function handleRideClick(event) {
  const button = event.target.closest('[data-ride-action="demo"]');
  if (!button || !document.querySelector('.ride-root')) return;
  if (R.state.on && !rideState.demoOn) {
    rideState.notice = 'Demo nicht gestartet: erst die verbundene Rolle trennen.';
    tickRide();
    return;
  }
  if (rideState.demoOn) {
    rideState.demoElapsed += Math.max(0, (Date.now() - rideState.demoStarted) / 1000);
    rideState.demoOn = false;
    rideState.notice = 'Demo-Ride pausiert. Deine Fahrt bleibt auf dieser Seite.';
  } else {
    rideState.demoStarted = Date.now();
    rideState.demoOn = true;
    rideState.notice = 'Demo aktiv. Für echte Werte verbinde unten deine FTMS-Rolle.';
  }
  renderRide();
}
function handleRideChange(event) {
  if (event.target.id !== 'fyf-ride-session') return;
  rideState.selectedId = event.target.value || null;
  rideState.notice = '';
  renderRide();
}

if (F && R && F.VIEWS) {
  F.VIEWS.fyfRide = rideView;
  document.addEventListener('click', handleRideClick);
  document.addEventListener('change', handleRideChange);
  window.setInterval(tickRide, 500);
}
