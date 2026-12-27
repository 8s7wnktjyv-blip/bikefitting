// Paket 6: Import – Zeilenfehler in der Vorschau, doppelte Kunden erkennen und zusammenführen
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 const E=f=>p.evaluate(f);

 // 1 Doppelte Kunden (gleiche E-Mail) anlegen
 await E(()=>{ const F=window.__fitframe, S=F.S();
  S.customers=[{id:'cA',name:'Anna Test',email:'anna@example.com',phone:'0171 1111111',since:'2026-01-01',body:{},est:[]},
    {id:'cB',name:'Anna Test',email:'ANNA@example.com',phone:'',since:'2026-03-01',body:{},est:[]},
    {id:'cC',name:'Bert Beispiel',email:'bert@example.com',phone:'0170 2222222',since:'2026-02-01',body:{},est:[]}];
  S.bikes=[{id:'bA',customerId:'cB',brand:'Canyon',model:'Grail',type:'Gravel'}];
  S.sessions=[]; S.workshop=[]; S.sales=[];
  F.save(); F.go('kunden'); });
 await p.waitForTimeout(350);
 let t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('1 Doppelte:',/Doppelte Kunden \(1\)/.test(t));
 if(!/Doppelte Kunden \(1\)/.test(t)) bad('Abschnitt „Doppelte Kunden (1)“ fehlt');

 // 2 Zusammenführen (mit Bestätigung im Fenster)
 await E(()=>window.__fitframe.ACT.dzMerge({dataset:{i:'0'}}));
 await p.waitForTimeout(250);
 t=await E(()=>document.getElementById('drawerBody').innerText.replace(/\s+/g,' '));
 console.log('2 Fenster:',/gibt es 2×/.test(t));
 if(!/gibt es 2×/.test(t)) bad('Fenster zeigt die Doppelten nicht');
 await E(()=>window.__fitframe.ACT.dzMergeGo({dataset:{i:'0'}}));
 await p.waitForTimeout(400);
 const st=await E(()=>{ const S=window.__fitframe.S(); return {n:S.customers.length,bike:S.bikes[0]&&S.bikes[0].customerId,ids:S.customers.map(c=>c.id)}; });
 console.log('3 danach:',JSON.stringify(st));
 if(st.n!==2) bad('Zwei Kunden erwartet ('+st.n+')');
 if(st.bike!=='cA') bad('Rad wurde nicht umgehängt ('+st.bike+')');
 if(st.ids.indexOf('cB')>=0) bad('Doppelter Eintrag ist noch da');

 // 4 Vorschau im Import mit Fehlern je Zeile
 await E(()=>{ const F=window.__fitframe; F.ACT.impOpen(); });
 await p.waitForTimeout(250);
 const csv='Name;E-Mail\nAnna Test;anna@example.com\n;leer@example.com\nBert Beispiel;bert@example.com\n';
 await p.setInputFiles('#im_f',{name:'kunden.csv',mimeType:'text/csv',buffer:Buffer.from(csv,'utf8')});
 await p.waitForTimeout(400);
 t=await E(()=>document.getElementById('drawerBody').innerText.replace(/\s+/g,' '));
 console.log('4 Vorschau:',/Vorschau \(erste 3 Zeilen\)/.test(t),'· Fehler je Zeile:',/Name fehlt/.test(t));
 if(!/Vorschau \(erste/.test(t)) bad('Vorschau der Zeilen fehlt');
 if(!/Name fehlt/.test(t)) bad('Fehler je Zeile (Name fehlt) fehlt');
 const ov=await E(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
