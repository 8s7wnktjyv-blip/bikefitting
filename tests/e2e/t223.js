// v.252 FYF Ride: Übersicht, Vollbild-Fahrmodus, Missions-Einblendung, Layout ohne Überlappung.
// Prüft: Demo/Mission öffnen die 3D-Fahrt im Vollbild (Radcomputer unten rechts, Minimap unten
// links, Beenden oben links), Titel 3 Sekunden groß, "MISSION ERFÜLLT" am Ende, keine Werbesprüche,
// nichts überlappt auf PC, iPhone 12, iPad und Android-Tablet.
const {chromium}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const open=async opts=>{ const c=await b.newContext({locale:'de-DE',...opts}); const p=await c.newPage(); p.on('pageerror',e=>errs.push(e.message));
   await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS.fyfRide, null, {timeout:10000});
   await p.evaluate(()=>{ const f=window.__fitframe,s=f.S(); s.settings=s.settings||{}; s.settings.shopType='studio'; s.settings.mods=['fitting']; f.go('fyfRide',{noPush:true}); });
   await p.waitForSelector('.ride-root'); return [c,p]; };
 const clash=async(p,pairs)=>p.evaluate(list=>{
   const box=sel=>{ const el=document.querySelector(sel); if(!el) return null; const r=el.getBoundingClientRect(); return r.width>2&&r.height>2?{t:r.top,b:r.bottom,l:r.left,r:r.right}:null; };
   const hits=[]; for(const [a,c] of list){ const x=box(a), y=box(c); if(!x||!y) continue;
     const ox=Math.min(x.r,y.r)-Math.max(x.l,y.l), oy=Math.min(x.b,y.b)-Math.max(x.t,y.t); if(ox>2&&oy>2) hits.push(a+' / '+c); }
   return hits; },pairs);
 const state=async p=>p.evaluate(()=>{ const vis=sel=>{ const el=document.querySelector(sel); return !!el&&getComputedStyle(el).display!=='none'; };
   const hud=document.querySelector('.ride-hud');
   return {live:!!document.querySelector('.ride-root.ride-live-on'),scene:!!document.querySelector('#fyf-city-canvas'),
     hud:vis('.ride-hud'),map:vis('.ride-map'),elev:vis('.ride-elev'),exit:vis('[data-ride-action="beenden"]'),
     banner:document.querySelector('#fyf-ride-banner')?.classList.contains('on')||false,
     title:(document.querySelector('#fyf-city-title')?.textContent||'').trim(),
     power:document.querySelector('#fyf-ride-power')?.textContent,hr:document.querySelector('#fyf-ride-hr')?.textContent,
     cadence:document.querySelector('#fyf-ride-cadence')?.textContent,speed:document.querySelector('#fyf-ride-speed')?.textContent,
     distance:document.querySelector('#fyf-ride-distance')?.textContent,time:document.querySelector('#fyf-ride-time')?.textContent,
     slope:document.querySelector('#fyf-ride-slope')?.textContent,
     rect:(()=>{ const r=document.querySelector('.ride-city')?.getBoundingClientRect(); return r?{t:Math.round(r.top),l:Math.round(r.left),w:Math.round(r.width),h:Math.round(r.height),vw:innerWidth,vh:innerHeight}:null; })(),
     wide:document.documentElement.scrollWidth-innerWidth}; });

 // 1 Übersicht (PC): kurze Texte, kein Vollbild von selbst
 const [c,q]=await open({viewport:{width:1280,height:900}});
 const txt=await q.evaluate(()=>document.querySelector('.ride-root').innerText);
 if(/Dein Trainer|Deine Watt|REAL WATTS|FICTIONAL|CITY SERIES|NO LIMITS|GOLDEN HOUR|PALM COAST/i.test(txt)) bad('Werbesprüche entfernt');
 if((await state(q)).live) bad('Vollbild erst nach dem Start');
 let hits=await clash(q,[['.ride-toolbar .ride-session','.ride-mode'],['#fyf-ride-session','[data-ride-action="night"]'],['[data-ride-action="demo"]','[data-ride-action="night"]']]);
 console.log('Übersicht Überlappungen:',JSON.stringify(hits)); if(hits.length) bad('Übersicht ohne Überlappung');

 // 2 Demo startet das Vollbild mit Radcomputer
 await q.click('[data-ride-action="demo"]'); await q.waitForSelector('.ride-root.ride-live-on',{timeout:5000}); await q.waitForTimeout(1100);
 let s=await state(q); console.log('Vollbild:',JSON.stringify({hud:s.hud,map:s.map,elev:s.elev,exit:s.exit,rect:s.rect,pw:s.power,hr:s.hr}));
 if(!s.live||!s.scene) bad('3D-Fahrt im Vollbild');
 if(!s.hud||!s.map||!s.exit) bad('Vollbild zeigt Radcomputer, Minimap und Beenden');
 if(!s.rect||Math.abs(s.rect.w-s.rect.vw)>3||Math.abs(s.rect.h-s.rect.vh)>3||s.rect.t!==0||s.rect.l!==0) bad('3D-Fahrt füllt den Bildschirm');
 if(!/\d/.test(s.power||'')||!/\d/.test(s.hr||'')||!/\d/.test(s.speed||'')||!/\d/.test(s.distance||'')||!/\d/.test(s.slope||'')) bad('Radcomputer zeigt Watt, Puls, Tempo, Distanz, Steigung');
 console.log('Radcomputer:',JSON.stringify({watt:s.power,puls:s.hr,tritt:s.cadence,tempo:s.speed,zeit:s.time,steigung:s.slope}));
 hits=await clash(q,[['[data-ride-action="beenden"]','.ride-hud'],['.ride-map','.ride-hud']]);
 console.log('Vollbild Überlappungen:',JSON.stringify(hits)); if(hits.length) bad('Vollbild ohne Überlappung');
 if(s.wide>3) bad('Vollbild ohne Querscrollen');
 await q.click('[data-ride-action="beenden"]'); await q.waitForTimeout(600);
 if((await state(q)).live) bad('Beenden führt zurück zur Übersicht');

 // 3 Mission: Titel 3 Sekunden groß, am Ende "MISSION ERFÜLLT"
 await q.click('[data-ride-action="select-mission"][data-mission="pier-sprint"]'); await q.waitForTimeout(400);
 await q.click('[data-ride-action="start-mission"]'); await q.waitForSelector('.ride-root.ride-live-on',{timeout:5000}); await q.waitForTimeout(500);
 s=await state(q); console.log('Einblendung Start:',JSON.stringify({on:s.banner,title:s.title}));
 if(!s.banner||!/PIER SPRINT/i.test(s.title)) bad('Missionstitel wird groß eingeblendet');
 await q.waitForTimeout(3200);
 s=await state(q); console.log('Einblendung nach 3 s:',s.banner); if(s.banner) bad('Einblendung nach 3 Sekunden aus');
 await q.waitForTimeout(1400);
 await q.click('[data-ride-action="beenden"]'); await q.waitForTimeout(600);
 s=await state(q); console.log('Einblendung Ende:',JSON.stringify({on:s.banner,title:s.title}));
 if(!s.banner||!/MISSION ERFÜLLT/i.test(s.title)) bad('"MISSION ERFÜLLT" wird eingeblendet');
 await q.waitForTimeout(3400);
 if((await state(q)).live) bad('Nach dem Missionsende zurück zur Übersicht');
 const notes=await q.evaluate(()=>window.__fitframe.ride.sessions().flatMap(x=>x.liveNotes||[]).filter(n=>n&&n.kind==='fyfRide').length);
 console.log('Live-Notizen:',notes); if(notes<1) bad('Mission als Live-Notiz gesichert');
 await c.close();

 // 4 iPhone 12, iPad und Android-Tablet: Layout und Vollbild ohne Überlappung
 const sizes=[{name:'iPhone 12',o:{viewport:{width:390,height:844},hasTouch:true,isMobile:true,deviceScaleFactor:2}},{name:'iPad',o:{viewport:{width:820,height:1180},hasTouch:true}},{name:'Android-Tablet',o:{viewport:{width:800,height:1280},hasTouch:true,isMobile:true}}];
 for(const size of sizes){
   const [cc,pp]=await open(size.o);
   const o=await clash(pp,[['.ride-toolbar .ride-session','.ride-mode'],['#fyf-ride-session','[data-ride-action="night"]']]);
   console.log(size.name+' Übersicht:',JSON.stringify(o)); if(o.length) bad(size.name+': Übersicht überlappt');
   await pp.click('[data-ride-action="demo"]'); await pp.waitForSelector('.ride-root.ride-live-on',{timeout:5000}); await pp.waitForTimeout(900);
   const f=await clash(pp,[['[data-ride-action="beenden"]','.ride-hud'],['.ride-map','.ride-hud']]); const st=await state(pp);
   console.log(size.name+' Vollbild:',JSON.stringify({hits:f,wide:st.wide,hud:st.hud,map:st.map}));
   if(f.length) bad(size.name+': Vollbild überlappt'); if(!st.hud||!st.map) bad(size.name+': Radcomputer und Minimap sichtbar'); if(st.wide>3) bad(size.name+': kein Querscrollen');
   await cc.close();
 }
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
