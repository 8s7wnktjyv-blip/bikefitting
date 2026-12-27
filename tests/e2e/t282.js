// v.347 Fitting-Paket 2 (Fokus Rennrad/Gravel): eine Geometrie-Konvention (Lenker-Oberkante/Mitte,
// Spacer ohne Steuersatzdeckel, Sitzwinkel des Rahmens), Knielot-Methodentrennung,
// strukturierte Beschwerden inkl. Negation, Bericht-Snapshot + Herkunft, Rahmengrößen-Hinweise.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const near=(v,t,tol)=>v!=null&&Math.abs(v-t)<=(tol||2);
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('software: '+e.message)); q.on('dialog',d=>d.accept());
  await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});

  // 1 Geometrie-Sollwerte Rennrad: Serienposition ergibt Überhöhung 71 / Sattel–Lenker 534 (vorher falsch 107/537)
  let r=await q.evaluate(()=>{ const F=window.__fitframe;
    const x={size:'56',stack:560,reach:390,headAngle:72.5,seatAngle:73.5,seatTube:540};
    const cust={body:{height:178,inseam:85}};
    const t=F.bodyTarget(cust,'Rennrad',{complaints:''},{},172.5,{x,h:750,sb:55,L:100,spacer:25},'mitte');
    const pos=F.fitPosition({bikeId:null,before:{},after:{saddleHeight:{value:750},saddleSetback:{value:55},reach:{value:534},drop:{value:71}}});
    const fs=F.frameSetup(pos,x,{});
    return {d:t.d,r:t.r,spacer:fs.spacerNeed,stem:fs.stemNeed,bx:Math.round(pos.bx),by:Math.round(pos.by)}; });
  log('1 Rennrad-Geometrie:',JSON.stringify(r));
  if(!near(r.d,71,3)||!near(r.r,534,3)) bad('Rennrad bodyTarget nicht auf echter Skala (71/534)');
  if(!near(r.spacer,25,3)||!near(r.stem,100,3)) bad('Rennrad frameSetup nicht invers zu Serienposition (25 Spacer/100 Vorbau)');

  // 2 Geometrie-Sollwerte Gravel: Überhöhung 33 / Sattel–Lenker 507, Spacer 25, Vorbau 90
  r=await q.evaluate(()=>{ const F=window.__fitframe;
    const x={size:'M',stack:590,reach:385,headAngle:71,seatAngle:74,seatTube:520};
    const cust={body:{height:176,inseam:84}};
    const t=F.bodyTarget(cust,'Gravel',{complaints:''},{},172.5,{x,h:740,sb:50,L:90,spacer:25},'mitte');
    const pos=F.fitPosition({bikeId:null,before:{},after:{saddleHeight:{value:740},saddleSetback:{value:50},reach:{value:507},drop:{value:33}}});
    const fs=F.frameSetup(pos,x,{});
    return {d:t.d,r:t.r,spacer:fs.spacerNeed,stem:fs.stemNeed}; });
  log('2 Gravel-Geometrie:',JSON.stringify(r));
  if(!near(r.d,33,3)||!near(r.r,507,3)) bad('Gravel bodyTarget nicht auf echter Skala (33/507)');
  if(!near(r.spacer,25,3)||!near(r.stem,90,3)) bad('Gravel frameSetup nicht invers (25/90)');

  // 3 Sitzwinkel des Rahmens statt Typ-Annahme + kurzer Sattel
  r=await q.evaluate(()=>{ const F=window.__fitframe; return {
    gravelTyp:F.sbStart('Gravel',740,false), gravel74:F.sbStart('Gravel',740,false,74),
    gravel755:F.sbStart('Gravel',740,false,75.5), roadTyp:F.sbStart('Rennrad',750,false),
    road74:F.sbStart('Rennrad',750,false,74), short:F.sbStart('Rennrad',750,true,74)}; });
  log('3 sbStart Sitzwinkel:',JSON.stringify(r));
  if(!near(r.gravel74,64,2)||!near(r.gravel755,45,2)||!near(r.road74,67,2)) bad('sbStart nutzt Rahmen-Sitzwinkel nicht');
  if(r.short-r.road74!==25) bad('Kurzer Sattel nicht +25 beim Versatz-Startwert');

  // 4 Knielot: Methoden getrennt, Legacy = Methode unbekannt, Kamera ohne Zielbereich/Empfehlung
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const base=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1')));
    const legacy={...base,before:{...base.before,kneeOverPedal:{key:'kneeOverPedal',value:30}},after:{...base.after}};
    delete legacy.before.kopsPatella; delete legacy.after.kopsPatella;
    const cam={...base,before:{...base.before,kopsCamera:{key:'kopsCamera',value:40}},after:{...base.after}};
    delete cam.before.kopsPatella; delete cam.after.kopsPatella; delete cam.before.kneeOverPedal; delete cam.after.kneeOverPedal;
    const pat={...base,before:{...base.before,kopsPatella:{key:'kopsPatella',value:30}},after:{...base.after}};
    delete pat.after.kopsPatella;
    return {legacy:F.kopsOf(legacy),legacySug:F.fitSuggestions(legacy).map(x=>x.key),
      camSug:F.fitSuggestions(cam).map(x=>x.key),patSug:F.fitSuggestions(pat).map(x=>x.key),
      camRange:F.measureRange('kopsCamera',{body:{inseam:85}},{type:'Rennrad'}),patRange:F.measureRange('kopsPatella',{body:{inseam:85}},{type:'Rennrad'}),
      txt:F.kopsText(5,'camera'),txtP:F.kopsText(5,'patella')}; });
  log('4 Knielot:',JSON.stringify(r));
  if(!r.legacy.legacy||r.legacy.legacy.value!==30||r.legacy.patella!=null) bad('Legacy-Knielot wird einer Methode zugeschlagen');
  if(r.legacySug.includes('saddleSetback')||r.camSug.includes('saddleSetback')) bad('Legacy/Kamera-Knielot löst Versatz-Empfehlung aus');
  if(!r.patSug.includes('saddleSetback')) bad('Patella-Knielot 30 löst keine Empfehlung mehr aus');
  if(!/Verlaufswert/.test(r.camRange.basis)||!/Zielbereich/.test(r.patRange.basis)) bad('Knielot-Zielbereiche nicht methodenspezifisch');
  if(!/Fußballen/.test(r.txt)||!/Pedalachse/.test(r.txtP)) bad('kopsText nennt Referenzpunkte nicht');

  // 5 Strukturierte Beschwerden: Migration, Seite steuert Cleat, Negation, Stärke ändert keine mm
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const base=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1')));
    const mig={...base,anamnesis:{...base.anamnesis,complaints:'Knie vorn, Hände taub'},pain:{'Knie vorn':{pre:6,post:2}}};
    delete mig.complaintItems;
    const items=F.complaintItemsOf(mig);
    const left={...base,anamnesis:{...base.anamnesis,complaints:'Knie innen'},
      complaintItems:[{id:'ci-knee_inner',area:'knee_inner',side:'left',sevPre:9,sevPost:null,onset:'after60',since:'weeks'}]};
    const neg={...base,anamnesis:{...base.anamnesis,complaints:'keine Knieschmerzen hinten, keine Nackenschmerzen'}};
    delete neg.complaintItems;
    const sev0={...base,anamnesis:{...base.anamnesis,complaints:'Knie vorn'},
      complaintItems:[{id:'ci-knee_front',area:'knee_front',side:'right',sevPre:1,onset:'unknown',since:'unknown'}]};
    const sev9=JSON.parse(JSON.stringify(sev0)); sev9.complaintItems[0].sevPre=9;
    return {items:items.map(i=>[i.area,i.sevPre,i.side]),
      leftKeys:F.fitSuggestions(left).map(x=>x.key),
      negHas:!!F.complaintHas(neg,['knee_back','neck']),negPlan:Object.keys(F.planReasons(neg)),
      sevSame:JSON.stringify(F.planReasons(sev0))===JSON.stringify(F.planReasons(sev9))}; });
  log('5 Beschwerden:',JSON.stringify(r));
  if(JSON.stringify(r.items)!==JSON.stringify([['hands',null,'unknown'],['knee_front',6,'unknown']])) bad('Beschwerden-Migration falsch (Chips/Stärke/Seite)');
  if(!r.leftKeys.includes('cleatRotL')) bad('Knie innen links steuert nicht cleatRotL');
  if(r.negHas||r.negPlan.length) bad('Negierte Beschwerden lösen Regeln aus');
  if(!r.sevSame) bad('Stärke verändert mm-Beträge');

  // 6 Import-Härtung Beschwerden/Snapshot/Herkunft + alte Daten ohne neue Felder laden
  r=await q.evaluate(()=>{ const F=window.__fitframe;
    const d=F.normalizeState({version:3,customers:[{id:'c1',name:'Alt',body:{height:178,inseam:85}}],bikes:[{id:'b1',customerId:'c1',brand:'X',model:'Y',type:'Rennrad'}],
      sessions:[{id:'s9',customerId:'c1',bikeId:'b1',status:'abgeschlossen',date:'2026-01-10',
        anamnesis:{complaints:'Knie vorn'},pain:{'Knie vorn':{pre:99,post:-3},evil:'<script>'},
        complaintItems:[{area:'<script>',side:'left',sevPre:99},{area:'knee_front',side:'<b>',sevPre:99,onset:'x',since:'y'}],
        before:{saddleHeight:{value:740,method:'Maßband',from:'Fahrradakte',origin:{kind:'copy',fromSession:'s1',fromDate:'2026-01-01',fromStatus:'abgeschlossen'}},
                kopsPatella:{value:5,leg:'L'},drop:{value:60,origin:{kind:'evil'}}},
        after:{},changes:[],check:{},comp:[],followUps:[],
        reportSnap:{v:1,at:'2026-01-10 12:00',rev:1,customer:{name:'<script>alert(1)</script>',body:{height:178,evil:1}},
          bike:{brand:'X',model:'Y',type:'Rennrad'},shop:{name:'Laden'},guarantee:true,
          session:{date:'2026-01-10',type:'Fitting',fitter:'F',anamnesis:{complaints:'Knie vorn'},
            before:{saddleHeight:{value:740}},after:{saddleHeight:{value:745}},changes:[],check:{}}}}]});
    const s=d.sessions[0];
    const old=F.normalizeState({version:3,customers:[{id:'c2',body:{height:170}}],sessions:[{id:'s10',customerId:'c2',status:'abgeschlossen',anamnesis:{complaints:'Knie vorn'},before:{kneeOverPedal:{value:12}},after:{},changes:[],check:{},comp:[],followUps:[]}]});
    return {items:s.complaintItems,pain:s.pain,from:s.before.saddleHeight.from,origin:s.before.saddleHeight.origin,
      leg:s.before.kopsPatella.leg,evilOrigin:s.before.drop.origin||null,
      snapName:s.reportSnap&&s.reportSnap.customer.name,snapBefore:s.reportSnap&&s.reportSnap.session.before.saddleHeight.value,
      oldLegacy:old.sessions[0].before.kneeOverPedal.value,oldSnap:old.sessions[0].reportSnap||null}; });
  log('6 Import/alte Daten:',JSON.stringify(r));
  if(!r.items||r.items.length!==1||r.items[0].area!=='knee_front'||r.items[0].side!=='unknown'||r.items[0].sevPre!==10) bad('complaintItems nicht validiert/geclampt');
  if(!r.pain||r.pain['Knie vorn'].pre!==10||r.pain['Knie vorn'].post!==0||r.pain.evil) bad('pain nicht validiert/geclampt');
  if(r.from!=='Fahrradakte'||!r.origin||r.origin.kind!=='copy'||r.leg!=='L'||r.evilOrigin) bad('Herkunft/leg überlebt Laden nicht oder Enum offen');
  if(!r.snapName||r.snapBefore!==740) bad('Snapshot überlebt Laden nicht');
  if(r.oldLegacy!==12||r.oldSnap) bad('Alte Daten ohne neue Felder laden nicht unverändert');

  // 7 Snapshot: Abschluss friert ein, spätere Änderungen ändern Bericht nicht; Legacy ehrlich
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const s=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1')));
    s.id='s347'; s.status='in Arbeit'; s.sheetAt='2026-12-27'; delete s.reportSnap; S.sessions.push(s);
    F.CHG.sessStatus({value:'abgeschlossen',dataset:{id:'s347'}});
    const snap1=s.reportSnap&&s.reportSnap.rev;
    const html1=F.reportHtml(s), txt1=F.reportText(s);
    const cust=S.customers.find(x=>x.id===s.customerId), bike=S.bikes.find(x=>x.id===s.bikeId);
    const oldName=cust.name, oldBrand=bike.brand, oldShop=S.shop&&S.shop.name;
    cust.name='GEAENDERT'; bike.brand='GEAENDERT'; S.shop=S.shop||{}; S.shop.name='GEAENDERT';
    s.after.saddleHeight={key:'saddleHeight',value:999};
    const html2=F.reportHtml(s), txt2=F.reportText(s);
    cust.name=oldName; bike.brand=oldBrand; if(oldShop!=null)S.shop.name=oldShop;
    const legacy=JSON.parse(JSON.stringify(s)); delete legacy.reportSnap;
    const legacyHtml=F.reportHtml(legacy);
    return {status:s.status,rev:snap1,same:html1===html2&&txt1===txt2,
      frozen:/eingefroren/.test(html1),legacyNote:/vor v\.347 abgeschlossen/.test(legacyHtml)}; });
  log('7 Snapshot:',JSON.stringify(r));
  if(r.status!=='abgeschlossen'||r.rev!==1) bad('Abschluss erzeugt keinen Snapshot Rev 1');
  if(!r.same||!r.frozen) bad('Bericht verändert sich trotz Snapshot');
  if(!r.legacyNote) bad('Alter Bericht ohne Snapshot nicht ehrlich gekennzeichnet');

  // 8 Herkunft: nur abgeschlossene Vorsitzung wird kopiert und markiert
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const s1=S.sessions.find(x=>x.id==='s1');
    const planned=JSON.parse(JSON.stringify(s1)); planned.id='s347p'; planned.status='geplant'; planned.date='2999-01-01';
    planned.after={saddleHeight:{key:'saddleHeight',value:111}}; S.sessions.push(planned);
    const ns=F.sess(F.createSession({cid:s1.customerId,bid:s1.bikeId,type:'Fitting',date:'2026-12-27',copy:true}));
    const sh=ns.before.saddleHeight;
    return {val:sh&&sh.value,origin:sh&&sh.origin,fromPlanned:sh&&sh.value===111}; });
  log('8 Herkunft:',JSON.stringify(r));
  if(r.fromPlanned) bad('Kopiert aus geplanter/zukünftiger Sitzung');
  if(!r.origin||r.origin.kind!=='copy'||r.origin.fromStatus!=='abgeschlossen') bad('Übernommene Werte ohne Herkunfts-Markierung');

  // 9 Rahmengrößen-Hinweise: Grenzwerte, nur Rennrad/Gravel, fehlende Daten kein Crash
  r=await q.evaluate(()=>{ const F=window.__fitframe;
    const x={seatTube:540,seatAngle:73.5};
    return {ok:F.frameFitHints(x,750,55,false,'Rennrad'),
      viel:F.frameFitHints(x,801,55,false,'Rennrad'),wenig:F.frameFitHints(x,609,55,false,'Gravel'),
      mtb:F.frameFitHints(x,801,55,false,'MTB'),leer:F.frameFitHints({},750,55,false,'Rennrad'),
      versatz:F.frameFitHints({seatTube:540,seatAngle:75.5},740,95,false,'Gravel')}; });
  log('9 Rahmen-Hinweise:',JSON.stringify(r));
  if(r.ok.length) bad('Normalgröße bekommt Rahmen-Hinweis');
  if(!r.viel.length||!r.wenig.length) bad('Stützenauszug-Grenzen ohne Hinweis');
  if(r.mtb.length||r.leer.length) bad('MTB/fehlende Daten bekommen Hinweis oder Crash');
  if(!r.versatz.length) bad('Versatz-Erreichbarkeit ohne Hinweis');

  log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
