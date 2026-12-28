// v.247 Pass: Galerie-Bilder liegen in IndexedDB statt im kleinen localStorage.
// Prüft: alte Bilder aus localStorage werden übernommen, 8 große Bilder passen (früher „Speicher voll“),
// nach Neuladen sind alle Bilder da, Sicherung nimmt die Galerie mit und bleibt unter der Größengrenze.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); await c.addInitScript(()=>{ try{ localStorage.setItem('fyfpass:intro','1'); localStorage.setItem('fyfpass:setupLater',String(Date.now())); }catch(e){} });
 const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(800);
 await q.click('#regb'); await q.click('#rgall'); await q.fill('#rb','Canyon'); await q.fill('#rm','Grail'); await q.fill('#rf','G'+Math.floor(Math.random()*1e6)); await q.check('#rx'); await q.click('#rg button.btn:not(#rfscan)'); await q.waitForTimeout(1400);
 const code=await q.evaluate(()=>((mine()[0]||{}).code)||''); if(!code){ bad('Rad angelegt'); await b.close(); process.exit(1); }
 // 1) Altbestand: zwei Bilder im localStorage wie vor v.247
 await q.evaluate(c=>{ const mk=t=>{ const cv=document.createElement('canvas'); cv.width=300; cv.height=200; const g=cv.getContext('2d'); g.fillStyle=t; g.fillRect(0,0,300,200); return cv.toDataURL('image/jpeg',.8); }; localStorage.setItem('fyfpass:imgs:'+c,JSON.stringify([mk('#eee'),mk('#ddd')])); },code);
 await q.reload(); await q.waitForTimeout(2000);
 const mig=await q.evaluate(async c=>({n:photosGet(c).length,ls:localStorage.getItem('fyfpass:imgs:'+c),idb:((await IDB.get('imgs:'+c))||[]).length}),code);
 log('1 Übernahme:',JSON.stringify(mig)); if(mig.n!==2) bad('alte Bilder sichtbar'); if(mig.idb!==2) bad('alte Bilder in IndexedDB'); if(mig.ls!==null) bad('localStorage aufgeräumt');
 // 2) 8 große Bilder (zusammen über 5 MB) – im localStorage wäre das „Speicher voll“
 const big=await q.evaluate(async c=>{ const L=[]; for(let i=0;i<8;i++) L.push('data:image/jpeg;base64,'+String.fromCharCode(65+i).repeat(700000)); const ok=photosSet(c,L); await new Promise(r=>setTimeout(r,800)); return {ok,n:photosGet(c).length,idb:((await IDB.get('imgs:'+c))||[]).length,title:(localStorage.getItem('fyfpass:img:'+c)||'').length}; },code);
 log('2 Acht große Bilder:',JSON.stringify(big)); if(!big.ok||big.n!==8||big.idb!==8) bad('8 große Bilder gespeichert'); if(big.title<700000) bad('Titelbild weiter im localStorage');
 await q.reload(); await q.waitForTimeout(2000);
 const after=await q.evaluate(c=>photosGet(c).length,code); log('3 nach Neuladen:',after); if(after!==8) bad('Bilder nach Neuladen da');
 // 3) Sicherung: Galerie dabei, aber Rahmen 2,2 MB eingehalten (übrige gezählt)
 const bk=await q.evaluate(async c=>{ const P=await vaCollect(); const j=P.files['imgs:'+c]; return {has:!!j,n:j?JSON.parse(j).length:0,size:j?j.length:0,skipped:P.skipped,lsImgs:Object.keys(P.ls).filter(k=>k.startsWith('fyfpass:imgs:')).length}; },code);
 log('4 Sicherung:',JSON.stringify(bk)); if(!bk.has||bk.n<2) bad('Galerie in der Sicherung'); if(bk.size>2200000) bad('Sicherung zu groß'); if(bk.skipped<1) bad('nicht passende Bilder gezählt'); if(bk.lsImgs) bad('Galerie doppelt im localStorage-Teil');
 // 4) Rad entfernen räumt die Galerie auf
 const del=await q.evaluate(async c=>{ mineDel(c); await new Promise(r=>setTimeout(r,400)); return {n:photosGet(c).length,idb:!!(await IDB.get('imgs:'+c))}; },code);
 log('5 Rad entfernt:',JSON.stringify(del)); if(del.idb) bad('Galerie nach Entfernen gelöscht');
 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
