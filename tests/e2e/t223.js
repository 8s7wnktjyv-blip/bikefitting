// v.249 Bikey Ride: Demo-Werte, Missionen und strukturierte Live-Notizen.
const {chromium}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const c=await b.newContext({viewport:{width:1280,height:900},locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS.fyfRide, null, {timeout:10000});
 await q.evaluate(()=>window.__fitframe.go('fyfRide')); await q.waitForSelector('.ride-root');
 if(!await q.locator('#fyf-city-canvas').count()) bad('3D-Viewport vorhanden');
 await q.click('[data-ride-action="demo"]'); await q.waitForFunction(()=>/\d/.test(document.querySelector('#fyf-ride-power')?.textContent||'')&&/\d/.test(document.querySelector('#fyf-ride-cadence')?.textContent||''),null,{timeout:20000}).catch(()=>{});
 const live=await q.evaluate(()=>({power:document.querySelector('#fyf-ride-power')?.textContent,cadence:document.querySelector('#fyf-ride-cadence')?.textContent,active:document.querySelector('.ride-mode')?.textContent||''}));
 console.log('Demo:',JSON.stringify(live)); if(!/\d/.test(live.power||'')) bad('Demo-Leistung wird live aktualisiert'); if(!/\d/.test(live.cadence||'')) bad('Demo-Trittfrequenz wird live aktualisiert');
 await q.click('[data-ride-action="start-mission"]'); await q.waitForSelector('[data-ride-action="finish-mission"]'); await q.click('[data-ride-action="finish-mission"]'); await q.waitForFunction(()=>!!document.querySelector('.ride-report'),null,{timeout:20000}).catch(()=>{});
 const report=await q.evaluate(()=>{const f=window.__fitframe, ss=f.ride.sessions(), n=ss.flatMap(s=>s.liveNotes||[]).filter(x=>x&&x.kind==='fyfRide'); return {visible:!!document.querySelector('.ride-report'),count:n.length,title:n.length&&n[n.length-1].report.title};});
 console.log('Live-Notiz:',JSON.stringify(report)); if(!report.visible||report.count<1||!report.title) bad('Mission als Vorher/Nachher-Notiz in der Sitzung gespeichert');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
