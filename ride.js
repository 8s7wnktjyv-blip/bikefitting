const F = window.__fitframe;
const R = F && F.ride;
const MISSIONS = [
  { id: 'pier-sprint', title: 'Pier Sprint', area: 'SUNSET PIER', goal: 0.45, target: 'Halte den Rhythmus bis zum Leuchtturm.' },
  { id: 'bridge-rise', title: 'Bridge Rise', area: 'SOLARA BRIDGE', goal: 0.8, target: 'Gleichmäßiger Druck auf dem Anstieg.' },
  { id: 'neon-loop', title: 'Neon Loop', area: 'MIRAGE DISTRICT', goal: 1.2, target: 'Runde durch die leuchtende Innenstadt.' }
];
const rideState = {
  selectedId: null, selectedMission: MISSIONS[0].id, demoOn: false, rideOn: false,
  rideStartedAt: 0, rideElapsed: 0, rideDistance: 0, lastTick: 0, lastSampleAt: 0,
  activeMission: null, localReports: [], notice: '', night: false
};
const rideEscape = value => String(value == null ? '' : value).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const rideFmt = value => value == null || !Number.isFinite(Number(value)) ? '–' : String(Math.round(Number(value)));
const rideClock = seconds => `${Math.floor(seconds / 60)}:${String(Math.max(0, Math.floor(seconds % 60))).padStart(2, '0')}`;
const rideDistance = value => Number(value || 0).toFixed(2).replace('.', ',');
let rideCity = null, rideCityHost = null, rideCityModule = null, rideCityPromise = null;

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
  const elapsed = rideState.rideElapsed + (rideState.rideOn ? Math.max(0, (Date.now() - rideState.rideStartedAt) / 1000) : 0);
  const cadence = rideState.demoOn ? Math.round(82 + Math.sin(elapsed / 9) * 7 + Math.sin(elapsed / 2.8) * 2) : kr.cad == null ? null : Number(kr.cad);
  const power = rideState.demoOn ? Math.round(142 + Math.sin(elapsed / 11) * 22 + Math.sin(elapsed / 3.4) * 6) : kr.power;
  const speed = rideState.demoOn ? Math.max(18, 27 + Math.sin(elapsed / 13) * 3 + Math.sin(elapsed / 4) * 0.8) : kr.speed == null ? (cadence == null ? null : cadence * 0.32) : Number(kr.speed);
  return { cadence, power, speed, elapsed, distance: rideState.rideDistance, demo: rideState.demoOn };
}
function activeMissionView() {
  const s = rideState.activeMission;
  if (!s) return null;
  return MISSIONS.find(m => m.id === s.id) || null;
}
function missionReports(session) {
  const notes = session && Array.isArray(session.liveNotes) ? session.liveNotes : [];
  const saved = notes.filter(n => n && n.kind === 'fyfRide' && n.report).map(n => n.report);
  return saved.length ? saved : rideState.localReports;
}
function showMetric(v, unit) {
  return `${v == null ? '–' : rideFmt(v)} ${unit}`;
}
function reportMarkup(session) {
  const reports = missionReports(session).slice().reverse();
  if (!reports.length) return '<p class="ride-report-empty">Nach der ersten Mission erscheint hier der Vorher/Nachher-Bericht aus den Live-Notizen.</p>';
  return `<div class="ride-report-list">${reports.map(r => `<article class="ride-report"><div class="ride-report-title"><div><span class="ride-eyebrow">${rideEscape(r.area || 'Bikey CITY')}</span><h3>${rideEscape(r.title || 'Ride Mission')}</h3></div><span class="ride-report-date">${rideEscape(r.date || '')}</span></div>
    <div class="ride-compare"><div><span>VORHER</span><b>${showMetric(r.before && r.before.power, 'W')}</b><small>${showMetric(r.before && r.before.cadence, 'U/min')}</small></div><i>→</i><div><span>NACHHER</span><b>${showMetric(r.after && r.after.power, 'W')}</b><small>${showMetric(r.after && r.after.cadence, 'U/min')}</small></div></div>
    <div class="ride-report-foot"><span>${rideDistance(r.distanceKm)} km · ${rideClock(r.durationSec || 0)}</span><span>${r.average && r.average.power != null ? `Missionsmittel ${rideFmt(r.average.power)} W · ${rideFmt(r.average.cad)} U/min` : 'Keine Trittwerte für Mittelwert'}</span></div><p class="ride-report-note">${rideEscape(r.note || '')}</p></article>`).join('')}</div>`;
}
function rideView() {
  const session = selectedRideSession();
  const metrics = rideMetrics();
  const sessions = rideSessions();
  const current = activeMissionView();
  const progress = current && rideState.activeMission ? Math.min(100, Math.round((metrics.distance - rideState.activeMission.startDistance) / current.goal * 100)) : 0;
  const featured = current || MISSIONS.find(m => m.id === rideState.selectedMission) || MISSIONS[0];
  window.requestAnimationFrame(mountRideCity);
  return `<div class="ride-root">
    <header class="ride-head">
      <div class="ride-city" id="fyf-city-scene">
        <canvas id="fyf-city-canvas" aria-label="3D-Fahrt durch Bikey City, eine erfundene Küstenmetropole"></canvas>
        <div class="ride-city-shade"></div>
        <div class="ride-brand"><span class="ride-mark">Bikey</span><span>RIDE / CITY SERIES</span></div>
        <div class="ride-minimap"><canvas id="fyf-city-minimap" aria-label="Runde Streckenkarte"></canvas><span>Bikey CITY · R01</span></div>
        <div class="ride-city-location"><span id="fyf-city-clock">GOLDEN HOUR · 19:42</span><b>PALM COAST</b></div>
        <div class="ride-city-hud"><div><b id="fyf-city-speed">–</b><span>KM/H</span></div><div><b id="fyf-city-power">–</b><span>WATT</span></div><div><b id="fyf-city-cadence">–</b><span>RPM</span></div></div>
        <div class="ride-city-mission"><span id="fyf-city-area">${rideEscape(featured.area)} · CHECKPOINT</span><h1 id="fyf-city-title">${rideEscape(featured.title)}</h1><p id="fyf-city-copy">${rideEscape(current ? current.target : 'Fahr los und entdecke die Küste.')}</p></div>
        <button class="ride-night-toggle" type="button" data-ride-action="night">${rideState.night ? 'NEON SHIFT' : 'NIGHT SHIFT'}</button>
        <div class="ride-city-caption"><span>FICTIONAL WORLD · REAL WATTS</span><b>NO LIMITS ON THE COAST</b></div>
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
        <div class="ride-stat"><span>FAHRZEIT / DISTANZ</span><b id="fyf-ride-time">${rideClock(metrics.elapsed)}</b><small><span id="fyf-ride-distance">${rideDistance(metrics.distance)}</span> km</small></div>
      </div>
      <div class="ride-actions"><button class="ride-cta" type="button" data-ride-action="demo">${rideState.demoOn ? 'Demo beenden' : 'Demo-Ride starten'} <span>→</span></button>
        ${R.state.on ? `<button class="ride-secondary" type="button" data-ride-action="live">${rideState.rideOn && !rideState.demoOn ? 'Live-Ride pausieren' : 'Live-Ride tracken'}</button>` : ''}
        <span class="ride-status" id="fyf-ride-notice">${rideEscape(rideState.notice || (session ? `Bericht wird an ${session.type || 'diese Sitzung'} angehängt.` : 'Ohne Sitzung kannst du die Demo trotzdem ausprobieren.'))}</span></div>
    </section>
    <section class="ride-missions"><div class="ride-section-head"><div><span class="ride-eyebrow">Bikey CITY · ROUTE 01</span><h2>Wähl deine Mission.</h2></div><span class="ride-mission-tag">${current ? 'MISSION AKTIV' : '3 STRECKEN · 3 VIBES'}</span></div>
      <div class="ride-mission-grid">${MISSIONS.map((m, i) => `<button class="ride-mission-card ${rideState.selectedMission === m.id ? 'selected' : ''} ${current && current.id === m.id ? 'active' : ''}" type="button" data-ride-action="select-mission" data-mission="${m.id}" ${rideState.activeMission && current && current.id !== m.id ? 'disabled' : ''}><span class="ride-mission-num">0${i + 1} · ${rideEscape(m.area)}</span><b>${rideEscape(m.title)}</b><span>${rideEscape(m.target)}</span><small>${rideDistance(m.goal)} KM · ${i === 1 ? 'ANSTIEG' : i === 2 ? 'NACHTFAHRT' : 'SPRINT'}</small></button>`).join('')}</div>
      <div class="ride-mission-live">${current ? `<div class="ride-mission-copy"><span class="ride-eyebrow">JETZT AUF DER STRECKE</span><h3>${rideEscape(current.title)}</h3><p>${rideEscape(current.target)} · noch ${rideDistance(Math.max(0, current.goal - (metrics.distance - rideState.activeMission.startDistance)))} km</p></div><div class="ride-progress"><div><span>MISSION-FORTSCHRITT</span><b>${progress}%</b></div><i><em style="width:${progress}%"></em></i></div><button class="ride-secondary" type="button" data-ride-action="finish-mission">Mission abschließen</button>` : `<div class="ride-mission-copy"><span class="ride-eyebrow">KURZMISSION</span><h3>Dein nächster Checkpoint wartet.</h3><p>${rideState.rideOn ? 'Du rollst. Mission auswählen und starten.' : 'Starte zuerst den Demo-Ride oder verbinde deine FTMS-Rolle.'}</p></div><button class="ride-cta" type="button" data-ride-action="start-mission" ${rideState.rideOn ? '' : 'disabled'}>Mission starten <span>→</span></button>`}</div>
    </section>
    <section class="ride-reports"><div class="ride-section-head"><div><span class="ride-eyebrow">LIVE NOTES · FITTING REPORT</span><h2>Vorher / Nachher</h2></div><span class="ride-mission-tag">${session ? rideEscape(session.date || 'Sitzung') : 'LOKALER DEMO-BERICHT'}</span></div><p class="ride-report-intro">Jeder Missionsabschluss landet als strukturierte Live-Notiz in der ausgewählten Fitting-Sitzung und fließt in deren Bericht ein.</p>${reportMarkup(session)}</section>
    <section class="ride-bridge"><div><span class="ride-eyebrow">ERG TRAINING · FTMS</span><h2>Dein Trainer. Deine Watt.</h2><p>Die bestehende Bikey-Rollensteuerung regelt die Last und speichert Messstufen direkt in den Live-Notizen des ausgewählten Fittings.</p></div></section>
    ${session ? `<section class="ride-trainer">${R.panel(session)}</section>` : '<section class="ride-trainer ride-empty"><b>Für eine Live-Messung zuerst ein Fitting anlegen.</b><span>Die Demo-Fahrt ist davon unabhängig. Live-ERG und Messbericht nutzen bewusst die bestehende Fitting-Sitzung.</span></section>'}
    <footer class="ride-foot"><span>Bikey RIDE · FICTIONAL WORLDS, REAL WATTS</span><span>Keine Trainings- oder medizinische Diagnose.</span></footer>
  </div>`;
}
function startRide(demo) {
  if (!demo && !R.state.on) { rideState.notice = 'Für Live-Tracking zuerst die Rolle verbinden.'; return; }
  if (rideState.rideOn) return;
  rideState.demoOn = !!demo;
  rideState.rideOn = true;
  rideState.rideStartedAt = Date.now();
  rideState.lastTick = Date.now();
  rideState.lastSampleAt = 0;
  rideState.notice = demo ? 'Demo aktiv. Die Beispielwerte sind simuliert und verändern keine Trainerlast.' : 'Live-Tracking aktiv · Messwerte kommen aus FTMS.';
}
function stopRide() {
  if (!rideState.rideOn) return;
  if (rideState.activeMission) finishMission();
  rideState.rideElapsed += Math.max(0, (Date.now() - rideState.rideStartedAt) / 1000);
  rideState.rideOn = false;
  rideState.demoOn = false;
  rideState.lastTick = 0;
}
function saveMissionReport() {
  const mission = rideState.activeMission;
  if (!mission) return;
  const definition = MISSIONS.find(m => m.id === mission.id);
  const after = rideMetrics();
  const avg = R.avg(mission.samples);
  const report = {
    title: definition.title, area: definition.area, date: new Date().toLocaleString('de-DE', { dateStyle: 'short', timeStyle: 'short' }),
    before: mission.before, after: { power: after.power, cadence: after.cadence, speed: after.speed, distanceKm: after.distance, elapsed: after.elapsed },
    distanceKm: Math.max(0, after.distance - mission.startDistance), durationSec: Math.max(0, after.elapsed - mission.startElapsed), average: avg,
    note: `Mission ${definition.title} · Vorher ${rideFmt(mission.before.power)} W / ${rideFmt(mission.before.cadence)} U/min · Nachher ${rideFmt(after.power)} W / ${rideFmt(after.cadence)} U/min`
  };
  const entry = { t: R.now(), x: `Bikey Ride · ${report.note} · Ø ${avg ? `${avg.power} W / ${avg.cad} U/min` : 'keine Mittelwerte'} · ${rideDistance(report.distanceKm)} km`, kind: 'fyfRide', report };
  const session = selectedRideSession();
  if (session) {
    session.liveNotes = Array.isArray(session.liveNotes) ? session.liveNotes : [];
    session.liveNotes.push(entry);
    F.save();
  } else rideState.localReports.push(report);
  rideState.activeMission = null;
  rideState.notice = `${definition.title} abgeschlossen · Vorher/Nachher in den Live-Notizen gesichert.`;
}
function finishMission() {
  if (!rideState.activeMission) return;
  saveMissionReport();
}
function startMission() {
  if (!rideState.rideOn) { rideState.notice = 'Starte zuerst eine Demo- oder Live-Fahrt.'; return; }
  const definition = MISSIONS.find(m => m.id === rideState.selectedMission) || MISSIONS[0];
  const m = rideMetrics();
  rideState.activeMission = {
    id: definition.id, startDistance: m.distance, startElapsed: m.elapsed,
    before: { power: m.power, cadence: m.cadence, speed: m.speed, distanceKm: m.distance, elapsed: m.elapsed }, samples: []
  };
  rideState.notice = `${definition.title} gestartet · Vorher-Werte erfasst.`;
}
function syncRideCity() {
  const m = rideMetrics(), current = activeMissionView();
  const progress = current && rideState.activeMission ? clampRide((rideState.rideDistance - rideState.activeMission.startDistance) / current.goal, 0, 1) : (rideState.rideDistance % 3.5) / 3.5;
  if (rideCity) rideCity.update({ distance: rideState.rideDistance, speed: m.speed || 0, cadence: m.cadence || 0, elapsed: m.elapsed, progress });
  if (rideCityModule) rideCityModule.drawRideMinimap(document.getElementById('fyf-city-minimap'), progress, rideState.night);
  const set = (id, value) => { const el = document.getElementById(id); if (el) el.textContent = value; };
  set('fyf-city-speed', m.speed == null ? '–' : Number(m.speed).toFixed(1).replace('.', ','));
  set('fyf-city-power', rideFmt(m.power)); set('fyf-city-cadence', rideFmt(m.cadence));
  set('fyf-city-title', current ? current.title : (MISSIONS.find(x => x.id === rideState.selectedMission) || MISSIONS[0]).title);
  set('fyf-city-area', `${current ? current.area : (MISSIONS.find(x => x.id === rideState.selectedMission) || MISSIONS[0]).area} · ${current ? 'MISSION AKTIV' : 'CHECKPOINT'}`);
  set('fyf-city-copy', current ? current.target : 'Fahr los und entdecke die Küste.');
  set('fyf-city-clock', rideState.night ? 'NEON NIGHT · 23:18' : 'GOLDEN HOUR · 19:42');
}
function clampRide(value, min, max) { return Math.max(min, Math.min(max, value)); }
function mountRideCity() {
  const host = document.getElementById('fyf-city-scene');
  if (!host) {
    if (rideCity) rideCity.dispose();
    rideCity = null; rideCityHost = null;
    return;
  }
  if (rideCityHost !== host) {
    if (rideCity) rideCity.dispose();
    rideCity = null; rideCityHost = host;
  }
  if (!rideCityPromise) rideCityPromise = import('./ride-city.js').then(module => (rideCityModule = module)).catch(() => { host.classList.add('ride-city-fallback'); return null; });
  rideCityPromise.then(module => {
    if (!module || rideCityHost !== host || document.getElementById('fyf-city-scene') !== host) return;
    if (!rideCity) { rideCity = module.createRideCity(host); rideCity.setNight(rideState.night); }
    syncRideCity();
  });
}
function tickRide() {
  const root = document.querySelector('.ride-root');
  if (!root) { rideState.lastTick = 0; mountRideCity(); return; }
  const now = Date.now();
  const m = rideMetrics();
  const dt = rideState.lastTick ? Math.min(2, Math.max(0, (now - rideState.lastTick) / 1000)) : 0;
  rideState.lastTick = now;
  if (rideState.rideOn && m.speed != null && (m.cadence == null || m.cadence > 20)) rideState.rideDistance += Math.max(0, Number(m.speed)) * dt / 3600;
  if (rideState.activeMission && rideState.rideOn && m.cadence > 20 && m.power != null && now - rideState.lastSampleAt >= 950) {
    rideState.activeMission.samples.push({ power: Number(m.power), cad: Number(m.cadence) });
    rideState.lastSampleAt = now;
  }
  const current = activeMissionView();
  if (current && rideState.rideDistance - rideState.activeMission.startDistance >= current.goal) {
    saveMissionReport();
    F.go('fyfRide', { noPush: true });
    return;
  }
  const speed = document.getElementById('fyf-ride-speed');
  const power = document.getElementById('fyf-ride-power');
  const cadence = document.getElementById('fyf-ride-cadence');
  const timer = document.getElementById('fyf-ride-time');
  const distance = document.getElementById('fyf-ride-distance');
  const note = document.getElementById('fyf-ride-notice');
  if (speed) speed.textContent = m.speed == null ? '–' : Number(m.speed).toFixed(1).replace('.', ',');
  if (power) power.textContent = rideFmt(m.power);
  if (cadence) cadence.textContent = rideFmt(m.cadence);
  if (timer) timer.textContent = rideClock(m.elapsed);
  if (distance) distance.textContent = rideDistance(rideState.rideDistance);
  if (note && rideState.notice) note.textContent = rideState.notice;
  const mode = root.querySelector('.ride-mode');
  if (mode) mode.innerHTML = `<span class="ride-dot ${R.state.on ? 'on' : rideState.demoOn ? 'demo' : ''}"></span><span>${R.state.on ? 'LIVE · ROLLE VERBUNDEN' : rideState.demoOn ? 'DEMO · LIVE-SIMULATION' : 'BEREIT ZUM START'}</span>`;
  const missionProgress = document.querySelector('.ride-progress');
  if (missionProgress && current && rideState.activeMission) {
    const pct = Math.min(100, Math.round((rideState.rideDistance - rideState.activeMission.startDistance) / current.goal * 100));
    const bar = missionProgress.querySelector('em'), label = missionProgress.querySelector('b');
    if (bar) bar.style.width = `${pct}%`;
    if (label) label.textContent = `${pct}%`;
  }
  syncRideCity();
}
function handleRideClick(event) {
  const button = event.target.closest('[data-ride-action]');
  if (!button) return;
  const action = button.dataset.rideAction;
  if (action === 'open-session') {
    rideState.selectedId = button.dataset.session || null;
    rideState.notice = '';
    F.go('fyfRide');
    return;
  }
  if (!document.querySelector('.ride-root')) return;
  if (action === 'demo') {
    if (rideState.demoOn) stopRide();
    else if (R.state.on) rideState.notice = 'Demo nicht gestartet: erst die verbundene Rolle trennen.';
    else startRide(true);
  } else if (action === 'live') {
    if (rideState.rideOn && !rideState.demoOn) stopRide(); else startRide(false);
  } else if (action === 'select-mission') {
    if (rideState.activeMission) return;
    rideState.selectedMission = button.dataset.mission;
  } else if (action === 'start-mission') startMission();
  else if (action === 'finish-mission') finishMission();
  else if (action === 'night') rideState.night = !rideState.night;
  F.go('fyfRide', { noPush: true });
}
function handleRideChange(event) {
  if (event.target.id !== 'fyf-ride-session') return;
  if (rideState.activeMission) { rideState.notice = 'Sitzung während einer Mission nicht wechseln.'; F.go('fyfRide', { noPush: true }); return; }
  rideState.selectedId = event.target.value || null;
  rideState.notice = '';
  F.go('fyfRide', { noPush: true });
}

if (F && R && F.VIEWS) {
  F.VIEWS.fyfRide = rideView;
  document.addEventListener('click', handleRideClick);
  document.addEventListener('change', handleRideChange);
  window.setInterval(tickRide, 500);
}
