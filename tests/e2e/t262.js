// v.300 Newsfeed im Marktplatz: „Neu im Marktplatz“ (Artikel) und Beiträge/Anzeigen von Marken.
// Geprüft: Reiter „Neu“ im Pass, nur freigegebene Beiträge, „Anzeige“ gekennzeichnet, neueste Artikel
// zuerst, abgelaufene Beiträge weg; in der Software der Bereich „Newsfeed & Anzeigen“ mit Cloud-Hinweis.
const {chromium,devices}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const E=encodeURIComponent, cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
 const seed=async(qs,p)=>{ try{ const r=await fetch(BASE+(p||'/__post?')+qs); if(!r.ok) bad('Testdaten fehlen ('+(p||'/__post')+' '+r.status+')'); }catch(e){ bad('Testdaten fehlen: '+e.message); } };
 await seed('tenant=t-cun&slug=cunuma&name='+E('Cunuma Laufräder')+'&city=Erlangen','/__shop?');
 await seed('title='+E('Neue AR40 ab Lager')+'&pub='+E('Cunuma Laufräder')+'&shop=t-cun&kind=anzeige&ad=1&at=2026-12-02T09:00:00.000Z');
 await seed('title='+E('Gravel-Testtag bei carbo')+'&pub='+E('carbo Laufräder')+'&shop=t-carbo&at=2026-12-01T09:00:00.000Z');
 await seed('title='+E('Noch nicht freigegeben')+'&shop=t-cun&status=offen&at=2026-12-03T09:00:00.000Z');
 await seed('title='+E('Abgelaufene Aktion')+'&shop=t-cun&until=2020-01-01&at=2026-12-03T10:00:00.000Z');

 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 const txt=()=>q.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
 await q.goto(BASE+'/finder.html#news&cfg='+cfg); await q.waitForTimeout(1200);
 let t=await txt();
 log('1 Feed:',/Neu im Marktplatz/.test(t),/Anzeige/.test(t),/Cunuma Laufräder/.test(t));
 if(!/Neu im Marktplatz/.test(t)) bad('Newsfeed fehlt');
 if(!/Neue AR40 ab Lager/.test(t)) bad('Freigegebener Beitrag fehlt');
 if(!/Anzeige/.test(t)) bad('Anzeige nicht gekennzeichnet');
 if(!/Gravel-Testtag bei carbo/.test(t)) bad('Zweiter Beitrag fehlt');
 if(/Noch nicht freigegeben/.test(t)) bad('Nicht freigegebener Beitrag steht im Feed');
 if(/Abgelaufene Aktion/.test(t)) bad('Abgelaufener Beitrag steht im Feed');

 // Reiter „Neu“ in der unteren Leiste (fünf Reiter), markiert
 const tb=await q.evaluate(()=>[...document.querySelectorAll('#tabs a')].map(a=>({t:a.innerText.trim(),on:a.classList.contains('on')})));
 log('2 Reiter:',JSON.stringify(tb));
 if(tb.length!==5||!tb.some(x=>x.t==='Neu')) bad('Reiter „Neu“ fehlt');
 if(!tb.some(x=>x.t==='Neu'&&x.on)) bad('Reiter „Neu“ nicht markiert');

 // Zuletzt eingestellt: das Neueste oben (Zeitstempel aus Stand 35)
 t=await txt();
 const iNew=t.indexOf('Sattel 611 Ergowave'), iOld=t.indexOf('AR40 Laufradsatz');
 log('3 Reihenfolge:',iNew,iOld);
 if(iNew<0||iOld<0) bad('Artikel im Feed fehlen');
 else if(iNew>iOld) bad('Neueste Artikel nicht oben');
 const ov=await q.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll im Feed');

 // Pass: Newsfeed im Pass selbst (rad.html#news), Karte in der Garage, Reiter „Neu“ führt in den Pass
 await q.goto(BASE+'/rad.html#news&cfg='+cfg); await q.waitForTimeout(2200);
 t=await txt(); log('4 Pass-Feed:',t.slice(0,150));
 if(!/Neu im Marktplatz/.test(t)) bad('Newsfeed im Pass fehlt');
 if(!/Neue AR40 ab Lager/.test(t)) bad('Beitrag fehlt im Pass');
 if(!/Anzeige/.test(t)) bad('Anzeige im Pass nicht gekennzeichnet');
 if(/Noch nicht freigegeben/.test(t)) bad('Nicht freigegebener Beitrag im Pass');
 if(!/Zuletzt eingestellt/.test(t)||!/Sattel 611 Ergowave/.test(t)) bad('„Zuletzt eingestellt“ fehlt im Pass');
 await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(2000);
 t=await txt(); if(!/Marktplatz/.test(t)||!/Neu/.test(t)) bad('Reiter im Pass fehlen');
 if(!(await q.locator('a.card[href*="#news"]').count())) bad('Karte „Neu im Marktplatz“ in der Garage fehlt');
 const tabHref=await q.evaluate(()=>{ const a=[...document.querySelectorAll('#tabs a')].find(x=>x.innerText.trim()==='Neu'); return a?a.getAttribute('href'):''; });
 log('5 Reiter Neu:',tabHref);
 if(!/rad\.html#news/.test(tabHref)) bad('Reiter „Neu“ führt nicht in den Pass');

 // Software: Bereich „Newsfeed & Anzeigen“ ohne Cloud → Hinweis, kein Fehler
 await q.goto(BASE+'/index.html'); await q.waitForTimeout(300);
 await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});
 const v=await q.evaluate(()=>typeof window.__fitframe.VIEWS.newsfeed);
 log('6 Bereich newsfeed:',v);
 if(v!=='function') bad('Bereich „newsfeed“ fehlt in der Software');
 await q.evaluate(()=>window.__fitframe.go('newsfeed',{noPush:true})); await q.waitForTimeout(500);
 t=await txt(); log('7 Software:',t.slice(0,150));
 if(!/Newsfeed & Anzeigen/.test(t)) bad('Seite „Newsfeed & Anzeigen“ fehlt');
 if(!/Cloud-Speicherung/.test(t)) bad('Hinweis auf Cloud-Speicherung fehlt');
 const ov2=await q.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov2) bad('Querscroll in der Software');
 await q.evaluate(()=>window.__fitframe.go('module',{noPush:true})); await q.waitForTimeout(400);
 t=await txt(); if(!/Newsfeed im Marktplatz/.test(t)) bad('„Stand aller Funktionen“ nennt den Newsfeed nicht');

 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
