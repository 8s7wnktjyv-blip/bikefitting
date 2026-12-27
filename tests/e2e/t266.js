// v.324: Klebepunkte per Farbe erkennen und auf die Körperpunkte einrasten; Farbwahl; Objektiv-Auswahl vorhanden
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
  const q=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); q.on('pageerror',e=>errs.push('Seite: '+e.message));
  await q.goto(BASE+'/index.html'); await q.waitForTimeout(1800);
  const r=await q.evaluate(()=>{ const F=window.__fitframe; const W=640,H=360; const c=document.createElement('canvas'); c.width=W; c.height=H; const x=c.getContext('2d');
    x.fillStyle='#6b6157'; x.fillRect(0,0,W,H); x.fillStyle='#222'; x.fillRect(200,100,60,200); // dunkle Hose
    const dots=[[230,120],[300,200],[260,300]]; x.fillStyle='#39e75f'; dots.forEach(([a,b])=>{ x.beginPath(); x.arc(a,b,7,0,Math.PI*2); x.fill(); });
    x.fillStyle='#e04040'; x.beginPath(); x.arc(500,60,7,0,Math.PI*2); x.fill(); // andere Farbe, darf nicht zählen
    F.live.mk={on:true,h:125,name:'gruen'}; const bl=F.mkDetect(c);
    const lmk=Array.from({length:33},()=>({x:0.1,y:0.1,visibility:0.9}));
    const put=(i,px,py)=>{ lmk[i]={x:px/W,y:py/H,visibility:0.9}; }; put(23,238,128); put(25,288,210); put(27,266,290); put(24,240,130); put(26,290,212); put(28,268,292);
    const sn=F.mkSnap(lmk,bl,W,H); const k=sn.lmk[sn.names.includes('Knie')?(sn.lmk[25].x*W===300?25:26):25];
    const ang=(a,b,c)=>{ const v1=[a.x-b.x,a.y-b.y], v2=[c.x-b.x,c.y-b.y]; return Math.acos((v1[0]*v2[0]+v1[1]*v2[1])/Math.hypot(...v1)/Math.hypot(...v2))*180/Math.PI; };
    const side=Math.abs(sn.lmk[25].x*W-300)<0.5?[23,25,27]:[24,26,28]; const P=i=>({x:sn.lmk[i].x*W,y:sn.lmk[i].y*H});
    const want=ang({x:230,y:120},{x:300,y:200},{x:260,y:300}), got=ang(P(side[0]),P(side[1]),P(side[2]));
    return {blobs:bl.map(b=>[Math.round(b.x),Math.round(b.y)]),n:sn.n,names:sn.names,want:Math.round(want*10)/10,got:Math.round(got*10)/10,panel:F.mkPanel().includes('Farbe im Bild antippen'),lv:F.levelHtml(0.5,0.4)}; });
  log('1 Punkte gefunden:',JSON.stringify(r.blobs)); if(r.blobs.length!==3) bad('Nicht genau 3 grüne Punkte erkannt');
  log('2 Eingerastet:',r.n,r.names.join(', '),'Winkel',r.got,'soll',r.want); if(r.n<3) bad('Punkte nicht eingerastet'); if(Math.abs(r.got-r.want)>0.6) bad('Kniewinkel nicht aus den Klebepunkten');
  if(!r.panel) bad('Farbwahl fehlt'); if(!/Kamera gerade/.test(r.lv)) bad('Wasserwaage-Anzeige fehlt');
  log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
