// v.254 Bikey Ride ist ein Modul: standardmäßig aus und kein Hauptmenüpunkt.
// Erreichbar über Mehr → Ladentyp & Module; die Fahrt selbst läuft unverändert.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const desktop=await b.newContext({viewport:{width:1280,height:900},locale:'de-DE'}); const q=await desktop.newPage(); q.on('pageerror',e=>errs.push('Desktop: '+e.message));
 await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS.fyfRide,null,{timeout:10000});

 // 1 Laden ohne Ride-Modul: weder Seitenmenü noch Hauptnavigation
 await q.evaluate(()=>{ const f=window.__fitframe,s=f.S(); s.settings.shopType='haendler'; s.settings.mods=['quickfit','verkauf','werkstatt']; f.save(); f.go('dashboard',{noPush:true}); });
 const off=await q.evaluate(()=>({side:!!document.querySelector('#side [data-nav="fyfRide"]'),nav:[...document.querySelectorAll('#bottomnav button')].map(x=>x.dataset.nav)}));
 console.log('1 ohne Modul:',JSON.stringify(off));
 if(off.side) bad('Bikey Ride steht ohne Modul im Seitenmenü');
 if(off.nav.includes('fyfRide')) bad('Bikey Ride steht in der Hauptnavigation');

 // 2 Modul einschalten → eigener Menüpunkt mit Icon
 await q.evaluate(()=>{ const f=window.__fitframe,s=f.S(); s.settings.mods=[...s.settings.mods,'ride']; f.save(); f.go('dashboard',{noPush:true}); });
 const on=await q.evaluate(()=>{ const e=document.querySelector('#side [data-nav="fyfRide"]'); return e?{visible:!!(e.offsetWidth||e.offsetHeight),text:e.innerText,icon:!!e.querySelector('svg')}:null; });
 console.log('2 mit Modul:',JSON.stringify(on)); if(!on||!on.visible||!/Bikey Ride/.test(on.text)||!on.icon) bad('Bikey Ride erscheint eingeschaltet als Menüpunkt mit Icon');

 // 3 Hauptnavigation bleibt ohne Modulpunkt
 await q.setViewportSize({width:820,height:1180});
 const tablet=await q.evaluate(()=>({display:getComputedStyle(document.querySelector('#bottomnav')).display,count:document.querySelectorAll('#bottomnav button').length,ride:!!document.querySelector('#bottomnav [data-nav="fyfRide"]')}));
 console.log('3 Tablet-Navigation:',JSON.stringify(tablet)); if(tablet.display==='none'||tablet.count!==5||tablet.ride) bad('Bikey Ride gehört nicht in die Hauptnavigation');
 await q.setViewportSize({width:1280,height:900});

 // 4 Sitzungseinstieg: „Mission starten“ bleibt an der Sitzung
 const sessionId=await q.evaluate(()=>{ const f=window.__fitframe,s=f.S(),ss=f.ride.sessions()[0]; if(!ss) return null; s.settings.shopType='studio'; s.settings.mods=['fitting']; f.ui.sess=ss.id; f.go('sitzung',{noPush:true}); return ss.id; });
 if(!sessionId) bad('Test-Fitting vorhanden');
 else {
   await q.waitForSelector('[data-ride-action="open-session"]');
   const entry=await q.locator('[data-ride-action="open-session"]').getAttribute('data-session');
   if(entry!==sessionId) bad('Mission starten ist an die aktuelle Sitzung gebunden');
   await q.click('[data-ride-action="open-session"]'); await q.waitForSelector('.ride-root');
   const selected=await q.locator('#fyf-ride-session').inputValue();
   console.log('4 Übernommene Sitzung:',selected); if(selected!==sessionId) bad('Bikey Ride übernimmt die aktuelle Sitzung');
   await q.goBack(); await q.waitForFunction(()=>window.__fitframe.ui.route==='sitzung');
   if(await q.locator('[data-ride-action="open-session"]').count()!==1) bad('Zurücknavigation führt zur Sitzung zurück');
 }

 // 5 iPhone: Fahrt läuft mit Demo-Werten
 const ios=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const p=await ios.newPage(); p.on('pageerror',e=>errs.push('iPhone: '+e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS.fyfRide,null,{timeout:10000});
 await p.evaluate(()=>{ const f=window.__fitframe,s=f.S(); s.settings.shopType='haendler'; s.settings.mods=['quickfit','verkauf','werkstatt']; f.save(); f.go('dashboard',{noPush:true}); });
 const mobile=await p.evaluate(()=>({count:document.querySelectorAll('#bottomnav button').length,kal:!!document.querySelector('#bottomnav [data-nav="termine"]'),plus:!!document.querySelector('#bottomnav [data-act="plusMenu"]'),ride:!!document.querySelector('#bottomnav [data-nav="fyfRide"]')}));
 console.log('5 iPhone-Navigation:',JSON.stringify(mobile)); if(mobile.count!==5||!mobile.kal||!mobile.plus||mobile.ride) bad('Untere Leiste am iPhone ist nicht Heute, Kalender, Kunden, Werkstatt und Plus');
 await p.evaluate(()=>window.__fitframe.go('fyfRide')); await p.waitForSelector('.ride-root');
 if(!await p.locator('[data-ride-action="demo"]').count()) bad('iPhone bietet den Demo-Ride an');
 await p.click('[data-ride-action="demo"]'); await p.waitForFunction(()=>/DEMO/.test(document.querySelector('.ride-mode')?.textContent||''));
 console.log('5 iPhone-Demo:',(await p.locator('.ride-mode').innerText()).trim());
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
