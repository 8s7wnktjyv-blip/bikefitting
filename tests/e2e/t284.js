// v.349 Video-Fitting fertig: Median je sauberer Umdrehung statt Mittelwert, Qualitätsgrenze
// (<4 kein Ergebnis, seitlich <10 / vorn <15 nicht speichern, Rückfrage bei schlechter Note /
// Erkennung <80 % / Yaw >=15°), Snapshot-Roundtrip (comp/ckNote/liveNotes/bodyMap/scan +
// eingefrorene Findings/Übungen), Beschwerden vollständig strukturiert (Freitext-Ableitung,
// Negations-Guard überall, Seite unbekannt nie still rechts), Knielot Kamera ehrlich,
// Legacy-Zuordnung, Video-first Einstiege + Checkliste.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('software: '+e.message)); q.on('dialog',d=>d.accept());
  await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});

  // 1 Median je Umdrehung: 11x Knie 145 + 1 Ausreißer 170 -> Median 145 (Mittelwert wäre ~147)
  let r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const s=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1')));
    s.before.crankLength={key:'crankLength',value:172.5,method:'Herstellerangabe',source:'vom Hersteller'};
    const frames=(revs,kneeOf)=>{ const out=[]; let t=0;
      for(let rev=0;rev<revs;rev++){ const target=kneeOf(rev), mid=(target+70)/2, amp=(target-70)/2;
        for(let i=0;i<20;i++){ const th=i*18, rad=th*Math.PI/180;
          const ball={x:500+100*Math.sin(rad),y:400-100*Math.cos(rad)};
          const kn={x:ball.x+10,y:ball.y-180,v:1};
          const kneeW=mid-amp*Math.cos(rad), hipP={x:430,y:180+3*Math.sin(rad)};
          const ux=hipP.x-kn.x, uy=hipP.y-kn.y, ul=Math.hypot(ux,uy), rot=kneeW*Math.PI/180;
          const an={x:kn.x+(ux*Math.cos(rot)-uy*Math.sin(rot))/ul*200,y:kn.y+(ux*Math.sin(rot)+uy*Math.cos(rot))/ul*200,v:1};
          out.push({t:t+=33.35,fwd:1,side:'L',sh:{x:560,y:150,v:1},el:{x:580,y:240,v:1},wr:{x:600,y:300,v:1},
            hip:{x:430,y:180+3*Math.sin(rad),v:1},kn,an,heel:{x:ball.x-20,y:ball.y,v:1},toe:{x:ball.x+30,y:ball.y,v:1},ball,
            legs:[{kn,an,heel:{x:ball.x-20,y:ball.y,v:1},toe:{x:ball.x+30,y:ball.y,v:1},ok:true},{kn,an,heel:{x:ball.x-20,y:ball.y,v:1},toe:{x:ball.x+30,y:ball.y,v:1},ok:true}],
            knee:kneeW,hipA:75-20*Math.cos(rad),torso:45,shoulder:85,elbow:155,ankle:90+8*Math.sin(rad),
            legLen:820,sideOn:0.1,swapped:false}); } }
      return out; };
    const m=F.liveModel(frames(12,rev=>rev===5?170:145),s,{det:0.95});
    const few=F.liveModel(frames(3,()=>145),s,{det:0.95});
    return {n:m.n,total:m.total,knee:m.knee,kneeTop:m.kneeTop,side:m.side,cad:m.cad,det:m.det,scale:m.scaleSrc,
      fewN:few.n,fewIns:few.insufficient,fewKnee:few.knee,fewReason:few.reason,
      gateFew:F.liveGate(few,'side'),gate9:F.liveGate({n:9,grade:'gut',det:95,yaw:3},'side'),
      gate10:F.liveGate({n:10,grade:'gut',det:95,yaw:3},'side'),
      gateDet:F.liveGate({n:12,grade:'mittel',det:79,yaw:3},'side'),
      gateYaw:F.liveGate({n:12,grade:'mittel',det:95,yaw:15},'side'),
      gateBad:F.liveGate({n:12,grade:'schlecht',det:95,yaw:3},'side'),
      gateFront14:F.liveGate({n:14,det:95,L:{sway:10}},'front'),
      gateFront15:F.liveGate({n:15,det:95,L:{sway:10}},'front')}; });
  log('1 Live-Median/Gates:',JSON.stringify(r));
  if(r.n<10||Math.abs(r.knee-145)>1.5) bad('Median je Umdrehung nicht 145 (Ausreißer zieht)');
  if(r.side!=='L'||r.cad<80||r.cad>100) bad('Gefilmte Seite/Kadenz falsch');
  if(!r.fewIns||r.fewKnee!=null||!/mindestens 4/.test(r.fewReason)) bad('Unter 4 sauberen Umdrehungen gibt es ein Ergebnis');
  if(!r.gateFew.block||!r.gate9.block||r.gate10.block||r.gate10.confirm) bad('Seitlich-Gate <10/>=10 falsch');
  if(!r.gateDet.confirm||!r.gateYaw.confirm||!r.gateBad.confirm) bad('Rückfrage bei Erkennung/Yaw/Note fehlt');
  if(!r.gateFront14.block||r.gateFront15.block||r.gateFront15.confirm) bad('Vorn-Gate Mindest-15 falsch');

  // 2 Front: Median je Umdrehung, <4 kein Ergebnis
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const s=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1')));
    const cust=S.customers.find(x=>x.id===s.customerId); const oldH=cust.body.height; cust.body.height=180;
    const mk=revs=>{ const fr=[],cy=[]; let t=0;
      for(let rev=0;rev<revs;rev++){ const t0=t;
        for(let i=0;i<20;i++){ const ph=i/20*2*Math.PI;
          fr.push({t:t+=33.35,offL:10*Math.sin(ph),offR:5*Math.sin(ph),tilt:2*Math.sin(ph),lenL:800,lenR:800,
            aL:{x:400,y:600+40*Math.sin(ph)},aR:{x:600,y:600-40*Math.sin(ph)}}); }
        cy.push({t0,t1:t,dur:t-t0}); }
      return {fr,cy}; };
    const a=mk(16), full=F.frontResult(a.fr,s,{cycles:a.cy,det:0.95});
    const b2=mk(3), few=F.frontResult(b2.fr,s,{cycles:b2.cy,det:0.95});
    cust.body.height=oldH;
    return {n:full.n,swayL:full.L.sway,swayR:full.R.sway,rock:full.rock,det:full.det,
      fewIns:few.insufficient,fewSway:few.L.sway}; });
  log('2 Front:',JSON.stringify(r));
  if(r.n<15||!(r.swayL>r.swayR)||r.swayL<12||r.swayL>30) bad('Front-Median je Umdrehung unplausibel');
  if(!r.fewIns||r.fewSway!=null) bad('Front unter 4 gibt ein Ergebnis');

  // 3 Snapshot-Roundtrip: comp/ckNote/liveNotes/bodyMap/scan + Findings/Übungen eingefroren
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const s=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1')));
    s.status='abgeschlossen';
    s.comp=[{t:'Ausgleich Testknie',status:'geplant'}];
    s.ckNote={kneeTrack:{obs:'Beobachtung Test',int:'Einschätzung Test'}};
    s.liveNotes=[{t:'10:00',x:'Notiz im Termin Test'}];
    s.bodyMap={points:[{id:'p1',view:'front',type:'schmerz',area:'Testknie',side:'links',sev:5,note:'Punkt Test',home:false,x:100,y:200}],links:[],tests:[],home:[],inReport:true};
    s.scan={date:'2026-12-27',shDiff:12,pelDiff:2,kneeL:{dev:5,dir:'nach innen (X-Bein)'}};
    s.check={...s.check,kneeTrackL:'fällt nach innen'};
    s.anamnesis={...s.anamnesis,complaints:'Nacken'};
    s.before.kneeBDC={key:'kneeBDC',value:145,method:'2D-Video live (automatisch)',source:'gemessen',unc:2,
      meta:{view:'side',side:'L',clean:24,total:27,cadence:90,detect:96,yaw:4,scale:'Kurbellänge (eingetragen)',grade:'gut',spread:1.2}};
    s.reportSnap=F.makeReportSnap(s);
    const state=JSON.parse(JSON.stringify(S));
    const idx=state.sessions.findIndex(x=>x.id===s.id); state.sessions[idx]=JSON.parse(JSON.stringify(s));
    const norm=F.normalizeState(state);
    const s2=norm.sessions[idx];
    const html=F.reportHtml(s2), txt=F.reportText(s2);
    return {comp:s2.reportSnap.session.comp,ck:s2.reportSnap.session.ckNote,live:s2.reportSnap.session.liveNotes,
      bm:s2.reportSnap.session.bodyMap&&s2.reportSnap.session.bodyMap.points[0].area,
      scan:s2.reportSnap.session.scan&&s2.reportSnap.session.scan.shDiff,
      findings:Array.isArray(s2.reportSnap.derived.findings)&&s2.reportSnap.derived.findings.length,
      exercises:Array.isArray(s2.reportSnap.derived.exercises)&&s2.reportSnap.derived.exercises.map(e=>e.t),
      meta:s2.before.kneeBDC.meta,
      htmlComp:/Ausgleich Testknie/.test(html),htmlCk:/Beobachtung Test/.test(html),
      htmlLive:/Notiz im Termin Test/.test(html),htmlBm:/Testknie/.test(html),
      frozen:/Bericht eingefroren/.test(html)&&/Bericht eingefroren/.test(txt)}; });
  log('3 Snapshot:',JSON.stringify(r));
  if(!r.comp.length||!r.ck.kneeTrack||!r.live.length||r.bm!=='Testknie'||r.scan!==12) bad('Snapshot-Felder gehen beim Reload verloren');
  if(!r.findings||!r.exercises.length) bad('Findings/Übungen nicht eingefroren');
  if(!r.meta||r.meta.side!=='L'||r.meta.clean!==24||r.meta.yaw!==4) bad('Video-Metadaten gehen beim Reload verloren');
  if(!r.htmlComp||!r.htmlCk||!r.htmlLive||!r.htmlBm||!r.frozen) bad('Bericht zeigt eingefrorene Inhalte/Hinweis nicht');

  // 4 Beschwerden: Freitext-Ableitung, Negation überall, Seite unbekannt nie still rechts
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const base=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1')));
    const mk=txt=>{ const s={...base,anamnesis:{...base.anamnesis,complaints:txt}}; delete s.complaintItems; return s; };
    const free=mk('Knieschmerzen vorn und Knie innen links');
    const unknown=mk('Knie innen');
    const neg=mk('keine Nackenschmerzen, kein Rücken, nicht taub');
    const pos=mk('Rücken');
    return {items:F.complaintItemsOf(free).map(i=>[i.area,i.side,i.source]),
      unknownKeys:F.fitSuggestions(unknown).map(x=>x.key),
      unknownTitle:(F.fitSuggestions(unknown).find(x=>/Seite offen/.test(x.title))||{}).title||'',
      leftKeys:F.fitSuggestions(free).map(x=>x.key),
      negEx:F.exercisesFor(neg).map(e=>e.k),negUpper:F.goalPreview(neg)&&F.goalPreview(neg).rows.map(x=>x.dir),
      negHip:F.fitProfile(neg).hip,posHip:F.fitProfile(pos).hip,
      negSug:F.fitSuggestions(neg).map(x=>x.title),
      painEmpty:F.painAreas(mk('keine Schmerzen'))}; });
  log('4 Beschwerden:',JSON.stringify(r));
  if(!r.items.some(i=>i[0]==='knee_front')||!r.items.some(i=>i[0]==='knee_inner'&&i[1]==='left')) bad('Freitext-Ableitung mit Seite fehlt');
  if(r.unknownKeys.includes('cleatRotR')||r.unknownKeys.includes('cleatRotL')||!/Seite offen/.test(r.unknownTitle)) bad('Seite unbekannt empfiehlt still eine Cleat-Seite');
  if(!r.leftKeys.includes('cleatRotL')) bad('Knie innen links empfiehlt nicht links');
  if(r.negEx.includes('neck')||r.negEx.includes('back')) bad('Negation löst Übungen aus');
  if(r.posHip[0]-r.negHip[0]!==3) bad('Rücken-Regel in fitProfile/Negation falsch');
  if(r.negSug.some(t=>/Nacken|Rücken|Hände/.test(t))) bad('Negation löst fitSuggestions aus');
  if(r.painEmpty.length) bad('Leere Chip-Überschrift bei „keine Schmerzen“');

  // 5 Video-first Texte, Checkliste, Legacy-Zuordnung, Knielot-Beschriftung
  r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const s=JSON.parse(JSON.stringify(S.sessions.find(x=>x.id==='s1')));
    s.before.kneeOverPedal={key:'kneeOverPedal',value:18};
    const panel=F.vidPanel(s,'before'), chk=F.liveChecklistHtml('side'), chkF=F.liveChecklistHtml('front');
    const legacy=F.legacyKopsHtml(s);
    return {panel:/Video-Fitting/.test(panel)&&/Ergänzung\/Fallback/.test(panel)&&/Median je Umdrehung/.test(panel),
      chk:/Schalthebeln/.test(chk)&&/85–95/.test(chk)&&/2–3 m/.test(chk)&&/warmgefahren/.test(chk),
      chkF:/von vorn/.test(chkF)&&/15 saubere/.test(chkF),
      legacy:/Methode unbekannt|ohne Methode/.test(legacy)&&/kopsAssign/.test(legacy),
      kopsCam:F.kopsText(20,'camera'),pre:F.livePrecheck(s,'side')}; });
  log('5 Video-first:',JSON.stringify(r));
  if(!r.panel||!r.chk||!r.chkF||!r.legacy) bad('Video-first/Checkliste/Legacy-UI fehlt');
  if(!/Fußballen/.test(r.kopsCam)||/Pedalachse/.test(r.kopsCam)) bad('Kamera-Knielot falsch beschriftet');
  if(!r.pre.block.some(x=>/Einwilligung/.test(x))) bad('Vorab-Prüfung Medien-Einwilligung fehlt (Demo ohne consentInfo)');

  log(errs.length?'Fehler: '+errs.join(' | '):'Fehler: keine');
  await b.close(); process.exit(errs.length?1:0);
})().catch(e=>{ console.error(e); process.exit(1); });
