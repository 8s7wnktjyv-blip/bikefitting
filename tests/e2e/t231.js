// Geometrie-Datenbank: geo-db.js lädt, App startet, bisherige 23 Einträge da, neue Einträge valide, Suche findet Tarmac/Grizl/Revolt
const {chromium,devices}=require('playwright'); const BASE='http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 await q.goto(BASE+'/index.html'); await q.waitForFunction(()=>window.__fitframe&&window.__fitframe.VIEWS,null,{timeout:20000});

 // 1 geo-db.js lädt, App startet, bisherige 23 Einträge noch da
 const n0=await q.evaluate(()=>window.GEO.length);
 console.log('1 GEO-Einträge gesamt:',n0);
 if(n0<23) bad('Weniger als die bisherigen 23 GEO-Einträge vorhanden');
 const ids=await q.evaluate(()=>window.GEO.map(g=>g.id));
 const erwartet=['canyon-endurace-cf-7','canyon-ultimate-cf-sl-7','canyon-aeroad-cf-slx-7-di2','canyon-grizl-cf-sl-7','canyon-grail-cf-sl-7-axs','canyon-speedmax-cf-8-di2','canyon-spectral-cf-7','giant-defy-advanced-1','giant-tcr-advanced-1','giant-revolt-advanced-1','cube-attain-c62-race','cube-kathmandu-hybrid-slt-800','rose-backroad','cube-agree-c62','cube-attain-alu','cube-litening-aero-c68x','cube-litening-air-c68x','cube-aerium','cube-cross-race-c62','cube-nuroad-c62','cube-nuroad-alu','cube-stereo-c62','cube-stereo-hpc','cube-fritzz-c62','cube-reaction-c68x','cube-reaction-c62','cube-reaction-alu','cube-reaction-tm','cube-aim','cube-stereo-hybrid-one44-hpc','cube-reaction-hybrid','cube-kathmandu','cube-touring','cube-nature','cube-nulane','specialized-tarmac-sl8','specialized-roubaix-sl8','specialized-aethos-2','specialized-crux','trek-madone-gen-8','bmc-teammachine-slr','focus-izalco-max','bxt-gravel-135','bombtrack-beyond-al','radon-spire-2015'];
 erwartet.forEach(id=>{ if(!ids.includes(id)) bad('bestehender Eintrag fehlt: '+id); });

 // 2 neue Einträge validieren
 const neu=await q.evaluate(()=>window.GEO.map(g=>({id:g.id,brand:g.brand,model:g.model,type:g.type,year:g.year,src:g.src,rows:g.rows})));
 const idsNeu=[...new Set(neu.map(x=>x.id))];
 if(idsNeu.length!==neu.length) bad('doppelte id in GEO');
 neu.forEach(g=>{
   if(!g.id||!/^[a-z0-9-]+$/.test(g.id)) bad('id ungültig: '+g.id);
   if(!g.brand||!g.model) bad('brand/model fehlt: '+g.id);
   if(g.type!=='Rennrad'&&g.type!=='Gravel') bad('type nicht Rennrad/Gravel: '+g.id+' ('+g.type+')');
   if(g.year==null||g.year<2025) bad('year < 2025: '+g.id);
   if(!g.src||!/^https:\/\//.test(g.src)) bad('src nicht https: '+g.id);
   const zeilen=g.rows||[];
   if(zeilen.length<1) bad('keine Zeile: '+g.id);
   zeilen.forEach(r=>{ if(!Array.isArray(r)||r.length!==15) bad('Zeile hat nicht 15 Werte: '+g.id); });
   const stacks=zeilen.filter(r=>r[1]!=null).map(r=>Number(r[1]));
   for(let i=1;i<stacks.length;i++){ if(stacks[i]<stacks[i-1]) bad('Stack nicht steigend: '+g.id); }
   // Plausibilität (nur prüfen): stack 440–720, reach 330–440, seatAngle 70–77, headAngle 66–75, chainstay 395–460, wheelbase 930–1120
   zeilen.forEach(r=>{
     if(r[1]!=null&&(r[1]<440||r[1]>720)) bad('stack ausserhalb: '+g.id+' '+r[0]+'='+r[1]);
     if(r[2]!=null&&(r[2]<330||r[2]>440)) bad('reach ausserhalb: '+g.id+' '+r[0]+'='+r[2]);
     if(r[5]!=null&&(r[5]<70||r[5]>77)) bad('seatAngle ausserhalb: '+g.id+' '+r[0]+'='+r[5]);
     if(r[6]!=null&&(r[6]<66||r[6]>75)) bad('headAngle ausserhalb: '+g.id+' '+r[0]+'='+r[6]);
     if(r[8]!=null&&(r[8]<395||r[8]>460)) bad('chainstay ausserhalb: '+g.id+' '+r[0]+'='+r[8]);
     if(r[9]!=null&&(r[9]<930||r[9]>1120)) bad('wheelbase ausserhalb: '+g.id+' '+r[0]+'='+r[9]);
   });
 });
 console.log('2 neue Einträge geprüft:',neu.length);

 // 3 Suche in Geometrie-Bibliothek findet Tarmac, Grizl, Revolt
 const suche=async(begriff)=>q.evaluate((s)=>{ const list=window.GEO.filter(g=>(g.brand+' '+g.model+' '+g.type).toLowerCase().includes(s.toLowerCase())); return list.map(g=>g.id); },begriff);
 const tarmac=await suche('Tarmac'); console.log('3 Suche Tarmac:',JSON.stringify(tarmac)); if(tarmac.length<1) bad('Suche „Tarmac“ findet nichts');
 const grizl=await suche('Grizl'); console.log('   Suche Grizl:',JSON.stringify(grizl)); if(grizl.length<1) bad('Suche „Grizl“ findet nichts');
 const revolt=await suche('Revolt'); console.log('   Suche Revolt:',JSON.stringify(revolt)); if(revolt.length<1) bad('Suche „Revolt“ findet nichts');

 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
