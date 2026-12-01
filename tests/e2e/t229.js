// v.267 FYF Ride Kurven: stetig über die Kachelgrenzen, Sprint gerade,
// jedes Objekt mit Abstand zur Fahrbahn (Warnung im Konsolen-Log geprüft).
const {chromium}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const c=await b.newContext({viewport:{width:390,height:844},hasTouch:true,locale:'de-DE'}); const q=await c.newPage();
 const warn=[]; q.on('console',m=>{ if(m.type()==='warning'&&/Fahrbahn/.test(m.text())) warn.push(m.text()); });
 q.on('pageerror',e=>errs.push(e.message));
 await q.goto(BASE+'/index.html');
 await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS&&typeof window.__fitRideCurve==='function', null, {timeout:20000});
 const cur=await q.evaluate(()=>{ const f=window.__fitRideCurve, C=[]; const step=220, n=10;
   for(let i=0;i<n;i++) C.push([f(i,0),f(i,step/2),f(i,step)]);
   let jump=0; for(let i=0;i<n;i++){ const nxt=C[(i+1)%n][0]; jump=Math.max(jump, Math.abs(C[i][2]-nxt)); }
   return {jump, sprint:[f(3,0),f(3,110),f(3,219)], mid:C[0][1]};
 });
 console.log('Kurven:',JSON.stringify(cur));
 if(!(Math.abs(cur.mid)>1)) bad('Kurve hat keinen seitlichen Versatz');
 if(cur.jump>0.05) bad('Knick an der Kachelgrenze ('+cur.jump.toFixed(3)+' m)');
 if(Math.max(...cur.sprint.map(Math.abs))>0.01) bad('Sprint ist nicht gerade');
 await q.evaluate(()=>{ const f=window.__fitframe,s=f.S(); s.settings=s.settings||{}; s.settings.shopType='studio'; s.settings.mods=['fitting']; f.go('fyfRide',{noPush:true}); });
 await q.waitForSelector('.ride-root');
 await q.click('[data-ride-action="demo"]'); await q.waitForSelector('.ride-root.ride-live-on',{timeout:5000});
 await q.waitForTimeout(6000);
 console.log('Warnungen:', warn.length?warn:'keine');
 if(warn.length) bad('Objekt zu nah an der Fahrbahn ('+warn[0]+')');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
