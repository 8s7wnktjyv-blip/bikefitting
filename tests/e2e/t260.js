// Prüfseite: Demo-Lookup zeigt Status, nie Kontaktdaten; Sprache umschaltbar; 20 Abfragen je Stunde
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/pruefen.html'); await p.waitForTimeout(400);
 let t=await p.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('1 Seite:',/Rad prüfen/.test(t),'· Demo:',/Demo – keine echte Prüfung/.test(t));
 if(!/Rad prüfen/.test(t)) bad('Prüfseite lädt nicht');
 if(!/Demo – keine echte Prüfung/.test(t)) bad('Demo-Kennzeichnung fehlt');

 // gestohlenes Demo-Rad über die Rahmennummer
 await p.fill('#q','WS-GH-654321'); await p.click('#go'); await p.waitForTimeout(300);
 t=await p.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('2 gestohlen:',/als gestohlen gemeldet/.test(t),'· Aktenzeichen:',/ST-2026-4711/.test(t),'· Ort:',/91054 Erlangen/.test(t));
 if(!/als gestohlen gemeldet/.test(t)) bad('Status „als gestohlen gemeldet“ fehlt');
 if(!/ST-2026-4711/.test(t)) bad('Aktenzeichen fehlt');
 if(!/91054 Erlangen/.test(t)) bad('Ort der Meldung fehlt');

 // nie Kontaktdaten
 if(/@/.test(t)) bad('Kontakt/E-Mail auf der Prüfseite sichtbar');
 if(/Anna|Bert|Telefon:/.test(t)) bad('Name oder Telefon auf der Prüfseite sichtbar');

 // unbekannte Nummer: keine Teiltreffer
 await p.fill('#q','WS-GH-654'); await p.click('#go'); await p.waitForTimeout(250);
 t=await p.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('3 Teiltreffer:',/nicht gefunden/.test(t));
 if(!/nicht gefunden/.test(t)) bad('Teiltreffer wurde gefunden (darf nicht sein)');

 // Englisch
 await p.click('#lang'); await p.waitForTimeout(250);
 t=await p.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('4 Englisch:',/Check a bike/.test(t));
 if(!/Check a bike/.test(t)) bad('Sprachumschalter zeigt kein Englisch');

 // 20 Abfragen je Stunde
 const n=await p.evaluate(()=>{ let c=0; for(let i=0;i<25;i++){ document.getElementById('q').value='WS-AB-'+String(100000+i); document.getElementById('go').click(); } return JSON.parse(localStorage.getItem('fyf-pruefen-hits')||'[]').length; });
 console.log('5 Abfragen gezählt:',n);
 if(n>20) bad('Mehr als 20 Abfragen gespeichert ('+n+')');
 const ov=await p.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
