// v.355 App-Icons exakt wie in der Bikey-Pass-App (Korrektur Dominik:
// „Icons sehen nicht so aus wie in Bikey App“ – echte Pass-Werte aus
// rad.html: .tool .ti 42×42 px, Radius 14 px, Hintergrund Farbe 16 %
// getönt, Symbol in voller TC-Farbe statt weiß, kein Verlauf, kein
// Schatten, SVG 22 px Strich 1.8; untere Leiste wie Pass-Tabs:
// inaktiv dunkel, aktiv orange getönt). Alle Menüpunkte bleiben,
// Widgets (Hero, Kennzahlen) bleiben ruhig, kein Querscroll 390 px.
const {chromium}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
  const c=await b.newContext({viewport:{width:390,height:844},locale:'de-DE',hasTouch:true,isMobile:true});
  const p=await c.newPage(); p.on('pageerror',e=>errs.push('software: '+e.message));
  await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
  const iconStyle=els=>els.map(e=>{ const s=getComputedStyle(e),r=e.getBoundingClientRect(),svg=e.querySelector('svg');
    return {w:Math.round(r.width),h:Math.round(r.height),radius:s.borderRadius,bg:s.backgroundColor,bgImg:s.backgroundImage,
      color:s.color,shadow:s.boxShadow,svg:svg?Math.round(svg.getBoundingClientRect().width):0,
      stroke:svg?getComputedStyle(svg).strokeWidth:''}; });
  const checkIcons=(label,list)=>{ if(list.length<5) bad(label+': zu wenige Icons '+list.length);
    for(const i of list){ if(i.w!==42||i.h!==42) bad(label+': Icon nicht 42×42 wie Pass: '+JSON.stringify(i));
      if(i.radius!=='14px') bad(label+': Radius nicht 14px wie Pass: '+i.radius);
      if(i.bgImg!=='none') bad(label+': Verlauf statt Pass-Tönung: '+i.bgImg);
      if(!/\/ 0\.16\)$/.test(i.bg)) bad(label+': Hintergrund nicht Farbe 16% wie Pass: '+i.bg);
      if(i.color==='rgb(255, 255, 255)') bad(label+': Symbol weiß statt farbig wie Pass');
      if(i.shadow!=='none') bad(label+': Schatten statt Pass (none): '+i.shadow);
      if(i.svg!==22) bad(label+': SVG nicht 22px wie Pass: '+i.svg);
      if(i.stroke!=='1.8px') bad(label+': Strich nicht 1.8 wie Pass: '+i.stroke); }
    if(new Set(list.map(i=>i.color)).size<5) bad(label+': Symbolfarben zu wenig verschieden'); };
  const dash=await p.evaluate(()=>{ const cs=e=>getComputedStyle(e);
    const nav=[...document.querySelectorAll('#bottomnav button:not(.plus)')];
    const act=document.querySelector('#bottomnav button[aria-current="page"]');
    return {ver:window.__fitframe.APP_VER,ov:document.documentElement.scrollWidth>innerWidth+1,
      navN:nav.length,navCol:[...new Set(nav.filter(n=>n!==act).map(n=>cs(n).color))],
      actBg:act?cs(act).backgroundColor:'',actCol:act?cs(act).color:''}; });
  const quick=await p.evaluate(()=>[...document.querySelectorAll('.dn-q1>span')].map(e=>{ const s=getComputedStyle(e),r=e.getBoundingClientRect(),svg=e.querySelector('svg');
    return {w:Math.round(r.width),h:Math.round(r.height),radius:s.borderRadius,bg:s.backgroundColor,bgImg:s.backgroundImage,color:s.color,shadow:s.boxShadow,svg:svg?Math.round(svg.getBoundingClientRect().width):0,stroke:svg?getComputedStyle(svg).strokeWidth:''}; }));
  console.log('1 Dashboard:',JSON.stringify(dash),'Schnell-Icons:',JSON.stringify(quick));
  if(!/\.355$/.test(dash.ver)) bad('APP_VER nicht v.355: '+dash.ver);
  if(dash.ov) bad('Dashboard Querscroll 390px');
  checkIcons('Schnellzugriff',quick);
  if(dash.navN<4) bad('Untere Leiste fehlt: '+dash.navN);
  if(dash.actCol!=='rgb(181, 74, 8)') bad('Aktive Leiste nicht Pass-Orange #b54a08: '+dash.actCol);
  const mehrN=await p.evaluate(()=>{ window.__fitframe.go('mehr');
    return {n:document.querySelectorAll('.moregrid .tile').length,ov:document.documentElement.scrollWidth>innerWidth+1}; });
  const mehr=await p.evaluate(()=>[...document.querySelectorAll('.moregrid .tile .ti')].map(e=>{ const s=getComputedStyle(e),r=e.getBoundingClientRect(),svg=e.querySelector('svg');
    return {w:Math.round(r.width),h:Math.round(r.height),radius:s.borderRadius,bg:s.backgroundColor,bgImg:s.backgroundImage,color:s.color,shadow:s.boxShadow,svg:svg?Math.round(svg.getBoundingClientRect().width):0,stroke:svg?getComputedStyle(svg).strokeWidth:''}; }));
  console.log('2 Alle Bereiche:',JSON.stringify(mehrN),'Icons:',mehr.length,JSON.stringify(mehr.slice(0,3)));
  if(mehrN.n<15) bad('Menüpunkte fehlen in Alle Bereiche: '+mehrN.n);
  if(mehrN.ov) bad('Alle Bereiche Querscroll 390px');
  checkIcons('Alle Bereiche',mehr);
  const dark=await p.evaluate(()=>{ document.documentElement.dataset.theme='dark'; window.__fitframe.go('dashboard');
    const act=document.querySelector('#bottomnav button[aria-current="page"]');
    return {ov:document.documentElement.scrollWidth>innerWidth+1,actCol:act?getComputedStyle(act).color:''}; });
  const darkQuick=await p.evaluate(()=>[...document.querySelectorAll('.dn-q1>span')].map(e=>{ const s=getComputedStyle(e),r=e.getBoundingClientRect(),svg=e.querySelector('svg');
    return {w:Math.round(r.width),h:Math.round(r.height),radius:s.borderRadius,bg:s.backgroundColor,bgImg:s.backgroundImage,color:s.color,shadow:s.boxShadow,svg:svg?Math.round(svg.getBoundingClientRect().width):0,stroke:svg?getComputedStyle(svg).strokeWidth:''}; }));
  console.log('3 Dunkel:',JSON.stringify(dark));
  if(dark.ov) bad('Dunkel Querscroll 390px');
  checkIcons('Dunkel Schnellzugriff',darkQuick);
  if(dark.actCol!=='rgb(255, 122, 61)') bad('Dunkel aktive Leiste nicht Pass-Orange #ff7a3d: '+dark.actCol);
  console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
