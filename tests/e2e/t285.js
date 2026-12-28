// v.350 Teil A+B: Pass kostenlos (kein Abo, unbegrenzt Räder), QR ehrlich, Registrierung Schritt 1/2 + Score,
// Fitting-Herkunft, Archiv statt Löschen (keine Erinnerungen/nächsten Schritte).
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); localStorage.setItem('fyfpass:setupLater',String(Date.now())); }catch(e){} });
 const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message)); await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(700);
 const free=await q.evaluate(()=>document.querySelector('[data-free350]')?.textContent||''); log('1 Kostenlos-Banner:',free.slice(0,60)); if(!/kein Abo, unbegrenzt/.test(free)) bad('Kostenlos-Banner');
 await q.click('#regb'); await q.click('#rgall'); await q.waitForTimeout(300);
 const step1=await q.evaluate(()=>document.querySelector('[data-regstep350]')?.textContent||''); if(!/Schritt 1 von 2/.test(step1)) bad('Schritt 1 von 2');
 await q.fill('#rb','Canyon'); await q.fill('#rm','Grail'); await q.fill('#rf','W350TEST99'); await q.evaluate(()=>{ document.getElementById('rc').value='Grün'; document.getElementById('rk').value='1234'; }); await q.check('#rx');
 await q.click('#rg button.btn:not(#rfscan)'); await q.waitForTimeout(1300);
 const st=await q.evaluate(()=>{ const code=mine()[0].code, x=X(code); return {code,frame:x.parts&&x.parts.frameFull,color:x.parts&&x.parts.color,km:x.km,
   step2:document.querySelector('[data-regstep2-350]')?.textContent||'',score:!!document.querySelector('#score350 .chip'),
   order:!!document.getElementById('orderReg')}; });
 log('2 Registrierung:',JSON.stringify(st));
 if(st.frame!=='W350TEST99'||st.color!=='Grün'||st.km!==1234) bad('Volle Daten lokal in X');
 if(!/Schritt 2 von 2/.test(st.step2)||!st.score) bad('Schritt 2 / Score-Chips');
 if(st.order) bad('Bestellen ohne bestätigten Preis sichtbar');
 const many=await q.evaluate(()=>{ for(let i=0;i<24;i++) mineAdd('T350'+String(i).padStart(4,'0'),'Rad '+i,'Gravel'); return mine().length; });
 log('3 Räder:',many); if(many<25) bad('20er-Kappung noch da');
 const arch=await q.evaluate(code=>{ archiveBike350(code,'2026-12-20'); const m=mine().find(x=>x.code===code);
   return {arch:m.arch,soldAt:m.soldAt,cal:calEvents(code).length,ns:nextSteps(code).length}; },st.code);
 log('4 Archiv:',JSON.stringify(arch)); if(!arch.arch||arch.cal||arch.ns) bad('Archiv/Erinnerungen');
 await q.evaluate(()=>{ location.hash='#meine'; }); await q.waitForTimeout(900);
 const det=await q.evaluate(()=>{ const d=document.querySelector('[data-arch350]'); return d?{open:d.open,txt:d.querySelector('summary').textContent}:null; });
 log('5 Archiv eingeklappt:',JSON.stringify(det)); if(!det||det.open) bad('Archiv-Details');

 // ---- Teil B: Diebstahl-Notfallpaket ----
 await q.evaluate(code=>{ unarchiveBike350(code);
   const o=X(code); o.parts={...(o.parts||{}),frameFull:'W350TEST99',color:'Grün',marks:'Kratzer am Oberrohr, blauer Sattel',lock:'Bügelschloss Test'};
   o.idf={holder:'Geheimer Halter'}; o.docs=[{id:'kb1',name:'Kaufbeleg Rad',date:'2025-05-01',amount:'2499'}]; Xset(code,o);
   const cv=document.createElement('canvas'); cv.width=400; cv.height=300; const g=cv.getContext('2d');
   g.fillStyle='#2a7'; g.fillRect(0,0,400,300); g.fillStyle='#fff'; g.fillRect(40,120,320,30);
   photosSet(code,[cv.toDataURL('image/jpeg',.85),cv.toDataURL('image/jpeg',.8)]);
   window.__PC=code; TOOLFN.theft(code); },st.code);
 await q.waitForTimeout(600);
 const th1=await q.evaluate(()=>({card:!!document.querySelector('[data-theft350]'),
   checks:document.querySelectorAll('[data-th-check]').length,lock:document.querySelector('#thLock')?.value||''}));
 log('6 Notfallpaket:',JSON.stringify(th1)); if(!th1.card||th1.checks!==6||th1.lock!=='Bügelschloss Test') bad('Notfallpaket-Karte/Checkliste');
 await q.fill('#thOrt','Bahnhofsvorplatz Teststadt'); await q.fill('#thAz','AZ-350-TEST');
 await q.check('[data-th-check="polizei"]'); await q.waitForTimeout(200);
 const th2=await q.evaluate(code=>X(code).theft,st.code);
 log('7 Vorfall gespeichert:',JSON.stringify(th2));
 if(!th2||th2.ort!=='Bahnhofsvorplatz Teststadt'||th2.aktenzeichen!=='AZ-350-TEST'||!th2.checks.polizei) bad('X.theft Zustand');
 await q.click('[data-th-start]'); await q.waitForTimeout(1500);
 const th3=await q.evaluate(code=>({at:X(code).theft.at,prev:(document.querySelector('[data-th-preview] img')||{}).src?.slice(0,15)||'',
   shareDisabled:document.querySelector('[data-th-share]').disabled,data:theftPosterData350(code)}),st.code);
 log('8 Fahndungsbild:',JSON.stringify(th3));
 if(!th3.at||th3.prev!=='data:image/jpeg'||th3.shareDisabled) bad('Fahndungsbild Vorschau');
 if(th3.data.frameMasked!=='W35…T99') bad('Rahmennummer maskiert: '+th3.data.frameMasked);
 if(JSON.stringify(th3.data).includes('W350TEST99')||JSON.stringify(th3.data).includes('Geheimer Halter')||JSON.stringify(th3.data).includes('2499')) bad('Fahndungsbild-Daten lecken Halter/Beleg/volle Nummer');
 await q.click('[data-th-pdf]'); await q.waitForTimeout(900);
 const th4=await q.evaluate(()=>{ const fr=document.querySelector('.docv iframe'); const h=fr?fr.srcdoc:'';
   return {doc:!!document.querySelector('.docv'),fotos:(h.match(/alt="Foto /g)||[]).length,
     az:h.includes('AZ-350-TEST'),check:h.includes('☑ Anzeige bei der Polizei'),frame:h.includes('W350TEST99')}; });
 log('9 Anzeige-Blatt:',JSON.stringify(th4));
 if(!th4.doc||th4.fotos!==2||!th4.az||!th4.check||!th4.frame) bad('PDF-Anzeige-Blatt Inhalt');
 await q.click('.docv [data-dv="back"]'); await q.waitForTimeout(400);
 await q.evaluate(()=>document.querySelectorAll('.tpage').forEach(e=>e.remove()));
 // ---- Teil B: Wartungs-Logbuch ----
 const svcCode=await q.evaluate(()=>{ mineAdd('T350SVC1','Logbuch Rad','Gravel');
   const o=X('T350SVC1'); o.svc={chain:{d:'2026-01-10',km:1000}}; o.km=2000; Xset('T350SVC1',o);
   window.__PC='T350SVC1'; TOOLFN.svc('T350SVC1'); return 'T350SVC1'; });
 await q.waitForTimeout(700);
 const sv1=await q.evaluate(c=>({log:svcLog350(c).length,seed:svcLog350(c)[0]?.seed,card:document.querySelector('[data-svclog350]')?.textContent.includes('Wartungs-Logbuch')}),svcCode);
 log('10 Logbuch gesät:',JSON.stringify(sv1)); if(sv1.log!==1||!sv1.seed||!sv1.card) bad('svcLog aus X.svc säen');
 await q.click('[data-done="brake"]'); await q.waitForTimeout(400);
 await q.fill('#sdCost','49,90'); await q.fill('#sdShop','Radhaus Test'); await q.fill('#sdNote','Beläge neu');
 await q.click('[data-sd-save]'); await q.waitForTimeout(800);
 await q.click('[data-done="chain"]'); await q.waitForTimeout(400);
 await q.fill('#sdCost','15'); await q.evaluate(()=>{ document.querySelector('.sheet details').open=true; document.querySelector('#sdM').value='1'; });
 await q.click('[data-sd-save]'); await q.waitForTimeout(800);
 const sv2=await q.evaluate(async c=>{ const log=svcLog350(c), cs=costState(c);
   const sell=sellText(c,{cond:'Gut'}), sheet=await saleSheetHtml(c,{amounts:true}), life=lifeEvents(c);
   const plan=svcPlan('Gravel',c).find(i=>i.k==='chain');
   return {n:log.length,costs:log.map(e=>e.cost),total:cs.total,svcTotal:cs.svcLogTotal,
     sellLog:sell.includes('Bremsbeläge prüfen')&&sell.includes('Radhaus Test'),
     sheetLog:sheet.includes('Wartungs-Logbuch')&&sheet.includes('Beläge neu'),
     lifeLog:life.some(e=>/Bremsbeläge/.test(e.t)&&/49,90/.test(e.s)),chainM:plan.m,
     card:document.querySelector('[data-svclog350]')?.textContent||''}; },svcCode);
 log('11 Logbuch 2 Einträge:',JSON.stringify({...sv2,card:sv2.card.slice(0,80)}));
 if(sv2.n!==3||!sv2.costs.includes(49.9)||!sv2.costs.includes(15)) bad('svcLog 2 neue Einträge mit Kosten');
 if(Math.abs(sv2.total-64.9)>0.001||Math.abs(sv2.svcTotal-64.9)>0.001) bad('Kosten in costState: '+sv2.total);
 if(!sv2.sellLog||!sv2.sheetLog||!sv2.lifeLog) bad('Logbuch in sellText/saleSheetHtml/lifeEvents');
 if(sv2.chainM!==1) bad('Intervall je Punkt');
 const ics=await q.evaluate(async()=>{ let blob=null; const orig=URL.createObjectURL;
   URL.createObjectURL=b=>{ blob=b; return orig.call(URL,b); };
   document.querySelector('[data-svclog-ics]').click(); await new Promise(r=>setTimeout(r,300));
   URL.createObjectURL=orig; return blob?await blob.text():''; });
 log('12 .ics:',ics.slice(0,120).replace(/\r/g,' '));
 if(!ics.includes('BEGIN:VCALENDAR')||!ics.includes('SUMMARY:')||!ics.includes('Kette messen')) bad('.ics Export');
 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
