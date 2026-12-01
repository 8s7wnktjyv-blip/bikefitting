// v.264 FYF Ride: Ladehinweis muss nach dem Start verschwinden (Beweis im Browser).
// Prüft: kein Element mit data-ride-loading mehr, „3D-Szene lädt" nicht sichtbar,
// Version 264 steht in der Ecke, HUD-Werte laufen danach weiter.
const {chromium}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const c=await b.newContext({viewport:{width:390,height:844},hasTouch:true,locale:'de-DE'});
 const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 await q.goto(BASE+'/index.html');
 await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS&&window.__fitframe.VIEWS.fyfRide&&window.__fitframe.S, null, {timeout:20000});
 await q.evaluate(()=>{ const f=window.__fitframe,s=f.S(); s.settings=s.settings||{}; s.settings.shopType='studio'; s.settings.mods=['fitting']; f.go('fyfRide',{noPush:true}); });
 await q.waitForSelector('.ride-root');
 const start=await q.evaluate(()=>({boxes:document.querySelectorAll('[data-ride-loading]').length,text:/3D-Szene lädt/.test(document.body.innerText),ver:document.querySelector('#fyf-ride-ver')?.textContent||''}));
 console.log('vor dem Start:',JSON.stringify(start));
 if(!start.boxes) bad('Ladehinweis fehlt vor dem Start');
 if(!/264/.test(start.ver)) bad('Version 264 nicht sichtbar ('+start.ver+')');
 await q.click('[data-ride-action="demo"]');
 await q.waitForSelector('.ride-root.ride-live-on',{timeout:5000});
 await q.waitForTimeout(2600);
 const after=await q.evaluate(()=>{
   const visible=[...document.querySelectorAll('[data-ride-loading]')].filter(el=>{ const r=el.getBoundingClientRect(); return r.width>2&&r.height>2; });
   const text=/3D-Szene lädt/.test(document.body.innerText);
   return {boxes:document.querySelectorAll('[data-ride-loading]').length,visible:visible.length,text,power:document.querySelector('#fyf-ride-power')?.textContent||''};
 });
 console.log('nach dem Start:',JSON.stringify(after));
 if(after.boxes) bad('Ladehinweis-Element bleibt nach dem Start ('+after.boxes+')');
 if(after.visible) bad('Ladehinweis bleibt sichtbar ('+after.visible+')');
 if(after.text) bad('Text „3D-Szene lädt" steht noch auf dem Bildschirm');
 if(!/\d/.test(after.power)) bad('HUD läuft nach dem Start nicht ('+after.power+')');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
