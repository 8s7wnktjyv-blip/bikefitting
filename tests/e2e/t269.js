// v.328 Community-Touren: im Planer speichern & veröffentlichen (Start/Ziel gekürzt), auf der Karte für andere sichtbar, übernehmen, melden, zurückziehen
const {chromium,devices}=require('playwright'); const BASE='http://localhost:8765'; const LCSS=require('fs').readFileSync(__dirname+'/../../vendor/leaflet/leaflet.css','utf8');
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
  const H=(a,b)=>{ const R=6371000,r=Math.PI/180,x=Math.sin((b[1]-a[1])*r/2)**2+Math.cos(a[1]*r)*Math.cos(b[1]*r)*Math.sin((b[0]-a[0])*r/2)**2; return 2*R*Math.asin(Math.sqrt(x)); };
  const ctx=async()=>{ const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); }catch(e){} });
    await c.route(/tile|waymarkedtrails|cyclosm/,r=>r.fulfill({status:200,contentType:'image/png',body:Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==','base64')}));
    await c.route(/overpass|mail\.ru/,r=>r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:'{"elements":[]}'}));
    await c.route(/brouter\.de\/brouter/,r=>{ const u=new URL(r.request().url()); const ll=u.searchParams.get('lonlats').split('|').map(x=>x.split(',').map(Number)); const co=[]; let len=0;
      for(let i=0;i<ll.length-1;i++) for(let k=(i?1:0);k<=40;k++){ const t=k/40, p=[ll[i][0]+(ll[i+1][0]-ll[i][0])*t,ll[i][1]+(ll[i+1][1]-ll[i][1])*t,300+k]; if(co.length) len+=H(co[co.length-1],p); co.push(p); }
      r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({type:'FeatureCollection',features:[{type:'Feature',properties:{'track-length':String(Math.round(len)),'filtered ascend':'40'},geometry:{type:'LineString',coordinates:co}}]})}); });
    return c; };
  const clean=q=>q.evaluate(()=>{ [...document.querySelectorAll('body > *')].filter(e=>!e.classList.contains('tpage')&&getComputedStyle(e).position==='fixed'&&e.id!=='tabs'&&!e.matches('.sheet[role=dialog]')).forEach(e=>e.remove()); document.querySelectorAll('.sheet:not([role=dialog])').forEach(e=>e.remove()); });
  const T=q=>q.evaluate(()=>[...document.querySelectorAll('.tpage')].pop()); const last=(q,sel)=>q.evaluate(s=>{ const p=[...document.querySelectorAll('.tpage')].pop(); const e=p&&p.querySelector(s); if(e) e.click(); return !!e; },sel);
  // Gerät A plant und veröffentlicht
  const cA=await ctx(); const q=await cA.newPage(); q.on('pageerror',e=>errs.push('A: '+e.message)); await q.goto(BASE+'/rad.html#karte&cfg='+cfg); await q.addStyleTag({content:LCSS}); await q.waitForTimeout(1500); await clean(q);
  await q.evaluate(()=>document.querySelector('[data-mp="plan"]').click()); await q.waitForTimeout(1500); await clean(q);
  await q.evaluate(()=>[...document.querySelectorAll('.tr-plan')].pop().scrollIntoView({block:'center'})); await q.waitForTimeout(300);
  const bb=await q.evaluate(()=>{ const r=[...document.querySelectorAll('.tr-plan')].pop().getBoundingClientRect(); return {x:r.x,y:r.y,w:r.width,h:r.height}; });
  await q.touchscreen.tap(bb.x+bb.w*0.2,bb.y+bb.h*0.7); await q.waitForTimeout(500); await q.touchscreen.tap(bb.x+bb.w*0.85,bb.y+bb.h*0.2); await q.waitForTimeout(1300);
  await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); p.querySelector('#tpNm').value='Feierabendrunde Test'; }); 
  const ok=await last(q,'[data-pa="savepub"]:not([disabled])'); log('1 Speichern & veröffentlichen:',ok); if(!ok) bad('Knopf Speichern & veröffentlichen fehlt');
  await q.waitForTimeout(700); let s=await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); return {h:p.querySelector('h1').textContent,tr:p.querySelector('#pbTr')&&p.querySelector('#pbTr').checked,nm:p.querySelector('#pbNm')&&p.querySelector('#pbNm').value}; }); log('2 Formular:',JSON.stringify(s)); if(s.h!=='Tour veröffentlichen'||!s.tr) bad('Veröffentlichen-Formular / Wohnort-Schutz');
  await q.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); p.querySelector('#pbDs').value='Flach und ruhig.'; p.querySelector('#pbGo').click(); }); await q.waitForTimeout(1200);
  const pub=await q.evaluate(()=>{ const B=mapBikes(); const t=trList(B[0].code).find(z=>z.name==='Feierabendrunde Test'); return t&&{pub:t.pub,first:t.pts[0],last:t.pts[t.pts.length-1],code:B[0].code}; }); log('3 Gespeichert + veröffentlicht:',pub&&pub.pub); if(!pub||!pub.pub) bad('Tour nicht veröffentlicht');
  const got=await q.evaluate(id=>trRpc('route_get',{p_id:id}),pub.pub); const d1=H([got.pts[0][1],got.pts[0][0]],[pub.first[1],pub.first[0]]), d2=H([got.pts[got.pts.length-1][1],got.pts[got.pts.length-1][0]],[pub.last[1],pub.last[0]]);
  log('4 Start/Ziel gekürzt um (m):',Math.round(d1),Math.round(d2),'Beschreibung:',got.descr); if(d1<350||d2<350) bad('Start/Ziel nicht gekürzt'); if(got.descr!=='Flach und ruhig.') bad('Beschreibung fehlt');
  // Gerät B sieht die Tour auf der Karte
  const cB=await ctx(); const q2=await cB.newPage(); q2.on('pageerror',e=>errs.push('B: '+e.message)); await q2.goto(BASE+'/rad.html#karte&cfg='+cfg); await q2.addStyleTag({content:LCSS}); await q2.waitForTimeout(1200); await clean(q2);
  await q2.evaluate(p=>document.querySelector('[data-mpmap]')._map.setView([p[0],p[1]],11),got.pts[0]); await q2.waitForTimeout(2000);
  s=await q2.evaluate(()=>({list:(document.querySelector('[data-mpcomm]')||{}).textContent||'',pins:[...document.querySelectorAll('.tr-help')].filter(e=>/🚲/.test(e.textContent)).length})); log('5 Gerät B Karte:',JSON.stringify(s).slice(0,160)); if(!/Feierabendrunde Test/.test(s.list)||s.pins<1) bad('Community-Tour für andere nicht sichtbar');
  if(process.env.SHOT){ await q2.evaluate(()=>document.querySelector('[data-mpcomm]').scrollIntoView({block:'end'})); await q2.screenshot({path:'/home/claude/shots/Community Liste.png'}); }
  await q2.evaluate(()=>document.querySelector('[data-cmi="0"]').click()); await q2.waitForTimeout(1200);
  s=await q2.evaluate(()=>{ const p=[...document.querySelectorAll('.tpage')].pop(); return {h:p.querySelector('h1').textContent,t:p.innerText.slice(0,200),exp:p.querySelectorAll('[data-cv="gpx"],[data-cv="tcx"]').length}; }); log('6 Ansicht:',s.h,'| Export:',s.exp); if(s.h!=='Feierabendrunde Test'||s.exp!==2) bad('Community-Ansicht');
  if(process.env.SHOT) await q2.screenshot({path:'/home/claude/shots/Community Ansicht.png'});
  await last(q2,'[data-cv="save"]'); await q2.waitForTimeout(500); const own=await q2.evaluate(()=>{ const B=mapBikes(); return trList(B[0].code).map(t=>t.name+':'+t.src).join(','); }); log('7 Übernommen bei B:',own); if(!/Feierabendrunde Test:community/.test(own)) bad('Übernehmen ging nicht');
  // Melden
  await q2.evaluate(()=>document.querySelectorAll('.tpage').forEach(e=>e.remove())); await q2.evaluate(id=>toolCommunityView(id,()=>{}),pub.pub); await q2.waitForTimeout(1000); await last(q2,'[data-cv="rep"]'); await q2.waitForTimeout(300); await q2.evaluate(()=>document.querySelector('.sheet[role=dialog] [data-ok]').click()); await q2.waitForTimeout(500);
  const toast2=await q2.evaluate(()=>document.body.innerText.includes('gemeldet')); log('8 Gemeldet:',toast2); if(!toast2) bad('Melden ging nicht');
  // A zieht zurück
  await q.evaluate(c=>{ document.querySelectorAll('.tpage').forEach(e=>e.remove()); toolRouteView(c,trList(c).find(z=>z.name==='Feierabendrunde Test'),()=>{}); },pub.code); await q.waitForTimeout(900);
  await last(q,'[data-tv="unpub"]'); await q.waitForTimeout(300); await q.evaluate(()=>document.querySelector('.sheet[role=dialog] [data-ok]').click()); await q.waitForTimeout(800);
  const gone=await q.evaluate(id=>trRpc('route_get',{p_id:id}),pub.pub); const lp=await q.evaluate(c=>!trList(c).find(z=>z.name==='Feierabendrunde Test').pub,pub.code); log('9 Zurückgezogen:',gone===null,lp); if(gone!==null||!lp) bad('Zurückziehen ging nicht');
  log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
