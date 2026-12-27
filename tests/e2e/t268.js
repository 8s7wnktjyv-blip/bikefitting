// v.326 Routenplaner: Profile (brouter.de-Namen), Ortssuche, Linie antippen = Punkt einfügen, Rückgängig/Vor, Untergrund/Wegart/Steigung, Rundtour, Unterwegs, Link teilen, Bearbeiten
const {chromium,devices}=require('playwright'); const LCSS=require('fs').readFileSync(__dirname+'/../../vendor/leaflet/leaflet.css','utf8'); /* Test-Server liefert CSS als octet-stream – hier wie live einbinden */ const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); }catch(e){} window.__shared=null; Object.defineProperty(navigator,'share',{value:o=>{ window.__shared=o.url; return Promise.resolve(); },configurable:true}); });
  await c.route(/tile|waymarkedtrails|cyclosm/,r=>r.fulfill({status:200,contentType:'image/png',body:Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==','base64')}));
  const H=(a,b)=>{ const R=6371000,r=Math.PI/180,x=Math.sin((b[1]-a[1])*r/2)**2+Math.cos(a[1]*r)*Math.cos(b[1]*r)*Math.sin((b[0]-a[0])*r/2)**2; return 2*R*Math.asin(Math.sqrt(x)); };
  const profs=[]; let brn=0;
  await c.route(/brouter\.de\/brouter/,r=>{ brn++; const u=new URL(r.request().url()); profs.push(u.searchParams.get('profile')); const ll=u.searchParams.get('lonlats').split('|').map(x=>x.split(',').map(Number));
    const co=[], msg=[['Longitude','Latitude','Elevation','Distance','CostPerKm','ElevCost','TurnCost','NodeCost','InitialCost','WayTags','NodeTags','Time','Energy']]; let len=0;
    for(let i=0;i<ll.length-1;i++){ for(let k=(i?1:0);k<=20;k++){ const t=k/20; const p=[ll[i][0]+(ll[i+1][0]-ll[i][0])*t,ll[i][1]+(ll[i+1][1]-ll[i][1])*t,300+(k<=10?k*12:120-(k-10)*2)]; if(co.length) len+=H(co[co.length-1],p); co.push(p);
      if(k===10) msg.push([String(Math.round(p[0]*1e6)),String(Math.round(p[1]*1e6)),'0','0','0','0','0','0','0','highway=primary surface=asphalt','','0','0']); if(k===20) msg.push([String(Math.round(p[0]*1e6)),String(Math.round(p[1]*1e6)),'0','0','0','0','0','0','0','highway=track tracktype=grade2','','0','0']); } }
    r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({type:'FeatureCollection',features:[{type:'Feature',properties:{'track-length':String(Math.round(len*1.25)),'filtered ascend':'300',messages:msg},geometry:{type:'LineString',coordinates:co}}]})}); });
  await c.route(/nominatim/,r=>r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify([{display_name:'Erlangen, Mittelfranken, Bayern, Deutschland',lat:'49.5897',lon:'11.0040'}])}));
  await c.route(/overpass/,r=>{ const q=decodeURIComponent(r.request().url()); const el=/drinking_water/.test(q)?[{type:'node',lat:49.6,lon:11.01,tags:{amenity:'drinking_water'}},{type:'node',lat:49.61,lon:11.02,tags:{amenity:'cafe',name:'Café Rad'}},{type:'node',lat:49.62,lon:11.03,tags:{shop:'bicycle',name:'Radl Huber'}}]:[];
    r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({elements:el})}); });
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('pass: '+e.message)); await q.goto(BASE+'/rad.html#karte&cfg='+cfg); await q.addStyleTag({content:LCSS}); await q.waitForTimeout(1500);
  const clean=()=>q.evaluate(()=>{ [...document.querySelectorAll('body > *')].filter(e=>!e.classList.contains('tpage')&&getComputedStyle(e).position==='fixed'&&e.id!=='tabs').forEach(e=>e.remove()); document.querySelectorAll('.sheet').forEach(e=>e.remove()); });
  await clean(); await q.evaluate(()=>document.querySelector('[data-mp="plan"]').click()); await q.waitForTimeout(1500); await clean();
  const P=()=>'.tpage:last-of-type ';
  let s=await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); return {ch:[...p.querySelectorAll('[data-p]')].map(b=>b.dataset.p),lay:!!p.querySelector('.leaflet-control-layers')}; }); log('1 Profile:',s.ch.join(','),'Ebenen:',s.lay);
  if(s.ch.length!==6||s.ch.includes('MTB')||!s.ch.includes('mtb')) bad('Profile falsch'); if(!s.lay) bad('Kartenebenen-Auswahl fehlt');
  // Ortssuche -> Start
  await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); p.querySelector('#tpQ').value='Erlangen'; p.querySelector('[data-pa="q"]').click(); }); await q.waitForTimeout(600);
  await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-g="s"]').click()); await q.waitForTimeout(500);
  let n=await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelectorAll('.tr-wp').length); log('2 Start per Suche:',n); if(n!==1) bad('Start aus Ortssuche nicht gesetzt');
  // zweiter Punkt per Tipp auf die Karte
  const box=await q.evaluate(()=>{ const m=[...document.querySelectorAll('.tr-plan')].pop(); m.scrollIntoView({block:'center'}); return 1; }); await q.waitForTimeout(300);
  const bb=await q.evaluate(()=>{ const r=[...document.querySelectorAll('.tr-plan')].pop().getBoundingClientRect(); return {x:r.x,y:r.y,w:r.width,h:r.height}; });
  await q.touchscreen.tap(bb.x+bb.w*0.85,bb.y+bb.h*0.2); await q.waitForTimeout(1300);
  s=await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); return {wp:p.querySelectorAll('.tr-wp').length,km:p.querySelector('[data-k="km"]').textContent,t:p.querySelector('[data-k="t"]').textContent,mix:p.querySelector('[data-tpmix]').textContent,el:p.querySelector('[data-trel]').textContent}; });
  log('3 Route:',JSON.stringify(s).slice(0,260)); if(s.wp!==2||s.km==='0') bad('Route nicht berechnet'); if(!/Asphalt/.test(s.mix)||!/Schotter/.test(s.mix)) bad('Untergrund fehlt'); if(!/Hauptstraße/.test(s.mix)) bad('Wegart fehlt'); if(!/Steilstes Stück/.test(s.el)) bad('Steigung fehlt'); if(!/h$/.test(s.t)) bad('Fahrzeit fehlt');
  // Profil MTB -> Server bekommt "mtb"
  await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-p="mtb"]').click()); await q.waitForTimeout(800); log('4 Profil an Server:',profs[profs.length-1]); if(profs[profs.length-1]!=='mtb') bad('MTB-Profil falsch an BRouter');
  // Farbmodus Untergrund
  await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-m="surf"]').click()); await q.waitForTimeout(300);
  const cols=await q.evaluate(()=>[...new Set([...[...document.querySelectorAll('.tr-plan')].pop().querySelectorAll('path.leaflet-interactive')].map(p=>p.getAttribute('stroke')))]); log('5 Farben Untergrund:',cols.join(' ')); if(cols.length<2) bad('Linie nicht nach Untergrund gefärbt');
  // Linie antippen -> Punkt einfügen
  await q.evaluate(()=>[...document.querySelectorAll('.tr-plan')].pop().scrollIntoView({block:'center'})); await q.waitForTimeout(400);
  const pt=await q.evaluate(()=>{ const p=[...[...document.querySelectorAll('.tr-plan')].pop().querySelectorAll('path.leaflet-interactive')][0]; const r=p.getBoundingClientRect(); return {x:r.x+r.width/2,y:r.y+r.height/2}; });
  await q.touchscreen.tap(pt.x,pt.y); await q.waitForTimeout(1200); n=await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelectorAll('.tr-wp').length); log('6 Punkt eingefügt:',n); if(n!==3) bad('Antippen der Linie fügt keinen Punkt ein');
  const lbl=await q.evaluate(()=>[...[...document.querySelectorAll('.tpage')].pop().querySelectorAll('.tr-wp')].map(e=>e.textContent).join('')); if(lbl!=='S1Z') bad('Punkt an falscher Stelle eingefügt: '+lbl);
  // Rückgängig / Vor
  await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-pa="undo"]').click()); await q.waitForTimeout(700); const u1=await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelectorAll('.tr-wp').length);
  await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-pa="redo"]').click()); await q.waitForTimeout(700); const u2=await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelectorAll('.tr-wp').length); log('7 Zurück/Vor:',u1,u2); if(u1!==2||u2!==3) bad('Rückgängig/Wiederholen');
  // Unterwegs
  await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-pa="poi"]').click()); await q.waitForTimeout(900); const poi=await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelectorAll('.tr-poi').length); log('8 Unterwegs:',poi); if(poi!==3) bad('Unterwegs-Punkte fehlen');
  // Link teilen
  await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-pa="share"]').click()); await q.waitForTimeout(300); const link=await q.evaluate(()=>window.__shared); log('9 Link:',String(link).slice(0,90)); if(!/#plan=[\d.,_]+&pp=mtb/.test(String(link))) bad('Teilen-Link fehlt');
  // Rundtour
  await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); p.querySelector('[data-tploop]').open=true; p.querySelector('#tpKm').value='30'; p.querySelector('#tpDir').value='90'; p.querySelector('[data-pa="gen"]').click(); }); await q.waitForTimeout(2500);
  s=await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); const w=[...p.querySelectorAll('.tr-wp')].map(e=>e.textContent); return {w:w.join(''),km:p.querySelector('[data-k="km"]').textContent,save:!p.querySelector('[data-pa="save"]').disabled,nm:p.querySelector('#tpNm').value}; });
  log('10 Rundtour:',JSON.stringify(s)); const km=parseFloat(s.km.replace(',','.')); if(s.w!=='S/Z123'||!s.save) bad('Rundtour nicht erzeugt'); if(!(km>24&&km<36)) bad('Rundtour-Länge weicht ab: '+km);
  if(process.env.SHOT){ await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-k="km"]').scrollIntoView({block:'start'})); await q.waitForTimeout(300); await q.screenshot({path:'/home/claude/shots/Planer unten1.png'}); await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-trel]').scrollIntoView({block:'start'})); await q.waitForTimeout(300); await q.screenshot({path:'/home/claude/shots/Planer unten2.png'}); }
  // Speichern und Bearbeiten
  await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); p.querySelector('#tpNm').value='Ostrunde'; p.querySelector('[data-pa="save"]').click(); }); await q.waitForTimeout(1200);
  const sv=await q.evaluate(()=>{ const B=mapBikes(); const L=trList(B[0].code); return L[0]&&{n:L[0].name,wp:(L[0].wp||[]).length,prof:L[0].prof,code:B[0].code}; }); log('11 Gespeichert:',JSON.stringify(sv)); if(!sv||sv.n!=='Ostrunde'||sv.wp!==5) bad('Rundtour nicht gespeichert');
  await q.evaluate(c=>{ document.querySelectorAll('.tpage').forEach(e=>e.remove()); toolRouteView(c,trList(c)[0],()=>{}); },sv.code); await q.waitForTimeout(800);
  await q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop().querySelector('[data-tv="edit"]').click()); await q.waitForTimeout(1500);
  s=await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); return {h:p.querySelector('h1').textContent,wp:p.querySelectorAll('.tr-wp').length,nm:p.querySelector('#tpNm').value}; }); log('12 Bearbeiten:',JSON.stringify(s)); if(s.h!=='Tour bearbeiten'||s.wp!==4||s.nm!=='Ostrunde') bad('Bearbeiten öffnet nicht richtig');
  if(process.env.SHOT) await q.screenshot({path:'/home/claude/shots/Vorschau Planer.png',fullPage:false});
  // Link in neuer Seite öffnen
  const q2=await c.newPage(); q2.on('pageerror',e=>errs.push('link: '+e.message)); await q2.goto(String(link).replace(/^https?:\/\/[^/]+/,BASE)); await q2.addStyleTag({content:LCSS}); await q2.waitForTimeout(2500);
  s=await q2.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); return p?{h:p.querySelector('h1').textContent,wp:p.querySelectorAll('.tr-wp').length,on:(p.querySelector('[data-p].on')||{}).dataset.p,hash:location.hash.slice(0,6)}:null; }); log('13 Link geöffnet:',JSON.stringify(s)); if(!s||s.wp!==3||s.on!=='mtb') bad('Geteilter Link öffnet die Tour nicht');
  const ov=await q.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
  log('BRouter-Abfragen:',brn,'Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
