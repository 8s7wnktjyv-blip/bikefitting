// v.262 FYF Ride: Abschluss-Test – Quer-/Hochformat, Vollbild, FPS-Messung.
// Schreibt Screenshots nach /tmp (fyf-ride-quer.png, fyf-ride-hoch.png) und
// druckt die gemessenen FPS. Kein Absturz, wenn Screenshots nicht erlaubt sind.
const {chromium}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const ready=async p=>{ const ok=()=>!!(window.__fitframe&&window.__fitframe.VIEWS&&window.__fitframe.VIEWS.fyfRide&&window.__fitframe.S);
   try { await p.waitForFunction(ok, null, {timeout:15000}); } catch (e) { await p.reload(); await p.waitForFunction(ok, null, {timeout:20000}); } };
 const open=async opts=>{ const c=await b.newContext({locale:'de-DE',...opts}); const p=await c.newPage(); p.on('pageerror',e=>errs.push(e.message));
   await p.goto(BASE+'/index.html'); await ready(p);
   await p.evaluate(()=>{ const f=window.__fitframe,s=f.S(); s.settings=s.settings||{}; s.settings.shopType='studio'; s.settings.mods=['fitting']; f.go('fyfRide',{noPush:true}); });
   await p.waitForSelector('.ride-root'); return [c,p]; };
 const fps=async p=>p.evaluate(()=>new Promise(ok=>{ let n=0, t0=performance.now();
   const tick=()=>{ n++; if(performance.now()-t0<2000) requestAnimationFrame(tick); else ok(Math.round(n*1000/(performance.now()-t0))); };
   requestAnimationFrame(tick); }));
 const shot=async(p,name)=>{ try { await p.screenshot({path:'/tmp/'+name}); console.log('Screenshot: /tmp/'+name); } catch (e) { console.log('Screenshot nicht möglich: '+name); } };

 // Querformat (iPhone 12 quer / PC)
 const [cq,q]=await open({viewport:{width:844,height:390},hasTouch:true});
 await q.click('[data-ride-action="demo"]'); await q.waitForSelector('.ride-root.ride-live-on',{timeout:5000}); await q.waitForTimeout(1400);
 const hud=await q.evaluate(()=>{ const r=document.querySelector('.ride-hud')?.getBoundingClientRect();
   return {w:Math.round(r?.width||0),h:Math.round(r?.height||0),beenden:!!document.querySelector('[data-ride-action="beenden"]'),karte:!!document.querySelector('.ride-map canvas'),hudVisible:getComputedStyle(document.querySelector('.ride-hud')).display!=='none'}; });
 console.log('Querformat:',JSON.stringify(hud));
 if(!hud.hudVisible||!hud.beenden||!hud.karte) bad('Querformat: HUD, Beenden und Karte vorhanden');
 if(hud.h>90) bad('Querformat: HUD ist keine schmale Leiste');
 await q.waitForTimeout(700);
 const fq=await fps(q); console.log('FPS Querformat:',fq); if(fq<45) bad('Querformat unter 45 FPS ('+fq+')');
 await shot(q,'fyf-ride-quer.png'); await cq.close();

 // Hochformat (iPhone 12)
 const [ch,h]=await open({viewport:{width:390,height:844},hasTouch:true});
 await h.click('[data-ride-action="demo"]'); await h.waitForSelector('.ride-root.ride-live-on',{timeout:5000}); await h.waitForTimeout(1400);
 const hoch=await h.evaluate(()=>({beenden:!!document.querySelector('[data-ride-action="beenden"]'),karte:!!document.querySelector('.ride-map canvas')}));
 if(!hoch.beenden||!hoch.karte) bad('Hochformat: Beenden und Karte vorhanden');
 const fh=await fps(h); console.log('FPS Hochformat:',fh); if(fh<45) bad('Hochformat unter 45 FPS ('+fh+')');
 await shot(h,'fyf-ride-hoch.png'); await ch.close();

 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
