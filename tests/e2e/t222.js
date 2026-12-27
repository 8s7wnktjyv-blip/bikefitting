// v.247 Marktplatz: Liste kommt ohne Bilder (schnell), Bilder werden danach in Gruppen nachgeladen.
// Prüft: erste Abfrage enthält kein img, Bild erscheint beim richtigen Artikel, Artikel ohne Bild bleibt ohne,
// Marke (Auftritt) steht als Chip.
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
const H=(o,t)=>({method:'POST',headers:{apikey:'k','Content-Type':'application/json',...(t?{Authorization:'Bearer '+t}:{})},body:JSON.stringify(o)});
const login=async email=>{ await fetch(BASE+'/auth/v1/otp',H({email,create_user:true})); const codes=await (await fetch(BASE+'/__codes')).json(); return (await fetch(BASE+'/auth/v1/verify',H({type:'email',email,token:codes[email]}))).json(); };
(async()=>{ const b=await chromium.launch(); const errs=[]; const log=(...a)=>console.log(...a); const bad=m=>{ errs.push(m); log('  FEHLT: '+m); };
 const A=await login('mkt'+Date.now()+'@test.de'); const t=await (await fetch(BASE+'/rest/v1/rpc/create_tenant',H({p_name:'Bildladen'},A.access_token))).json();
 const slug='bildladen'+Date.now()%100000;
 await fetch(BASE+'/rest/v1/rpc/save_profile',H({p_tenant:t,p:{published:true,slug,name:'Bildladen',zip:'91080',city:'Uttenreuth',services:['Inspektion']}},A.access_token));
 const img='data:image/jpeg;base64,'+Buffer.from('bild').toString('base64');
 const products=[{id:'pa1',cat:'Laufräder',name:'G50 Laufradsatz',price:790,pub:true,note:'Carbon',img,act:'m1',actName:'Cunuma bikeparts'},{id:'pa2',cat:'Zubehör',name:'Lenkerstopfen',price:8,pub:true,note:'3D-Druck'}];
 const st=await (await fetch(BASE+'/rest/v1/rpc/save_state',H({p_tenant:t,p_data:{products},p_expected:0},A.access_token))); log('Stand gespeichert:',st.status);
 const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
 const c=await b.newContext({...devices['iPhone 13'],locale:'de-DE'}); const q=await c.newPage(); q.on('pageerror',e=>errs.push(e.message));
 const reqs=[]; q.on('request',r=>{ if(r.url().includes('/rest/v1/public_products')) reqs.push(decodeURIComponent(r.url())); });
 await q.goto(BASE+'/finder.html#markt=1&cfg='+cfg); await q.waitForTimeout(2500);
 const list=reqs.find(u=>/order=name/.test(u)), batch=reqs.find(u=>/id=in\./.test(u));
 log('Abfragen:',reqs.length); if(!list||/img/.test(list.split('select=')[1].split('&')[0])) bad('Liste ohne Bilder'); if(!batch) bad('Bilder nachgeladen');
 const v=await q.evaluate(()=>[...document.querySelectorAll('.prod')].map(p=>({t:p.innerText.slice(0,80),img:!!p.querySelector('img'),wait:!!p.querySelector('[data-pimg]')})));
 log('Artikel:',JSON.stringify(v)); const g=v.find(x=>/G50/.test(x.t)), s=v.find(x=>/Lenkerstopfen/.test(x.t));
 if(!g||!g.img) bad('Bild beim Laufradsatz'); if(!s||s.img) bad('kein Bild beim Artikel ohne Bild'); if(v.some(x=>x.wait)) bad('keine offenen Platzhalter'); if(!g||!/Cunuma bikeparts/.test(g.t)) bad('Marke als Chip');
 log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
