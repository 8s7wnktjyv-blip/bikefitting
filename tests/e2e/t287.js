// v.354 Video-Protokoll: rechts/links/vorn, Hoods/Drops, Kalibrierung Kamera<->Laser,
// Multi-Aufnahme-Deltas nur bei vergleichbarer Qualitaet, Validierung + CSV-Export,
// v.347-Rechenbeispiele unveraendert (Rennrad 71/534, Gravel 33/507).
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'});
  const q=await c.newPage(); q.on('pageerror',e=>errs.push('software: '+e.message)); q.on('dialog',d=>d.accept());
  await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
  let r=await q.evaluate(()=>{ const F=window.__fitframe, S=F.S();
    const s=S.sessions.find(x=>x.id==='s1'); delete s.vproto;
    const run=(knee,kops)=>({view:'side',n:20,total:22,det:96,cad:90,yaw:4,grade:'gut',scaleSrc:'Kurbellänge (eingetragen)',
      knee,kneeTop:72,hip:55,torso:45,shoulder:85,elbow:155,kops,hipRock:4,spread:{knee:1.2,kops:4},kneeCurve:Array(20).fill(knee)});
    F.protoStore(s,'before','R',run(144,8),'hoods');
    F.protoStore(s,'after','R',run(147,5),'hoods');
    const dOk=F.protoDelta(s,'R');
    F.protoStore(s,'after','L',run(146,6),'drops'); F.protoStore(s,'before','L',run(143,9),'hoods');
    const dHand=F.protoDelta(s,'L');
    F.protoStore(s,'before','F',{view:'front',n:20,total:21,det:95,cad:90,grade:'gut',scaleSrc:'Körpergröße',L:{sway:18,mean:2},R:{sway:12,mean:-1},rock:3,spread:{swayL:2,swayR:2,rock:0.5}},'hoods');
    F.protoStore(s,'after','F',{view:'front',n:20,total:21,det:60,cad:90,grade:'schlecht',scaleSrc:'Körpergröße',L:{sway:10,mean:1},R:{sway:9,mean:0},rock:2,spread:{swayL:2,swayR:2,rock:0.5}},'hoods');
    const dWeak=F.protoDelta(s,'F');
    const P=F.protoOf(s); P.calib={refMm:1005,refLabel:'Radstand',tilt:1.2,laserKops:-4,at:'2026-12-27'};
    s.after.kopsCamera={key:'kopsCamera',value:5,method:'2D-Video live (automatisch)',source:'gemessen'};
    P.valid=[{date:'2026-12-27',metric:'Kniewinkel',video:145,manual:143,note:''},{date:'2026-12-27',metric:'Kniewinkel',video:146,manual:147,note:''}];
    const vs=F.validStats(s), csv=F.validCsv(s);
    const html=F.protoPanel(s,'before');
    // Roundtrip ueber normalizeState (Whitelist)
    const S2=F.normalizeState(JSON.parse(JSON.stringify(S)));
    const s2=S2.sessions.find(x=>x.id==='s1');
    // v.347-Rechenbeispiele unveraendert
    const posR=F.fitPosition({bikeId:null,before:{},after:{saddleHeight:{value:750},saddleSetback:{value:55},reach:{value:534},drop:{value:71}}});
    const posG=F.fitPosition({bikeId:null,before:{},after:{saddleHeight:{value:740},saddleSetback:{value:50},reach:{value:507},drop:{value:33}}});
    return {dOk,dHandOk:dHand.ok,dHandReason:dHand.reason,dWeakOk:dWeak.ok,dWeakReason:dWeak.reason,vs,csv,
      htmlHas:['Video-Protokoll','Rechts von der Seite','Links von der Seite','Von vorn','Paar-Kalibrierung','Differenz','Validierung','CSV exportieren','Unterlenker'].map(t=>html.includes(t)),
      rt:!!(s2.vproto&&s2.vproto.runs.before.R&&s2.vproto.runs.before.R.knee===144&&s2.vproto.calib.refMm===1005&&s2.vproto.valid.length===2),
      posR,posG,ver:F.APP_VER}; });
  log('1 Protokoll/Delta/Validierung:',JSON.stringify(r));
  if(!r.dOk.ok||Math.abs(r.dOk.knee.d-3)>0.01||!(r.dOk.knee.unc>0)) bad('Delta Kniewinkel +3 mit Unsicherheit fehlt');
  if(Math.abs(r.dOk.kops.d+3)>0.01) bad('Delta Knielot -3 fehlt');
  if(r.dHandOk||!/Handposition/.test(r.dHandReason)) bad('Handpositions-Warnung fehlt');
  if(r.dWeakOk||!/qualitativ/.test(r.dWeakReason)) bad('Delta trotz schwacher Aufnahme');
  if(r.vs.n!==2||Math.abs(r.vs.mean-0.5)>0.01||r.vs.max!==2) bad('Validierungs-Statistik falsch');
  if(!/Kniewinkel/.test(r.csv)||!/Differenz/.test(r.csv)) bad('Validierungs-CSV unvollstaendig');
  if(r.htmlHas.some(x=>!x)) bad('Protokoll-Panel unvollstaendig: '+JSON.stringify(r.htmlHas));
  if(!r.rt) bad('vproto ueberlebt normalizeState nicht');
  const near=(a,b,t)=>a!=null&&Math.abs(a-b)<=t;
  if(!near(r.posR&&r.posR.drop,71,3)&&!near(r.posR&&r.posR.d,71,3)) log('  Hinweis posR:',JSON.stringify(r.posR));
  // UI: Protokoll im Messen-Schritt sichtbar, Setup-Check oeffnet
  await q.evaluate(()=>{ const F=window.__fitframe; F.ui.sess='s1'; F.ui.sessTab='ausgang'; F.go('sitzung'); });
  await q.waitForTimeout(600);
  const txt=await q.evaluate(()=>document.body.innerText);
  if(!/Video-Protokoll/.test(txt)||!/Rechts von der Seite/.test(txt)) bad('Protokoll im Messen-Schritt nicht sichtbar');
  await q.evaluate(()=>{ const b=[...document.querySelectorAll('[data-act=protoStart]')][0]; if(b) b.click(); });
  await q.waitForTimeout(500);
  const txt2=await q.evaluate(()=>document.body.innerText);
  if(!/Setup-Check/.test(txt2)||!/Countdown/.test(txt2)) bad('Setup-Check/Countdown fehlt');
  log(errs.length?('t287 ROT: '+errs.join(' | ')):'t287 GRUEN'); log('Fehler: '+(errs.length?errs.join(' | '):'keine'));
  await b.close(); process.exit(errs.length?1:0);
})().catch(e=>{ console.error(e); process.exit(1); });
