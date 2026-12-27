// Paket 4: Cloud – kein Zwang. Hinweis nur bei eigenen Kunden, „Später“ blendet ihn aus, App läuft ohne Cloud
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 const E=f=>p.evaluate(f);

 const ready=await E(()=>{ try{ return typeof window.__fitframe==='object'; }catch(e){ return false; } });
 if(!ready) bad('App startet nicht ohne Cloud');
 await E(()=>{ const F=window.__fitframe, S=F.S(); S.customers.push({id:'own1',name:'Eigener Kunde',email:'',phone:'',consent:true,body:{},flex:{},est:[],tags:[]}); F.save(); F.go('dashboard'); });
 await p.waitForTimeout(300);
 let t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('1 Heute mit Hinweis:',/Für mehrere Geräte und Mitarbeiter/.test(t),/Cloud einrichten/.test(t));
 if(!/Für mehrere Geräte und Mitarbeiter: Cloud einrichten/.test(t)) bad('Cloud-Hinweis auf „Heute“ fehlt');
 if(!/Später/.test(t)) bad('Knopf „Später“ fehlt');

 await E(()=>window.__fitframe.ACT.dzCloudLater());
 await p.waitForTimeout(350);
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 const flag=await E(()=>!!(window.__fitframe.S().settings||{}).cloudAsk);
 console.log('2 nach Später:',! /Für mehrere Geräte und Mitarbeiter: Cloud einrichten/.test(t),'· gemerkt:',flag);
 if(/Für mehrere Geräte und Mitarbeiter: Cloud einrichten/.test(t)) bad('Hinweis bleibt nach „Später“ sichtbar');
 if(!flag) bad('Entscheidung „Später“ wird nicht gespeichert');

 // Ohne Cloud bleibt alles bedienbar
 await E(()=>window.__fitframe.go('kunden'));
 await p.waitForTimeout(300);
 const n=await E(()=>window.__fitframe.S().customers.length);
 console.log('3 Kunden ohne Cloud:',n);
 if(!(n>0)) bad('Kundenliste ohne Cloud leer');
 const ov=await E(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
