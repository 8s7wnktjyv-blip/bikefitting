// v.352 Perfekt-Runde Handy: 390x844 ohne Querscroll (Dashboard + Pass 5 Punkte),
// Demo-Chip UND Handlungsbedarf-Chips gleichzeitig in der Kundenliste (t171-Regression),
// Demo-Pille erklärt sich sichtbar, Pass-Toast bricht um statt zu überlaufen,
// Tab-Schrift >=11px, .mp-load bricht um.
const {chromium}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
  const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
  const c=await b.newContext({viewport:{width:390,height:844},locale:'de-DE',hasTouch:true,isMobile:true});
  await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); }catch(e){} });
  const p=await c.newPage(); p.on('pageerror',e=>errs.push('software: '+e.message));
  await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});
  const dash=await p.evaluate(()=>({ov:document.documentElement.scrollWidth>innerWidth+1,
    pill:document.querySelector('.demo-pill')?document.querySelector('.demo-pill').innerText.replace(/\s+/g,' '):'',
    kpiMask:(()=>{ const k=document.querySelector('.dn-kpis'); return k?getComputedStyle(k).maskImage||getComputedStyle(k).webkitMaskImage:''; })()}));
  console.log('1 Dashboard:',JSON.stringify(dash));
  if(dash.ov) bad('Dashboard Querscroll 390px');
  if(!/Demo/.test(dash.pill)||!/fiktiv/.test(dash.pill)) bad('Demo-Pille ohne sichtbare Erklärung: '+dash.pill);
  // Kundenliste: Demo-Chip + Nachkontrolle-Chip am selben (Demo-)Kunden
  const cust=await p.evaluate(()=>{ window.__fitframe.go('kunden',{noPush:true});
    const rows=[...document.querySelectorAll('tr[data-act="openCustomer"]')].map(tr=>tr.innerText.replace(/\s+/g,' '));
    return {ov:document.documentElement.scrollWidth>innerWidth+1,rows}; });
  console.log('2 Kunden:',JSON.stringify(cust.rows.map(r=>r.slice(0,90))));
  const lena=cust.rows.find(r=>r.startsWith('LH Lena Hoffmann')||/Lena Hoffmann/.test(r));
  if(!lena) bad('Lena Hoffmann fehlt in Kundenliste');
  else { if(!/Demo/.test(lena)) bad('Demo-Chip bei Lena fehlt'); if(!/Nachkontrolle überfällig/.test(lena)) bad('Nachkontrolle-Chip bei Demo-Kundin fehlt (t171)'); }
  if(cust.ov) bad('Kundenliste Querscroll 390px');
  // Pass: 5 Punkte, Tab-Schrift, Toast-Umbruch, mp-load-Umbruch
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('pass: '+e.message));
  const pages=[['Garage','/rad.html#meine&cfg='],['Werkstätten','/finder.html#w=1&cfg='],['Karte','/rad.html#karte&cfg='],['Marktplatz','/finder.html#markt=1&cfg='],['News','/rad.html#news&cfg=']];
  for(const [name,path] of pages){
    await q.goto(BASE+path+cfg);
    await q.waitForFunction(()=>document.querySelectorAll('#tabs a').length===5,null,{timeout:20000}).catch(()=>{});
    const st=await q.evaluate(()=>({tabs:document.querySelectorAll('#tabs a').length,
      ov:document.documentElement.scrollWidth>innerWidth+1,
      tabFs:Math.min(...[...document.querySelectorAll('#tabs a')].map(a=>parseFloat(getComputedStyle(a).fontSize)))}));
    console.log('3',name,JSON.stringify(st));
    if(st.tabs!==5) bad(name+': Pass-Menü nicht 5 Punkte');
    if(st.ov) bad(name+': Querscroll 390px');
    if(st.tabFs<11) bad(name+': Tab-Schrift unter 11px ('+st.tabFs+')');
  }
  const toast=await q.evaluate(()=>{ if(typeof window.toast==='function') window.toast('Ein sehr langer Hinweis, der auf dem Handy umbrechen muss statt rechts aus dem Bild zu laufen und abgeschnitten zu werden.');
    let el=document.getElementById('fyToast');
    if(!el){ el=document.createElement('div'); el.id='fyToast'; document.body.appendChild(el); el.textContent='Ein sehr langer Hinweis, der auf dem Handy umbrechen muss statt rechts aus dem Bild zu laufen.'; }
    el.style.opacity='1'; const r=el.getBoundingClientRect(), cs=getComputedStyle(el);
    const mp=document.createElement('div'); mp.className='mp-load'; mp.textContent='Werkstätten und Helfer in der Nähe werden geladen …';
    document.body.appendChild(mp); const mr=mp.getBoundingClientRect(), mcs=getComputedStyle(mp); mp.remove();
    return {left:r.left,right:r.right,ws:cs.whiteSpace,h:r.height,mpLeft:mr.left,mpRight:mr.right,mpWs:mcs.whiteSpace}; });
  console.log('4 Toast/mp-load:',JSON.stringify(toast));
  if(toast.left<0||toast.right>391) bad('Toast läuft aus dem Bild');
  if(toast.ws==='nowrap') bad('Toast nowrap');
  if(toast.mpLeft<0||toast.mpRight>391||toast.mpWs==='nowrap') bad('.mp-load läuft aus dem Bild / nowrap');
  console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
