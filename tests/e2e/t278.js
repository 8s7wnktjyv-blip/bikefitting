// v.342 Sicherheit: XSS-Helfer, Creator-Beitrag bleibt offen, Pass-Foto-Ausbruch blockiert
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});
  const p=await c.newPage(); p.on('pageerror',e=>errs.push('pass: '+e.message)); p.on('dialog',d=>d.accept());
  await p.goto(BASE+'/rad.html'); await p.waitForTimeout(1200);
  let r=await p.evaluate(()=>({url:typeof safeUrl,img:typeof safeImgSrc,
    js:safeUrl('JaVaScRiPt:alert(1)'),tab:safeUrl('java\tscript:alert(1)'),cred:safeUrl('https://user:pass@example.org/x'),
    ok:safeUrl('https://example.org/x'),rel:safeUrl('//evil.example/x'),
    breakout:safeImgSrc('data:image/jpeg;base64," onerror="window.__xss=1'),
    svg:safeImgSrc('data:image/svg+xml;base64,PHN2Zz48L3N2Zz4='),
    jpeg:!!safeImgSrc('data:image/jpeg;base64,/9j/4AAQSkZJRg=='),
    https:!!safeImgSrc('https://cdn.example.org/bild.jpg')}));
  log('1 Helfer Pass:',JSON.stringify(r));
  if(r.url!=='function'||r.img!=='function'||r.js||r.tab||r.cred||!r.ok||r.rel||r.breakout||r.svg||!r.jpeg||!r.https) bad('safeUrl/safeImgSrc im Pass falsch');
  // Präpariertes lokales Foto darf kein onerror auslösen
  await p.evaluate(()=>{ localStorage.setItem('fyfpass:img:ABCD2345','data:image/jpeg;base64," onerror="window.__xss=1'); localStorage.setItem('fyfpass:mine',JSON.stringify([{code:'ABCD2345',name:'Testrad',type:'gravel'}])); });
  await p.reload(); await p.waitForTimeout(1200);
  r=await p.evaluate(()=>({xss:!!window.__xss,html:document.body.innerHTML.includes('onerror="window.__xss')}));
  log('2 Foto-Ausbruch:',JSON.stringify(r));
  if(r.xss||r.html) bad('Präpariertes Pass-Foto löst aus / steht im HTML');
  // Creator-Auto-Freigabe aus
  r=await p.evaluate(async()=>{ try{ return await postAuto(); }catch(e){ return 'err:'+e.message; } });
  log('3 Creator-Auto-Freigabe:',r);
  if(r!==false) bad('Creator-Beiträge würden automatisch freigegeben');
  // Händler-App Helfer + Version/DB
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('software: '+e.message)); q.on('dialog',d=>d.accept());
  await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
  r=await q.evaluate(()=>{ const F=window.__fitframe; return {js:F.safeUrl('javascript:alert(1)'),ok:F.safeUrl('https://example.org'),img:F.safeImgSrc('data:image/png;base64," onerror="x'),ver:F.APP_VER,db:F.DB_SCHEMA}; });
  log('4 Helfer Software:',JSON.stringify(r));
  if(r.js||!r.ok||r.img||r.db!==41||!/^\d{4}-\d{2}-\d{2}\.\d+$/.test(r.ver)) bad('Helfer/Version/DB-Stand in Software falsch');
  log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
