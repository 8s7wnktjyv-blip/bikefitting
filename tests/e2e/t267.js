// v.325: Tour per Link, KML/TCX, Export für jedes Navi, Bikeparks breiter + sofort auf der Karte, „Rad prüfen“ in der Garage
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); }catch(e){} });
  await c.route(/tile\.(openstreetmap|opentopomap)\.org/,r=>r.fulfill({status:200,contentType:'image/png',body:Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==','base64')}));
  let ovq=0; await c.route(/overpass|maps\.mail\.ru/,r=>{ ovq++; if(/police/.test(decodeURIComponent(r.request().url()))) return r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({elements:[{type:'node',lat:49.61,lon:11.01,tags:{amenity:'police',name:'Polizeiinspektion Test',phone:'+49 9131 0'}},{type:'way',center:{lat:49.605,lon:11.02},tags:{amenity:'hospital',emergency:'yes',name:'Klinikum Test'}},{type:'node',lat:49.602,lon:11.03,tags:{amenity:'compressed_air'}}]})}); r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({elements:[{type:'way',center:{lat:49.62,lon:11.05},tags:{leisure:'pitch',cycling:'pump_track',name:'Pumpi'}},{type:'way',center:{lat:49.6,lon:11.0},tags:{landuse:'recreation_ground',name:'Bikepark Ochsenkopf'}}]})}); });
  let gpx='<?xml version="1.0"?><gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1"><trk><name>Linkrunde</name><trkseg>'; for(let i=0;i<120;i++) gpx+=`<trkpt lat="${(49.6+i*0.001).toFixed(6)}" lon="${(11.0+i*0.001).toFixed(6)}"><ele>${300+i}</ele></trkpt>`; gpx+='</trkseg></trk></gpx>';
  await c.route(/example-touren\.test\/.*\.gpx/,r=>r.fulfill({status:200,contentType:'application/gpx+xml',headers:{'access-control-allow-origin':'*'},body:gpx}));
  await c.route(/geschlossen\.test/,r=>r.abort());
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('pass: '+e.message)); await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(800);
  // Menü: kein „Rad prüfen“ mehr, dafür in der Garage
  let tab=await q.evaluate(()=>[...document.querySelectorAll('#tabs a')].map(a=>a.textContent.trim())); log('1 Menü:',tab.join(' | ')); if(tab.includes('Rad prüfen')) bad('„Rad prüfen“ noch im Menü'); if(tab.length!==5) bad('Menü hat nicht 5 Punkte');
  const g=await q.evaluate(()=>!!document.querySelector('[data-gpruefen]')); log('2 Garage-Eintrag Rad prüfen:',g); if(!g) bad('Rad prüfen fehlt in der Garage');
  await q.evaluate(()=>document.querySelector('[data-gpruefen]').click()); await q.waitForTimeout(700);
  let pr=await q.evaluate(()=>({h:(document.querySelector('h1')||{}).textContent,back:!!document.querySelector('[data-gback]'),on:(document.querySelector('#tabs a.on')||{}).textContent,scan:!!document.getElementById('scanb')})); log('3 Prüfseite:',JSON.stringify(pr)); if(pr.h!=='Rad prüfen'||!pr.scan) bad('Prüfseite öffnet nicht'); if(!pr.back) bad('Zurück zur Garage fehlt'); if(!pr.on||pr.on.trim()!=='Garage') bad('Garage nicht markiert');
  await q.evaluate(()=>document.querySelector('[data-gback]').click()); await q.waitForTimeout(600);
  // Rad anlegen
  await q.click('#regb'); await q.click('#rgall'); await q.fill('#rb','Canyon'); await q.fill('#rm','Grail'); await q.fill('#rf','U'+Date.now()%100000); await q.check('#rx'); await q.click('#rg button.btn:not(#rfscan)'); await q.waitForTimeout(1300);
  const code=await q.evaluate(()=>mine()[0].code); await q.evaluate(c=>{ location.hash='#c='+c; },code); await q.waitForTimeout(1500);
  await q.evaluate(()=>document.querySelector('[data-tool="routes"]').click()); await q.waitForTimeout(500);
  // Direkter GPX-Link
  await q.evaluate(v=>{ document.querySelector('#trLk').value=v; },'https://example-touren.test/touren/linkrunde.gpx'); await q.evaluate(()=>document.querySelector('#trLkGo').click()); await q.waitForTimeout(1200);
  let r=await q.evaluate(c=>(X(c).routes||[]).map(t=>t.name+':'+t.src+':'+t.km),code); log('4 Link-Import:',r.join(', ')); if(!r.some(x=>/^Linkrunde:link:/.test(x))) bad('Tour per Link nicht übernommen');
  // Komoot-Link -> Anleitung, kein Abruf
  await q.evaluate(()=>document.querySelectorAll('.tpage').forEach(e=>e.remove())); await q.evaluate(()=>document.querySelector('[data-tool="routes"]').click()); await q.waitForTimeout(400);
  await q.evaluate(v=>{ document.querySelector('#trLk').value=v; },'https://www.komoot.com/de-de/tour/123456789'); await q.evaluate(()=>document.querySelector('#trLkGo').click()); await q.waitForTimeout(500);
  let t=await q.evaluate(()=>(document.getElementById('trLkOut')||{}).textContent||''); log('5 Komoot-Link:',t.slice(0,90)); if(!/GPX/.test(t)||!/Komoot/.test(t)) bad('Komoot-Anleitung fehlt');
  await q.evaluate(v=>{ document.querySelector('#trLk').value=v; },'https://geschlossen.test/tour.gpx'); await q.evaluate(()=>document.querySelector('#trLkGo').click()); await q.waitForTimeout(800);
  t=await q.evaluate(()=>(document.getElementById('trLkOut')||{}).textContent||''); log('6 Gesperrte Seite:',t.slice(0,70)); if(!/nicht zu|Download|Export/.test(t)) bad('Hinweis bei gesperrter Seite fehlt');
  // KML / TCX lesen, Export rund
  const k=await q.evaluate(c=>{ const kml='<?xml version="1.0"?><kml xmlns="http://www.opengis.net/kml/2.2"><Document><name>KML-Tour</name><Placemark><LineString><coordinates>11.0,49.6,300 11.01,49.61,310 11.02,49.62,320</coordinates></LineString></Placemark></Document></kml>';
    const a=trParseAny(kml); const T=X(c).routes[0]; const tcx=trTcx(T); const b=trParseAny(tcx); const rt=trGpxRoute(T); const d=new DOMParser().parseFromString(rt,'application/xml');
    return {kml:a&&a.pts.length+':'+a.name+':'+a.pts[0].join(','),tcx:b&&b.pts.length===T.pts.length,rte:d.getElementsByTagName('rtept').length,ok:!d.getElementsByTagName('parsererror').length}; },code);
  log('7 Formate:',JSON.stringify(k)); if(!k.kml||!/^3:KML-Tour:49.6,11,300$/.test(k.kml)) bad('KML falsch gelesen'); if(!k.tcx) bad('TCX-Export nicht wieder lesbar'); if(!(k.rte>=2&&k.ok)) bad('GPX-Route ungültig');
  const ex=await q.evaluate(c=>{ document.querySelectorAll('.tpage').forEach(e=>e.remove()); toolRouteView(c,X(c).routes[0],()=>{}); const p=[...document.querySelectorAll('.tpage')].pop(); return ['gpx','rte','tcx'].filter(x=>p.querySelector(`[data-tv="${x}"]`)).length; },code); log('8 Export-Knöpfe:',ex); if(ex!==3) bad('Export-Knöpfe fehlen');
  // Karte: Bikeparks sofort sichtbar, breite Suche
  await q.evaluate(()=>document.querySelectorAll('.tpage').forEach(e=>e.remove()));
  await q.evaluate(()=>{ const a=[...document.querySelectorAll('#tabs a')].find(a=>a.textContent.trim()==='Karte'); location.hash=a.getAttribute('href').split('#')[1]; }); await q.waitForTimeout(2600);
  const pk=await q.evaluate(()=>({n:document.querySelectorAll('.tr-park').length,lk:!!document.querySelector('[data-mplink] #trLk')})); log('9 Karte:',JSON.stringify(pk),'Abfragen:',ovq); const nb=await q.evaluate(()=>TR_BP.length); if(pk.n!==nb+2) bad('Bikeparks nicht automatisch auf der Karte');
  const hp=await q.evaluate(()=>({n:document.querySelectorAll('.tr-help').length,z:document.querySelector('[data-mpmap]')._map&&document.querySelector('[data-mpmap]')._map.getZoom(),chips:[...document.querySelectorAll('[data-l].on')].map(b=>b.dataset.l).join(',')})); log('10 Luft/Notaufnahme/Polizei:',JSON.stringify(hp)); if(hp.n!==3) bad('Luft, Notaufnahme, Polizei fehlen auf der Karte'); if(!pk.lk) bad('Link-Feld fehlt auf der Karte');
  const qs=await q.evaluate(()=>TRPARK_Q('1,2,3,4')); if(!/pump_track/.test(qs)||!/bike \?park/.test(qs)) bad('Bikepark-Suche zu eng');
  if(process.env.SHOT) await q.screenshot({path:'/home/claude/shots/Vorschau Karte Bikeparks.png'});
  const ov=await q.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
  log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
