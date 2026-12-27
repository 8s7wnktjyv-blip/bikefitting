// Paket 3: Lager – Bestellung je Lieferant mit CSV und E-Mail-Text, Veloconnect nur vorbereitet
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 const E=f=>p.evaluate(f);

 await E(()=>{ const F=window.__fitframe, S=F.S();
  S.suppliers=[{id:'sup1',name:'Großhandel A',email:'bestellung@example.com'},{id:'sup2',name:'Ohne E-Mail'}];
  S.inventory=[{sku:'K1',name:'Kette 11-fach',stock:1,min:4,ek:20,supplierId:'sup1'},{sku:'B1',name:'Bremsbeläge',stock:0,min:2,supplierId:'sup2'}];
  S.purchaseOrders=S.purchaseOrders||[]; F.save(); F.go('lager'); });
 await p.waitForTimeout(350);
 let t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('1 Abschnitt:',/Bestellung je Lieferant/.test(t),'· Knopf:',/E-Mail schreiben/.test(t));
 if(!/Bestellung je Lieferant/.test(t)) bad('Abschnitt „Bestellung je Lieferant“ fehlt');
 if(!/E-Mail schreiben/.test(t)) bad('Knopf „E-Mail schreiben“ fehlt');

 // E-Mail-Text für Lieferant mit Adresse
 await E(()=>{ const b=[...document.querySelectorAll('[data-act="dzOrderMail"]')].find(b=>b.dataset.sup==='sup1'); b.click(); });
 await p.waitForTimeout(300);
 // Titel steht im Drawer-Kopf (.drawer-h), Bestelltext in sichtbarer Textarea (value, nicht innerText)
 t=await E(()=>{ const h=document.querySelector('.drawer-h'); return h?h.innerText.replace(/\s+/g,' '):''; });
 const bestell=await E(()=>{ const ta=document.querySelector('#drawerBody textarea'); if(!ta) return {val:'',sichtbar:false}; const r=ta.getBoundingClientRect(); return {val:ta.value,sichtbar:r.width>0&&r.height>0&&getComputedStyle(ta).visibility!=='hidden'}; });
 const link=await E(()=>{ const a=document.querySelector('#drawerBody a[href^="mailto:"]'); return a?a.getAttribute('href').slice(0,60):''; });
 console.log('2 Bestellung:',/Bestellung an Großhandel A/.test(t),'· Mail-Link:',!!link,'· Artikel sichtbar:',/Kette 11-fach/.test(bestell.val)&&bestell.sichtbar);
 if(!/Bestellung an Großhandel A/.test(t)) bad('Bestellung für den Lieferanten fehlt');
 if(!link) bad('E-Mail-Link zum Lieferanten fehlt');
 if(!/Kette 11-fach/.test(bestell.val)) bad('Artikel im Bestelltext fehlt');
 else if(!bestell.sichtbar) bad('Bestelltext ist für Nutzer unsichtbar');

 // Lieferant ohne E-Mail: ehrlicher Hinweis statt Knopf
 await E(()=>{ window.__fitframe.closeDrawer(); const b=[...document.querySelectorAll('[data-act="dzOrderMail"]')].find(b=>b.dataset.sup==='sup2'); b.click(); });
 await p.waitForTimeout(300);
 t=await E(()=>document.getElementById('drawerBody').innerText.replace(/\s+/g,' '));
 console.log('3 ohne E-Mail:',/keine E-Mail beim Lieferanten/.test(t));
 if(!/keine E-Mail beim Lieferanten/.test(t)) bad('Hinweis „keine E-Mail beim Lieferanten“ fehlt');

 // Veloconnect: nur vorbereitet
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('4 Veloconnect:',/Veloconnect \(vorbereitet\)/.test(t),'· Abfrage folgt:',/Abfrage folgt/.test(t));
 if(!/Veloconnect \(vorbereitet\)/.test(t)) bad('Veloconnect-Abschnitt fehlt');
 if(!/Abfrage folgt/.test(t)) bad('Hinweis „Abfrage folgt“ fehlt');
 const ov=await E(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
