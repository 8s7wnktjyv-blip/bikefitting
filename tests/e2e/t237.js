// Paket 9: Verkaufsvorbereitung – Konfigurator „Was brauche ich?“, ROI-Rechner, Demo-Tour Werkstatt
const {chromium,devices}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 const E=f=>p.evaluate(f);

 // 1 Konfigurator: Fitting an → 149 €, Fitting aus → 99 €
 await E(()=>{ const F=window.__fitframe; F.ui().dzCfg={type:'haendler',staff:2,fit:'ja',loc:1}; F.go('dzBrauche'); });
 await p.waitForTimeout(300);
 let t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('1 Ergebnis:',/149,00/.test(t),'· zzgl. MwSt.:',/zzgl\. MwSt\./.test(t),'· Schulung 98,00:',/98,00/.test(t));
 if(!/Was brauche ich\?/.test(t)) bad('Seite „Was brauche ich?“ fehlt');
 if(!/149,00/.test(t)) bad('Preis 149,00 € mit Fitting fehlt');
 if(!/zzgl\. MwSt\./.test(t)) bad('Hinweis „zzgl. MwSt.“ fehlt');
 if(!/98,00/.test(t)) bad('Schulung 2 × 49 € = 98,00 € fehlt');

 await E(()=>window.__fitframe.ACT.dzCfgSet({dataset:{k:'fit',v:'nein'}}));
 await p.waitForTimeout(300);
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('2 ohne Fitting:',/99,00/.test(t));
 if(!/99,00/.test(t)) bad('Preis 99,00 € ohne Fitting fehlt');

 // 2 ROI: Annahme ändern, Ergebnis rechnet mit
 await E(()=>window.__fitframe.go('dzRoi'));
 await p.waitForTimeout(300);
 const vor=await E(()=>document.getElementById('roiOut').innerText.replace(/\s+/g,' '));
 await E(()=>{ const i=document.getElementById('roi_wo'); i.value='20'; i.dispatchEvent(new Event('change',{bubbles:true})); });
 await p.waitForTimeout(300);
 const nach=await E(()=>document.getElementById('roiOut').innerText.replace(/\s+/g,' '));
 console.log('3 ROI vorher/nachher:',vor.slice(0,40),'→',nach.slice(0,40));
 if(!/gesparte Stunden je Monat/.test(nach)) bad('Ergebnis des ROI-Rechners fehlt');
 if(vor===nach) bad('ROI rechnet nicht neu');
 if(!/keine Zusage|Schätzung/.test(nach)) bad('Ehrlicher Hinweis zur Schätzung fehlt');

 // 3 Demo-Tour Werkstatt
 await E(()=>window.__fitframe.go('werkstatt'));
 await p.waitForTimeout(300);
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('4 Knopf Demo-Tour:',/Demo-Tour Werkstatt/.test(t));
 if(!/Demo-Tour Werkstatt/.test(t)) bad('Knopf „Demo-Tour Werkstatt“ fehlt');
 await E(()=>window.__fitframe.ACT.dzDemoGo());
 await p.waitForTimeout(400);
 const tour=await E(()=>{ const e=document.getElementById('tour'); return e?e.innerText.replace(/\s+/g,' ').slice(0,120):''; });
 console.log('5 Tour:',tour.slice(0,70));
 if(!/Werkstatt-Alltag/.test(tour)) bad('Tour startet nicht beim Werkstatt-Schritt');
 const ov=await E(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
