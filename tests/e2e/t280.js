// v.345 Fitting-Regressionen (Fokus Rennrad/Gravel): Minus im Pass, harte Grenzen überall,
// Komma/Tausender, cm/mm-Verwechslung, Drop-Ziel nicht um Ist zentriert, Negation, NaN, XSS-Import.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});

  // 1 Bikey Pass: −20 bleibt −20 (Gravel-Überhöhung), Versatz/Cleat negativ, Unplausibles fällt raus
  const p=await c.newPage(); p.on('pageerror',e=>errs.push('pass: '+e.message)); p.on('dialog',d=>d.accept());
  await p.goto(BASE+'/rad.html'); await p.waitForTimeout(1000);
  let r=await p.evaluate(()=>window.__bikeyFit.parseFitVals('Sitzposition nach Bikefitting: Sattelhöhe 736 mm, Sattelversatz -5 mm, Sattel–Lenker 531 mm, Überhöhung −20 mm, Cleat längs -3 mm'));
  log('1 Pass-Minus:',JSON.stringify(r));
  if(r.drop!==-20||r.saddleSetback!==-5||r.cleatFore!==-3||r.saddleHeight!==736) bad('Pass verliert Minuszeichen oder Werte');
  r=await p.evaluate(()=>window.__bikeyFit.parseFitVals('Sattelhöhe 7.500 mm, Überhöhung 999 mm'));
  log('1b Pass-Plausibilität:',JSON.stringify(r));
  if(r.saddleHeight!=null||r.drop!=null) bad('Pass übernimmt unplausible Werte');

  // 2 Software
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('software: '+e.message)); q.on('dialog',d=>d.accept());
  await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
  r=await q.evaluate(()=>{ const F=window.__fitframe; return {
    comma:F.parseNum('81,5'), thou:F.parseNum('7.500'), neg:F.parseNum('−20'), crank:F.parseNum('172.5'), both:F.parseNum('1.234,5'),
    nan:F.mPlaus('saddleHeight',NaN), inf:F.mPlaus('drop',Infinity), ok:F.mPlaus('drop',-20),
    hint:F.bodyUnitHint('inseam',815), sbHint:F.bodyUnitHint('sitBone',12) }; });
  log('2 parseNum/Plausibilität:',JSON.stringify(r));
  if(r.comma!==81.5||r.thou!==7500||r.neg!==-20||r.crank!==172.5||r.both!==1234.5) bad('parseNum falsch');
  if(r.nan!==false||r.inf!==false||r.ok!==true) bad('mPlaus(NaN/Infinit) nicht false');
  if(!/81,5/.test(r.hint)||!/120/.test(r.sbHint)) bad('cm/mm-Hinweis fehlt: '+r.hint+' / '+r.sbHint);

  // 3 change() 7.500 abgelehnt, Maßblatt 7.500 abgelehnt, gültiger Maßblatt-Wert mit Protokoll
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const s=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1'))); s.id='s345'; s.status='in Arbeit'; delete s.sheetAt; S.sessions.push(s);
    const before=s.after.saddleHeight.value;
    const fd=new FormData(); fd.set('key','saddleHeight'); fd.set('value','7.500'); fd.set('reason','Test'); fd.set('method','Maßband'); fd.set('source','gemessen');
    const rej=F.FORMS.change({dataset:{id:'s345'}},fd);
    const fd2=new FormData(); fd2.set('m_saddleHeight','7500');
    const rej2=F.FORMS.fitSheet({dataset:{id:'s345',finish:'0'}},fd2);
    const mid=s.after.saddleHeight.value;
    const fd3=new FormData(); fd3.set('m_saddleHeight','740');
    F.FORMS.fitSheet({dataset:{id:'s345',finish:'0'}},fd3);
    return {before,rej,rej2,mid,after:s.after.saddleHeight.value,
      proto:s.changes.some(ch=>ch.key==='saddleHeight'&&ch.to===740&&/Maßblatt/.test(ch.reason)),
      audit:(S.audit||[]).some(a=>/Maßblatt-Endwert/.test(a.what||''))}; });
  log('3 Harte Grenzen change/Maßblatt:',JSON.stringify(r));
  if(r.rej!==false||r.rej2!==false||r.mid!==r.before) bad('7.500 wurde als Endwert übernommen');
  if(r.after!==740||!r.proto||!r.audit) bad('Maßblatt-Endwert ohne Protokoll/Audit');

  // 4 Körpermaße: 815 abgelehnt mit Hinweis, 81,5 angenommen; partsAdvice ohne Fantasiewerte
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S(), cu=S.customers.find(x=>x.id==='c1');
    const mk=ins=>{ const fd=new FormData(); [['height','172'],['inseam',ins],['torso','58'],['arm','61'],['shoulder','38'],['footL','258'],['footR','261'],['sitBone','125'],['hamstring',''],['hip',''],['ankle','']].forEach(([k,v])=>fd.set(k,v)); return fd; };
    const rej=F.FORMS.body({dataset:{id:'c1',ctx:'session'}},mk('815'));
    const toast=[...document.querySelectorAll('.toast')].map(e=>e.textContent).join(' ');
    const kept=cu.body.inseam;
    F.FORMS.body({dataset:{id:'c1',ctx:'session'}},mk('81,5'));
    const accepted=cu.body.inseam;
    const s=S.sessions.find(x=>x.id==='s345'); const oldCheck={...s.check};
    s.check={...s.check,sitBone:12}; cu.body.footL=26.5; cu.body.footR=26.5;
    const pa=F.partsAdvice(s);
    cu.body.footL=258; cu.body.footR=261; s.check=oldCheck;
    return {rej,kept,accepted,toast,shoe:pa.shoe||null,saddle:pa.saddle||null}; });
  log('4 Körpermaße/partsAdvice:',JSON.stringify(r));
  if(r.rej!==false||r.kept!==81.5||r.accepted!==81.5||!/81,5/.test(r.toast)) bad('Schritt 815 nicht sauber abgelehnt / Komma nicht angenommen');
  if(r.shoe||r.saddle) bad('partsAdvice rechnet aus 26,5 cm Fuß / 12 cm Sitzknochen Fantasiewerte');

  // 5 Quick-Fit: 815 zeigt Warnung statt 7.196 mm Startwert
  await q.evaluate(()=>{ const F=window.__fitframe; F.ui.qf={cid:'c1',bid:'b1',inseam:'815',height:'172'}; F.go('quickfit'); });
  await q.waitForTimeout(300);
  r=await q.evaluate(()=>document.body.innerText);
  log('5 Quick-Fit 815:',/meinst du 81,5/.test(r)?'Warnung da':'KEINE Warnung', /7\.196|7196/.test(r)?'7196 GEFUNDEN':'kein 7196');
  if(!/meinst du 81,5/.test(r)||/7\.196|7196/.test(r)) bad('Quick-Fit rechnet mit 815 weiter');

  // 6 Drop-Ziel Rennrad: 140 nicht im Bereich (auch mit Winkeln im Ziel); Gravel getrennt, −20 ok
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const mk=(bikeId,drop)=>{ const s=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1'))); s.bikeId=bikeId;
      s.before.drop={key:'drop',value:drop,method:'Laser-Wasserwaage',source:'gemessen'}; delete s.after.drop;
      s.before.torsoAngle={key:'torsoAngle',value:45,method:'Goniometer',source:'gemessen'};
      s.before.hipAngle={key:'hipAngle',value:55,method:'Goniometer',source:'gemessen'}; delete s.after.torsoAngle;
      return F.targetFit(s).rows.find(x=>x.key==='drop'); };
    return {road140:mk('b1',140), gravel85:mk('b2',85), gravelNeg:mk('b2',-20), road60:mk('b1',60)}; });
  log('6 Drop-Ziele:',JSON.stringify(r));
  if(!r.road140||r.road140.diff===0||r.road140.hi>100) bad('Rennrad-Drop 140 gilt als im Bereich');
  if(!r.gravel85||r.gravel85.diff===0||r.gravel85.hi>70) bad('Gravel-Drop-Ziel nicht getrennt/strenger als Rennrad');
  if(!r.gravelNeg||r.gravelNeg.diff!==0) bad('Gravel-Überhöhung −20 sollte im Bereich liegen');

  // 7 Negation löst keine Regel aus, positive Angabe schon
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const base=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1')));
    const neg={...base,anamnesis:{...base.anamnesis,complaints:'keine Knieschmerzen vorn, keine tauben Hände, ohne Nackenschmerzen'}};
    const pos={...base,anamnesis:{...base.anamnesis,complaints:'Knieschmerzen vorn und taube Hände'}};
    return {neg:F.planReasons(neg),posKeys:Object.keys(F.planReasons(pos)),
      negSug:F.fitSuggestions(neg).map(x=>x.title),posSug:F.fitSuggestions(pos).map(x=>x.title)}; });
  log('7 Negation:',JSON.stringify(r));
  if(Object.keys(r.neg).length||r.negSug.includes('Knie vorn')||r.negSug.includes('Hände entlasten')) bad('Negierte Beschwerden lösen Regeln aus');
  if(!r.posKeys.includes('saddleHeight')||!r.posSug.includes('Knie vorn')) bad('Echte Beschwerden lösen keine Regel mehr aus');

  // 8 Status-Dropdown umgeht Abschlussprüfung nicht
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S(), s=S.sessions.find(x=>x.id==='s345');
    s.status='in Arbeit'; delete s.sheetAt;
    F.CHG.sessStatus({value:'abgeschlossen',dataset:{id:'s345'}});
    return {status:s.status,drawer:document.body.innerText.includes('Maßblatt für den Kunden')||document.body.innerText.includes('Pflichtangaben fehlen')}; });
  log('8 Status-Dropdown:',JSON.stringify(r));
  if(r.status==='abgeschlossen'||!r.drawer) bad('Dropdown setzt abgeschlossen ohne Abschlussprüfung');

  // 9 XSS-Import: IDs/Mess-Keys/Zahlen werden neutralisiert, Legitimes bleibt
  r=await q.evaluate(()=>{ const F=window.__fitframe;
    const evil='c1" onerror="window.__xss=1';
    const d=F.normalizeState({version:3,customers:[{id:evil,body:{height:172,inseam:'81,5',evil:1}}],
      sessions:[{id:'s9',customerId:evil,status:'abgeschlossen',anamnesis:{complaints:'x'},
        before:{saddleHeight:{value:'736',method:'Maßband'},evilKey:{value:1},drop:{value:'abc'}},
        after:{drop:{value:-20,method:'Laser'}},
        changes:[{key:'x" onmouseover="y',to:1},{key:'drop',to:-20,reason:'ok'}],
        check:{sitBone:12,hamstring:12,evil:'<script>alert(1)</script>'},comp:[],followUps:[]}]});
    const s=d.sessions[0];
    return {cid:d.customers[0].id,ref:s.customerId,inseam:d.customers[0].body.inseam,bodyKeys:Object.keys(d.customers[0].body),
      before:Object.keys(s.before),sh:s.before.saddleHeight&&s.before.saddleHeight.value,afterDrop:s.after.drop&&s.after.drop.value,
      changes:s.changes.map(x=>x.key),check:s.check}; });
  log('9 XSS-Import:',JSON.stringify(r));
  if(/["<>\s]/.test(r.cid)||r.cid!==r.ref||r.inseam!==81.5||r.bodyKeys.includes('evil')) bad('ID/Körpermaße nicht bereinigt');
  if(JSON.stringify(r.before)!=='["saddleHeight"]'||r.sh!==736||r.afterDrop!==-20) bad('Mess-Whitelist kaputt oder legitime Werte weg');
  if(JSON.stringify(r.changes)!=='["drop"]'||r.check.evil||r.check.sitBone||r.check.hamstring!==12) bad('Changes/Check-Whitelist kaputt');

  // 10 Entwurf nach Submit gelöscht + Rescue-Kopien max. 3
  r=await q.evaluate(()=>{ const F=window.__fitframe;
    localStorage.setItem('fyf:wizdraft:v2',JSON.stringify({s345:{'saddleHeight|value':'736','saddleHeight|method':'Maßband'}}));
    const f=document.createElement('form'); f.dataset.form='measure'; f.dataset.wiz='1'; f.dataset.id='s345'; f.dataset.i='0';
    f.innerHTML='<input type="hidden" name="key" value="saddleHeight"><input name="value" value="736"><input type="hidden" name="method" value="Maßband"><input type="hidden" name="source" value="gemessen">';
    document.body.appendChild(f); f.dispatchEvent(new Event('submit',{bubbles:true,cancelable:true})); f.remove();
    const draft=localStorage.getItem('fyf:wizdraft:v2');
    for(let i=0;i<5;i++) localStorage.setItem('fitframe-rescue-'+(1000+i),'{}');
    F.pruneRescue(3);
    const rescues=Object.keys(localStorage).filter(k=>k.startsWith('fitframe-rescue-')).length;
    return {draft,rescues}; });
  log('10 Entwurf/Rescue:',JSON.stringify(r));
  if(r.draft&&r.draft.includes('saddleHeight')) bad('Entwurf bleibt nach Submit liegen');
  if(r.rescues>3) bad('Rescue-Kopien nicht auf 3 begrenzt');

  log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
