// Polizei-Demo: ohne Anmeldung vorführbar, fiktive Räder, Liste gestohlener Räder, keine Besitzerdaten
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/polizei.html'); await p.waitForTimeout(400);
 let t=await p.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('1 Demo:',/Demo – fiktive Daten/.test(t),'· nicht angebunden:',/nicht angebunden/.test(t));
 if(!/Demo – fiktive Daten/.test(t)) bad('Demo-Kennzeichnung fehlt');
 if(!/nicht angebunden/.test(t)) bad('Hinweis zum echten Zugang fehlt');

 // Rad prüfen: Aktenzeichen und Meldedatum
 await p.fill('#q','WS-XY-123456'); await p.click('#go'); await p.waitForTimeout(300);
 t=await p.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('2 Prüfung:',/als gestohlen gemeldet/.test(t),'· Aktenzeichen:',/ST-2026-4711/.test(t),'· ADFC:',/codiert/.test(t));
 if(!/ST-2026-4711/.test(t)) bad('Aktenzeichen fehlt');
 if(!/codiert/.test(t)) bad('ADFC-Codierung fehlt');
 if(/@|anna|Bert/.test(t)) bad('Besitzerdaten sichtbar');

 // Besitzer benachrichtigen: Vermerk, kein Versand
 await p.click('#notify'); await p.waitForTimeout(250);
 t=await p.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('3 Benachrichtigung:',/nichts automatisch versendet/.test(t));
 if(!/nichts automatisch versendet/.test(t)) bad('Hinweis „nichts automatisch versendet“ fehlt');

 // Liste gestohlener Räder: nur Räder mit „für Polizei sichtbar“
 await p.evaluate(()=>window.scrollTo(0,0));
 await p.click('#tab2'); await p.waitForTimeout(300);
 t=await p.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 const zeilen=await p.evaluate(()=>document.querySelectorAll('#listOut tbody tr').length);
 console.log('4 Liste:',/Räder: 2/.test(t),'· Zeilen:',zeilen);
 if(zeilen!==2) bad('Zwei Demo-Räder mit Polizei-Sichtbarkeit erwartet ('+zeilen+')');
 if(/Giant/.test(t)) bad('Rad ohne Polizei-Sichtbarkeit steht in der Liste');

 // PLZ-Filter
 await p.fill('#plz','90'); await p.click('#listGo'); await p.waitForTimeout(300);
 const z2=await p.evaluate(()=>document.querySelectorAll('#listOut tbody tr').length);
 console.log('5 Filter 90:',z2);
 if(z2!==1) bad('PLZ-Filter 90 sollte 1 Rad zeigen ('+z2+')');

 // Protokoll
 await p.click('#tab3'); await p.waitForTimeout(250);
 t=await p.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('6 Protokoll:',/Abfragen/.test(t),/Abfrage:/.test(t));
 if(!/Abfrage:/.test(t)) bad('Protokoll zeigt keine Abfrage');
 const ov=await p.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
