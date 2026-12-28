// v.357 „Fertige App“: Einstellungen als eigene Seite, Rad anlegen Schritt für Schritt (mit Rückweg, Prüfung, Fehler springt zum Feld),
// Ringe zeigen ihren Stand, Kachel-Reihen ohne Lücke, Blatt per Wisch zu, Unterseite gleitet hinaus. Hell/dunkel, 390 und 320 px ohne Querscroll.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
 for(const [w,th] of [[390,'light'],[320,'dark']]){ const c=await b.newContext({...devices['iPhone 13'],viewport:{width:w,height:700},locale:'de-DE'}); await c.addInitScript(t=>{ try{ localStorage.setItem('fyfpass:intro','1'); localStorage.setItem('fyfpass:setupLater',String(Date.now())); if(!localStorage.getItem('fyfpass:theme')) localStorage.setItem('fyfpass:theme',t); }catch(e){} },th);
  const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message)); const T=w+' '+th; const ov=async n=>{ if(await q.evaluate(()=>document.documentElement.scrollWidth>innerWidth+1)) bad('Querscroll '+n+' '+T); };
  await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(900); await ov('Garage leer');
  const cta=await q.evaluate(()=>{ const r=document.getElementById('regb').getBoundingClientRect(), t=document.getElementById('tabs').getBoundingClientRect(); return r.bottom<=t.top; }); if(!cta&&w===390) bad('Hauptknopf in leerer Garage nicht ohne Scrollen sichtbar');
  // Einstellungen
  await q.click('.set-btn'); await q.waitForTimeout(700); let r=await q.evaluate(()=>({h:document.querySelector('#app h1').textContent,theme:!!document.querySelector('.set-seg [data-themeset]').offsetHeight,lang:!!document.querySelector('.set-seg [data-lang]').offsetHeight,law:['datenschutz.html','impressum.html'].every(x=>document.querySelector(`#setHost a[href="${x}"]`).offsetHeight>=44),garage:!!document.querySelector('.empty').offsetHeight})); log('1 Einstellungen',T,JSON.stringify(r));
  if(r.h!=='Einstellungen'||!r.theme||!r.lang||!r.law||r.garage) bad('Einstellungen unvollständig'); await ov('Einstellungen');
  await q.click('.set-back'); await q.waitForTimeout(600); if(!(await q.locator('#regb').isVisible())) bad('Zurück aus Einstellungen');
  // Rad anlegen
  const step=()=>q.evaluate(()=>[...document.querySelectorAll('.wz-s')].findIndex(x=>!x.hidden)+1);
  await q.click('#regb'); await q.waitForTimeout(400); if(await step()!==1) bad('Schritt 1'); await ov('Schritt 1'); await q.click('[data-cat="1"]'); if((await q.inputValue('#rt'))!=='Gravel') bad('Radart per Tippen');
  await q.click('#rgnext'); await q.click('#rgnext'); if(await step()!==2) bad('leere Marke hält nicht an'); await q.fill('#rb','Canyon'); await q.fill('#rm','Grail'); await ov('Schritt 2'); await q.click('.wz-back'); if(await step()!==1) bad('Zurück'); await q.click('#rgnext'); if((await q.inputValue('#rb'))!=='Canyon') bad('Eingabe nach Zurück weg');
  await q.click('#rgnext'); await q.fill('#rf','W1'); await q.click('#rgnext'); if(await step()!==3) bad('kurze Rahmennummer hält nicht an'); const nr='W357'+w+'X'; await q.fill('#rf',nr); await q.press('#rf','Enter'); if(await step()!==4) bad('Enter führt weiter'); await ov('Schritt 4'); await q.click('#rgnext');
  const sum=await q.textContent('#wzSum'); if(!/Canyon Grail/.test(sum)||!sum.includes(nr)) bad('Zusammenfassung: '+sum); await ov('Schritt 5'); await q.check('#rx'); await q.click('#rg button.btn.block:not(#rfscan)'); await q.waitForTimeout(1500);
  const code=await q.evaluate(()=>(mine()[0]||{}).code); if(!code){ bad('Rad nicht angelegt'); continue; } if(!(await q.locator('#tabs').isVisible())) bad('Menüleiste nach dem Anlegen weg');
  // gleiche Nummer noch einmal: Fehler springt zur Rahmennummer
  await q.evaluate(()=>{ location.hash='#meine'; }); await q.waitForTimeout(900); await q.click('#regb'); await q.click('#rgnext'); await q.fill('#rb','A'); await q.fill('#rm','B'); await q.click('#rgnext'); await q.fill('#rf',nr); await q.click('#rgnext'); await q.click('#rgnext'); await q.check('#rx'); await q.click('#rg button.btn.block:not(#rfscan)'); await q.waitForTimeout(900); if(await step()!==3) bad('Fehler springt nicht zum Feld');
  await q.click('.wz-back'); await q.click('.wz-back'); await q.click('.wz-back'); await q.waitForTimeout(400); if(!(await q.locator('.garage').isVisible())) bad('Abbrechen führt nicht zur Garage'); await ov('Garage');
  // Radseite
  await q.evaluate(c=>{ location.hash='#c='+c; },code); await q.waitForTimeout(1900); await ov('Rad');
  r=await q.evaluate(()=>({ring:getComputedStyle(document.querySelector('.ck-ring')).backgroundImage,tools:[...document.querySelectorAll('.tools .tool')].filter(x=>x.offsetHeight).every(x=>x.offsetHeight>=44&&x.offsetWidth>innerWidth*.8)})); log('2 Rad',T,JSON.stringify(r).slice(0,160)); if(!/conic/.test(r.ring)) bad('Ringe ohne Stand'); if(!r.tools) bad('Werkzeuge nicht als Liste');
  // Blatt nach unten wischen, Unterseite schließen
  await q.click('#qrShow'); await q.waitForTimeout(600); await q.evaluate(()=>{ const x=document.querySelector('.sheet>div'), t=y=>[new Touch({identifier:1,target:x,clientX:100,clientY:y})]; const f=(n,y)=>x.dispatchEvent(new TouchEvent(n,{bubbles:true,touches:n==='touchend'?[]:t(y),changedTouches:t(y)})); f('touchstart',300); f('touchmove',360); f('touchmove',480); f('touchend',480); }); await q.waitForTimeout(500); if(await q.locator('.sheet').count()) bad('Blatt lässt sich nicht wegwischen');
  await q.evaluate(c=>TOOLFN.svc(c),code); await q.waitForTimeout(500); await ov('Service'); await q.click('.tp-back'); if(await q.locator('.tpage').count()) bad('Unterseite nicht sofort zu'); await q.waitForTimeout(500); if(await q.locator('.tp-ghost').count()) bad('Unterseite bleibt liegen');
  await c.close(); }
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
