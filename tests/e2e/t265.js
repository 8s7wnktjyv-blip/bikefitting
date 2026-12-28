// v.322: Touren im Pass – Komoot/GPX-Import, Tour ansehen, Tour planen (BRouter, im Test nachgebildet), Kilometer zum Rad
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); }catch(e){} });
  // Karten-Kacheln und Routen-Server nachbilden (kein Internet im Test)
  await c.route(/tile\.(openstreetmap|opentopomap)\.org/,r=>r.fulfill({status:200,contentType:'image/png',body:Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==','base64')}));
  let brq=null; await c.route(/brouter\.de\/brouter/,r=>{ brq=r.request().url(); const u=new URL(brq); const ll=u.searchParams.get('lonlats').split('|').map(x=>x.split(',').map(Number));
    const co=[]; for(let i=0;i<ll.length-1;i++){ for(let k=0;k<=10;k++){ const t=k/10; co.push([ll[i][0]+(ll[i+1][0]-ll[i][0])*t,ll[i][1]+(ll[i+1][1]-ll[i][1])*t,300+k*5]); } }
    r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({type:'FeatureCollection',features:[{type:'Feature',properties:{'track-length':'12345','filtered ascend':'210','total-time':'2400'},geometry:{type:'LineString',coordinates:co}}]})}); });
  await c.route(/overpass/,r=>r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({elements:[{type:'way',center:{lat:49.62,lon:11.05},tags:{leisure:'sports_centre',sport:'mtb',name:'Bikepark Test'}},{type:'node',lat:49.6,lon:11.0,tags:{leisure:'track',sport:'pumptrack',name:'Pumptrack Uttenreuth'}}]})}));
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('pass: '+e.message)); await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(800);
  await q.click('#regb'); await q.click('#rgall'); await q.fill('#rb','Canyon'); await q.fill('#rm','Grail'); await q.fill('#rf','U'+Date.now()%100000); await q.check('#rx'); await q.click('#rg button.btn:not(#rfscan)'); await q.waitForTimeout(1300);
  const code=await q.evaluate(()=>mine()[0].code); await q.evaluate(c=>{ location.hash='#c='+c; },code); await q.waitForTimeout(1500);
  const has=await q.evaluate(()=>!!document.querySelector('[data-tool="routes"]')); log('1 Knopf Touren:',has); if(!has) bad('Kein Knopf „Touren“');
  await q.evaluate(()=>document.querySelector('[data-tool="routes"]').click()); await q.waitForTimeout(500);
  // Komoot-GPX importieren
  let gpx='<?xml version="1.0"?><gpx version="1.1" creator="https://www.komoot.de" xmlns="http://www.topografix.com/GPX/1/1"><metadata><name>Walberla-Runde</name></metadata><trk><name>Walberla-Runde</name><trkseg>';
  for(let i=0;i<400;i++){ const a=i/400*Math.PI*2; gpx+=`<trkpt lat="${(49.65+Math.sin(a)*0.05).toFixed(6)}" lon="${(11.1+Math.cos(a)*0.08).toFixed(6)}"><ele>${(320+Math.sin(a*3)*60).toFixed(1)}</ele></trkpt>`; }
  gpx+='</trkseg></trk></gpx>';
  await q.setInputFiles('#trFile',{name:'Walberla-Runde.gpx',mimeType:'application/gpx+xml',buffer:Buffer.from(gpx)}); await q.waitForTimeout(1200);
  let r=await q.evaluate(c=>{ const L=X(c).routes||[]; const p=[...document.querySelectorAll('.tpage')].pop(); return {n:L.length,name:L[0]&&L[0].name,src:L[0]&&L[0].src,km:L[0]&&L[0].km,up:L[0]&&L[0].up,pts:L[0]&&L[0].pts.length,title:p&&p.querySelector('h1').textContent,map:!!(p&&p.querySelector('.leaflet-container')),elev:!!(p&&p.querySelector('.tr-elev'))}; },code);
  log('2 Import:',JSON.stringify(r)); if(r.n!==1||r.src!=='komoot') bad('Komoot-Tour nicht übernommen'); if(!(r.km>30&&r.km<45)) bad('Länge falsch (erwartet ca. 37 km)'); if(!(r.up>150)) bad('Höhenmeter fehlen'); if(!(r.pts<400)) bad('Punkte nicht ausgedünnt'); if(!r.map) bad('Karte fehlt in der Tour-Ansicht'); if(!r.elev) bad('Höhenprofil fehlt');
  // Kilometer zum Rad
  q.on('dialog',d=>d.accept()); const km0=await q.evaluate(c=>X(c).km||0,code);
  await q.evaluate(()=>[...document.querySelectorAll('[data-tv="ride"]')].pop().click()); await q.waitForTimeout(300); await q.click('.sheet [data-ok]'); await q.waitForTimeout(500);
  const km1=await q.evaluate(c=>X(c).km||0,code); log('3 km:',km0,'→',km1); if(!(km1-km0>30)) bad('Kilometer nicht zum Rad addiert');
  // GPX-Export erzeugt gültige Datei
  const g2=await q.evaluate(c=>{ const t=X(c).routes[0]; const x=trGpx(t); const p=trParseGpx(x); return p&&p.pts.length===t.pts.length&&p.name===t.name; },code); log('4 Export rund:',g2); if(!g2) bad('GPX-Export nicht wieder einlesbar');
  // Tour planen
  await q.evaluate(()=>document.querySelectorAll('.tpage').forEach(e=>e.remove())); await q.evaluate(()=>document.querySelector('[data-tool="routes"]').click()); await q.waitForTimeout(400);
  await q.evaluate(()=>[...document.querySelectorAll('[data-tr="plan"]')].pop().click()); await q.waitForTimeout(1500);
  await q.evaluate(()=>{ [...document.querySelectorAll('body > *')].filter(e=>!e.classList.contains('tpage')&&/Home-Bildschirm/.test(e.textContent)&&getComputedStyle(e).position==='fixed').forEach(e=>e.remove()); });
  const box=await q.evaluate(()=>{ const m=[...document.querySelectorAll('.tr-plan')].pop(); m.scrollIntoView({block:'center'}); const r=m.getBoundingClientRect(); return {x:r.x,y:r.y,w:r.width,h:r.height}; }); await q.waitForTimeout(300);
  const b2=await q.evaluate(()=>{ const r=[...document.querySelectorAll('.tr-plan')].pop().getBoundingClientRect(); return {x:r.x,y:r.y,w:r.width,h:r.height}; });
  await q.touchscreen.tap(b2.x+b2.w*0.3,b2.y+b2.h*0.4); await q.waitForTimeout(600); await q.touchscreen.tap(b2.x+b2.w*0.7,b2.y+b2.h*0.6); await q.waitForTimeout(1200);
  r=await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); return {km:p.querySelector('[data-k="km"]').textContent,up:p.querySelector('[data-k="up"]').textContent,save:!p.querySelector('[data-pa="save"]').disabled,wp:p.querySelectorAll('.tr-wp').length}; });
  log('5 Planen:',JSON.stringify(r),'Profil:',brq&&new URL(brq).searchParams.get('profile')); if(r.km!=='12,3') bad('Route nicht berechnet'); if(!r.save) bad('Speichern nicht möglich'); const want=await q.evaluate(c=>trProfFor(c)+'|'+bikeType(c),code); log('  Radtyp:',want); if(brq&&new URL(brq).searchParams.get('profile')!==want.split('|')[0]) bad('Profil passt nicht zum Radtyp');
  if(process.env.SHOT) await q.screenshot({path:'/home/claude/shots/Vorschau Tour planen.png'});
  await q.fill('#tpNm','Testrunde'); await q.evaluate(()=>[...document.querySelectorAll('[data-pa="save"]')].pop().click()); await q.waitForTimeout(500);
  const n=await q.evaluate(c=>(X(c).routes||[]).map(t=>t.name+':'+t.src),code); log('6 Gespeichert:',n.join(', ')); if(!n.includes('Testrunde:plan')) bad('Geplante Tour nicht gespeichert');
  // Bikeparks
  await q.evaluate(()=>document.querySelectorAll('.tpage').forEach(e=>e.remove())); await q.evaluate(()=>document.querySelector('[data-tool="routes"]').click()); await q.waitForTimeout(400);
  await q.evaluate(()=>[...document.querySelectorAll('[data-tr="parks"]')].pop().click()); await q.waitForTimeout(2500);
  if(process.env.SHOT) await q.screenshot({path:'/home/claude/shots/Vorschau Bikeparks.png'});
  const pk=await q.evaluate(()=>[...document.querySelectorAll('.tr-park')].length); log('7 Bikeparks auf Karte:',pk); const nb=await q.evaluate(()=>TR_BP.length); if(pk!==nb+2) bad('Bikeparks nicht angezeigt (feste Liste + OSM)');
  // v.323 Menüpunkt Karte
  await q.evaluate(()=>document.querySelectorAll('.tpage').forEach(e=>e.remove()));
  const tab=await q.evaluate(()=>[...document.querySelectorAll('#tabs a')].map(a=>a.textContent.trim())); log('8 Menü:',tab.join(' | ')); if(!tab.includes('Karte')) bad('Menüpunkt Karte fehlt');
  await q.evaluate(()=>{ const a=[...document.querySelectorAll('#tabs a')].find(a=>a.textContent.trim()==='Karte'); location.hash=a.getAttribute('href').split('#')[1]; }); await q.waitForTimeout(1800);
  const mp=await q.evaluate(()=>({map:!!document.querySelector('[data-mpmap] .leaflet-container, [data-mpmap].leaflet-container'),lines:document.querySelectorAll('[data-mpmap] path.leaflet-interactive').length,rows:document.querySelectorAll('[data-mpi]').length,on:(document.querySelector('#tabs a.on')||{}).textContent,cut:[...document.querySelectorAll('#tabs a')].some(a=>a.scrollWidth>a.clientWidth+1)}));
  log('9 Karte:',JSON.stringify(mp)); if(!mp.map) bad('Karte fehlt im Menüpunkt'); if(mp.lines<2) bad('Touren nicht auf der Karte'); if(mp.rows<2) bad('Tourenliste fehlt'); if(mp.on&&mp.on.trim()!=='Karte') bad('Menüpunkt nicht markiert'); if(mp.cut) bad('Menü-Beschriftung abgeschnitten');
  if(process.env.SHOT) await q.screenshot({path:'/home/claude/shots/Vorschau Karte.png'});
  const ov=await q.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
  log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
