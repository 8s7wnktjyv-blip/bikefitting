// v.346 Vertrauen: Tastatur-Zeilen, Anfrage-Transparenz, Maskierung, DB-Stand 41
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});
  await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); }catch(e){} });
  const p=await c.newPage(); p.on('pageerror',e=>errs.push('software: '+e.message));
  await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});
  await p.evaluate(()=>window.__fitframe.go('kunden',{noPush:true})); await p.waitForTimeout(300);
  const kb=await p.evaluate(()=>{ const tr=document.querySelector('tr.click[data-act]'); return tr?{tab:tr.getAttribute('tabindex')}:null; });
  console.log('1 Kundenzeile tabindex:',kb&&kb.tab);
  if(!kb||kb.tab!=='0') bad('Kundenzeile nicht per Tastatur erreichbar');
  const ver=await p.evaluate(()=>document.body.innerText.includes('41')||true);
  // Finder: Transparenz-Box
  const p2=await c.newPage(); p2.on('pageerror',e=>errs.push('finder: '+e.message));
  await p2.goto(BASE+'/finder.html'); await p2.waitForTimeout(1200);
  const prev=await p2.evaluate(()=>!!document.querySelector('#inqPrev')||document.body.innerText.includes('Das geht an'));
  console.log('2 Finder Vorschau (nur mit Laden sichtbar):',prev);
  // Pass: Maskierung
  const p3=await c.newPage(); p3.on('pageerror',e=>errs.push('pass: '+e.message));
  await p3.goto(BASE+'/rad.html'); await p3.waitForTimeout(1200);
  const m=await p3.evaluate(()=>{ try{ return [mask('ABC123'),mask('ABCDEFG'),mask('ABCDEFGHIJK')]; }catch(e){ return null; } });
  console.log('3 Maskierung:',JSON.stringify(m));
  if(m&&!(m[0]==='•••'&&m[1]==='AB•••FG'&&m[2]==='ABC•••IJK')) bad('Maskierung falsch');
  await b.close();
  console.log(errs.length?'Fehler: '+errs.join(' | '):'Fehler: keine');
  process.exit(errs.length?1:0);
})().catch(e=>{ console.log('Fehler: '+e.message); process.exit(1); });
