// Paket 9: Verkaufsvorbereitung – Konfigurator „Was brauche ich?“, ROI-Rechner, Demo-Tour Werkstatt
// Bedienung wie ein Nutzer: über „Mehr“ → Verkaufsvorbereitung und die Knöpfe der Seiten
// (keine interne Schnittstelle wie früher F.ui()/ACT.dzCfgSet direkt).
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 const E=(f,a)=>p.evaluate(f,a);
 const klick=async(sel)=>{ const ok=await E(s=>{ const el=document.querySelector(s); if(!el) return false; el.click(); return true; },sel); if(!ok) bad('Knopf fehlt: '+sel); await p.waitForTimeout(300); return ok; };

 // 1 Konfigurator über „Mehr“ öffnen: 2 Mitarbeiter, Fitting an, 1 Standort → 149 €, Schulung 98 €
 await E(()=>window.__fitframe.go('mehr'));
 await p.waitForTimeout(350);
 await klick('[data-act="dzCfgGo"]');
 await klick('[data-act="dzCfgSet"][data-k="staff"][data-v="2"]');
 await klick('[data-act="dzCfgSet"][data-k="fit"][data-v="ja"]');
 await klick('[data-act="dzCfgSet"][data-k="loc"][data-v="1"]');
 let t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('1 Ergebnis:',/149,00/.test(t),'· zzgl. MwSt.:',/zzgl\. MwSt\./.test(t),'· Schulung 98,00:',/98,00/.test(t));
 if(!/Was brauche ich\?/.test(t)) bad('Seite „Was brauche ich?“ fehlt');
 if(!/149,00/.test(t)) bad('Preis 149,00 € mit Fitting fehlt');
 if(!/zzgl\. MwSt\./.test(t)) bad('Hinweis „zzgl. MwSt.“ fehlt');
 if(!/98,00/.test(t)) bad('Schulung 2 × 49 € = 98,00 € fehlt');

 // Fitting aus → 99 €
 await klick('[data-act="dzCfgSet"][data-k="fit"][data-v="nein"]');
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('2 ohne Fitting:',/99,00/.test(t));
 if(!/99,00/.test(t)) bad('Preis 99,00 € ohne Fitting fehlt');

 // 2 ROI über den Knopf auf der Konfigurator-Seite: Annahme ändern, Ergebnis rechnet mit
 await klick('[data-act="dzRoiGo"]');
 const setWo=async(v)=>{ await E(val=>{ const i=document.getElementById('roi_wo'); i.value=val; i.dispatchEvent(new Event('change',{bubbles:true})); },v); await p.waitForTimeout(250); };
 await setWo('8');
 const vor=await E(()=>{ const o=document.getElementById('roiOut'); return o?o.innerText.replace(/\s+/g,' '):''; });
 await setWo('20');
 const nach=await E(()=>{ const o=document.getElementById('roiOut'); return o?o.innerText.replace(/\s+/g,' '):''; });
 console.log('3 ROI vorher/nachher:',vor.slice(0,40),'→',nach.slice(0,40));
 if(!/gesparte Stunden je Monat/.test(nach)) bad('Ergebnis des ROI-Rechners fehlt');
 if(!vor||vor===nach) bad('ROI rechnet nicht neu');
 if(!/keine Zusage|Schätzung/.test(nach)) bad('Ehrlicher Hinweis zur Schätzung fehlt');

 // 3 Demo-Tour Werkstatt über den Knopf in der Werkstatt
 await E(()=>window.__fitframe.go('werkstatt'));
 await p.waitForTimeout(350);
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('4 Knopf Demo-Tour:',/Demo-Tour Werkstatt/.test(t));
 if(!/Demo-Tour Werkstatt/.test(t)) bad('Knopf „Demo-Tour Werkstatt“ fehlt');
 await klick('[data-act="dzDemoGo"]');
 await p.waitForTimeout(150);
 const tour=await E(()=>{ const e=document.getElementById('tour'); return e?e.innerText.replace(/\s+/g,' ').slice(0,160):''; });
 console.log('5 Tour:',tour.slice(0,70));
 if(!/Werkstatt-Alltag/.test(tour)) bad('Tour startet nicht beim Werkstatt-Schritt');
 const ov=await E(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
