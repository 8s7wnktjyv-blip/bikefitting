// Paket 2: Werkstatt – „Rechnung aus Auftrag“ übernimmt Positionen, Teile-Warnung bei zu wenig Bestand
const {chromium,devices}=require('playwright'); const BASE=process.env.FYF_BASE||'http://localhost:8765';
(async()=>{ const b=await chromium.launch(); const errs=[]; const bad=m=>{ errs.push(m); console.log('  FEHLT: '+m); };
 const p=await (await b.newContext({...devices['iPhone 13'],locale:'de-DE'})).newPage(); p.on('pageerror',e=>errs.push(e.message));
 await p.goto(BASE+'/index.html'); await p.waitForFunction(()=>window.__fitframe&&window.__fitframe.S,null,{timeout:20000});
 const E=f=>p.evaluate(f);

 await E(()=>{ const F=window.__fitframe, S=F.S();
  S.shop={name:'Radhaus Test',addr:'Hauptstr. 1, 91054 Erlangen',phone:'09131 123456',email:'laden@example.com',owner:'Max Muster',taxNo:'216/123/45678',iban:'DE89370400440532013000'};
  S.customers=[{id:'cT',name:'Anna Test',email:'anna@example.com',phone:'0171 1234567',consent:true,body:{},est:[]}];
  S.bikes=[{id:'bT',customerId:'cT',brand:'Canyon',model:'Grail',type:'Gravel',size:'M',km:1200}];
  S.inventory=[{sku:'INS-1',name:'Inspektion E-Bike',cat:'Werkstatt',stock:1,min:2,price:89,loc:'Regal'}];
  S.invoices=[]; S.payments=[];
  S.workshop=[{id:'WO-T233',customerId:'cT',bikeId:'bT',title:'Jahresinspektion',status:'In Arbeit',created:'2026-12-01',due:'2026-12-05',mechanic:'Felix',positions:[{t:'Inspektion E-Bike',kind:'Arbeit',qty:1,price:89},{t:'Bremsbeläge',kind:'Teil',qty:1,price:24.9}],log:[],approval:{time:'2026-12-01 10:00',by:'Anna Test'}}];
  F.save(); F.go('werkstatt'); F.ACT.openWO({dataset:{id:'WO-T233'}}); });
 await p.waitForTimeout(350);
 let t=await E(()=>document.getElementById('drawerBody').innerText.replace(/\s+/g,' '));
 console.log('1 Auftrag:',/Rechnung aus Auftrag erstellen/.test(t));
 if(!/Rechnung aus Auftrag erstellen/.test(t)) bad('Knopf „Rechnung aus Auftrag erstellen“ fehlt');

 await E(()=>window.__fitframe.ACT.woInvoice({dataset:{id:'WO-T233'}}));
 await p.waitForTimeout(350);
 // Titel steht im Drawer-Kopf (.drawer-h), Positionen in sichtbaren Eingabefeldern (value, nicht innerText)
 const kopf=await E(()=>{ const h=document.querySelector('.drawer-h'); return h?h.innerText.replace(/\s+/g,' '):''; });
 const felder=await E(()=>[...document.querySelectorAll('#drawerBody input')].map(i=>{ const r=i.getBoundingClientRect(); return {val:i.value,sichtbar:r.width>0&&r.height>0&&getComputedStyle(i).visibility!=='hidden'}; }));
 const pos=felder.find(f=>f.val==='Inspektion E-Bike');
 console.log('2 Formular:',/Rechnung zu WO-T233/.test(kopf),'· Position übernommen:',!!pos,'· sichtbar:',!!(pos&&pos.sichtbar));
 if(!/Rechnung zu WO-T233/.test(kopf)) bad('Titel „Rechnung zu WO-T233“ fehlt im Drawer-Kopf');
 if(!pos) bad('Position aus dem Auftrag fehlt im Rechnungsformular');
 else if(!pos.sichtbar) bad('Position im Rechnungsformular ist für Nutzer unsichtbar');

 await E(()=>{ const f=document.querySelector('#drawerBody form[data-form="invCreate"]'); f.querySelector('#iv_name').value='Anna Test'; f.querySelector('#iv_street').value='Weg 2'; f.querySelector('#iv_zip').value='91054'; f.querySelector('#iv_city').value='Erlangen'; f.querySelector('#iv_email').value='anna@example.com'; f.requestSubmit(); });
 await p.waitForTimeout(450);
 const inv=await E(()=>{ const S=window.__fitframe.S(); const i=(S.invoices||[])[0]; return i?{no:i.no,items:i.items.map(x=>x.name),note:i.note,total:Math.round((i.items||[]).reduce((a,x)=>a+x.qty*x.price,0)*100)/100}:null; });
 console.log('3 Rechnung:',JSON.stringify(inv));
 if(!inv) bad('Keine Rechnung aus dem Auftrag erstellt');
 else { if(inv.items.indexOf('Inspektion E-Bike')<0) bad('Position fehlt in der Rechnung'); if(!/WO-T233/.test(inv.note||'')) bad('Auftrag steht nicht in der Rechnung'); if(inv.total!==113.9) bad('Summe 113,90 erwartet ('+inv.total+')'); }

 // Teile-Warnung: Bestand reicht nicht
 await E(()=>{ const F=window.__fitframe; F.ACT.openWO({dataset:{id:'WO-T233'}}); });
 await p.waitForTimeout(250);
 await E(()=>{ const f=document.querySelector('#drawerBody form[data-form="woPos"]'); f.querySelector('#p_t').value='Inspektion E-Bike'; f.querySelector('#p_k').value='Teil'; f.querySelector('#p_q').value='3'; f.querySelector('#p_p').value='89'; f.requestSubmit(); });
 await p.waitForTimeout(350);
 t=await E(()=>document.body.innerText.replace(/\s+/g,' '));
 console.log('4 Warnung Bestand:',/nur 0 im Lager|nur 1 im Lager|bitte beim Lieferanten bestellen/.test(t));
 if(!/bitte beim Lieferanten bestellen/.test(t)) bad('Warnung bei zu wenig Bestand fehlt');
 const ov=await E(()=>document.documentElement.scrollWidth>innerWidth+1); if(ov) bad('Querscroll');
 console.log('Fehler:',errs.length?errs:'keine'); await b.close(); process.exit(errs.length?1:0); })();
