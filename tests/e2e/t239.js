// Kopfzeilen und Filter: nichts wird abgeschnitten, kein seitliches Scrollen (iPhone 390 px)
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 const E=f=>p.evaluate(f);
 const W=await E(()=>innerWidth); console.log('0 Breite:',W);

 const routen=['dashboard','kunden','fahrraeder','termine','rechnungen','lager','werkstatt','tafel','module','mehr','aufgaben','dzBrauche','dzRoi','geometrie'];
 for(const r of routen){
   await E(x=>window.__fitframe.go(x),r);
   await p.waitForTimeout(220);
   const o=await E(()=>document.documentElement.scrollWidth-innerWidth);
   if(o>1) bad('Seitliches Scrollen in „'+r+'“: '+o+' px zu breit');
 }

 // Kundenkopf: Suchfeld und „Kunde anlegen“ ganz sichtbar
 await E(()=>window.__fitframe.go('kunden'));
 await p.waitForTimeout(250);
 const k=await E(()=>{ const s=document.getElementById('custSearch'); const btn=[...document.querySelectorAll('#view [data-act="newCustomer"]')].pop();
   const f=e=>{ if(!e) return null; const r=e.getBoundingClientRect(); return {l:Math.round(r.left),r:Math.round(r.right),w:Math.round(r.width),h:Math.round(r.height)}; };
   return {s:f(s),btn:f(btn),W:innerWidth}; });
 console.log('1 Kundenkopf:',JSON.stringify(k));
 if(!k.s||!k.btn) bad('Suchfeld oder Knopf „Kunde anlegen“ fehlt');
 if(k.s&&(k.s.l<0||k.s.r>k.W+1)) bad('Suchfeld ragt heraus ('+k.s.l+'–'+k.s.r+' von '+k.W+')');
 if(k.btn&&(k.btn.l<0||k.btn.r>k.W+1)) bad('Knopf „Kunde anlegen“ ragt heraus ('+k.btn.l+'–'+k.btn.r+' von '+k.W+')');
 if(k.btn&&k.btn.h<44) bad('Knopf „Kunde anlegen“ kleiner als 44 px ('+k.btn.h+')');
 if(k.s&&k.s.h<44) bad('Suchfeld kleiner als 44 px ('+k.s.h+')');

 // Werkstatt und Rechnungen: Knopf im Kopf ganz sichtbar
 for(const [r,act] of [['werkstatt','newWO'],['rechnungen','invNew'],['tafel','openWO'],['lager','newItem']]){
   await E(x=>window.__fitframe.go(x),r);
   await p.waitForTimeout(200);
   const x=await E(a=>{ const btns=[...document.querySelectorAll('#view [data-act="'+a+'"]')];
     if(!btns.length) return {n:0};
     return {n:btns.length,bad:btns.map(b=>{ const r=b.getBoundingClientRect(); return r.left<-1||r.right>innerWidth+1||r.height<40; }).filter(Boolean).length}; },act);
   console.log('2 '+r+':',JSON.stringify(x));
   if(x.n&&x.bad) bad('Knopf in „'+r+'“ ragt heraus oder ist zu klein ('+x.bad+' von '+x.n+')');
 }

 const ov=await E(()=>document.documentElement.scrollWidth>innerWidth+1);
 if(ov) bad('Querscroll am Ende');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
