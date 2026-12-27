// v.252 Stufe 1: Fitting-Studio zeigt Start, Kunden, Fitting, Berichte, Termine.
// Alles andere liegt unter „Module“, ist standardmäßig aus und bleibt über die Module-Tabelle erreichbar.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
  await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});

  // 1 Bestehender Studio-Laden ohne Modul-Wahl → beim Laden einmalig auf „nur Fitting“
  await q.evaluate(()=>{ const f=window.__fitframe; f.S().settings={shopType:'studio'}; f.save(); });
  await q.reload(); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});
  const mig=await q.evaluate(()=>{ const s=window.__fitframe.S(); return {mods:s.settings.mods,migrated:s.settings.modsMigrated}; });
  console.log('1 Migration:',JSON.stringify(mig));
  if(JSON.stringify(mig.mods)!==JSON.stringify(['fitting'])) bad('Studio startet nicht mit nur „Fitting“');
  if(Number(mig.migrated)!==2) bad('Migration nicht vermerkt');

  // 2 Hauptnavigation: Start, Kunden, Fitting, Berichte, Termine, Mehr
  const nav=await q.evaluate(()=>[...document.querySelectorAll('#bottomnav button')].map(x=>x.dataset.nav));
  console.log('2 Hauptnavigation:',JSON.stringify(nav));
  const want=['dashboard','termine','kunden','werkstatt'];
  if(nav.length!==5||want.some((r,i)=>nav[i]!==r)) bad('Hauptnavigation ist nicht Heute, Kalender, Kunden, Werkstatt und Plus');

  // 3 Ausgeschaltete Module erscheinen nicht im Seitenmenü
  const side=await q.evaluate(()=>[...document.querySelectorAll('#side [data-nav]')].map(x=>x.dataset.nav));
  ['werkstatt','quickfit','preise','lager','produktdb','fahrwerk','portal','hardware','ki','qualitaet'].forEach(r=>{ if(side.includes(r)) bad('trotz aus im Menü: '+r); });

  // 4 Alle 38 Bereiche bauen sich ohne Fehler auf
  const all=await q.evaluate(()=>{ const f=window.__fitframe; const routes=Object.keys(f.VIEWS).filter(r=>typeof f.VIEWS[r]==='function'); const bad=[];
    routes.forEach(r=>{ try{ f.ui.route=r; f.VIEWS[r](); }catch(e){ bad.push(r+': '+e.message); } }); return {n:routes.length,bad}; });
  console.log('4 Bereiche:',JSON.stringify(all));
  if(all.n<38) bad('weniger als 38 Bereiche ('+all.n+')');
  if(all.bad.length) bad('Bereich bricht: '+all.bad.join(', '));

  // 5 Mehr → Ladentyp & Module listet alle Bereiche mit Schalter
  await q.evaluate(()=>window.__fitframe.go('mehr',{noPush:true})); await q.waitForTimeout(400);
  const table=await q.evaluate(()=>{ const d=[...document.querySelectorAll('details.more')].find(x=>/Alle Bereiche und ihr Modul/.test((x.querySelector('summary')||{}).innerText||'')); return d?{rows:d.querySelectorAll('tbody tr').length,switches:d.querySelectorAll('input[data-change=modSet]').length}:null; });
  console.log('5 Module-Tabelle:',JSON.stringify(table));
  if(!table||table.rows<38) bad('Module-Tabelle listet nicht alle Bereiche');
  if(!table||!table.switches) bad('Module-Tabelle hat keine Schalter');

  // 6 „Alles zeigen“ und „Standard Fitting-Studio“ wirken sofort
  await q.evaluate(()=>window.__fitframe.ACT.modAll()); await q.waitForTimeout(300);
  const on=await q.evaluate(()=>({mods:window.__fitframe.S().settings.mods,side:[...document.querySelectorAll('#side [data-nav]')].map(x=>x.dataset.nav)}));
  console.log('6 alles an:',JSON.stringify({mods:on.mods,module:on.side.includes('module')}));
  if(on.mods.length!==6||!on.mods.includes('werkstatt')||!on.mods.includes('ride')) bad('„Alles zeigen“ schaltet nicht alle Module an');
  await q.evaluate(()=>window.__fitframe.ACT.modPreset()); await q.waitForTimeout(300);
  const back=await q.evaluate(()=>{ const s=window.__fitframe.S(); return {mods:s.settings.mods,shopType:s.settings.shopType}; });
  console.log('7 zurück:',JSON.stringify(back));
  if(JSON.stringify(back.mods)!==JSON.stringify(['fitting'])||back.shopType!=='studio') bad('„Standard Fitting-Studio“ stellt nicht zurück');

  // 7 Die fünf Bereiche öffnen und sind nicht leer
  for(const r of ['dashboard','kunden','fitting','berichte','termine']){
    await q.evaluate(r=>window.__fitframe.go(r,{noPush:true}),r); await q.waitForTimeout(300);
    const n=await q.evaluate(()=>document.body.innerText.replace(/\s+/g,' ').length);
    if(n<60) bad('Seite leer: '+r);
  }

  // 8 Version (steht unter Mehr → Ladentyp & Module; erst dorthin wechseln)
  await q.evaluate(()=>window.__fitframe.go('mehr',{noPush:true})); await q.waitForTimeout(300);
  const ver=await q.evaluate(()=>document.getElementById('appVer')?document.getElementById('appVer').textContent:'');
  console.log('8 Version:',ver); const vn=Number((ver.match(/v\.(\d+)/)||[])[1]||0); if(vn<252) bad('Version nicht ab v.252');

  console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
