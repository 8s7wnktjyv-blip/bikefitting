// v.348 Perfekt-Runde: ehrliche Sicherung (ohne Fotos/Videos), Import-Vorschau, automatische
// Sicherungen begrenzt + beschriftet + löschbar, Demo-Markierung/Chip/Pille, Kundenlöschung
// über eine Liste (Garantie/Angebote/Reservierungen/Termine/Leihgaben/Rechnung anonym),
// Drawer-Fokusfalle + Rücksprung, Pass mineDel löscht alle IDB-Präfixe, SW-Precache.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});
  await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); }catch(e){} });
  const p=await c.newPage(); p.on('pageerror',e=>errs.push('software: '+e.message));
  await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});
  // Demo: Pille + Chip + demo:true im Seed
  const demo=await p.evaluate(()=>{ const F=window.__fitframe; F.go('kunden',{noPush:true});
    return {pill:!document.querySelector('.demo-pill').hidden, present:F.demoPresent(),
      flagged:F.S().customers.filter(x=>x.demo).length, chip:document.body.innerText.includes('Demo')}; });
  console.log('1 Demo:',JSON.stringify(demo));
  if(!demo.pill||!demo.present||demo.flagged<4||!demo.chip) bad('Demo-Pille/Chip/Markierung');
  // Daten-Panel ehrlich
  const panel=await p.evaluate(()=>{ window.__fitframe.go('mehr',{noPush:true}); return document.body.textContent; });
  console.log('2 Panel ehrlich:',/Fotos und Videos sind nicht darin/.test(panel),'· Vorschau:',/Vorschau mit Zählern/.test(panel));
  if(!/Fotos und Videos sind nicht darin/.test(panel)) bad('Export-Panel nennt fehlende Fotos/Videos');
  if(!/Besitzer-Codes \(Teil II\) stehen ebenfalls nicht/.test(panel)) bad('Export-Panel nennt Besitzer-Codes');
  // rescueSave Erfolg + pruneBefore max 3 + Labels
  const bk=await p.evaluate(()=>{ const F=window.__fitframe;
    const ok=F.rescueSave(F.S());
    for(let i=0;i<5;i++) localStorage.setItem('fitframe-before-import-'+(20261227000000+i),JSON.stringify({customers:[]}));
    F.pruneBefore(3);
    const before=F.backupKeys().filter(k=>k.startsWith('fitframe-before-'));
    return {ok,before:before.length,label:F.backupLabel(before.find(k=>k.startsWith('fitframe-before-import-'))||'')}; });
  console.log('3 Sicherungen:',JSON.stringify(bk));
  if(bk.ok!==true) bad('rescueSave gibt Erfolg zurück');
  if(bk.before>3) bad('fitframe-before-* max. 3 ('+bk.before+')');
  if(!/Stand vor Sicherung laden/.test(bk.label)) bad('Label Import-Sicherung: '+bk.label);
  // Import-Vorschau + Bestätigen
  const imp=await p.evaluate(()=>{ const F=window.__fitframe;
    const data={version:3,customers:[{id:'cX283',name:'Import Test',email:'',discipline:'',body:{},flex:{}}],bikes:[],sessions:[]};
    F.importJson(JSON.stringify({app:'FYF',data}));
    const t=document.body.innerText; const hasPrev=/Vorschau/.test(t)&&/1 Kunden/.test(t);
    const btn=document.querySelector('[data-act="importConfirm"]'); if(btn) btn.click();
    return {hasPrev,now:F.S().customers.some(x=>x.id==='cX283')}; });
  console.log('4 Import:',JSON.stringify(imp));
  if(!imp.hasPrev) bad('Import-Vorschau mit Zählern');
  if(!imp.now) bad('Import nach Bestätigung ergänzt (altes FYF-Format lesbar)');
  // Kundenlöschung über eine Liste + Auskunft
  const del=await p.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    S.warranty.push({id:'GA-283',customerId:'cX283',item:'x'}); S.offers=S.offers||[]; S.offers.push({id:'OF-283',customerId:'cX283'});
    S.reservations=S.reservations||[]; S.reservations.push({id:'RS-283',customerId:'cX283'});
    S.appts=S.appts||[]; S.appts.push({id:'AP-283',customerId:'cX283'}); S.loaners=S.loaners||[]; S.loaners.push({id:'LN-283',customerId:'cX283'});
    S.invoices=S.invoices||[]; S.invoices.push({id:'IN-283',customerId:'cX283',buyer:{name:'Import Test'}});
    const auskunft=F.custDataOf('cX283');
    const hasAll=['warranty','offers','reservations','appts','loaners','invoices'].every(k=>(auskunft[k]||[]).length===1);
    F.deleteCustomer('cX283');
    const left=['warranty','offers','reservations','appts','loaners'].map(k=>(S[k]||[]).filter(x=>x.customerId==='cX283').length);
    const inv=S.invoices.find(x=>x.id==='IN-283');
    return {hasAll,left,invAnon:!!inv&&inv.customerId===null&&!inv.buyer.name}; });
  console.log('5 Löschung:',JSON.stringify(del));
  if(!del.hasAll) bad('Auskunft enthält alle Bereiche');
  if(del.left.some(n=>n)) bad('Löschung entfernt alle Bereiche: '+del.left);
  if(!del.invAnon) bad('Rechnung anonymisiert aufbewahrt');
  // Drawer-Fokus: Trap + Rücksprung
  await p.evaluate(()=>{ const F=window.__fitframe; F.go('kunden',{noPush:true});
    const btn=document.querySelector('[data-act="newCustomer"]'); btn.id='t283btn'; btn.focus(); F.openDrawer('Test','<button class="btn" id="t283a">A</button><button class="btn" id="t283b">B</button>'); });
  await p.waitForTimeout(200);
  const foc1=await p.evaluate(()=>document.activeElement&&document.activeElement.getAttribute('aria-label'));
  await p.evaluate(()=>document.getElementById('t283b').focus());
  await p.keyboard.press('Tab'); await p.waitForTimeout(100);
  const foc2=await p.evaluate(()=>{ const d=document.querySelector('.drawer'); return d&&d.contains(document.activeElement); });
  await p.evaluate(()=>window.__fitframe.closeDrawer()); await p.waitForTimeout(100);
  const foc3=await p.evaluate(()=>document.activeElement&&document.activeElement.id);
  console.log('6 Fokus:',foc1,'· Trap:',foc2,'· zurück:',foc3);
  if(foc1!=='Schließen') bad('Drawer-Fokus startet auf Schließen');
  if(!foc2) bad('Fokusfalle im Drawer');
  if(foc3!=='t283btn') bad('Fokus-Rücksprung nach Schließen');
  // SW-Precache
  const sw=await p.evaluate(async()=>{ const t=await (await fetch('sw.js')).text();
    return {jsqr:t.includes('jsQR-1.4.0.js'),en:t.includes('pass-en.js'),archivo:t.includes('archivo.woff'),plex:t.includes('plexmono'),timeout:t.includes('2500'),fails:t.includes('__precacheFails')}; });
  console.log('7 SW:',JSON.stringify(sw));
  if(!sw.jsqr||!sw.en||sw.archivo||sw.plex||!sw.timeout||!sw.fails) bad('SW CORE/Timeout/Fehlerzähler');
  // Pass: mineDel löscht alle IDB-Präfixe
  const p2=await c.newPage(); p2.on('pageerror',e=>errs.push('pass: '+e.message));
  await p2.goto(BASE+'/rad.html'); await p2.waitForTimeout(1000);
  const md=await p2.evaluate(async()=>{ const code='ABCD2345';
    mineAdd(code,'Testrad','Gravel');
    Xset(code,{docs:[{id:'d283',img:true}],acc:[{id:'a283',n:2}],leaseRet:{n:2}});
    for(const k of ['doc:d283','acc:a283:0','acc:a283:1','ret:'+code+':0','ret:'+code+':1','imgt0:'+code,'imgs:'+code])
      await IDB.put(k,new Blob(['x']));
    mineDel(code); await new Promise(r=>setTimeout(r,400));
    const left=[]; for(const k of ['doc:d283','acc:a283:0','acc:a283:1','ret:'+code+':0','ret:'+code+':1','imgt0:'+code,'imgs:'+code])
      if(await IDB.get(k)) left.push(k);
    return {left,mine:mine().some(m=>m.code===code)}; });
  console.log('8 mineDel:',JSON.stringify(md));
  if(md.left.length||md.mine) bad('mineDel IDB-Präfixe: '+md.left);
  // Polizei-Demo-Daten relativ zu heute: Liste zeigt 2
  const p3=await c.newPage(); p3.on('pageerror',e=>errs.push('polizei: '+e.message));
  await p3.goto(BASE+'/polizei.html'); await p3.waitForTimeout(400);
  await p3.click('#tab2'); await p3.waitForTimeout(300);
  const rows=await p3.evaluate(()=>document.querySelectorAll('#listOut tbody tr').length);
  console.log('9 Polizei-Liste:',rows);
  if(rows!==2) bad('Polizei-Demo relativ zu heute (2 Räder)');
  await b.close();
  console.log(errs.length?'Fehler: '+errs.join(' | '):'Fehler: keine');
  process.exit(errs.length?1:0);
})().catch(e=>{ console.log('Fehler: '+e.message); process.exit(1); });
