const F = window.__fitframe;
const R = F && F.ride;
const MISSIONS = [
  { id: 'pier-sprint', title: 'Pier Sprint', area: 'SUNSET PIER', goal: 0.45, target: 'Rhythmus halten bis zum Leuchtturm.' },
  { id: 'bridge-rise', title: 'Bridge Rise', area: 'SOLARA BRIDGE', goal: 0.8, target: 'Gleichmäßiger Druck am Anstieg.' },
  { id: 'neon-loop', title: 'Neon Loop', area: 'MIRAGE DISTRICT', goal: 1.2, target: 'Runde durch die Innenstadt.' }
];
/* Höhenprofile der drei Strecken – nur für die Anzeige (erfundene Welt). */
const ELEVATIONS = {
  'pier-sprint': [4, 8, 12, 10, 15, 21, 18, 12, 8, 6, 5, 8, 11, 9, 6, 4],
  'bridge-rise': [3, 7, 14, 24, 36, 48, 44, 34, 40, 52, 60, 55, 46, 34, 26, 20],
  'neon-loop': [6, 10, 8, 13, 9, 15, 11, 7, 10, 14, 9, 6, 8, 12, 7, 5]
};
const BANNER_MS = 3000;
/* v.263 Versions-Kennung: steht klein in der Ecke und hängt an allen Modul-Adressen,
   damit Safari keine alte ride-city.js aus dem Cache nimmt. Bei Änderungen erhöhen. */
const RIDE_VER = '2026-12-01.264';
/* v.253 Qualitätsstufen: automatisch nach gemessenen FPS oder fest gewählt (bleibt gespeichert). */
const QUALITY_KEY = 'fyf-ride-quality', DEV_KEY = 'fyf-ride-dev';
const QUALITIES = [['auto', 'Automatisch'], ['niedrig', 'Niedrig'], ['mittel', 'Mittel'], ['hoch', 'Hoch']];
function rideQualitySetting() { try { const v = localStorage.getItem(QUALITY_KEY); return QUALITIES.some(q => q[0] === v) ? v : 'auto'; } catch (e) { return 'auto'; } }
function rideDevMode() { try { if (/[?&#]dev/i.test(location.search + location.hash)) return true; return localStorage.getItem(DEV_KEY) === '1'; } catch (e) { return false; } }
function rideTier() { const setting = rideQualitySetting(); return setting === 'auto' ? (rideState.quality || 'mittel') : setting; }
const rideState = {
  selectedId: null, selectedMission: MISSIONS[0].id, demoOn: false, rideOn: false, fullscreen: false,
  rideStartedAt: 0, rideElapsed: 0, rideDistance: 0, lastTick: 0, lastSampleAt: 0,
  activeMission: null, localReports: [], notice: '', night: false, bannerTimer: null, leaveTimer: null,
  quality: (typeof matchMedia === 'function' && matchMedia('(max-width: 820px)').matches ? 'niedrig' : 'mittel'), fpsChecked: 0, fpsDropped: false, loadTimer: null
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
  const pulse = rideState.demoOn ? Math.round(138 + Math.sin(elapsed / 7) * 9 + Math.sin(elapsed / 2.1) * 2) : kr.hr == null ? null : Number(kr.hr);
  return { cadence, power, speed, pulse, elapsed, distance: rideState.rideDistance, demo: rideState.demoOn };
}
function activeMissionView() {
  const s = rideState.activeMission;
  if (!s) return null;
  return MISSIONS.find(m => m.id === s.id) || null;
}
function selectedMissionView() {
  return MISSIONS.find(m => m.id === rideState.selectedMission) || MISSIONS[0];
}
function rideProfile() {
  const id = (rideState.activeMission && rideState.activeMission.id) || rideState.selectedMission;
  return ELEVATIONS[id] || ELEVATIONS[MISSIONS[0].id];
}
function rideProgress01() {
  const current = activeMissionView();
  if (current && rideState.activeMission) return clampRide((rideState.rideDistance - rideState.activeMission.startDistance) / current.goal, 0, 1);
  return (rideState.rideDistance % 3.5) / 3.5;
}
function rideSlope() {
  const profile = rideProfile(), p01 = rideProgress01();
  const idx = Math.min(profile.length - 2, Math.round(p01 * (profile.length - 1)));
  const current = activeMissionView() || selectedMissionView();
  const segment = Math.max(25, current.goal * 1000 / (profile.length - 1));
  return (profile[idx + 1] - profile[idx]) / segment * 100;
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
  if (!reports.length) return '<p class="ride-report-empty">Nach der ersten Mission steht hier der Vorher/Nachher-Bericht.</p>';
  return `<div class="ride-report-list">${reports.map(r => `<article class="ride-report"><div class="ride-report-title"><div><span class="ride-eyebrow">${rideEscape(r.area || 'FYF CITY')}</span><h3>${rideEscape(r.title || 'Mission')}</h3></div><span class="ride-report-date">${rideEscape(r.date || '')}</span></div>
    <div class="ride-compare"><div><span>VORHER</span><b>${showMetric(r.before && r.before.power, 'W')}</b><small>${showMetric(r.before && r.before.cadence, 'U/min')}</small></div><i>→</i><div><span>NACHHER</span><b>${showMetric(r.after && r.after.power, 'W')}</b><small>${showMetric(r.after && r.after.cadence, 'U/min')}</small></div></div>
    <div class="ride-report-foot"><span>${rideDistance(r.distanceKm)} km · ${rideClock(r.durationSec || 0)}</span><span>${r.average && r.average.power != null ? `Ø ${rideFmt(r.average.power)} W · ${rideFmt(r.average.cad)} U/min` : 'Kein Mittelwert'}</span></div><p class="ride-report-note">${rideEscape(r.note || '')}</p></article>`).join('')}</div>`;
}

/* ---------- 3D-Fahrt: nur im Vollbild sichtbar, sonst Vorschau ---------- */
function rideStage(featured) {
  return `<div class="ride-head"><div class="ride-city" id="fyf-city-scene">
    <canvas id="fyf-city-canvas" aria-label="3D-Fahrt durch FYF City"></canvas>
    <div class="ride-loading-screen" data-ride-loading><b>FYF RIDE</b><span data-ride-load-msg>Strecke wird gebaut …</span><i></i><em data-ride-load-err hidden></em></div>
    <div class="ride-ver" id="fyf-ride-ver">${RIDE_VER}</div>
    <div class="ride-city-shade"></div>
    <div class="ride-fps" id="fyf-ride-fps" hidden>– FPS</div>
    <div class="ride-fs-exit"><button class="ride-fs-exit-btn" type="button" data-ride-action="beenden">Beenden</button></div>
    <div class="ride-banner" id="fyf-ride-banner" data-ride-banner aria-live="polite"><span id="fyf-city-area">${rideEscape(featured.area)}</span><h1 id="fyf-city-title">${rideEscape(featured.title)}</h1><p id="fyf-city-copy">${rideEscape(featured.target)}</p></div>
    <div class="ride-map"><canvas id="fyf-city-minimap" aria-label="Streckenkarte mit Route und Ziel"></canvas><span>STRECKE</span></div>
    <div class="ride-elev"><div class="ride-elev-head"><span>HÖHENPROFIL</span><b id="fyf-ride-ascent">– m</b></div><canvas id="fyf-ride-elevation" aria-label="Höhenprofil der Strecke"></canvas></div>
    <div class="ride-hud" aria-label="Radcomputer">
      <div class="ride-hud-main"><b id="fyf-ride-power">–</b><span>WATT</span></div>
      <div class="ride-hud-grid">
        <div><span>TRITT</span><b id="fyf-ride-cadence">–</b></div>
        <div><span>TEMPO</span><b id="fyf-ride-speed">–</b></div>
        <div><span>DISTANZ</span><b id="fyf-ride-distance">0,00</b></div>
        <div><span>ZEIT</span><b id="fyf-ride-time">0:00</b></div>
        <div><span>PULS</span><b id="fyf-ride-hr">–</b></div>
        <div><span>STEIGUNG</span><b id="fyf-ride-slope">–</b></div>
      </div>
    </div>
  </div></div>`;
}
function rideToolbar(session) {
  const sessions = rideSessions();
  return `<div class="ride-toolbar">
    <div class="ride-session field"><label for="fyf-ride-session">Fitting-Sitzung</label><select class="input" id="fyf-ride-session" ${sessions.length ? '' : 'disabled'}>${sessions.length ? sessions.map(s => `<option value="${rideEscape(s.id)}" ${session && s.id === session.id ? 'selected' : ''}>${rideEscape([s.date, s.type || 'Fitting', s.status].filter(Boolean).join(' · '))}</option>`).join('') : '<option>Keine Sitzung vorhanden</option>'}</select></div>
    <div class="ride-mode"><span class="ride-dot ${R.state.on ? 'on' : rideState.demoOn ? 'demo' : ''}"></span><span>${R.state.on ? 'ROLLE VERBUNDEN' : rideState.demoOn ? 'DEMO' : 'BEREIT'}</span></div>
    <div class="ride-quality field"><label for="fyf-ride-quality">Grafik</label><select class="input" id="fyf-ride-quality">${QUALITIES.map(([k, l]) => `<option value="${k}" ${rideQualitySetting() === k ? 'selected' : ''}>${l}</option>`).join('')}</select></div>
  </div>`;
}
function rideNow(session) {
  const metrics = rideMetrics();
  return `<section class="ride-live" aria-label="Werte">
    <div class="ride-live-head"><div><span class="ride-eyebrow">WERTE</span><h2>Live</h2></div><span class="ride-live-note">${rideState.demoOn ? 'Simulation' : R.state.on ? 'Werte von der Rolle' : 'Demo oder Rolle wählen'}</span></div>
    <div class="ride-stats">
      <div class="ride-stat"><span>TEMPO</span><b id="fyf-ov-speed">${metrics.speed == null ? '–' : Number(metrics.speed).toFixed(1).replace('.', ',')}</b><small>km/h</small></div>
      <div class="ride-stat"><span>LEISTUNG</span><b id="fyf-ov-power">${rideFmt(metrics.power)}</b><small>Watt</small></div>
      <div class="ride-stat"><span>TRITTFREQUENZ</span><b id="fyf-ov-cadence">${rideFmt(metrics.cadence)}</b><small>U/min</small></div>
      <div class="ride-stat"><span>DISTANZ</span><b id="fyf-ov-distance">${rideDistance(metrics.distance)}</b><small>km</small></div>
    </div>
    <div class="ride-actions"><button class="ride-cta" type="button" data-ride-action="demo">${rideState.demoOn ? 'Demo beenden' : 'Demo starten'} <span>→</span></button>
      ${R.state.on ? `<button class="ride-secondary" type="button" data-ride-action="live">${rideState.rideOn && !rideState.demoOn ? 'Live pausieren' : 'Live starten'}</button>` : ''}
      <button class="ride-secondary" type="button" data-ride-action="night">${rideState.night ? 'Tag' : 'Nacht'}</button>
      <span class="ride-status" id="fyf-ride-notice">${rideEscape(rideState.notice || (session ? `Bericht geht an ${session.type || 'diese Sitzung'}.` : 'Ohne Sitzung bleibt der Bericht lokal.'))}</span></div>
  </section>`;
}
function rideMissions(current, selected, progress) {
  return `<section class="ride-missions"><div class="ride-section-head"><div><span class="ride-eyebrow">MISSIONEN</span><h2>Mission wählen</h2></div><span class="ride-mission-tag">${current ? 'MISSION AKTIV' : `${MISSIONS.length} STRECKEN`}</span></div>
    <div class="ride-mission-grid">${MISSIONS.map((m, i) => `<button class="ride-mission-card ${selected.id === m.id ? 'selected' : ''} ${current && current.id === m.id ? 'active' : ''}" type="button" data-ride-action="select-mission" data-mission="${m.id}" ${rideState.activeMission && current && current.id !== m.id ? 'disabled' : ''}><span class="ride-mission-num">0${i + 1} · ${rideEscape(m.area)}</span><b>${rideEscape(m.title)}</b><span>${rideEscape(m.target)}</span><small>${rideDistance(m.goal)} km</small></button>`).join('')}</div>
    <div class="ride-mission-live">${current ? `<div class="ride-mission-copy"><span class="ride-eyebrow">MISSION LÄUFT</span><h3>${rideEscape(current.title)}</h3><p>noch ${rideDistance(Math.max(0, current.goal - (rideMetrics().distance - rideState.activeMission.startDistance)))} km</p></div><div class="ride-progress"><div><span>FORTSCHRITT</span><b>${progress}%</b></div><i><em style="width:${progress}%"></em></i></div><button class="ride-secondary" type="button" data-ride-action="finish-mission">Mission beenden</button>` : `<div class="ride-mission-copy"><span class="ride-eyebrow">BEREIT</span><h3>${rideEscape(selected.title)}</h3><p>${rideDistance(selected.goal)} km · startet im Vollbild</p></div><button class="ride-cta" type="button" data-ride-action="start-mission">Mission starten <span>→</span></button>`}</div>
  </section>`;
}
function rideReports(session) {
  return `<section class="ride-reports"><div class="ride-section-head"><div><span class="ride-eyebrow">VORHER / NACHHER</span><h2>Berichte</h2></div><span class="ride-mission-tag">${session ? rideEscape(session.date || 'Sitzung') : 'LOKAL'}</span></div>
    <p class="ride-report-intro">Jede Mission wird als Live-Notiz in der Sitzung gesichert.</p>${reportMarkup(session)}</section>`;
}
function rideTrainer(session) {
  return session ? `<section class="ride-trainer">${R.panel(session)}</section>` : '<section class="ride-trainer ride-empty"><b>Für Live-Werte zuerst ein Fitting anlegen.</b><span>Die Demo läuft ohne Rolle und ohne Sitzung.</span></section>';
}
function rideView() {
  const session = selectedRideSession();
  const current = activeMissionView();
  const metrics = rideMetrics();
  const selected = selectedMissionView();
  const progress = current && rideState.activeMission ? Math.min(100, Math.round((metrics.distance - rideState.activeMission.startDistance) / current.goal * 100)) : 0;
  if (rideState.fullscreen) window.requestAnimationFrame(mountRideCity);
  return `<div class="ride-root${rideState.fullscreen ? ' ride-live-on' : ''}${rideDevMode() ? ' ride-dev' : ''}">
    ${rideStage(current || selected)}
    ${rideToolbar(session)}
    ${rideNow(session)}
    ${rideMissions(current, selected, progress)}
    ${rideReports(session)}
    ${rideTrainer(session)}
    <p class="ride-disclaimer">Keine Trainings- oder medizinische Diagnose.</p>
  </div>`;
}

/* ---------- Fahrt ---------- */
function startRide(demo) {
  if (!demo && !R.state.on) { rideState.notice = 'Für Live-Werte zuerst die Rolle verbinden.'; return; }
  if (rideState.rideOn) return;
  rideState.demoOn = !!demo;
  rideState.rideOn = true;
  rideState.rideStartedAt = Date.now();
  rideState.lastTick = Date.now();
  rideState.lastSampleAt = 0;
  rideState.notice = demo ? 'Simulation · Beispielwerte, keine Rolle nötig.' : 'Live · Messwerte von der Rolle.';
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
  const entry = { t: R.now(), x: `FYF Ride · ${report.note} · Ø ${avg ? `${avg.power} W / ${avg.cad} U/min` : 'keine Mittelwerte'} · ${rideDistance(report.distanceKm)} km`, kind: 'fyfRide', report };
  const session = selectedRideSession();
  if (session) {
    session.liveNotes = Array.isArray(session.liveNotes) ? session.liveNotes : [];
    session.liveNotes.push(entry);
    F.save();
  } else rideState.localReports.push(report);
  rideState.activeMission = null;
  rideState.notice = `${definition.title} abgeschlossen · Vorher/Nachher in den Live-Notizen.`;
}
function finishMission() {
  if (!rideState.activeMission) return;
  saveMissionReport();
}
function startMission() {
  if (!rideState.rideOn) { rideState.notice = 'Erst Demo oder Rolle starten.'; return; }
  const definition = selectedMissionView();
  const m = rideMetrics();
  rideState.activeMission = {
    id: definition.id, startDistance: m.distance, startElapsed: m.elapsed,
    before: { power: m.power, cadence: m.cadence, speed: m.speed, distanceKm: m.distance, elapsed: m.elapsed }, samples: []
  };
  rideState.notice = `${definition.title} gestartet · Vorher-Werte erfasst.`;
}
function clampRide(value, min, max) { return Math.max(min, Math.min(max, value)); }

/* Missions-Einblendung: drei Sekunden groß, dann aus. */
function showRideBanner(title, note) {
  const banner = document.getElementById('fyf-ride-banner');
  const area = document.getElementById('fyf-city-area'), titleEl = document.getElementById('fyf-city-title'), copy = document.getElementById('fyf-city-copy');
  const current = activeMissionView() || selectedMissionView();
  if (area) area.textContent = current.area;
  if (titleEl) titleEl.textContent = title;
  if (copy) copy.textContent = note || '';
  if (banner) { banner.classList.remove('compact'); banner.classList.add('on'); }
  if (rideState.bannerTimer) clearTimeout(rideState.bannerTimer);
  rideState.bannerTimer = setTimeout(() => {
    const el = document.getElementById('fyf-ride-banner');
    if (el) el.classList.add('compact');
    rideState.bannerTimer = setTimeout(() => {
      const e2 = document.getElementById('fyf-ride-banner');
      if (e2) { e2.classList.remove('on'); e2.classList.remove('compact'); }
    }, Math.max(300, BANNER_MS - 1200));
  }, 1200);
}
function hideRideBanner() {
  if (rideState.bannerTimer) { clearTimeout(rideState.bannerTimer); rideState.bannerTimer = null; }
  const el = document.getElementById('fyf-ride-banner');
  if (el) el.classList.remove('on');
}

/* Vollbild: Browser-Vollbild, am PC und Tablet zusätzlich Querformat. */
function enterRide() {
  rideState.fullscreen = true;
  const root = document.querySelector('.ride-root');
  if (root) root.classList.add('ride-live-on');
  syncRideCity();
  window.requestAnimationFrame(mountRideCity);
  try {
    const panel = document.getElementById('fyf-city-scene');
    const request = panel && (panel.requestFullscreen || panel.webkitRequestFullscreen);
    if (request) { const p = request.call(panel); if (p && p.catch) p.catch(() => {}); }
  } catch (e) {}
  try { if (screen.orientation && screen.orientation.lock) { const l = screen.orientation.lock('landscape'); if (l && l.catch) l.catch(() => {}); } } catch (e) {}
}
function leaveRideView() {
  rideState.fullscreen = false;
  if (rideState.leaveTimer) { clearTimeout(rideState.leaveTimer); rideState.leaveTimer = null; }
  hideRideBanner();
  const root = document.querySelector('.ride-root');
  if (root) root.classList.remove('ride-live-on');
  try {
    if (document.fullscreenElement && document.exitFullscreen) { const p = document.exitFullscreen(); if (p && p.catch) p.catch(() => {}); }
    if (screen.orientation && screen.orientation.unlock) screen.orientation.unlock();
  } catch (e) {}
  if (rideCity) rideCity.dispose();
  rideCity = null; rideCityHost = null;
  F.go('fyfRide', { noPush: true });
}
function endRide() {
  const hadMission = !!rideState.activeMission;
  if (hadMission) {
    const definition = MISSIONS.find(m => m.id === rideState.activeMission.id) || MISSIONS[0];
    finishMission();
    showRideBanner('MISSION ERFÜLLT', `${definition.title} · Bericht gesichert`);
  }
  stopRide();
  if (hadMission) rideState.leaveTimer = setTimeout(leaveRideView, BANNER_MS);
  else leaveRideView();
}
function refreshRide() {
  if (rideState.fullscreen) { syncRideCity(); return; }
  F.go('fyfRide', { noPush: true });
}

function syncRideCity() {
  const m = rideMetrics(), p01 = rideProgress01(), profile = rideProfile();
  if (rideCity) rideCity.update({ distance: rideState.rideDistance, speed: m.speed || 0, cadence: m.cadence || 0, elapsed: m.elapsed, progress: p01, slope: rideSlope() });
  if (rideCityModule) {
    rideCityModule.drawRideMinimap(document.getElementById('fyf-city-minimap'), p01, rideState.night);
    rideCityModule.drawRideElevation(document.getElementById('fyf-ride-elevation'), profile, p01, rideState.night);
  }
  const set = (id, value) => { const el = document.getElementById(id); if (el) el.textContent = value; };
  set('fyf-ride-speed', m.speed == null ? '–' : Number(m.speed).toFixed(1).replace('.', ','));
  set('fyf-ride-power', rideFmt(m.power));
  set('fyf-ride-cadence', rideFmt(m.cadence));
  set('fyf-ride-hr', rideFmt(m.pulse));
  set('fyf-ride-distance', rideDistance(rideState.rideDistance));
  set('fyf-ride-time', rideClock(m.elapsed));
  set('fyf-ov-speed', m.speed == null ? '–' : Number(m.speed).toFixed(1).replace('.', ','));
  set('fyf-ov-power', rideFmt(m.power));
  set('fyf-ov-cadence', rideFmt(m.cadence));
  set('fyf-ov-distance', rideDistance(rideState.rideDistance));
  const ascent = profile[Math.min(profile.length - 1, Math.round(p01 * (profile.length - 1)))];
  set('fyf-ride-ascent', `+${Math.round(ascent)} m`);
  const slope = rideSlope();
  set('fyf-ride-slope', `${slope >= 0 ? '+' : '−'}${Math.abs(slope).toFixed(1).replace('.', ',')} %`);
  const fpsBadge = document.getElementById('fyf-ride-fps');
  if (fpsBadge) fpsBadge.hidden = !rideDevMode();
  const mode = document.querySelector('.ride-mode');
  if (mode) mode.innerHTML = `<span class="ride-dot ${R.state.on ? 'on' : rideState.demoOn ? 'demo' : ''}"></span><span>${R.state.on ? 'ROLLE VERBUNDEN' : rideState.demoOn ? 'DEMO' : 'BEREIT'}</span>`;
}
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
  const loadFail = (message) => {
    const box = document.querySelector('[data-ride-loading]');
    if (!box) return;
    const text = box.querySelector('[data-ride-load-msg]'), err = box.querySelector('[data-ride-load-err]');
    if (text) text.textContent = 'Die 3D-Szene konnte nicht starten.';
    if (err) {
      err.hidden = false;
      err.textContent = `${String(message || 'unbekannter Fehler').slice(0, 200)} · Version ${RIDE_VER}`;
    }
    try { console.error('[FYF Ride]', message); } catch (e) {}
  };
  if (rideState.loadTimer) clearTimeout(rideState.loadTimer);
  rideState.loadTimer = setTimeout(() => {
    if (!rideCity) loadFail('Zeitüberschreitung: ride-city.js kam in 8 s nicht hoch');
  }, 8000);
  if (!rideCityPromise) {
    rideCityPromise = import('./ride-city.js?v=264')
      .then(module => (rideCityModule = module))
      .catch(error => { host.classList.add('ride-city-fallback'); loadFail('Modul ride-city.js: ' + (error && error.message ? error.message : error)); return null; });
  }
  rideCityPromise.then(module => {
    if (!module || rideCityHost !== host || document.getElementById('fyf-city-scene') !== host) return;
    if (!rideCity) {
      try { rideCity = module.createRideCity(host, { quality: rideTier() }); }
      catch (error) { loadFail('Start der Szene: ' + (error && error.message ? error.message : error)); rideCity = null; return; }
      rideCity.setNight(rideState.night);
      if (rideState.loadTimer) { clearTimeout(rideState.loadTimer); rideState.loadTimer = null; }
      const loading = document.querySelector('[data-ride-loading]');
      if (loading) loading.remove();
      try { window.__fyfRideReady = RIDE_VER; } catch (e) {}
    }
    syncRideCity();
  }).catch(error => loadFail('Start: ' + (error && error.message ? error.message : error)));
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
  if (current && rideState.activeMission && rideState.rideDistance - rideState.activeMission.startDistance >= current.goal) {
    const definition = MISSIONS.find(x => x.id === rideState.activeMission.id) || current;
    saveMissionReport();
    showRideBanner('MISSION ERFÜLLT', `${definition.title} · Bericht gesichert`);
  }
  /* FPS messen, Stufe automatisch anpassen (nur bei Einstellung "Automatisch"). */
  if (rideCity) {
    const fps = typeof rideCity.fps === 'function' ? rideCity.fps() : 0;
    const badge = document.getElementById('fyf-ride-fps');
    if (badge) badge.textContent = `${fps || '–'} FPS`;
    if (rideQualitySetting() === 'auto' && fps > 0 && now - rideState.fpsChecked > 3500) {
      rideState.fpsChecked = now;
      const order = ['niedrig', 'mittel', 'hoch'], idx = order.indexOf(rideTier());
      if (fps < 34 && idx > 0) { rideState.quality = order[idx - 1]; rideState.fpsDropped = true; rideCity.setQuality(rideState.quality); }
      else if (fps > 57 && !rideState.fpsDropped && rideTier() === 'mittel') { rideState.quality = 'hoch'; rideCity.setQuality('hoch'); }
    }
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
  if (action === 'beenden') { endRide(); return; }
  if (action === 'demo') {
    if (rideState.demoOn) endRide();
    else if (R.state.on) { rideState.notice = 'Demo nicht gestartet: erst die Rolle trennen.'; refreshRide(); }
    else { startRide(true); enterRide(); }
  } else if (action === 'live') {
    if (rideState.rideOn && !rideState.demoOn) endRide();
    else if (R.state.on) { startRide(false); enterRide(); }
    else { rideState.notice = 'Live-Werte brauchen eine verbundene Rolle.'; refreshRide(); }
  } else if (action === 'select-mission') {
    if (rideState.activeMission) return;
    rideState.selectedMission = button.dataset.mission;
    refreshRide();
  } else if (action === 'start-mission') {
    if (rideState.activeMission) return;
    if (!rideState.rideOn) startRide(!R.state.on);
    const definition = selectedMissionView();
    startMission();
    enterRide();
    showRideBanner(definition.title, rideState.demoOn && !R.state.on ? 'Simulation · Beispielwerte' : 'Mission läuft');
  } else if (action === 'finish-mission') {
    if (!rideState.activeMission) return;
    const definition = MISSIONS.find(m => m.id === rideState.activeMission.id) || MISSIONS[0];
    finishMission();
    showRideBanner('MISSION ERFÜLLT', `${definition.title} · Bericht gesichert`);
    if (!rideState.fullscreen) refreshRide();
  } else if (action === 'night') {
    rideState.night = !rideState.night;
    if (rideCity) rideCity.setNight(rideState.night);
    button.textContent = rideState.night ? 'Tag' : 'Nacht';
    syncRideCity();
  }
}
function handleRideChange(event) {
  if (event.target.id === 'fyf-ride-quality') {
    try { localStorage.setItem(QUALITY_KEY, event.target.value); } catch (e) {}
    rideState.quality = rideTier();
    rideState.fpsDropped = false;
    if (rideCity) rideCity.setQuality(rideState.quality);
    return;
  }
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
