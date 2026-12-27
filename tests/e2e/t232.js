// Paket 1: Zahlungen zur Rechnung – Teilzahlung, Status „teilweise bezahlt“, Bar-Hinweis mit TSE, Karten-CSV mit Vorschau
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 const E=f=>p.evaluate(f);

 // Testrechnung anlegen und öffnen
 await E(()=>{ const F=window.__fitframe, S=F.S(); const inv={id:'inv-t232',no:'RE-2026-9001',date:'2026-12-01',serviceDate:'2026-12-01',due:'2026-12-15',mode:'brutto',type:'rechnung',status:'offen',created:'2026-12-01 10:00',items:[{name:'Fitting',qty:1,price:119}],buyer:{name:'Testkunde'},seller:{}}; S.invoices=[inv]; S.payments=[]; F.save(); F.go('rechnungen'); F.ACT.invOpen({dataset:{id:'inv-t232'}}); });
 await p.waitForTimeout(300);
 let t=await E(()=>document.getElementById('drawerBody').innerText.replace(/\s+/g,' '));
 console.log('1 Formular:',/Zahlung erfassen/.test(t),'· Bar-Hinweis TSE:',/Ladenkasse mit TSE/.test(t));
 if(!/Zahlung erfassen/.test(t)) bad('Zahlungsformular fehlt');
 if(!/Ladenkasse mit TSE/.test(t)) bad('Hinweis zur Ladenkasse mit TSE fehlt');

 // Teilzahlung 50 € bar
 await E(()=>{ const f=document.querySelector('#drawerBody form[data-form="payAdd"]'); f.querySelector('#pa_a').value='50'; f.querySelector('#pa_k').value='Anzahlung'; f.requestSubmit(); });
 await p.waitForTimeout(350);
 t=await E(()=>document.getElementById('drawerBody').innerText.replace(/\s+/g,' '));
 console.log('2 nach Teilzahlung:',/teilweise bezahlt/.test(t),'· offen 69,00:',/69,00/.test(t));
 if(!/teilweise bezahlt/.test(t)) bad('Status „teilweise bezahlt“ fehlt');
 if(!/69,00/.test(t)) bad('offener Rest 69,00 € fehlt');

 // Karten-CSV: eine Zeile mit Rechnungsnummer, eine ohne Treffer
 await E(()=>window.__fitframe.ACT.payImport());
 await p.waitForTimeout(250);
 const csv='Datum;Betrag;Verwendungszweck\n02.12.2026;69,00;RE-2026-9001 Fitting\n02.12.2026;99,00;Unbekannt\n';
 await p.setInputFiles('#dzpay_f',{name:'karte.csv',mimeType:'text/csv',buffer:Buffer.from(csv,'utf8')});
 await p.waitForTimeout(400);
 t=await E(()=>document.getElementById('drawerBody').innerText.replace(/\s+/g,' '));
 console.log('3 Vorschau:',/Diese Zahlung gehört zu Rechnung RE-2026-9001/.test(t));
 if(!/Diese Zahlung gehört zu Rechnung RE-2026-9001/.test(t)) bad('Zuordnung über die Rechnungsnummer fehlt');
 if(!/Vorschau/.test(t)) bad('Vorschau fehlt');

 // Buchen (nur bestätigte Zeile)
 await E(()=>window.__fitframe.ACT.dzPayBook());
 await p.waitForTimeout(400);
 const st=await E(()=>{ const F=window.__fitframe, S=F.S(); const inv=S.invoices.find(i=>i.id==='inv-t232'); return {n:(S.payments||[]).length,sum:Math.round((S.payments||[]).reduce((a,x)=>a+Number(x.amount||0),0)*100)/100,status:inv&&inv.status}; });
 console.log('4 gebucht:',JSON.stringify(st));
 if(st.n!==2) bad('Zwei Zahlungen erwartet ('+st.n+')');
 if(st.sum!==119) bad('Summe 119,00 erwartet ('+st.sum+')');
 if(st.status!=='bezahlt') bad('Rechnung sollte bezahlt sein ('+st.status+')');

 // Kasse/TSE ehrlich als nicht angebunden
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('5 Kasse:',/Kasse, Zahlungen & TSE/.test(t),'· nicht angebunden:',/nicht angebunden/.test(t));
 if(!/Kasse, Zahlungen & TSE/.test(t)) bad('Kassen-Abschnitt fehlt');
 if(!/nicht angebunden/.test(t)) bad('Hinweis „nicht angebunden“ fehlt');
 const ov=await E(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
