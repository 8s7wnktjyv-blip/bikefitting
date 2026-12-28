// v.331 UX: Deutsch als Standard (auch bei englischem Handy), Onboarding 6 Seiten mit Icons, Knöpfe, leere Zustände, Foto beim Anlegen, Pass-Struktur
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
 const c=await b.newContext({...devices['iPhone 13'],locale:'en-US'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push('Seite: '+e.message));
 await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(1500);
 let r=await q.evaluate(()=>({lang:window.FYF_LANG,h:(document.querySelector('.intro h1')||{}).textContent})); log('1 Sprache bei englischem Handy:',JSON.stringify(r)); if(r.lang!=='de'||!/Pass/.test(r.h||'')) bad('Standard ist nicht Deutsch');
 const S=[]; for(let i=0;i<10;i++){ const x=await q.evaluate(()=>{ const s=document.querySelector('.intro .ill svg'); const nx=document.getElementById('inx'); return {h:document.querySelector('.intro h1').textContent,svg:!!s,shapes:s?s.querySelectorAll('path,circle,rect').length:0,gDraw:s?s.querySelectorAll('g.draw').length:0,li:document.querySelectorAll('.intro .ilist li').length,btn:nx.textContent,cls:nx.className,n:document.querySelector('.intro .muted').textContent}; }); S.push(x); if(/anlegen/.test(x.btn)) break; await q.evaluate(()=>document.getElementById('inx').click()); await q.waitForTimeout(250); }
 log('2 Onboarding:',S.map(x=>x.h).join(' | ')); if(S.length!==6) bad('Onboarding hat nicht 6 Seiten: '+S.length);
 if(S.some(x=>!x.svg||x.shapes<2||x.gDraw)) bad('Icon fehlt oder animiert über <g>'); if(S.some(x=>x.li>4)) bad('Mehr als 4 Punkte pro Seite'); if(S.some(x=>!/\bbtn\b/.test(x.cls))) bad('Weiter-Knopf ohne Hauptknopf-Stil');
 if(!/Diebstahl/.test(S[1].h)) bad('Diebstahlschutz nicht vorne');
 await q.evaluate(()=>document.getElementById('inx').click()); await q.waitForTimeout(900);
 r=await q.evaluate(()=>({h:(document.querySelector('h1')||{}).textContent,ph:!!document.querySelector('[data-regph] input[type=file]')})); log('3 Nach Onboarding:',JSON.stringify(r)); if(r.h!=='Rad registrieren'||!r.ph) bad('„Rad jetzt anlegen“ öffnet nicht das Formular mit Foto');
 // Foto wählen (1×1 PNG) und registrieren
 const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==','base64');
 await q.setInputFiles('[data-regph] input[type=file]',{name:'rad.png',mimeType:'image/png',buffer:png}); await q.waitForTimeout(600);
 r=await q.evaluate(()=>!!document.querySelector('[data-regph] img')); log('4 Fotovorschau:',r); if(!r) bad('Fotovorschau fehlt');
 if(await q.locator('#rgall').count()) await q.click('#rgall'); await q.fill('#rb','Canyon'); await q.fill('#rm','Grizl'); await q.fill('#rf','WTEST'+Date.now()%100000); await q.check('#rx'); await q.evaluate(()=>document.querySelector('#rg button.btn:not(#rfscan):not([data-regphx])').click()); await q.waitForTimeout(1500);
 r=await q.evaluate(()=>({h:(document.querySelector('h1')||{}).textContent,ps:[...document.querySelectorAll('.pass-struct [data-psk]')].map(b=>b.querySelector('b').textContent),code:(mine()[0]||{}).code})); log('5 Nach Registrierung:',JSON.stringify(r)); if(r.ps.length!==6) bad('Pass-Struktur fehlt');
 const ph=await q.evaluate(c=>photosGet(c).length,r.code); log('6 Foto im Pass:',ph); if(ph!==1) bad('Foto nicht im Pass gespeichert');
 // News leer
 await q.goto(BASE+'/rad.html#news&cfg='+cfg); await q.waitForTimeout(1500); r=await q.evaluate(()=>{ const e=document.querySelector('.es'); const cards=document.querySelectorAll('.nw-card,.news-card,[data-nid]').length; const h=emptyState('news','T','X','<button class="btn">A</button>'); return {es:e?e.querySelector('.es-t').textContent:null,cards,fn:/class="card es"/.test(h)}; }); log('7 News:',JSON.stringify(r)); if(!r.fn) bad('Leerer Zustand fehlt');
 // Dunkel: Hauptknopf lesbar
 await q.evaluate(()=>{ localStorage.setItem('fyfpass:theme','dark'); }); await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.reload(); await q.waitForTimeout(1500);
 r=await q.evaluate(()=>{ const e=document.querySelector('.btn:not(.ghost)'); const s=getComputedStyle(e); return {bg:s.backgroundColor,col:s.color}; }); log('8 Knopf dunkel:',JSON.stringify(r)); if(r.bg===r.col||/245, 245, 247\)$/.test(r.col)&&/245, 245, 247\)$/.test(r.bg)) bad('Knopf im Dunkelmodus unlesbar');
 // Marktplatz Deutsch
 await q.goto(BASE+'/finder.html#markt=1&cfg='+cfg); await q.waitForTimeout(1500); r=await q.evaluate(()=>document.body.innerText); if(/Marketplace|Workshops/.test(r)) bad('Finder noch englisch');
 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
