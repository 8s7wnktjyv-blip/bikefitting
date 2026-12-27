// v.265: Heute-Seite wie die Vorlage – gefüllte Fitting-Karte, „Dein Tag", „Zu erledigen".
// Kalender: Monat als Standard, heute rot, gewählter Tag gefüllt, Tagesliste darunter.
const {chromium}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const p=await (await b.newContext({viewport:{width:390,height:844},locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForTimeout(1600);
 const heute=await p.evaluate(()=>{ const F=window.__fitframe.T118, u=F.ui(); u.route='dashboard'; F.render(); const v=document.querySelector('#view'); return {t:v.innerText.replace(/\s+/g,' '),live:!!v.querySelector('.dn-live'),tl:!!v.querySelector('.dn-tl'),now:!!v.querySelector('.dn-tl .now'),todo:!!v.querySelector('.dn-grp'),alt:/Braucht deine Aufmerksamkeit/.test(v.innerText)}; });
 log('1 Heute:',JSON.stringify({live:heute.live,tl:heute.tl,now:heute.now,todo:heute.todo,alt:heute.alt}));
 if(!/Heute/.test(heute.t)) bad('Heute-Seite fehlt');
 if(!heute.live) bad('Gefüllte Karte „Fitting läuft" fehlt');
 if(!heute.tl||!heute.now) bad('Zeitleiste „Dein Tag" mit rotem Jetzt-Strich fehlt');
 if(heute.alt) bad('Alte Überschrift „Braucht deine Aufmerksamkeit" steht noch auf der Seite');
 const kal=await p.evaluate(()=>{ const F=window.__fitframe.T118, u=F.ui(); u.route='termine'; F.render(); const v=document.querySelector('#view'); return {cal:!!v.querySelector('.dn-cal'),today:!!v.querySelector('.dn-cal .today'),days:v.querySelectorAll('.dn-cal .d').length,list:!!v.querySelector('.dn-grp'),seg:/Monat/.test(v.innerText)&&/Woche/.test(v.innerText),over:document.documentElement.scrollWidth>innerWidth+1}; });
 log('2 Kalender:',JSON.stringify({cal:kal.cal,today:kal.today,days:kal.days,list:kal.list,seg:kal.seg}));
 if(!kal.cal||!kal.today) bad('Monatsraster fehlt oder heute ist nicht rot');
 if(kal.days<28) bad('Monat zeigt nicht alle Tage ('+kal.days+')');
 if(!kal.list) bad('Tagesliste unter dem Monat fehlt');
 if(!kal.seg) bad('Umschalter Monat/Woche fehlt');
 if(kal.over) bad('Querscrollen auf dem iPhone');
 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
