// v.304 News: Reiter „News“ im Pass und öffentlich – NUR Beiträge (Läden, Magazine, Content Creator, Firmen),
// keine Artikel aus dem Marktplatz. Geprüft: nur freigegebene Posts, „Anzeige“ und „Angebot“ gekennzeichnet,
// Posten ohne Konto („Meine Posts“ mit Status), Karte und Reiter im Pass, Bereich in der Software.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const E=encodeURIComponent, cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
 const seed=async(qs,p)=>{ try{ const r=await fetch(BASE+(p||'/__post?')+qs); if(!r.ok) bad('Testdaten fehlen ('+(p||'/__post')+' '+r.status+')'); }catch(e){ bad('Testdaten fehlen: '+e.message); } };
 await seed('title='+E('Neue AR40 ab Lager')+'&pub='+E('Cunuma Laufräder')+'&shop=t-cun&ad=1&at=2026-12-02T09:00:00.000Z');
 await seed('title='+E('Rennrad-Test im Schnee')+'&creator='+E('Rennrad Max')+'&handle=rennrad.max&source=instagram&link='+E('https://www.instagram.com/p/xyz/')+'&at=2026-12-01T09:00:00.000Z');
 await seed('title='+E('Angebot: Sattel 611 Ergowave')+'&pub='+E('carbo Laufräder')+'&shop=t-carbo&kind=angebot&price=149&until=2030-12-31&at=2026-11-30T09:00:00.000Z');
 await seed('title='+E('Noch nicht freigegeben')+'&shop=t-cun&status=offen&at=2026-12-03T09:00:00.000Z');
 await seed('title='+E('Abgelaufene Aktion')+'&shop=t-cun&until=2020-01-01&at=2026-12-03T10:00:00.000Z');

 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 const txt=()=>q.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));

 // 1 Öffentlich: finder.html#news – Beiträge, Instagram-Link, Angebot, Anzeige
 await q.goto(BASE+'/finder.html#news&cfg='+cfg); await q.waitForTimeout(1200);
 let t=await txt(); log('1 finder:',t.slice(0,180));
 if(!/\bNews\b/.test(t)) bad('Überschrift „News“ fehlt');
 if(!/Neue AR40 ab Lager/.test(t)) bad('Freigegebener Beitrag fehlt');
 if(!/Anzeige/.test(t)) bad('Anzeige nicht gekennzeichnet');
 if(!/Rennrad Max/.test(t)||!/@rennrad\.max/.test(t)) bad('Content Creator mit Handle fehlt');
 if(!/Auf Instagram ansehen/.test(t)) bad('Instagram-Knopf fehlt');
 if(!/Angebot: Sattel 611 Ergowave/.test(t)) bad('Angebot des Ladens fehlt');
 if(!/Angebot/.test(t)||!/149/.test(t)) bad('Angebot ohne Preis');
 if(/Noch nicht freigegeben/.test(t)) bad('Nicht freigegebener Beitrag steht im Feed');
 if(/Abgelaufene Aktion/.test(t)) bad('Abgelaufener Beitrag steht im Feed');
 if(/Zuletzt eingestellt/.test(t)) bad('Marktplatz-Artikel stehen in den News');
 if(/AR40 Laufradsatz/.test(t)) bad('Marktplatz-Artikel in den News');
 const tb=await q.evaluate(()=>[...document.querySelectorAll('#tabs a')].map(a=>({t:a.innerText.trim(),on:a.classList.contains('on')})));
 log('2 Reiter:',JSON.stringify(tb));
 if(tb.length!==5||!tb.some(x=>x.t==='News')) bad('Reiter „News“ fehlt');
 if(!tb.some(x=>x.t==='News'&&x.on)) bad('Reiter „News“ nicht markiert');
 const ov=await q.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll im Feed');

 // 2 Pass: rad.html#news – gleiche Inhalte, Posten ohne Konto
 await q.goto(BASE+'/rad.html#news&cfg='+cfg); await q.waitForTimeout(2200);
 t=await txt(); log('3 Pass:',t.slice(0,180));
 if(!/\bNews\b/.test(t)) bad('News im Pass fehlt');
 if(!/Rennrad Max/.test(t)||!/Auf Instagram ansehen/.test(t)) bad('Instagram-Post im Pass fehlt');
 if(!/Angebot: Sattel 611 Ergowave/.test(t)||!/149/.test(t)) bad('Angebot im Pass fehlt');
 if(!/Beitrag posten/.test(t)) bad('Knopf „Beitrag posten“ fehlt im Pass');
 if(/Noch nicht freigegeben/.test(t)) bad('Nicht freigegebener Beitrag im Pass');

 // 3 Posten im Pass: Name, Link, Titel → geprüft, erscheint unter „Meine Posts“
 await q.click('#ncNew'); await q.waitForTimeout(400);
 if(!(await q.locator('#ncLink').count())) bad('Formular „Beitrag posten“ fehlt');
 await q.click('#ncMore summary'); await q.fill('#ncName','Rennrad Max'); await q.fill('#ncHandle','@rennrad.max');
 await q.fill('#ncLink','https://www.instagram.com/p/neu/'); await q.fill('#ncTitle','Mein Testbeitrag');
 await q.fill('#ncBody','Kurz zum Test.'); await q.click('#nc button[type=submit]'); await q.waitForTimeout(1200);
 t=await txt(); log('4 nach dem Posten:',t.slice(0,160));
 if(!/Meine Posts/.test(t)) bad('„Meine Posts“ fehlt nach dem Posten');
 if(!/Mein Testbeitrag/.test(t)) bad('Eigener Post fehlt');
 if(!/offen/.test(t)) bad('Eigener Post steht nicht auf „offen“');
 const mine=await fetch(BASE+'/__posts').then(r=>r.json()).catch(()=>[]);
 if(!mine.some(m=>m.title==='Mein Testbeitrag'&&m.status==='offen'&&m.tenant_id==null&&m.source==='instagram')) bad('Post nicht als Instagram-Post gespeichert');

 // 4 Garage: Karte „News“, Reiter führt in den Pass
 await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(2000);
 t=await txt(); if(!/Marktplatz/.test(t)||!/News/.test(t)) bad('Reiter im Pass fehlen');
 if(!(await q.locator('#tabs a[href*="#news"]').count())) bad('Reiter „News“ in der Garage fehlt'); /* v.357: doppelte News-Karte entfällt, der Reiter bleibt */
 const tabHref=await q.evaluate(()=>{ const a=[...document.querySelectorAll('#tabs a')].find(x=>x.innerText.trim()==='News'); return a?a.getAttribute('href'):''; });
 log('5 Reiter News:',tabHref);
 if(!/rad\.html#news/.test(tabHref)) bad('Reiter „News“ führt nicht in den Pass');

 // 5 Software: Bereich „Newsfeed & Anzeigen“ ohne Cloud → Hinweis, kein Fehler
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
