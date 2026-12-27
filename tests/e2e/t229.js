// v.254 Ohne gewählten Ladentyp gilt Fitting-Studio: sechs Punkte im Hauptmenü, alles andere aus.
// Bikey Ride ist ein Modul und standardmäßig aus.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});

 // 1 Demo-Laden ohne Ladentyp verhält sich wie Fitting-Studio
 const st=await q.evaluate(()=>{ const s=window.__fitframe.S(); return {shopType:s.settings.shopType||'',mods:s.settings.mods,migrated:s.settings.modsMigrated}; });
 console.log('1 Einstellungen:',JSON.stringify(st));
 if(st.shopType) bad('Der Demo-Laden hat schon einen Ladentyp');
 if(JSON.stringify(st.mods)!==JSON.stringify(['fitting'])) bad('Module sind nicht auf „nur Fitting“ gesetzt ('+JSON.stringify(st.mods)+')');
 if(Number(st.migrated)!==2) bad('Migration nicht vermerkt');

 // 2 Hauptmenü: Start, Kunden, Fitting, Berichte, Termine, Mehr
 const nav=await q.evaluate(()=>[...document.querySelectorAll('#bottomnav button')].map(x=>x.dataset.nav).filter(Boolean));
 console.log('2 Hauptnavigation:',JSON.stringify(nav));
 if(JSON.stringify(nav)!==JSON.stringify(['dashboard','termine','kunden','werkstatt'])) bad('Hauptmenü ist nicht die neue Leiste (Heute, Kalender, Kunden, Werkstatt, Plus)');

 // 3 Bikey Ride ist aus und nirgends im Menü; die Module-Tabelle kennt es
 const side=await q.evaluate(()=>[...document.querySelectorAll('#side [data-nav]')].map(x=>x.dataset.nav));
 console.log('3 Seitenmenü:',JSON.stringify(side));
 ['werkstatt','quickfit','preise','fyfRide','fahrwerk'].forEach(r=>{ if(side.includes(r)) bad('trotz aus im Menü: '+r); });
 await q.evaluate(()=>window.__fitframe.go('mehr',{noPush:true})); await q.waitForTimeout(400);
 const row=await q.evaluate(()=>{ const d=[...document.querySelectorAll('details.more')].find(x=>/Alle Bereiche und ihr Modul/.test((x.querySelector('summary')||{}).innerText||'')); if(!d) return null; d.open=true;
   const tr=[...d.querySelectorAll('tbody tr')].find(x=>x.querySelector('[data-nav="fyfRide"]')); return tr?{text:tr.innerText.replace(/\s+/g,' '),on:!!tr.querySelector('input[data-change=modSet]:checked')}:null; });
 console.log('4 Module-Zeile Bikey Ride:',JSON.stringify(row));
 if(!row) bad('Module-Tabelle führt Bikey Ride nicht');
 if(row&&row.on) bad('Bikey Ride ist standardmäßig an');

 // 4 „Alles zeigen“ schaltet Ride mit ein, „Standard Fitting-Studio“ wieder aus
 await q.evaluate(()=>window.__fitframe.ACT.modAll()); await q.waitForTimeout(300);
 const all=await q.evaluate(()=>window.__fitframe.S().settings.mods);
 console.log('5 alles an:',JSON.stringify(all));
 if(!all.includes('ride')) bad('„Alles zeigen“ schaltet Bikey Ride nicht ein');
 await q.evaluate(()=>window.__fitframe.ACT.modPreset()); await q.waitForTimeout(300);
 const back=await q.evaluate(()=>window.__fitframe.S().settings.mods);
 console.log('6 zurück:',JSON.stringify(back)); if(back.includes('ride')) bad('„Standard Fitting-Studio“ lässt Bikey Ride an');

 // 5 Kennzahlen starten nie negativ (0 → Zielwert)
 await q.evaluate(()=>window.__fitframe.go('dashboard',{noPush:true})); await q.waitForTimeout(90);
 const neg=await q.evaluate(()=>[...document.querySelectorAll('.kpi b.num')].map(b=>b.textContent.trim()).filter(t=>/^[-\u2212]\d/.test(t)));
 console.log('7 Kennzahlen während des Hochzählens:',JSON.stringify(neg)); if(neg.length) bad('Kennzahlen zeigen negative Zwischenwerte: '+neg.join(', '));
 await q.waitForTimeout(900);
 const fin=await q.evaluate(()=>[...document.querySelectorAll('.kpi b.num')].map(b=>b.textContent.trim()));
 console.log('8 Kennzahlen am Ende:',JSON.stringify(fin)); if(fin.some(t=>/^[-\u2212]/.test(t))) bad('Kennzahl bleibt negativ');

 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
