// v.1 Fit-Test: Messung (1 Wert je Sekunde), Speichern, Vergleichsrechnung,
// Auswertung ohne die erste Minute, Demo-Modus, Export-Knöpfe.
const {chromium}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const c=await b.newContext({viewport:{width:390,height:844},hasTouch:true,locale:'de-DE'});
 const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 await q.goto(BASE+'/index.html');
 await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS, null, {timeout:20000});
 // Zwei Fahrten einsetzen (reine Rechenwege, 1 Wert je Sekunde, erste Minute 100 W,
 // danach 150 W mit kleiner Schwankung; Fahrt 2 konstant 100 W)
 await q.evaluate(()=>{ const f=window.__fitframe, s=f.S(); s.settings=s.settings||{}; s.settings.shopType='studio'; const c0=s.customers[0];
   const mk=(id,kind,w)=>({id,customerId:c0.id,customerName:c0.name,sessionId:'',date:'2026-12-01',kind,minutes:5,durationSec:120,erg:true,targetWatt:200,targetCadence:null,
     samples:Array.from({length:120},(_,i)=>({t:i+1,w:i<60?100:(w==null?100:w+((i%5)-2)),c:85,hr:140})),comfort:kind==='nach'?4:2,pain:'Knie'});
   localStorage.setItem('fyf:fittest:v1',JSON.stringify({version:1,tests:[mk('a','vor',150),mk('b','nach',null)]})); });
 await q.reload(); await q.waitForFunction(()=>window.__fitTest, null, {timeout:15000});

 // 1 Rechenweg: Auswertung ohne erste Minute, Watt pro Puls, Schwankung, Differenz in %
 const math=await q.evaluate(()=>{ const t=window.__fitTest, s=t.stats({samples:Array.from({length:120},(_,i)=>({t:i+1,w:i<60?100:150+((i%5)-2),c:85,hr:150}))});
   return {warm:t.warmup,avgW:s.avgW,avgHr:s.avgHr,wp:s.wp,cv:s.cv,diff:t.diff(100,150)}; });
 console.log('Rechnen:',JSON.stringify(math));
 if(math.warm!==60) bad('Aufwärmen ist nicht 60 s');
 if(Math.abs(math.avgW-150)>0.5) bad('erste Minute zählt in die Auswertung ('+math.avgW+')');
 if(!math.avgHr||!math.wp||!isFinite(math.wp)) bad('Watt pro Puls fehlt');
 if(!(math.cv>0)||!isFinite(math.cv)) bad('Schwankung fehlt');
 if(Math.round(math.diff)!==50) bad('Differenz in % falsch ('+math.diff+')');

 // 2 Seite, Liste, Vergleich (automatisch vor/nach, Differenz sichtbar)
 await q.evaluate(()=>window.__fitframe.go('fitTest',{noPush:true}));
 await q.waitForSelector('.ft-panel');
 await q.click('[data-ft-act="goList"]'); await q.waitForSelector('.ft-table');
 const rows=await q.locator('.ft-table tbody tr').count(); console.log('Gespeicherte Tests:',rows);
 if(rows<2) bad('gespeicherte Tests fehlen in der Liste');
 await q.click('[data-ft-act="exportJson"]'); await q.waitForTimeout(400);
 await q.click('[data-ft-act="exportCsv"]'); await q.waitForTimeout(400);
 await q.click('[data-ft-act="compare"]'); await q.waitForSelector('.ft-compare'); await q.waitForTimeout(300);
 // Bewusst die Vergleichstabelle selbst lesen: auf der Seite liegen zwei Fenster
 // (Liste und Vergleich), das erste .ft-panel ist die Liste und hat diese Zeilen nicht.
 const cmp=await q.evaluate(()=>({text:(()=>{ const t=document.querySelector('.ft-compare'); const box=t.closest('.ft-panel')||t.parentElement; return box.innerText; })(),ca:document.querySelector('#ft-ca')?.value,cb:document.querySelector('#ft-cb')?.value}));
 console.log('Vergleich:',JSON.stringify({ca:cmp.ca,cb:cmp.cb}));
 if(!cmp.ca||!cmp.cb) bad('Vergleich wählt nicht automatisch vor/nach');
 if(!/Differenz/.test(cmp.text)) bad('Differenz-Spalte fehlt im Vergleich');
 if(!/Komfort/.test(cmp.text)) bad('Komfort fehlt im Vergleich');
 if(!/Schmerzen/.test(cmp.text)) bad('Schmerzen fehlen im Vergleich');
 if(!/Tagesform/.test(cmp.text)) bad('Hinweis zur Tagesform fehlt');
 if(!/−33,3 %|−33.3 %/.test(cmp.text)) bad('Differenz in % zwischen den Fahrten fehlt');

 // 3 Ablauf: Start, Pause, Abbrechen, Demo-Modus klar angesagt
 await q.click('[data-ft-act="setup"]'); await q.waitForSelector('#ft-cust');
 await q.selectOption('#ft-cust',{index:1});
 await q.click('[data-ft-act="start"]'); await q.waitForSelector('[data-ft-live]'); await q.waitForTimeout(2300);
 const live=await q.evaluate(()=>({watt:document.querySelector('#ft-watt')?.textContent,left:document.querySelector('#ft-left')?.textContent,demo:/Demo/.test(document.querySelector('.ft-live').innerText),bar:!!document.querySelector('#ft-bar')}));
 console.log('Live:',JSON.stringify(live));
 if(!/\d/.test(live.watt||'')) bad('Watt im Testbildschirm fehlt');
 if(!/\d/.test(live.left||'')) bad('Restzeit fehlt');
 if(!live.demo) bad('Demo-Modus ist nicht angesagt');
 if(!live.bar) bad('Fortschrittsbalken fehlt');
 await q.click('[data-ft-act="pause"]'); await q.waitForTimeout(600);
 if(!/paused/.test(await q.getAttribute('[data-ft-live]','class')||'')) bad('Pause wirkt nicht');
 await q.click('[data-ft-act="abort"]'); await q.waitForSelector('#ft-cust');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
