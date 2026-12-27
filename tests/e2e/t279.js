// v.344 Smoke: alle Händler-Bereiche über go() öffnen + alle 5 Pass-Menüpunkte, keine Seitenfehler, kein Querscroll
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
  const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});
  await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); }catch(e){} });
  const p=await c.newPage(); p.on('pageerror',e=>errs.push('software: '+e.message));
  await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});
  const routes=await p.evaluate(()=>Object.keys(window.__fitframe.VIEWS).filter(r=>typeof window.__fitframe.VIEWS[r]==='function'));
  console.log('1 Bereiche:',routes.length);
  if(routes.length<38) bad('weniger als 38 Bereiche ('+routes.length+')');
  for(const r of routes){
    await p.evaluate(x=>window.__fitframe.go(x,{noPush:true}),r); await p.waitForTimeout(120);
    const st=await p.evaluate(()=>{ const v=document.getElementById('view'); return {len:v?v.innerText.trim().length:0,ov:document.documentElement.scrollWidth>innerWidth+1,err:/konnte nicht geladen werden/.test(document.body.innerText)}; });
    if(!st.len) bad('Bereich leer: '+r);
    if(st.err) bad('Bereich Fehleransicht: '+r);
    if(st.ov) bad('Querscroll: '+r);
  }
  // Demo-/Speicherstatus sichtbar
  const pill=await p.evaluate(()=>{ const d=document.querySelector('.demo-pill'),s=document.querySelector('.topbar .savepill');
    const vis=x=>!!x&&getComputedStyle(x).display!=='none'&&x.getBoundingClientRect().width>0;
    return {demo:vis(d),save:vis(s),demoHidden:d?d.hidden:null}; });
  console.log('2 Status-Pillen:',JSON.stringify(pill));
  if(!pill.save) bad('Speicherstatus nicht sichtbar');
  if(!pill.demoHidden&&!pill.demo) bad('Demo-Kennzeichnung nicht sichtbar');
  // Pass: alle 5 Menüpunkte
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('pass: '+e.message));
  const pages=[['Garage','/rad.html#meine&cfg='],['Werkstätten','/finder.html#w=1&cfg='],['Karte','/rad.html#karte&cfg='],['Marktplatz','/finder.html#markt=1&cfg='],['News','/rad.html#news&cfg=']];
  for(const [name,path] of pages){
    await q.goto(BASE+path+cfg); await q.waitForTimeout(1400);
    const st=await q.evaluate(()=>({tabs:document.querySelectorAll('#tabs a').length,len:document.body.innerText.trim().length,ov:document.documentElement.scrollWidth>innerWidth+1,title:document.title}));
    console.log('3',name,JSON.stringify(st));
    if(st.tabs!==5) bad(name+': Pass-Menü nicht 5 Punkte');
    if(!st.len) bad(name+': leer');
    if(st.ov) bad(name+': Querscroll');
  }
  // cfg-XSS: präparierter Hash darf kein Markup injizieren
  await q.goto(BASE+'/rad.html#meine&cfg='+encodeURIComponent('x"><img src=x onerror="window.__xss=1">')); await q.waitForTimeout(900);
  const xss=await q.evaluate(()=>({hit:!!window.__xss,img:!!document.querySelector('img[src="x"]')}));
  console.log('4 cfg-XSS:',JSON.stringify(xss));
  if(xss.hit||xss.img) bad('cfg-Hash injiziert Markup');
  console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
