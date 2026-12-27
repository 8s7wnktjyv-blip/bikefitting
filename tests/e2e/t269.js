// v.327 News: öffentliche Instagram-Posts mit Bild und Text (offizielle Einbettung), aber erst nach Zustimmung.
// Geprüft: vor dem Tippen kein Aufruf an instagram.com; nach „Instagram-Posts anzeigen“ wird embed.js geladen
// und der Post als Einbettung gezeigt; Zustimmung bleibt gespeichert; „Ausschalten“ nimmt sie zurück;
// Posten mit Instagram-Link geht ohne Titel; Profil-Links werden nicht eingebettet. Pass und öffentliche Seite.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const E=encodeURIComponent, cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
 const seed=async qs=>{ try{ const r=await fetch(BASE+'/__post?'+qs); if(!r.ok) bad('Testdaten fehlen ('+r.status+')'); }catch(e){ bad('Testdaten fehlen: '+e.message); } };
 await seed('title='+E('Gravel-Runde Fränkische')+'&creator='+E('Gravel Gerda')+'&handle=gravel.gerda&source=instagram&link='+E('https://www.instagram.com/gravel.gerda/p/ABCdef123_x/?igsh=xyz')+'&at=2026-12-05T09:00:00.000Z');
 await seed('title='+E('Profil-Link ohne Post')+'&creator='+E('Profil Paul')+'&source=instagram&link='+E('https://www.instagram.com/profil.paul/')+'&at=2026-12-04T09:00:00.000Z');

 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});
 const igCalls=[];
 await c.route(/instagram\.com/,r=>{ igCalls.push(r.request().url());
   if(/embed\.js/.test(r.request().url())) return r.fulfill({status:200,contentType:'application/javascript',body:"window.instgrm={Embeds:{process(){document.querySelectorAll('blockquote.instagram-media').forEach(q=>{q.setAttribute('data-done','1');});window.__igProcessed=(window.__igProcessed||0)+1;}}};"});
   return r.fulfill({status:204,body:''}); });
 const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 const txt=()=>q.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));

 // 1 Pass ohne Zustimmung: Platzhalter, nichts von Instagram geladen
 await q.goto(BASE+'/rad.html#news&cfg='+cfg); await q.waitForTimeout(2200);
 let t=await txt(); log('1 Pass:',t.slice(0,160));
 if(!/Gravel Gerda/.test(t)) bad('Instagram-Post fehlt im Pass');
 if(!(await q.locator('.igph[data-ig="https://www.instagram.com/p/ABCdef123_x/"]').count())) bad('Platzhalter mit fester Post-Adresse fehlt');
 if(/Instagram-Posts anzeigen/.test(t)) bad('Instagram-Knopf ist wieder das Primärerlebnis (v.336: nur noch aufklappbar)'); if(!/Post hier einblenden/.test(t)) bad('Fallback „Post hier einblenden“ fehlt');
 if(igCalls.length) bad('Instagram vor der Zustimmung aufgerufen: '+igCalls.join(', '));
 if(!/Auf Instagram ansehen/.test(t)) bad('Knopf „Auf Instagram ansehen“ fehlt');
 const prof=await q.evaluate(()=>[...document.querySelectorAll('.card')].filter(x=>/Profil-Link ohne Post/.test(x.innerText)).map(x=>!!x.querySelector('.igph,blockquote')));
 if(!prof.length) bad('Post mit Profil-Link fehlt'); else if(prof[0]) bad('Profil-Link wird eingebettet');

 // 2 Zustimmung: embed.js geladen, Einbettung statt Platzhalter
 await q.click('.igph summary'); await q.click('[data-igok]'); await q.waitForTimeout(800);
 const st=await q.evaluate(()=>({ph:document.querySelectorAll('.igph').length,bq:document.querySelectorAll('blockquote.instagram-media').length,done:document.querySelectorAll('blockquote.instagram-media[data-done]').length,pr:window.__igProcessed||0,key:localStorage.getItem('fyf:igembed'),perma:(document.querySelector('blockquote.instagram-media')||{}).getAttribute?document.querySelector('blockquote.instagram-media').getAttribute('data-instgrm-permalink'):''}));
 log('2 nach Zustimmung:',JSON.stringify(st),igCalls.length);
 if(st.ph) bad('Platzhalter nach Zustimmung noch da');
 if(st.bq!==1||st.done!==1) bad('Einbettung nicht gestartet');
 if(!st.pr) bad('Instagram-Skript nicht ausgeführt');
 if(st.key!=='1') bad('Zustimmung nicht gespeichert');
 if(!/^https:\/\/www\.instagram\.com\/p\/ABCdef123_x\/\?utm_source=ig_embed$/.test(st.perma||'')) bad('Falsche Post-Adresse in der Einbettung');
 if(!igCalls.some(u=>/embed\.js/.test(u))) bad('embed.js nicht geladen');

 // 3 Öffentliche Seite: Zustimmung gilt weiter, sofort eingebettet
 await q.goto(BASE+'/finder.html#news&cfg='+cfg); await q.waitForTimeout(1500);
 const fs=await q.evaluate(()=>({bq:document.querySelectorAll('blockquote.instagram-media[data-done]').length,ph:document.querySelectorAll('.igph').length}));
 log('3 finder:',JSON.stringify(fs));
 if(fs.bq!==1||fs.ph) bad('Öffentliche News betten nach Zustimmung nicht ein');
 t=await txt(); if(!/Ausschalten/.test(t)) bad('„Ausschalten“ fehlt');
 const ov=await q.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll im Feed');

 // 4 Ausschalten: wieder Platzhalter
 await q.click('[data-igoff]'); await q.waitForTimeout(1500);
 const off=await q.evaluate(()=>({k:localStorage.getItem('fyf:igembed'),ph:document.querySelectorAll('.igph').length}));
 log('4 aus:',JSON.stringify(off));
 if(off.k!==null||off.ph!==1) bad('Ausschalten wirkt nicht');

 // 5 Posten nur mit Instagram-Link (ohne Titel) → Titel automatisch
 await q.goto(BASE+'/rad.html#news&cfg='+cfg); await q.waitForTimeout(2000);
 await q.click('#ncNew'); await q.waitForTimeout(400);
 await q.click('#ncMore summary'); await q.fill('#ncName','Gravel Gerda'); await q.fill('#ncHandle','gravel.gerda');
 await q.fill('#ncLink','https://www.instagram.com/reel/XYZ98765/'); await q.click('#nc button[type=submit]'); await q.waitForTimeout(1200);
 const mine=await fetch(BASE+'/__posts').then(r=>r.json()).catch(()=>[]);
 log('5 gespeichert:',JSON.stringify(mine.filter(m=>/XYZ98765/.test(m.link||'')).map(m=>m.title)));
 if(!mine.some(m=>/XYZ98765/.test(m.link||'')&&m.title==='Instagram-Post von @gravel.gerda'&&m.source==='instagram')) bad('Instagram-Post ohne Titel nicht gespeichert');
 // Ohne Instagram-Link bleibt der Titel Pflicht
 await q.click('#ncNew'); await q.waitForTimeout(400);
 await q.click('#ncMore summary'); await q.fill('#ncHandle',''); await q.fill('#ncName','Firma X'); await q.fill('#ncLink','https://example.com/neu'); await q.click('#nc button[type=submit]'); await q.waitForTimeout(500);
 const er=await q.evaluate(()=>(document.querySelector('#ncErr')||{}).textContent||'');
 if(!/Titel/.test(er)) bad('Website-Link ohne Titel wird nicht abgelehnt');

 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
