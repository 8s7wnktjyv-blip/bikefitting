// v.319: Messablauf neu – Körpercheck nach Position sortiert, Messen am Rad in fester Reihenfolge,
// Knie- und Knielot-Messung per Foto im Fenster (Punkte antippen), Faustregel Sattelversatz einheitlich.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push('Seite: '+e.message));
 await q.goto(BASE+'/index.html'); await q.waitForTimeout(1500);
 const go=(tab,i)=>q.evaluate(([tab,i])=>{ const F=window.__fitframe.T118; const u=F.ui(); u.route='sitzung'; u.sess='s1'; u.sessTab=tab; u.wIdx=i; F.render(); },[tab,i]);

 // 1 Körpercheck: Reihenfolge nach Position, kein Wechsel Liegen–Stehen–Liegen
 await go('koerper',null); await q.waitForTimeout(200);
 const heads=await q.evaluate(()=>[...document.querySelectorAll('.poshead b')].map(e=>e.textContent));
 log('1 Positionen:',heads.join(' → '));
 const posOrder=['Gespräch','Im Stehen an der Wand','Im Stehen, ruhig','Im Stehen, kleine Übungen','Im Sitzen','Auf dem Rücken liegen','Auf dem Bauch liegen','Auf der Matte'];
 const idx=heads.map(h=>posOrder.indexOf(h)); if(idx.some(x=>x<0)||idx.some((x,i)=>i&&x<=idx[i-1])) bad('Positionen nicht in fester Reihenfolge');
 if(new Set(heads).size!==heads.length) bad('Eine Position kommt doppelt vor (Hin und Her)');

 // 2 Wizard: Positionskasten, Anleitung vor den Eingaben, Brettchen beim Beckenstand
 const pi=await q.evaluate(()=>{ const F=window.__fitframe.T118; return null; });
 await q.evaluate(()=>{ const F=window.__fitframe.T118; const u=F.ui(); u.wIdx=0; F.render(); });
 let r=await q.evaluate(()=>{ const t=document.querySelector('.wiz h2').textContent; return t; }); log('2 Erster Test:',r); if(!/Schmerzen/.test(r)) bad('Erster Test ist nicht das Gespräch');
 // Beckenstand finden
 const pel=await q.evaluate(()=>{ const rows=[...document.querySelectorAll('.wiz')]; return true; });
 for(let k=0;k<25;k++){ const t=await q.evaluate(()=>document.querySelector('.wiz h2')?.textContent||''); if(/Beckenstand/.test(t)) break; await q.evaluate(()=>document.querySelector('[data-act="wSkip"]').click()); await q.waitForTimeout(80); }
 r=await q.evaluate(()=>{ const w=document.querySelector('.wiz'); const how=w.querySelector('.howtop'), form=w.querySelector('#wizForm'); return {t:w.querySelector('h2').textContent,pos:!!w.querySelector('.posbox'),howFirst:how&&form?!!(how.compareDocumentPosition(form)&Node.DOCUMENT_POSITION_FOLLOWING):false,brett:!!w.querySelector('#llBs')}; });
 log('3 Beckenstand:',JSON.stringify(r)); if(!r.pos) bad('Kein Positionskasten'); if(!r.howFirst) bad('Anleitung steht nicht vor den Eingaben'); if(!r.brett) bad('Brettchen-Gegenprobe fehlt beim Beckenstand');
 for(let k=0;k<25;k++){ const t=await q.evaluate(()=>document.querySelector('.wiz h2')?.textContent||''); if(/Beinlänge/.test(t)) break; await q.evaluate(()=>document.querySelector('[data-act="wSkip"]').click()); await q.waitForTimeout(80); }
 r=await q.evaluate(()=>({t:document.querySelector('.wiz h2').textContent,brett:!!document.querySelector('.wiz #llBs')})); log('4 Beinlänge:',JSON.stringify(r)); if(r.brett) bad('Brettchen steht noch bei der Beinlänge im Liegen');

 // 3 Messen: Reihenfolge Rad → Schuhe → Kunde auf dem Rad, Knielot vorhanden
 await go('ausgang',null); await q.waitForTimeout(200);
 const order=await q.evaluate(()=>[...document.querySelectorAll('.mgroup .label')].map(e=>e.textContent.replace(/·.*/,'').trim()));
 log('5 Messgruppen:',order.join(' | ')); if(!/Kunde auf dem Rad/.test(order[order.length-1]||'')) bad('Kunde-auf-dem-Rad nicht am Ende');
 const kops=await q.evaluate(()=>[...document.querySelectorAll('.mgroup .t')].some(e=>/Knielot/.test(e.textContent))); if(!kops) bad('Knielot fehlt im Messen');

 // 4 Genaue Skizze + Foto-Messung Kniewinkel im Fenster
 const ki=await q.evaluate(()=>{ return null; });
 await q.evaluate(()=>{ const F=window.__fitframe.T118; const u=F.ui(); u.wIdx=[...document.querySelectorAll('.mgroup .li')].findIndex(e=>/Kniewinkel/.test(e.textContent)); });
 const kneeIdx=await q.evaluate(()=>{ const L=[...document.querySelectorAll('.mgroup .li')]; const e=L.find(e=>/Kniewinkel/.test(e.textContent)); return Number(e.dataset.i); });
 await go('ausgang',kneeIdx); await q.waitForTimeout(200);
 r=await q.evaluate(()=>({fig:!!document.querySelector('.wiz .illus.mfig svg'),cam:!!document.querySelector('[data-act="vidQuick"]')})); log('6 Kniewinkel-Schritt:',JSON.stringify(r)); if(!r.fig) bad('Genaue Skizze fehlt'); if(!r.cam) bad('Foto-Knopf fehlt');
 await q.evaluate(()=>{ window.__noClick=true; const i=HTMLInputElement.prototype.click; HTMLInputElement.prototype.click=function(){ if(this.type==='file') return; return i.call(this); }; document.querySelector('[data-act="vidQuick"]').click(); });
 await q.waitForTimeout(300);
 // Testbild erzeugen
 const png=await q.evaluate(()=>{ const c=document.createElement('canvas'); c.width=800; c.height=600; const x=c.getContext('2d'); x.fillStyle='#ccc'; x.fillRect(0,0,800,600); return c.toDataURL('image/png').split(',')[1]; });
 await q.setInputFiles('#vidPhoto',{name:'knie.png',mimeType:'image/png',buffer:Buffer.from(png,'base64')});
 await q.waitForFunction(()=>{ const cv=document.getElementById('vidCanvas'); return cv&&cv.getBoundingClientRect().width>0&&/Tippe/.test(document.getElementById('vidResult')?.textContent||''); },null,{timeout:10000}).catch(()=>{});
 const vis=await q.evaluate(()=>{ const cv=document.getElementById('vidCanvas'); return cv?{w:cv.width,shown:cv.getBoundingClientRect().width>0,n:document.querySelectorAll('#vidCanvas').length}:null; });
 log('7 Foto im Fenster:',JSON.stringify(vis)); if(!vis||!vis.shown) bad('Foto erscheint nicht im Fenster'); if(vis&&vis.n!==1) bad('Zeichenfläche doppelt vorhanden');
 await q.evaluate(()=>document.getElementById('vidCanvas').scrollIntoView({block:'center'})); await q.waitForTimeout(300);
 // Hüfte, Knie, Knöchel: 145° erwartet. Box je Klick frisch holen (Layout kann sich noch setzen).
 const P=async(fx,fy)=>{ const box=await q.$eval('#vidCanvas',e=>{ const r=e.getBoundingClientRect(); return {x:r.x,y:r.y,w:r.width,h:r.height}; }); await q.mouse.click(box.x+box.w*fx,box.y+box.h*fy); await q.waitForTimeout(150); };
 const kx=0.5, ky=0.5, L=0.3; const a1=-110*Math.PI/180, a2=(-110+145)*Math.PI/180;
 await P(kx+Math.cos(a1)*L*0.75,ky+Math.sin(a1)*L); await P(kx,ky); await P(kx+Math.cos(a2)*L*0.75,ky+Math.sin(a2)*L);
 await q.waitForFunction(()=>/Kniewinkel: \d+°/.test(document.getElementById('vidResult')?.textContent||''),null,{timeout:5000}).catch(()=>{});
 const res=await q.$eval('#vidResult',e=>e.textContent); log('8 Ergebnis:',res); if(!/Kniewinkel: \d+°/.test(res)) bad('Kein Winkel nach 3 Punkten');
 await q.evaluate(()=>document.querySelector('[data-act="vidSave"]').click()); await q.waitForTimeout(300);
 const saved=await q.evaluate(()=>{ const s=window.__fitframe.T118.S().sessions.find(x=>x.id==='s1'); return {v:s.before.kneeBDC&&(s.before.kneeBDC.video?s.before.kneeBDC.video.value:s.before.kneeBDC.value),drawer:!!document.querySelector('.drawer')}; });
 log('9 Gespeichert:',JSON.stringify(saved)); if(saved.v==null) bad('Winkel nicht gespeichert'); if(saved.drawer) bad('Fenster bleibt nach dem Speichern offen');

 // Knielot per Foto: Kurbellänge als Maßstab
 const kopsIdx=kneeIdx+1; await go('ausgang',kopsIdx); await q.waitForTimeout(200);
 await q.evaluate(()=>document.querySelector('[data-act="vidQuick"]').click()); await q.waitForTimeout(300);
 await q.setInputFiles('#vidPhoto',{name:'kops.png',mimeType:'image/png',buffer:Buffer.from(png,'base64')});
 await q.waitForFunction(()=>{ const cv=document.getElementById('vidCanvas'); return cv&&cv.getBoundingClientRect().width>0&&/Tippe/.test(document.getElementById('vidResult')?.textContent||''); },null,{timeout:10000}).catch(()=>{});
 await q.evaluate(()=>document.getElementById('vidCanvas').scrollIntoView({block:'center'})); await q.waitForTimeout(300);
 const T=async(fx,fy)=>{ const b2=await q.$eval('#vidCanvas',e=>{ const r=e.getBoundingClientRect(); return {x:r.x,y:r.y,w:r.width,h:r.height}; }); await q.mouse.click(b2.x+b2.w*fx,b2.y+b2.h*fy); await q.waitForTimeout(150); };
 await T(0.3,0.5); await T(0.5,0.5); await T(0.55,0.2);
 await q.waitForFunction(()=>/[+-]?\d+ mm/.test(document.getElementById('vidResult')?.textContent||''),null,{timeout:5000}).catch(()=>{});
 const kr=await q.$eval('#vidResult',e=>e.textContent); log('10a Knielot:',kr); const kv=Number((kr.match(/([+-]?\d+) mm/)||[])[1]); if(!(kv>=38&&kv<=48)) bad('Knielot aus Foto falsch berechnet (erwartet ca. +43 mm)');
 await q.evaluate(()=>document.querySelector('[data-act="vidSave"]').click()); await q.waitForTimeout(300);

 // 5 Faustregel Sattelversatz: enger, nachvollziehbarer Bereich
 const sb=await q.evaluate(()=>{ const F=window.__fitframe; const s=F.T118.S().sessions.find(x=>x.id==='s1'); ['kneeOverPedal','kopsPatella','kopsCamera'].forEach(k=>{ delete s.before[k]; delete s.after[k]; }); const r=F.targetFit(s).rows.find(r=>r.key==='saddleSetback'); return r; });
 log('10 Versatz-Bereich:',JSON.stringify(sb)); if(!sb||sb.hi-sb.lo>31) bad('Bereich Sattelversatz zu breit'); if(sb&&(sb.lo<30||sb.hi>110)) bad('Bereich Sattelversatz unplausibel');

 // v.320: Entwurf darf nicht in den nächsten Messpunkt rutschen (725 mm landete bei Cleat)
 await q.evaluate(()=>{ const F=window.__fitframe.T118; const S=F.S(); const s=S.sessions.find(x=>x.id==='s3'); s.before={}; const u=F.ui(); u.route='sitzung'; u.sess='s3'; u.sessTab='ausgang'; u.wIdx=0; F.render(); });
 await q.waitForTimeout(300);
 await q.fill('#mc_saddleHeight','725'); await q.waitForTimeout(800);
 await q.evaluate(()=>document.querySelector('#wizForm').requestSubmit()); await q.waitForTimeout(400);
 const nxt=await q.evaluate(()=>({h:document.querySelector('.wiz h2').textContent,v:(document.querySelector('#wizForm input.num:not([type=hidden])')||{}).value}));
 log('11 Nächster Messpunkt:',JSON.stringify(nxt)); if(nxt.v) bad('Wert aus dem vorigen Messpunkt steht im nächsten Feld');
 // Unplausible Werte: nicht rechnen, sondern „neu messen“
 const gl=await q.evaluate(()=>{ const F=window.__fitframe; const S=F.T118.S(); const s=S.sessions.find(x=>x.id==='s1'); const mv=(v)=>({value:v,method:'Maßband',source:'gemessen'}); s.before.cleatFore=mv(725); s.before.kopsPatella=mv(-431); s.after.kopsPatella=mv(-431); s.after.cleatFore=mv(725);
   const tg=F.targetFit(s); const sb=tg.rows.find(r=>r.key==='saddleSetback'), cl=tg.rows.find(r=>r.key==='cleatFore'); return {sb:[sb.lo,sb.hi],cl:cl.need||''}; });
 log('12 Unplausibel:',JSON.stringify(gl)); if(!(gl.sb[0]>0)) bad('Versatz-Bereich rechnet mit unplausiblem Knielot'); if(!/unplausibel/.test(gl.cl)) bad('Cleat 725 mm nicht als unplausibel erkannt');

 // v.321: Ziel-Wahl verschiebt die Zielbereiche spürbar
 const gz=await q.evaluate(()=>{ const F=window.__fitframe; const s=F.T118.S().sessions.find(x=>x.id==='s3'); const r={}; for(const cf of ['Komfort zuerst','Ausgewogen','Leistung / Aero zuerst']){ s.anamnesis.comfort=cf; const t=F.targetFit(s); const g=k=>{ const x=t.rows.find(y=>y.key===k); return x&&x.lo!=null?(x.lo+x.hi)/2:null; }; r[cf]={h:g('saddleHeight'),d:g('drop'),re:g('reach')}; } return r; });
 log('13 Ziel-Wahl:',JSON.stringify(gz)); const K=gz['Komfort zuerst'], A=gz['Leistung / Aero zuerst'];
 if(!(A.d-K.d>=30)) bad('Lenkerhöhe ändert sich kaum mit dem Ziel'); if(!(A.h>K.h)) bad('Sattelhöhe reagiert nicht auf das Ziel'); if(K.re!=null&&!(A.re>K.re)) bad('Sattel–Lenker reagiert nicht auf das Ziel');

 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
