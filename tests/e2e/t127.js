// v.341: Keine persönlichen Kundendaten mehr fest in der App (früher fester Demo-Kunde).
// Vorhandene eigene Einträge bleiben erhalten und sind nicht gesperrt.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765'; const KEY='fitframe-demo-v3';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a);
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const p=await c.newPage(); p.on('pageerror',e=>errs.push(e.message)); p.on('dialog',d=>d.accept());
 await p.goto(BASE+'/index.html'); await p.waitForTimeout(1500);
 let r=await p.evaluate(K=>{ const S=JSON.parse(localStorage.getItem(K)||'{}'); return (S.customers||[]).map(x=>x.id+':'+x.name); },KEY);
 log('1 Frischer Start:',JSON.stringify(r));
 if(r.some(x=>x.startsWith('p-dominik'))) errs.push('Persönlicher Seed noch vorhanden');
 // Eigener vorhandener Eintrag mit alter ID bleibt und wird nicht neu gesperrt
 await p.evaluate(K=>{ const S=JSON.parse(localStorage.getItem(K)); S.customers.push({id:'p-dominik-boehm',name:'Eigener Eintrag',body:{},flex:{},tags:[]}); localStorage.setItem(K,JSON.stringify(S)); },KEY);
 await p.reload(); await p.waitForTimeout(1500);
 r=await p.evaluate(K=>{ const S=JSON.parse(localStorage.getItem(K)||'{}'); const cu=(S.customers||[]).filter(x=>x.id==='p-dominik-boehm'); return {n:cu.length,name:cu[0]&&cu[0].name}; },KEY);
 log('2 Vorhandener Eintrag bleibt:',JSON.stringify(r));
 if(r.n!==1||r.name!=='Eigener Eintrag') errs.push('Vorhandener Eintrag verändert/vervielfacht');
 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
