const {chromium,webkit,devices}=require('playwright'); const BASE='http://localhost:8765'; const cfg=Buffer.from(JSON.stringify({u:BASE,k:'sb_publishable_TESTKEY_1234567890abc'})).toString('base64url');
(async()=>{ let B; try{ B=await webkit.launch(); console.log('webkit'); }catch(e){ B=await chromium.launch(); console.log('chromium'); }
 for(const theme of ['light','dark']){ const c=await B.newContext({...devices['iPhone 13'],locale:'de-DE'}); await c.addInitScript(t=>{ try{ localStorage.setItem('fyfpass:theme',t); }catch(e){} },theme);
  const q=await c.newPage(); await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(1800);
  for(let i=0;i<6;i++){ await q.screenshot({path:`/tmp/p-${theme}-${i}.png`}); if(i<5){ await q.evaluate(()=>document.getElementById('inx').click()); await q.waitForTimeout(900); } }
  await q.evaluate(()=>{ localStorage.setItem('fyfpass:intro','1'); document.querySelector('.intro')&&document.querySelector('.intro').remove(); }); await q.goto(BASE+'/rad.html#news&cfg='+cfg); await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.reload(); await q.waitForTimeout(1800);
  await q.screenshot({path:`/tmp/p-${theme}-g1.png`}); await q.evaluate(()=>window.scrollTo(0,420)); await q.waitForTimeout(300); await q.screenshot({path:`/tmp/p-${theme}-g2.png`}); await c.close(); }
 const c=await B.newContext({viewport:{width:1440,height:900}}); await c.addInitScript(()=>{ localStorage.setItem('fyfpass:intro','1'); }); const q=await c.newPage(); await q.goto(BASE+'/rad.html#meine&cfg='+cfg); await q.waitForTimeout(1800); await q.screenshot({path:'/tmp/p-desk.png'});
 await B.close(); })();
