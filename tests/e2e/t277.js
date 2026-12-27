// v.341 P0: keine persönlichen Seed-Daten, alle Rollen klickbar, kaputte Daten heilen, pruefen.html ehrliche Demo
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});
  const p=await c.newPage(); p.on('pageerror',e=>errs.push('software: '+e.message)); p.on('dialog',d=>d.accept());
  await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
  let r=await p.evaluate(()=>{ const S=window.__fitframe.S(); return {names:S.customers.map(x=>x.name),perm:S.customers.some(x=>x.id==='p-dominik-boehm')}; });
  log('1 Frischer Start ohne persönlichen Seed:',JSON.stringify(r));
  if(r.perm||r.names.includes('Dominik Böhm')) bad('Persönlicher Datensatz wird noch geseedet');
  // Beschädigter/unvollständiger Stand darf nicht abstürzen
  await p.evaluate(()=>{ localStorage.setItem('fitframe-demo-v3',JSON.stringify({version:3,customers:[{id:'x1',name:'Test Kunde'}],sessions:'kaputt',bikes:null,workshop:[null,{id:'w1',title:'Inspektion'}]})); });
  await p.reload(); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000}); await p.waitForTimeout(600);
  r=await p.evaluate(()=>{ const S=window.__fitframe.S(); return {cust:S.customers.length,body:!!(S.customers[0]&&S.customers[0].body),sessions:Array.isArray(S.sessions),bikes:Array.isArray(S.bikes),workshop:S.workshop.length,title:document.title}; });
  log('2 Unvollständiger Stand geheilt:',JSON.stringify(r));
  if(r.cust!==1||!r.body||!r.sessions||!r.bikes||r.workshop!==1) bad('normalizeState heilt unvollständigen Stand nicht');
  if(!/Bikey/.test(r.title)) bad('Seitentitel fehlt');
  // Alle Rollen: allowed() darf nie werfen, Kundenliste rendert
  for(const role of ['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung','buchhaltung']){
    await p.evaluate(role=>{ const cl=JSON.parse(localStorage.getItem('fyf-cloud')||'{}'); cl.role=role; cl.tenant=cl.tenant||'test-tenant'; cl.session=cl.session||{access_token:'x',refresh_token:'y',expires_at:Math.floor(Date.now()/1000)+3600,email:'test@example.de'}; localStorage.setItem('fyf-cloud',JSON.stringify(cl)); },role);
    await p.reload(); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000}); await p.waitForTimeout(500);
    r=await p.evaluate(()=>{ try{ window.__fitframe.go('kunden'); }catch(e){ return {err:e.message}; } return {text:document.body.innerText.replace(/\s+/g,' ').slice(0,200)}; });
    log('3 Rolle '+role+':',r.err||'Kundenliste ok');
    if(r.err) bad('Rolle '+role+' bricht ab: '+r.err);
  }
  // pruefen.html: ehrliche Demo, maskiert, Kontakt nicht gesendet
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('pruefen: '+e.message));
  await q.goto(BASE+'/pruefen.html'); await q.waitForTimeout(500);
  let t=await q.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
  log('4 Demo ehrlich:',/Demo – keine echte Prüfung/.test(t),'· Link echte Prüfung:',/Echte Prüfung im Bikey Pass/.test(t));
  if(!/Demo – keine echte Prüfung/.test(t)||!/kein Beweis/.test(t)&&!/nicht, dass ein Rad nicht registriert/.test(t)) bad('Demo-Hinweis fehlt/unklar');
  await q.fill('#q','ABCD-EF23'); await q.click('#go'); await q.waitForTimeout(500);
  t=await q.evaluate(()=>document.body.innerText.replace(/\s+/g,' '));
  log('5 Demo-Treffer maskiert:',/WSX…456/.test(t),'· volle Nummer weg:',!/WSXY123456/.test(t));
  if(!/WSX…456/.test(t)||/WSXY123456/.test(t)) bad('Rahmennummer nicht maskiert');
  log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
