// Geometrie-Datenbank: geo-db.js lädt, App startet, bisherige Einträge da, alle Einträge valide
// (Plausibilität je Radtyp – Plattform deckt den kompletten Fahrradbereich ab), neue geo-db.js-
// Einträge streng (Rennrad/Gravel, Jahr >= 2025), Suche findet Tarmac/Grizl/Revolt
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});

 // 1 geo-db.js lädt, App startet, bisherige Einträge noch da
 const n0=await q.evaluate(()=>window.GEO.length);
 console.log('1 GEO-Einträge gesamt:',n0);
 if(n0<23) bad('Weniger als die bisherigen 23 GEO-Einträge vorhanden');
 const ids=await q.evaluate(()=>window.GEO.map(g=>g.id));
 const erwartet=['canyon-endurace-cf-7','canyon-ultimate-cf-sl-7','canyon-aeroad-cf-slx-7-di2','canyon-grizl-cf-sl-7','canyon-grail-cf-sl-7-axs','canyon-speedmax-cf-8-di2','canyon-spectral-cf-7','giant-defy-advanced-1','giant-tcr-advanced-1','giant-revolt-advanced-1','cube-attain-c62-race','cube-kathmandu-hybrid-slt-800','rose-backroad','cube-agree-c62','cube-attain-alu','cube-litening-aero-c68x','cube-litening-air-c68x','cube-aerium','cube-cross-race-c62','cube-nuroad-c62','cube-nuroad-alu','cube-stereo-c62','cube-stereo-hpc','cube-fritzz-c62','cube-reaction-c68x','cube-reaction-c62','cube-reaction-alu','cube-reaction-tm','cube-aim','cube-stereo-hybrid-one44-hpc','cube-reaction-hybrid','cube-kathmandu','cube-touring','cube-nature','cube-nulane','specialized-tarmac-sl8','specialized-roubaix-sl8','specialized-aethos-2','specialized-crux','trek-madone-gen-8','bmc-teammachine-slr','focus-izalco-max','bxt-gravel-135','bombtrack-beyond-al','radon-spire-2015'];
 erwartet.forEach(id=>{ if(!ids.includes(id)) bad('bestehender Eintrag fehlt: '+id); });

 // 2 Alle Einträge validieren. Die Datenbank enthält bewusst mehr als Rennrad/Gravel
 // (MTB, E-Bike, Trekking, Triathlon) – Plausibilitätsgrenzen daher je Typ, mit
 // etwas Luft, aber eng genug, um Tippfehler (z. B. vertauschte Ziffern) zu fangen.
 // Spalten: 1 stack, 2 reach, 5 seatAngle, 6 headAngle, 8 chainstay, 9 wheelbase
 const GRENZEN={
   'Rennrad':  {1:[440,720],2:[330,450],5:[70,77],  6:[68,75],8:[390,460],9:[930,1130]},
   'Gravel':   {1:[440,720],2:[330,470],5:[70,77.5],6:[68,75],8:[400,470],9:[950,1160]},
   'Triathlon':{1:[440,660],2:[340,490],5:[76,82],  6:[70,75],8:[390,450],9:[930,1120]},
   'MTB':      {1:[550,720],2:[360,550],5:[72,79],  6:[62,70],8:[400,470],9:[1050,1350]},
   'E-Bike':   {1:[550,760],2:[360,540],5:[71,78],  6:[62,71],8:[430,520],9:[1100,1350]},
   'Trekking': {1:[480,740],2:[340,460],5:[71,77],  6:[67,74],8:[420,500],9:[1000,1200]},
 };
 const NAMEN={1:'stack',2:'reach',5:'seatAngle',6:'headAngle',8:'chainstay',9:'wheelbase'};
 const alle=await q.evaluate(()=>window.GEO.map(g=>({id:g.id,brand:g.brand,model:g.model,type:g.type,year:g.year,src:g.src,rows:g.rows})));
 if(new Set(alle.map(x=>x.id)).size!==alle.length) bad('doppelte id in GEO');
 // Alle Radtypen der Plattform müssen vertreten sein (nichts still streichen)
 Object.keys(GRENZEN).forEach(t=>{ if(!alle.some(g=>g.type===t)) bad('Radtyp fehlt komplett in GEO: '+t); });
 alle.forEach(g=>{
   if(!g.id||!/^[a-z0-9-]+$/.test(g.id)) bad('id ungültig: '+g.id);
   if(!g.brand||!g.model) bad('brand/model fehlt: '+g.id);
   const gr=GRENZEN[g.type];
   if(!gr) bad('unbekannter type (Grenzen im Test ergänzen): '+g.id+' ('+g.type+')');
   // year darf leer sein (ältere Einträge ohne Modelljahr), sonst plausibel
   if(g.year!=null&&(!Number.isInteger(g.year)||g.year<2010||g.year>2028)) bad('year unplausibel: '+g.id+' ('+g.year+')');
   if(!g.src||!/^https:\/\//.test(g.src)) bad('src nicht https: '+g.id);
   const zeilen=g.rows||[];
   if(zeilen.length<1) bad('keine Zeile: '+g.id);
   zeilen.forEach(r=>{ if(!Array.isArray(r)||r.length!==15) bad('Zeile hat nicht 15 Werte: '+g.id+' '+(r&&r[0])); });
   const stacks=zeilen.filter(r=>r[1]!=null).map(r=>Number(r[1]));
   for(let i=1;i<stacks.length;i++){ if(stacks[i]<stacks[i-1]) bad('Stack nicht steigend: '+g.id); }
   if(gr) zeilen.forEach(r=>{
     Object.keys(gr).forEach(k=>{ const v=r[k];
       if(v!=null&&(typeof v!=='number'||v<gr[k][0]||v>gr[k][1])) bad(NAMEN[k]+' ausserhalb ('+g.type+'): '+g.id+' '+r[0]+'='+v);
     });
   });
 });
 console.log('2 alle Einträge geprüft:',alle.length,'· Typen:',[...new Set(alle.map(g=>g.type))].join(', '));

 // 3 Neue Einträge aus geo-db.js (FYF_GEO) streng wie bisher: nur Rennrad/Gravel, Jahr >= 2025
 const neu=await q.evaluate(()=>(window.FYF_GEO||[]).map(g=>({id:g.id,type:g.type,year:g.year,src:g.src,rows:g.rows})));
 if(neu.length<1) bad('geo-db.js liefert keine Einträge (FYF_GEO leer)');
 if(new Set(neu.map(x=>x.id)).size!==neu.length) bad('doppelte id in geo-db.js');
 neu.forEach(g=>{
   if(g.type!=='Rennrad'&&g.type!=='Gravel') bad('geo-db.js type nicht Rennrad/Gravel: '+g.id+' ('+g.type+')');
   if(g.year==null||g.year<2025) bad('geo-db.js year < 2025: '+g.id);
   if(!g.src||!/^https:\/\//.test(g.src)) bad('geo-db.js src nicht https: '+g.id);
   (g.rows||[]).forEach(r=>{ if(!Array.isArray(r)||r.length!==15) bad('geo-db.js Zeile hat nicht 15 Werte: '+g.id+' '+(r&&r[0])); });
 });
 console.log('3 geo-db.js-Einträge streng geprüft:',neu.length);

 // 4 Suche in Geometrie-Bibliothek findet Tarmac, Grizl, Revolt
 const suche=async(begriff)=>q.evaluate((s)=>{ const list=window.GEO.filter(g=>(g.brand+' '+g.model+' '+g.type).toLowerCase().includes(s.toLowerCase())); return list.map(g=>g.id); },begriff);
 const tarmac=await suche('Tarmac'); console.log('4 Suche Tarmac:',JSON.stringify(tarmac)); if(tarmac.length<1) bad('Suche „Tarmac“ findet nichts');
 const grizl=await suche('Grizl'); console.log('   Suche Grizl:',JSON.stringify(grizl)); if(grizl.length<1) bad('Suche „Grizl“ findet nichts');
 const revolt=await suche('Revolt'); console.log('   Suche Revolt:',JSON.stringify(revolt)); if(revolt.length<1) bad('Suche „Revolt“ findet nichts');

 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
