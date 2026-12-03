// Aufgaben: Liste gemerkt, abends auf „Heute“, abhaken und neue Aufgabe anlegen
const {chromium,devices}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 const E=f=>p.evaluate(f);

 const n=await E(()=>window.__fitframe.S().tasks.length);
 console.log('1 Aufgaben gemerkt:',n);
 if(n<8) bad('Aufgabenliste wurde nicht angelegt ('+n+')');

 await E(()=>window.__fitframe.go('dashboard'));
 await p.waitForTimeout(300);
 let t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('2 heute fällig:',/Tests laufen lassen/.test(t));
 if(!/Tests laufen lassen/.test(t)) bad('Heute zeigt die fällige Aufgabe nicht');

 // abhaken
 const id=await E(()=>{ const F=window.__fitframe; const x=F.S().tasks.filter(t=>/Tests laufen lassen/.test(t.text))[0]; F.ACT.dzTaskDone({dataset:{id:x.id}}); return x.id; });
 await p.waitForTimeout(350);
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 const done=await E(()=>{ const F=window.__fitframe; const x=F.S().tasks.filter(t=>t.id===arguments[0]||true); return F.S().tasks.filter(t=>t.done).length; });
 console.log('3 abgehakt:',!/Tests laufen lassen/.test(t),'· erledigt gezählt:',done);
 if(/Tests laufen lassen/.test(t)) bad('Erledigte Aufgabe bleibt auf „Heute“');
 if(done<1) bad('Aufgabe wurde nicht als erledigt gespeichert');

 // neue Aufgabe
 await E(()=>window.__fitframe.go('aufgaben'));
 await p.waitForTimeout(300);
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 if(!/Offen ·/.test(t)) bad('Aufgabenseite fehlt');
 await E(()=>{ const f=document.querySelector('form[data-form="dzTask"]'); f.querySelector('#dz_t').value='Kasse beim Lieferanten anfragen'; f.querySelector('#dz_d').value=new Date().toISOString().slice(0,10); f.querySelector('#dz_n').value='Telefon 09131'; f.requestSubmit(); });
 await p.waitForTimeout(350);
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('4 neue Aufgabe:',/Kasse beim Lieferanten anfragen/.test(t));
 if(!/Kasse beim Lieferanten anfragen/.test(t)) bad('Neue Aufgabe fehlt');
 const auf=await E(()=>window.__fitframe.S().tasks.filter(t=>/Kasse beim Lieferanten/.test(t.text)).length);
 if(auf!==1) bad('Aufgabe nicht genau einmal gespeichert ('+auf+')');

 await E(()=>window.__fitframe.go('dashboard'));
 await p.waitForTimeout(300);
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('5 auf Heute:',/Kasse beim Lieferanten anfragen/.test(t));
 if(!/Kasse beim Lieferanten anfragen/.test(t)) bad('Neue Aufgabe steht nicht auf „Heute“');
 const ov=await E(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
