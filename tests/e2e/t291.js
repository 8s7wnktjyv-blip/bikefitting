// v.358 Cloud-Fehler-Diagnose: Fehlerarten (Konflikt/Anmeldung/abgelehnt/offline/unbekannt)
// mit Klartext + nächstem Schritt, Pille nennt die Art, Diagnose mit letztem Abgleich,
// kopierbarer Fehlerbericht ohne E-Mail/Schlüssel/IDs, Konflikt nur mit Rückfrage
// (Abbrechen ändert nichts, Hochladen sichert den Cloud-Stand vorher als Kopie).
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
const H=(o,t)=>({method:'POST',headers:{apikey:'k','Content-Type':'application/json',...(t?{Authorization:'Bearer '+t}:{})},body:JSON.stringify(o)});
const login=async email=>{ await fetch(BASE+'/auth/v1/otp',H({email,create_user:true})); const codes=await (await fetch(BASE+'/__codes')).json(); return (await fetch(BASE+'/auth/v1/verify',H({type:'email',email,token:codes[email]}))).json(); };
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const ts=Date.now(), email='diag'+ts+'@test.de';
 const A=await login(email); const t=await (await fetch(BASE+'/rest/v1/rpc/create_tenant',H({p_name:'Diagnose-Laden'},A.access_token))).json();
 await fetch(BASE+'/__schema?v=41');
 const c=await b.newContext({...devices['iPhone 13'],viewport:{width:390,height:844},locale:'de-DE'});
 await c.grantPermissions(['clipboard-read','clipboard-write'],{origin:BASE}).catch(()=>{});
 await c.addInitScript(([B,S,T])=>{ if(!localStorage.getItem('fyf-cloud')) localStorage.setItem('fyf-cloud',JSON.stringify({url:B,key:'sb_publishable_TESTKEY_1234567890abc',session:{...S,expires_at:Math.floor(Date.now()/1000)+3600},tenant:T,role:'admin',ver:0})); },[BASE,A,t]);
 const p=await c.newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 await p.waitForFunction(()=>{ const cl=JSON.parse(localStorage.getItem('fyf-cloud')||'{}'); return cl.status==='ok'&&cl.ver>=1; },null,{timeout:20000}).catch(()=>bad('erster Cloud-Abgleich nicht ok'));
 // Fehlerarten-Klassifikation + Klartext
 const kinds=await p.evaluate(()=>{ const F=window.__fitframe; return {
   ver:F.APP_VER,
   conflict:F.clDiag('conflict','FYF_CONFLICT 2').kind, auth:F.clDiag('err','JWT expired',401).kind,
   denied:F.clDiag('denied','Nur Admin darf das').kind, offline:F.clDiag('err','Keine Verbindung zum Server',null,true).kind,
   unknown:F.clDiag('err','irgendwas').kind,
   next:F.clDiag('auth','Anmeldung abgelaufen').next }; });
 console.log('1 Arten:',JSON.stringify(kinds));
 if(!/\.358$/.test(kinds.ver)) bad('APP_VER nicht v.358: '+kinds.ver);
 if(kinds.conflict!=='conflict'||kinds.auth!=='auth'||kinds.denied!=='denied'||kinds.offline!=='offline'||kinds.unknown!=='unknown') bad('Fehlerarten falsch');
 if(!/derselben E-Mail/.test(kinds.next)) bad('Auth nächster Schritt fehlt');
 // Konflikt echt erzeugen: Server-Stand direkt ändern, dann lokal speichern
 const st=async()=>(await (await fetch(BASE+'/rest/v1/rpc/state_get',H({p_tenant:t},A.access_token))).json());
 const s1=await st(); const data={...s1.data,shop:{...(s1.data.shop||{}),name:'ServerStand'}};
 await fetch(BASE+'/rest/v1/rpc/save_state',H({p_tenant:t,p_data:data,p_expected:s1.version},A.access_token));
 await p.evaluate(()=>{ const F=window.__fitframe,S=F.S(); S.shop={...(S.shop||{}),name:'GeraeteStand'}; F.save(); });
 await p.waitForFunction(()=>JSON.parse(localStorage.getItem('fyf-cloud')||'{}').status==='conflict',null,{timeout:20000}).catch(()=>bad('Konflikt nicht erkannt'));
 const ui1=await p.evaluate(()=>{ const F=window.__fitframe; F.go('mehr'); window.scrollTo(0,0);
   const box=document.getElementById('cloudBox');
   return {pill:document.getElementById('savePill').textContent,txt:box?box.innerText:'',
     ov:document.documentElement.scrollWidth>innerWidth+1,
     btns:[...box.querySelectorAll('[data-act]')].map(e=>e.dataset.act)}; });
 console.log('2 Konflikt-UI Pille:',ui1.pill,'Buttons:',ui1.btns.join(','));
 if(!/Konflikt/.test(ui1.pill)) bad('Pille nennt Konflikt nicht: '+ui1.pill);
 if(!/Konflikt: Es gibt zwei Stände/.test(ui1.txt)||!/Nächster Schritt/.test(ui1.txt)) bad('Diagnose-Klartext fehlt');
 if(!/Letzter erfolgreicher Abgleich/.test(ui1.txt)) bad('Letzter Abgleich fehlt in Diagnose');
 if(!ui1.btns.includes('cloudTakeServer')||!ui1.btns.includes('cloudTakeLocal')||!ui1.btns.includes('cloudReportCopy')) bad('Konflikt-Buttons/Bericht fehlen');
 if(ui1.ov) bad('Querscroll 390px Konflikt');
 // Fehlerbericht kopieren: ohne E-Mail, Schlüssel, Tenant-ID
 await p.evaluate(()=>{ const d=document.querySelector('.cl-diag'); if(d) d.open=true; });
 await p.click('[data-act="cloudReportCopy"]'); await p.waitForTimeout(400);
 const rep=await p.evaluate(()=>navigator.clipboard.readText().catch(()=>window.__fitframe.cloudReport()));
 console.log('3 Bericht:',rep.split('\n').slice(0,5).join(' | '));
 if(!/Fehlerart: conflict/.test(rep)||!/Letzter erfolgreicher Abgleich:/.test(rep)) bad('Bericht unvollständig');
 if(rep.includes(email)||rep.includes('sb_publishable')||rep.includes(String(t))||rep.includes(A.access_token)) bad('Bericht enthält Geheimnis/Personendaten');
 // Abbrechen ändert nichts
 const vBefore=(await st()).version;
 await p.evaluate(()=>document.querySelector('[data-act="cloudTakeLocal"]').scrollIntoView({block:'center'}));
 await p.click('[data-act="cloudTakeLocal"]'); await p.waitForTimeout(400);
 const ask=await p.evaluate(()=>[...document.querySelectorAll('[role="dialog"]')].map(e=>e.innerText).join(' '));
 if(!/Meinen Stand hochladen\?/.test(ask)) bad('Rückfrage vor Hochladen fehlt: '+ask.slice(0,80));
 await p.click('[role="dialog"] [data-no]'); await p.waitForTimeout(400);
 if((await st()).version!==vBefore) bad('Abbrechen hat trotzdem hochgeladen');
 if(await p.evaluate(()=>JSON.parse(localStorage.getItem('fyf-cloud')).status)!=='conflict') bad('Konflikt nach Abbrechen weg');
 // Bestätigen: Cloud-Stand als Kopie gesichert, dann Geräte-Stand in der Cloud
 await p.click('[data-act="cloudTakeLocal"]'); await p.waitForTimeout(400);
 await p.click('[role="dialog"] [data-ok]');
 await p.waitForFunction(()=>JSON.parse(localStorage.getItem('fyf-cloud')||'{}').status==='ok',null,{timeout:20000}).catch(()=>bad('Hochladen nach Bestätigung nicht ok'));
 const s2=await st(); const rescue=await p.evaluate(()=>Object.keys(localStorage).filter(k=>k.startsWith('fitframe-rescue-')).map(k=>localStorage.getItem(k)).join(' '));
 console.log('4 Nach Hochladen: Cloud-Version',s2.version,'Name',s2.data.shop&&s2.data.shop.name,'Kopie mit ServerStand',/ServerStand/.test(rescue));
 if(!s2.data.shop||s2.data.shop.name!=='GeraeteStand') bad('Geräte-Stand nicht in der Cloud');
 if(!/ServerStand/.test(rescue)) bad('Cloud-Stand nicht als Kopie gesichert');
 // Anmeldung abgelaufen: Pille + Diagnose + E-Mail vorbelegt, Laden bleibt verbunden
 const ui2=await p.evaluate(em=>{ const F=window.__fitframe,cl=F.CL(); cl.session.email=em; cl.lastEmail=cl.session.email; cl.session=null; cl.status='err'; cl.msg='Anmeldung abgelaufen. Bitte neu anmelden.'; cl.errKind='auth';
   F.save(); F.go('mehr'); const box=document.getElementById('cloudBox');
   return {pill:document.getElementById('savePill').textContent,txt:box?box.innerText:'',
     mail:(document.getElementById('cl_mail')||{}).value||'',ov:document.documentElement.scrollWidth>innerWidth+1}; },email);
 console.log('5 Auth-UI Pille:',ui2.pill,'Mail vorbelegt:',ui2.mail===email);
 if(!/Anmeldung|anmelden/.test(ui2.pill)) bad('Pille nennt Anmeldung nicht: '+ui2.pill);
 if(!/Anmeldung abgelaufen/.test(ui2.txt)||!/Nächster Schritt/.test(ui2.txt)) bad('Auth-Diagnose fehlt');
 if(ui2.mail!==email) bad('E-Mail für Neu-Anmeldung nicht vorbelegt');
 if(ui2.ov) bad('Querscroll 390px Auth');
 // Dunkel + Desktop ohne Querscroll
 await p.evaluate(()=>{ document.documentElement.dataset.theme='dark'; window.__fitframe.go('mehr'); });
 if(await p.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1)) bad('Dunkel Querscroll 390px');
 await p.setViewportSize({width:1280,height:800}); await p.waitForTimeout(300);
 if(await p.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1)) bad('Desktop Querscroll 1280px');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
