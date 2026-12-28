// v.356 Handy-Fixes (Dominik): Werkstatt nur „Rad annehmen“ oben, andere
// drei unter „Mehr“, „Heute zu erledigen“ ohne Scrollen sichtbar;
// Kundenliste ohne rotes X, Löschen im „Mehr“-Menü mit Rückfrage;
// Start-Kennzahlen bündig zur schwarzen Karte, dritte Kachel ganz;
// Alle Bereiche Beschreibungen zweizeilig statt „…“; Kunden/Werkstatt/
// Rechnungen 16 px Abstand Einleitung–Knopf. Hell/dunkel, 390 + 1280,
// kein Querscroll, Touch-Ziele 44 px.
const {chromium}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
  const setup=async p=>{ await p.goto(BASE+'/index.html');
    await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
    await p.evaluate(()=>{ const F=window.__fitframe,S=F.S();
      S.settings={...(S.settings||{}),shopType:'haendler',shopAsked:true,
        mods:['fitting','quickfit','fahrwerk','verkauf','werkstatt','ride'],extra:true}; F.save(); }); };
  const gap=()=>{ const p=document.querySelector('.pagehead p');
    const row=document.querySelector('.pagehead>.row');
    return Math.round(row.getBoundingClientRect().top-p.getBoundingClientRect().bottom); };
  const c=await b.newContext({viewport:{width:390,height:844},locale:'de-DE',hasTouch:true,isMobile:true});
  const p=await c.newPage(); p.on('pageerror',e=>errs.push('software: '+e.message));
  await setup(p);
  // Start: Kennzahlen bündig, dritte Kachel ganz sichtbar
  const dash=await p.evaluate(()=>{ window.__fitframe.go('dashboard');
    const live=document.querySelector('.dn-live').getBoundingClientRect();
    const k=[...document.querySelectorAll('.dn-kpi')].map(e=>e.getBoundingClientRect());
    return {ver:window.__fitframe.APP_VER,ov:document.documentElement.scrollWidth>innerWidth+1,
      liveX:Math.round(live.x),k0x:Math.round(k[0].x),k2r:Math.round(k[2].right),
      kh:Math.min(...k.map(r=>Math.round(r.height)))}; });
  console.log('1 Start:',JSON.stringify(dash));
  if(!/\.357$/.test(dash.ver)) bad('APP_VER nicht v.357: '+dash.ver);
  if(dash.ov) bad('Start Querscroll 390px');
  if(Math.abs(dash.liveX-dash.k0x)>1) bad('Kennzahlen linker Rand nicht wie schwarze Karte: '+dash.k0x+' vs '+dash.liveX);
  if(dash.k2r>390-31) bad('Dritte Kennzahl abgeschnitten, rechts='+dash.k2r);
  if(dash.kh<44) bad('Kennzahl Touch-Ziel unter 44px: '+dash.kh);
  // Werkstatt: nur Rad annehmen + Mehr, Heute ohne Scrollen, 16px Abstand
  const wo=await p.evaluate(()=>{ window.__fitframe.go('werkstatt'); window.scrollTo(0,0);
    const h=[...document.querySelectorAll('.panel-h h3')].find(e=>/Heute zu erledigen/.test(e.textContent));
    const panel=h.closest('section').getBoundingClientRect();
    const menu=[...document.querySelectorAll('.wo-more-menu .btn')];
    const intake=document.querySelector('.wo-intake').getBoundingClientRect();
    const mehr=document.querySelector('.wo-more>summary').getBoundingClientRect();
    return {ov:document.documentElement.scrollWidth>innerWidth+1,
      intakeH:Math.round(intake.height),mehrH:Math.round(mehr.height),mehrR:Math.round(mehr.right),
      menuN:menu.length,menuHidden:menu.every(e=>e.getBoundingClientRect().height===0),
      heuteTop:Math.round(panel.top),heuteBottom:Math.round(panel.bottom)}; });
  const woGap=await p.evaluate(gap);
  console.log('2 Werkstatt:',JSON.stringify(wo),'Abstand',woGap);
  if(wo.ov) bad('Werkstatt Querscroll 390px');
  if(wo.intakeH<44||wo.mehrH<44) bad('Werkstatt Touch-Ziele unter 44px');
  if(wo.mehrR>390-31) bad('Mehr-Knopf abgeschnitten, rechts='+wo.mehrR);
  if(wo.menuN!==3||!wo.menuHidden) bad('Andere drei Knöpfe nicht unter Mehr versteckt: '+JSON.stringify(wo));
  if(wo.heuteBottom>844-90) bad('Heute zu erledigen nicht ohne Scrollen sichtbar, unten='+wo.heuteBottom);
  if(Math.abs(woGap-16)>1) bad('Werkstatt Abstand Einleitung–Knopf nicht 16px: '+woGap);
  await p.click('.wo-more>summary'); await p.waitForTimeout(250);
  const menuOpen=await p.evaluate(()=>[...document.querySelectorAll('.wo-more-menu .btn')]
    .map(e=>e.textContent.trim()+'|'+Math.round(e.getBoundingClientRect().height)));
  console.log('3 Mehr-Menü offen:',JSON.stringify(menuOpen));
  if(menuOpen.length!==3||menuOpen.some(x=>Number(x.split('|')[1])<44)) bad('Mehr-Menü nicht drei Knöpfe mit 44px');
  // Kunden: kein rotes X, Mehr-Menü, Löschen nur mit Rückfrage, 16px
  const ku=await p.evaluate(()=>{ window.__fitframe.go('kunden'); window.scrollTo(0,0);
    const m=[...document.querySelectorAll('.cust-more')];
    return {ov:document.documentElement.scrollWidth>innerWidth+1,
      x:document.querySelectorAll('tr [data-act="custDelete"]').length,
      mehrN:m.length,mehrH:Math.min(...m.map(e=>Math.round(e.getBoundingClientRect().height))),
      mehrR:Math.max(...m.map(e=>Math.round(e.getBoundingClientRect().right))),
      n:window.__fitframe.S().customers.length}; });
  const kuGap=await p.evaluate(gap);
  console.log('4 Kunden:',JSON.stringify(ku),'Abstand',kuGap);
  if(ku.ov) bad('Kunden Querscroll 390px');
  if(ku.x) bad('Rotes X noch in Kundenliste: '+ku.x);
  if(ku.mehrN<4||ku.mehrH<44) bad('Mehr-Knöpfe fehlen oder unter 44px: '+JSON.stringify(ku));
  if(ku.mehrR>390-31) bad('Mehr-Knopf in Kundenliste abgeschnitten: '+ku.mehrR);
  if(Math.abs(kuGap-16)>1) bad('Kunden Abstand Einleitung–Knopf nicht 16px: '+kuGap);
  await p.evaluate(()=>document.querySelector('.cust-more').scrollIntoView({block:'center'}));
  await p.click('.cust-more'); await p.waitForTimeout(350);
  const drawer=await p.evaluate(()=>document.querySelector('.drawer')?.textContent||'');
  if(!/Kundenakte öffnen/.test(drawer)||!/Kunde löschen/.test(drawer)) bad('Mehr-Menü ohne Öffnen/Löschen: '+drawer.slice(0,120));
  await p.click('.drawer [data-act="custDelete"]'); await p.waitForTimeout(350);
  const confirm=await p.evaluate(()=>({t:document.querySelector('.drawer')?.textContent||'',
    input:!!document.querySelector('.drawer #cd_n'),n:window.__fitframe.S().customers.length}));
  console.log('5 Löschen-Rückfrage:',confirm.input,'Kunden unverändert:',confirm.n===ku.n);
  if(!/endgültig löschen/.test(confirm.t)||!confirm.input) bad('Löschen ohne Rückfrage mit Namensbestätigung');
  if(confirm.n!==ku.n) bad('Kunde wurde ohne Bestätigung gelöscht');
  await p.evaluate(()=>{ const b=[...document.querySelectorAll('.drawer .btn')].find(e=>e.textContent.trim()==='Abbrechen'); if(b) b.click(); });
  // Rechnungen: 16px Abstand
  await p.evaluate(()=>{ window.__fitframe.go('rechnungen'); window.scrollTo(0,0); });
  const reGap=await p.evaluate(gap);
  const reOv=await p.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1);
  console.log('6 Rechnungen Abstand',reGap,'Querscroll',reOv);
  if(reOv) bad('Rechnungen Querscroll 390px');
  if(Math.abs(reGap-16)>1) bad('Rechnungen Abstand Einleitung–Knopf nicht 16px: '+reGap);
  // Alle Bereiche: Beschreibungen zweizeilig, kein „…“, nichts abgeschnitten
  const mehr=await p.evaluate(()=>{ window.__fitframe.go('mehr'); window.scrollTo(0,0);
    const spans=[...document.querySelectorAll('.moregrid .tile>span:not(.ti)')];
    return {ov:document.documentElement.scrollWidth>innerWidth+1,n:spans.length,
      cut:spans.filter(e=>e.scrollHeight>e.clientHeight+1).map(e=>e.textContent),
      dots:spans.filter(e=>/…\s*$/.test(e.textContent)).length,
      tileH:Math.min(...[...document.querySelectorAll('.moregrid .tile')].map(e=>Math.round(e.getBoundingClientRect().height)))}; });
  console.log('7 Alle Bereiche:',JSON.stringify(mehr));
  if(mehr.ov) bad('Alle Bereiche Querscroll 390px');
  if(mehr.n<15) bad('Menüpunkte fehlen: '+mehr.n);
  if(mehr.cut.length) bad('Beschreibungen abgeschnitten: '+mehr.cut.join(' / '));
  if(mehr.dots) bad('Beschreibungen mit …: '+mehr.dots);
  if(mehr.tileH<44) bad('Bereichs-Zeile unter 44px: '+mehr.tileH);
  // Dunkel: Start + Werkstatt
  const dark=await p.evaluate(()=>{ document.documentElement.dataset.theme='dark';
    window.__fitframe.go('dashboard');
    const live=document.querySelector('.dn-live').getBoundingClientRect();
    const k=document.querySelector('.dn-kpi').getBoundingClientRect();
    const d1={ov:document.documentElement.scrollWidth>innerWidth+1,align:Math.abs(live.x-k.x)<=1};
    window.__fitframe.go('werkstatt');
    return {...d1,ov2:document.documentElement.scrollWidth>innerWidth+1}; });
  console.log('8 Dunkel:',JSON.stringify(dark));
  if(dark.ov||dark.ov2) bad('Dunkel Querscroll 390px');
  if(!dark.align) bad('Dunkel Kennzahlen nicht bündig');
  await c.close();
  // Desktop 1280: Werkstatt Mehr öffnet, Start ohne Querscroll
  const c2=await b.newContext({viewport:{width:1280,height:800},locale:'de-DE'});
  const p2=await c2.newPage(); p2.on('pageerror',e=>errs.push('desktop: '+e.message));
  await setup(p2);
  await p2.evaluate(()=>window.__fitframe.go('werkstatt')); await p2.waitForTimeout(300);
  await p2.click('.wo-more>summary'); await p2.waitForTimeout(250);
  const desk=await p2.evaluate(()=>({ov:document.documentElement.scrollWidth>innerWidth+1,
    menu:[...document.querySelectorAll('.wo-more-menu .btn')].filter(e=>e.getBoundingClientRect().height>=44).length}));
  console.log('9 Desktop Werkstatt:',JSON.stringify(desk));
  if(desk.ov) bad('Desktop Werkstatt Querscroll');
  if(desk.menu!==3) bad('Desktop Mehr-Menü nicht drei Knöpfe: '+desk.menu);
  await c2.close();
  console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
