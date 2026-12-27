// v.330: Rad im Rollentrainer – Wahoo KICKR ROLLR wählbar, Achshöhen → Neigung, Lot-/Winkelmaße werden auf waagerecht umgerechnet
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push('Seite: '+e.message));
 await q.goto(BASE+'/index.html'); await q.waitForTimeout(1500);
 const go=(tab,i)=>q.evaluate(([tab,i])=>{ const F=window.__fitframe.T118; const u=F.ui(); u.route='sitzung'; u.sess='s1'; u.sessTab=tab; u.wIdx=i; F.render(); },[tab,i]);
 const S1=()=>q.evaluate(()=>{ const s=window.__fitframe.T118.S().sessions.find(x=>x.id==='s1'); return JSON.parse(JSON.stringify({trainer:s.trainer,before:s.before})); });
 await go('ausgang',null); await q.waitForTimeout(300);
 let r=await q.evaluate(()=>({chips:[...document.querySelectorAll('[data-act="trainerType"]')].map(b=>b.textContent)})); log('1 Trainer-Auswahl:',r.chips.join(' | ')); if(!r.chips.some(x=>/KICKR ROLLR/.test(x))) bad('KICKR ROLLR nicht wählbar');
 await q.evaluate(()=>[...document.querySelectorAll('[data-act="trainerType"]')].find(b=>/ROLLR/.test(b.textContent)).click()); await q.waitForTimeout(300);
 r=await q.evaluate(()=>{ const d=[...document.querySelectorAll('details')].find(x=>/Rollentrainer/.test(x.querySelector('summary').textContent)); return {sum:d.querySelector('summary').textContent,txt:d.textContent}; }); log('2 ROLLR gewählt:',r.sum); if(!/ROLLR/.test(r.sum)||!/Reifengreifer/.test(r.txt)||!/zwei Rollen|beiden Rollen/.test(r.txt)) bad('ROLLR-Anleitung fehlt');
 // Ausgangswert Sattelversatz vorher setzen (Rohwert), dann Achshöhen: Hinterrad 20 mm höher
 const idx=await q.evaluate(()=>{ const L=[...document.querySelectorAll('.mgroup .li')]; const e=L.find(e=>/Sattelversatz/.test(e.textContent)); return Number(e.dataset.i); });
 await go('ausgang',idx); await q.waitForTimeout(300);
 r=await q.evaluate(()=>{ const x=document.querySelector('.wiz .lvlbox'); return x?x.textContent:''; }); log('3 Hinweis im Assistenten:',r.slice(0,60)); if(!/Rad-Lage noch nicht geprüft/.test(r)) bad('Hinweis Rad-Lage fehlt im Assistenten');
 await q.evaluate(()=>{ const set=(f,v)=>{ const e=document.querySelector(`.wiz .lvlbox [data-f="${f}"]`); e.value=v; e.dispatchEvent(new Event('change',{bubbles:true})); }; set('rear','340'); }); await q.waitForTimeout(200);
 await q.evaluate(()=>{ const e=document.querySelector(`.wiz .lvlbox [data-f="front"]`); e.value='320'; e.dispatchEvent(new Event('change',{bubbles:true})); }); await q.waitForTimeout(300);
 const th=await q.evaluate(()=>window.__fitframe.lvlTheta(window.__fitframe.T118.S().sessions.find(x=>x.id==='s1'))); log('4 Neigung:',th&&th.toFixed(2)+'°'); if(!(th>0.9&&th<1.4)) bad('Neigung falsch berechnet');
 r=await q.evaluate(()=>{ const x=document.querySelector('.wiz .lvlbox'); return x?x.textContent:''; }); if(!/umgerechnet/.test(r)) bad('Assistent zeigt Umrechnung nicht an');
 await q.evaluate(()=>{ document.getElementById('mc_saddleSetback').value='60'; const e2=document.getElementById('mc2_saddleSetback'); if(e2) e2.value='60'; document.getElementById('wizForm').requestSubmit(); }); await q.waitForTimeout(500);
 let s=await S1(); const e=s.before.saddleSetback; log('5 Sattelversatz:',JSON.stringify({raw:e&&e.raw,value:e&&e.value,lvl:e&&e.lvl})); if(!e||e.raw!==60||!(e.value>68&&e.value<80)) bad('Sattelversatz nicht auf waagerecht umgerechnet');
 // Sattelneigung: + θ
 const ti=await q.evaluate(()=>{ const s=window.__fitframe.T118.S().sessions.find(x=>x.id==='s1'); const en={key:'saddleTilt',value:-3,method:'Digitaler Winkelmesser',source:'gemessen'}; window.__fitframe.lvlFix(s,'saddleTilt',en); return en; }); log('6 Sattelneigung −3° →',ti.value); if(!(ti.value>-2.1&&ti.value<-1.7)) bad('Sattelneigung nicht umgerechnet');
 const kn=await q.evaluate(()=>{ const s=window.__fitframe.T118.S().sessions.find(x=>x.id==='s1'); const en={key:'kneeBDC',value:145}; window.__fitframe.lvlFix(s,'kneeBDC',en); return en.value; }); if(kn!==145) bad('Gelenkwinkel darf nicht umgerechnet werden');
 // Rad gerade stellen → Rohwert gilt wieder
 await go('ausgang',null); await q.waitForTimeout(200); await q.evaluate(()=>{ const e=document.getElementById('tr_f'); e.value='340'; e.dispatchEvent(new Event('change',{bubbles:true})); }); await q.waitForTimeout(300);
 s=await S1(); log('7 Nach Ausrichten:',JSON.stringify({raw:s.before.saddleSetback.raw,value:s.before.saddleSetback.value})); if(s.before.saddleSetback.value!==60||s.before.saddleSetback.raw!=null) bad('Nach dem Ausrichten nicht auf Rohwert zurückgesetzt');
 r=await q.evaluate(()=>[...document.querySelectorAll('details')].find(x=>/Rollentrainer/.test(x.querySelector('summary').textContent)).querySelector('summary').textContent); log('8 Zusammenfassung:',r); if(!/gerade/.test(r)) bad('„gerade“ fehlt');
 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
