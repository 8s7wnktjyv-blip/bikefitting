// v.250 FYF Ride als eigener Menüpunkt: Desktop, Tablet, iPhone und Sitzungseinstieg.
const {chromium,devices}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 /* App kann beim ersten Aufruf noch laden: warten, sonst einmal neu laden. */
 const ready=async p=>{ const ok=()=>!!(window.__fitframe&&window.__fitframe.VIEWS&&window.__fitframe.VIEWS.fyfRide&&window.__fitframe.S&&window.__fitframe.S()&&window.__fitframe.S().settings);
   try { await p.waitForFunction(ok, null, {timeout:15000}); }
   catch(e){ await p.reload(); await p.waitForFunction(ok, null, {timeout:20000}); } };
 const desktop=await b.newContext({viewport:{width:1280,height:900},locale:'de-DE'}); const q=await desktop.newPage(); q.on('pageerror',e=>errs.push('Desktop: '+e.message));
 await q.goto(BASE+'/index.html'); await ready(q);
 await q.evaluate(()=>{ const f=window.__fitframe,s=f.S(); s.settings.shopType='haendler'; s.settings.mods=['quickfit','verkauf','werkstatt']; f.go('dashboard',{noPush:true}); });
 const side=await q.locator('#side [data-nav="fyfRide"]').evaluate(el=>({visible:!!(el.offsetWidth||el.offsetHeight),text:el.innerText,icon:!!el.querySelector('svg')})).catch(()=>null);
 console.log('Desktop-Menü:',JSON.stringify(side)); if(!side||!side.visible||!/FYF Ride/.test(side.text)||!side.icon) bad('FYF Ride ist als eigener Menüpunkt mit Icon sichtbar');
 await q.setViewportSize({width:820,height:1180});
 const tablet=await q.evaluate(()=>({display:getComputedStyle(document.querySelector('#bottomnav')).display,count:document.querySelectorAll('#bottomnav button').length,ride:!!document.querySelector('#bottomnav [data-nav="fyfRide"]')}));
 console.log('Tablet-Navigation:',JSON.stringify(tablet)); if(tablet.display==='none'||tablet.count!==6||!tablet.ride) bad('FYF Ride ist in der Tablet-Hauptnavigation sichtbar');
 await q.setViewportSize({width:1280,height:900});
 const sessionId=await q.evaluate(()=>{ const f=window.__fitframe,s=f.S(),ss=f.ride.sessions()[0]; if(!ss) return null; s.settings.shopType='studio'; delete s.settings.mods; f.ui.sess=ss.id; f.go('sitzung',{noPush:true}); return ss.id; });
 if(!sessionId) bad('Test-Fitting vorhanden');
 else {
   await q.waitForSelector('[data-ride-action="open-session"]');
   const entry=await q.locator('[data-ride-action="open-session"]').getAttribute('data-session');
   if(entry!==sessionId) bad('Mission starten ist an die aktuelle Sitzung gebunden');
   await q.click('[data-ride-action="open-session"]'); await q.waitForSelector('.ride-root');
   const selected=await q.locator('#fyf-ride-session').inputValue();
   console.log('Übernommene Sitzung:',selected); if(selected!==sessionId) bad('FYF Ride übernimmt die aktuelle Sitzung');
   await q.goBack(); await q.waitForFunction(()=>window.__fitframe.ui.route==='sitzung');
   if(await q.locator('[data-ride-action="open-session"]').count()!==1) bad('Zurücknavigation führt zur Sitzung zurück');
 }
 const ios=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const p=await ios.newPage(); p.on('pageerror',e=>errs.push('iPhone: '+e.message));
 await p.goto(BASE+'/index.html'); await ready(p);
 await p.evaluate(()=>{ const f=window.__fitframe,s=f.S(); s.settings.shopType='haendler'; s.settings.mods=['quickfit','verkauf','werkstatt']; f.go('dashboard',{noPush:true}); });
 const mobile=await p.evaluate(()=>({display:getComputedStyle(document.querySelector('#bottomnav')).display,count:document.querySelectorAll('#bottomnav button').length,ride:!!document.querySelector('#bottomnav [data-nav="fyfRide"]')}));
 console.log('iPhone-Navigation:',JSON.stringify(mobile)); if(mobile.display==='none'||mobile.count!==6||!mobile.ride) bad('FYF Ride ist in der iPhone-Hauptnavigation sichtbar');
 await p.click('#bottomnav [data-nav="fyfRide"]'); await p.waitForSelector('.ride-root');
 if(!await p.locator('[data-ride-action="demo"]').count()) bad('iPhone bietet den Demo-Ride an');
 await p.click('[data-ride-action="demo"]'); await p.waitForFunction(()=>/DEMO/.test(document.querySelector('.ride-mode')?.textContent||''));
 console.log('iPhone-Demo:',(await p.locator('.ride-mode').innerText()).trim());
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();