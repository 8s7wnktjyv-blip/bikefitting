// v.171: Kundenliste zeigt Handlungsbedarf am Namen (Nachkontrolle überfällig, offene Aufträge).
const {chromium}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const p=await (await b.newContext({viewport:{width:1300,height:800},locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message)); await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.T118,null,{timeout:20000});
 const r=await p.evaluate(()=>{ const F=window.__fitframe.T118; F.ui().route='kunden'; F.render(); const o={}; document.querySelectorAll('tr[data-act="openCustomer"]').forEach(tr=>{ const f=tr.querySelector('.cl-flags'); o[tr.querySelector('.avatar').nextElementSibling.firstElementChild.textContent]=f?f.innerText.replace(/\s+/g,' '):''; }); return o; }); log(JSON.stringify(r));
 const lena=Object.keys(r).find(k=>k.startsWith('Lena Hoffmann')); if(!lena||!/Nachkontrolle überfällig/.test(r[lena]||'')) bad('Lena: Nachkontrolle'); if(!lena||!/Demo/.test(lena)) bad('Lena: Demo-Chip am Namen');
 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
