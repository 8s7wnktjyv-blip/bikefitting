// v.256 Stufe 3b: ein Schritt je Bildschirm – Neuer Kunde und Fitting-Messung.
const {chromium,devices}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});

 // 1 Neuer Kunde öffnet sich in Schritten
 const n0=await q.evaluate(()=>window.__fitframe.S().customers.length);
 await q.evaluate(()=>window.__fitframe.ACT.newCustomer()); await q.waitForTimeout(400);
 const s1=await q.evaluate(()=>{ const w=[...document.querySelectorAll('#ncForm .wizstep')]; return {steps:w.length,visible:w.filter(x=>!x.hidden).map(x=>x.dataset.step),count:(document.getElementById('ncCount')||{}).textContent,title:(document.getElementById('ncTitle')||{}).textContent,back:(document.getElementById('ncBack')||{}).disabled,skip:!document.getElementById('ncSkip'),next:(document.getElementById('ncNext')||{}).textContent}; });
 console.log('1 Schritt 1:',JSON.stringify(s1));
 if(s1.steps<3) bad('Der Kundenassistent hat keine Schritte');
 if(s1.visible.join(',')!=='0') bad('Es sind nicht genau die Felder des ersten Schritts sichtbar');
 if(!/^1 von \d+$/.test(s1.count||'')) bad('Kein Fortschritt „1 von n“');
 if(!s1.back) bad('„Zurück“ ist im ersten Schritt nicht gesperrt');

 // 2 Weiter ohne Namen wird abgefangen
 await q.click('#ncNext'); await q.waitForTimeout(3400);
 const s2=await q.evaluate(()=>({vis:[...document.querySelectorAll('#ncForm .wizstep')].filter(x=>!x.hidden).map(x=>x.dataset.step),n:window.__fitframe.S().customers.length}));
 if(s2.vis.join(',')!=='0'||s2.n!==n0) bad('Ohne Namen geht es weiter (oder es wird gespeichert)');

 // 3 Durch alle Schritte bis zum Speichern, mit Autospeichern
 await q.fill('#nc_n','Test Person Assistent'); await q.waitForTimeout(650);
 const pill=await q.evaluate(()=>{ const p=document.querySelector('.savepill[data-drawer]'); return p?p.textContent.trim():''; });
 console.log('2 Autospeichern im Fenster:',JSON.stringify(pill)); if(!/gespeichert/.test(pill)) bad('Kein Statussignal „gespeichert“ im Assistenten');
 await q.click('#ncNext'); await q.waitForTimeout(200);
 const s3=await q.evaluate(()=>({vis:[...document.querySelectorAll('#ncForm .wizstep')].filter(x=>!x.hidden).map(x=>x.dataset.step),count:(document.getElementById('ncCount')||{}).textContent}));
 console.log('3 Schritt 2:',JSON.stringify(s3)); if(s3.vis.join(',')!=='1') bad('„Weiter“ zeigt nicht den zweiten Schritt');
 await q.fill('#nc_w','78'); await q.click('#ncNext'); await q.waitForTimeout(200);
 await q.fill('#nc_height','178'); await q.fill('#nc_inseam','84'); await q.click('#ncNext'); await q.waitForTimeout(200);
 const s4=await q.evaluate(()=>({vis:[...document.querySelectorAll('#ncForm .wizstep')].filter(x=>!x.hidden).map(x=>x.dataset.step),next:(document.getElementById('ncNext')||{}).textContent,skip:!!(document.getElementById('ncSkip')&&!document.getElementById('ncSkip').hidden)}));
 console.log('4 letzter Schritt:',JSON.stringify(s4));
 if(s4.vis.join(',')!=='3') bad('Der letzte Schritt erscheint nicht');
 if(!/anlegen/.test(s4.next||'')) bad('Der letzte Schritt heißt nicht „Kunde anlegen“');
 if(s4.skip) bad('Im letzten Schritt wird noch „Überspringen“ angeboten');

 // 4 Plausibilität am Feld: 300 cm Körpergröße wird abgefangen
 await q.click('#ncBack'); await q.waitForTimeout(200);
 const back1=await q.evaluate(()=>[...document.querySelectorAll('#ncForm .wizstep')].filter(x=>!x.hidden).map(x=>x.dataset.step).join(','));
 console.log('5 Zurück zu:',back1); if(back1!=='2') bad('„Zurück“ führt nicht einen Schritt zurück');
 await q.fill('#nc_height','300'); await q.click('#ncNext'); await q.waitForTimeout(250);
 const s5=await q.evaluate(()=>({vis:[...document.querySelectorAll('#ncForm .wizstep')].filter(x=>!x.hidden).map(x=>x.dataset.step).join(','),n:window.__fitframe.S().customers.length}));
 console.log('6 unplausibler Wert:',JSON.stringify(s5));
 if(s5.vis!=='2'||s5.n!==n0) bad('Unplausible Körpergröße wird nicht am Feld abgefangen');
 await q.fill('#nc_height','178');

 // 5 Kunde anlegen
 await q.click('#ncNext'); await q.waitForTimeout(200); await q.click('#ncNext'); await q.waitForTimeout(500);
 const done=await q.evaluate(()=>{ const S=window.__fitframe.S(); const c=S.customers[S.customers.length-1]; return {n:S.customers.length,name:c.name,height:c.body.height,weight:c.weight,drawer:!!document.querySelector('.drawer'),draft:JSON.parse(localStorage.getItem('fyf:wizdraft:v1')||'{}')['nc']||null}; });
 console.log('7 angelegt:',JSON.stringify({n:done.n,name:done.name,height:done.height,weight:done.weight,drawer:done.drawer,draft:!!done.draft}));
 if(done.n!==n0+1) bad('Kunde wurde nicht angelegt');
 if(done.name!=='Test Person Assistent') bad('Name nicht übernommen');
 if(Number(done.height)!==178) bad('Körpergröße nicht übernommen');
 if(Number(done.weight)!==78) bad('Gewicht nicht übernommen');
 if(done.draft) bad('Entwurf bleibt nach dem Speichern liegen');

 // 6 Fitting-Messung: ein Messwert je Bildschirm, mit Skizze und Schrittknöpfen
 await q.evaluate(()=>{ const f=window.__fitframe,u=f.ui; u.sess='s1'; u.sessTab='ausgang'; u.wIdx=0; f.go('sitzung',{noPush:true}); });
 await q.waitForTimeout(300);
 const m1=await q.evaluate(()=>({wiz:!!document.querySelector('.wiz'),form:!!document.getElementById('wizForm'),count:(document.querySelector('.wiz-count')||{}).textContent,bar:!!document.querySelector('.wiz-bar i'),illus:!!document.querySelector('.wiz .illus'),illusSvg:!!document.querySelector('.wiz .illus svg'),skip:!!document.querySelector('[data-act="wSkip"]'),back:!!document.querySelector('[data-act="wGo"]'),num:document.querySelectorAll('#wizForm input.num').length,step:document.querySelectorAll('.stepn .btn').length}));
 console.log('8 Messschritt:',JSON.stringify(m1));
 if(!m1.wiz||!m1.form) bad('Messung zeigt keinen Schritt');
 if(!/^1 von \d+$/.test(m1.count||'')) bad('Messung ohne Schritt-Zähler');
 if(!m1.bar) bad('Messung ohne Fortschrittsbalken');
 if(!m1.illus) bad('Messung ohne Skizze');
 if(!m1.skip||!m1.back) bad('Messung ohne Zurück/Überspringen');
 if(m1.num<1) bad('Messung ohne Zahlenfeld');
 if(m1.step<2) bad('Messung ohne −/+ am Feld');
 const before=await q.evaluate(()=>window.__fitframe.ui.wIdx);
 await q.click('[data-act="wSkip"]'); await q.waitForTimeout(300);
 const after=await q.evaluate(()=>window.__fitframe.ui.wIdx);
 console.log('9 Überspringen:',before,'→',after); if(!(after===before+1)) bad('„Überspringen“ geht nicht zum nächsten Messwert');

 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
