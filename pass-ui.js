/* v.336 Gemeinsame Bausteine für rad.html (Pass) und finder.html (Werkstätten, Marktplatz, News):
   1. FYFCARD – Beitragskarte im Newsfeed (Kopf, Bild/Video, Text mit „mehr“, Herz/Kommentar/Teilen)
   2. Formulare – Fehlermeldung direkt unter dem Feld statt Browser-Blase oder alert() */
(function(){
  const esc=s=>String(s==null?'':s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const safeUrl=(v,allowHttp)=>{ const s=String(v??'').trim(); if(!s||/[\s\u0000-\u001f\u007f]/.test(s)) return ''; try{ const u=new URL(s); if(u.protocol!=='https:'&&!(allowHttp&&u.protocol==='http:')) return ''; if(u.username||u.password||!u.hostname) return ''; return u.href; }catch(e){ return ''; } };
const safeImgSrc=v=>{ const s=String(v??'').trim(); if(!s||s.length>3000000) return ''; if(/^data:image\/(jpeg|png|webp|gif);base64,[A-Za-z0-9+/]+={0,2}$/.test(s)) return s; if(/^blob:https?:\/\/[^/\s"']+\/[0-9a-f-]{36}$/i.test(s)) return s; if(/^https:\/\//i.test(s)) return safeUrl(s); if(/^[A-Za-z0-9_./-]+$/.test(s)&&!s.startsWith('//')&&!s.includes('..')) return s; return ''; };
const safeVideoSrc=v=>{ const s=String(v??'').trim(); if(!s||s.length>8000000) return ''; if(/^data:video\/(mp4|webm);base64,[A-Za-z0-9+/]+={0,2}$/.test(s)) return s; if(/^blob:https?:\/\/[^/\s"']+\/[0-9a-f-]{36}$/i.test(s)) return s; if(/^https:\/\//i.test(s)) return safeUrl(s); return ''; };

  const svg=(d,x)=>`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"${x||''}>${d}</svg>`;
  const I={heart:'<path d="M12 20.5S3.5 15.4 3.5 9.3A4.8 4.8 0 0 1 12 6.4a4.8 4.8 0 0 1 8.5 2.9c0 6.1-8.5 11.2-8.5 11.2z"/>',
    talk:'<path d="M20.5 11.5a8.2 8.2 0 0 1-12 7.3L3.5 20.5l1.7-5A8.2 8.2 0 1 1 20.5 11.5z"/>',
    send:'<path d="M21 3 10.5 13.5M21 3l-6.7 18-3.8-7.5L3 9.7z"/>',
    ext:'<path d="M14 4h6v6M20 4l-9 9M18 14v4a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h4"/>'};
  const eur=v=>Number(v||0).toLocaleString('de-DE',{style:'currency',currency:'EUR'});
  const day=v=>{ const d=new Date(String(v||'')); return isNaN(d)?'':d.toLocaleDateString('de-DE',{day:'2-digit',month:'2-digit',year:'numeric'}); };
  /* Zeitstempel: gerade eben, vor 5 Min., vor 3 Std., vor 2 Tagen, sonst Datum */
  function ago(v){ const t=new Date(String(v||'')).getTime(); if(!t) return ''; const m=Math.floor((Date.now()-t)/6e4); if(m<0) return day(v); if(m<2) return 'gerade eben'; if(m<60) return 'vor '+m+' Min.'; const h=Math.floor(m/60); if(h<24) return 'vor '+h+' Std.'; const d=Math.floor(h/24); return d===1?'gestern':d<7?'vor '+d+' Tagen':day(v); }
  const src=s=>({instagram:'Auf Instagram ansehen',youtube:'Auf YouTube ansehen',tiktok:'Auf TikTok ansehen',facebook:'Auf Facebook ansehen'}[s]||'Zur Website');
  const media=v=>{ const s=String(v||''); return safeImgSrc(s)||safeVideoSrc(s)||''; };
  const initials=n=>{ const w=String(n||'?').replace(/^@/,'').trim().split(/\s+/); return ((w[0]||'?')[0]+(w.length>1?w[w.length-1][0]:'')).toUpperCase(); };
  const hue=n=>{ let h=0; for(const c of String(n||'')) h=(h*31+c.charCodeAt(0))>>>0; return h%6; };
  /* In der App erstellte Beiträge ohne eigenen Link tragen die News-Adresse (die Datenbank verlangt einen Link) – die wird nicht angezeigt. */
  const APPLINK='https://8s7wnktjyv-blip.github.io/bikefitting/rad.html#news';
  const extLink=l=>{ const u=safeUrl(l); return u&&!/\/rad\.html#news$/.test(u)?u:''; };
  const likes=()=>{ try{ return JSON.parse(localStorage.getItem('fyfpass:newslike')||'{}')||{}; }catch(e){ return {}; } };
  function html(p){ const name=p.creator||p.publisher||'Bikey', im=media(p.img), ad=!!p.ad, offer=p.kind==='angebot', link=extLink(p.link), id=String(p.id||'');
    const who=p.handle?'@'+String(p.handle).replace(/^@/,''):''; let body=String(p.body||'').trim(), place=p.city||'';
    const pm=/(?:^|\n)📍 ?([^\n]{2,60})$/.exec(body); if(pm){ place=pm[1].trim(); body=body.slice(0,pm.index).trim(); }
    const auto=/^(Foto|Beitrag|Instagram-Post) von /.test(p.title||''), t0=String(p.title||'').replace(/…$/,''); const dup=t0&&body.startsWith(t0);
    const igu=window.FYFIG&&link?window.FYFIG.url(link):'', embed=igu&&!im&&window.FYFIG.ok()?window.FYFIG.quote(igu):'';
    const tile=!im&&!embed; const title=dup||(auto&&(body||im))?'':String(p.title||''); const liked=!!likes()[id];
    const m=embed?embed:im?(/^data:video\/|\.(mp4|webm|mov)(\?|$)/i.test(im)?`<div class="nf-m"><video src="${esc(safeVideoSrc(im))}" playsinline muted loop controls preload="metadata"></video></div>`:`<div class="nf-m"><img src="${esc(safeImgSrc(im))}" alt="Bild zum Beitrag von ${esc(name)}" loading="lazy" decoding="async"></div>`)
      :`<div class="nf-m nf-t" data-hue="${hue(name)}"><span>${esc((title||body||p.title||'').slice(0,160))}</span></div>`;
    const cap=tile?(title?body:(body.length>160?body:'')):[title?`§${title}§`:'',body].filter(Boolean).join('\n');
    const capH=esc(cap).replace(/^§([\s\S]*?)§\n?/,'<b>$1</b> ');
    const st=p._st==='sending'?'<span class="chip">wird gepostet …</span>':p._st==='offen'?'<span class="chip">wird geprüft</span>':'';
    return `<article class="card nf${p._st==='sending'?' nf-busy':''}" data-nid="${esc(id)}">
     <header class="nf-h"><span class="nf-av" data-hue="${hue(name)}" aria-hidden="true">${esc(initials(name))}</span><div class="nf-who"><b>${esc(name)}${p.byShop&&p.verified?`<svg class="nf-ok" viewBox="0 0 24 24" role="img" aria-label="Geprüfter Laden"><path fill="currentColor" d="M12 1.8l2.7 2.2 3.5-.3.9 3.4 3 1.8-1.3 3.2 1.3 3.2-3 1.8-.9 3.4-3.5-.3L12 22.4l-2.7-2.2-3.5.3-.9-3.4-3-1.8 1.3-3.2-1.3-3.2 3-1.8.9-3.4 3.5.3z"/><path d="M8 12.2l2.7 2.7L16 9.5" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>`:''}</b><span>${[who,place,ago(p.created_at)].filter(Boolean).map(esc).join(' · ')}</span></div><div class="nf-tags">${ad?'<span class="nf-ad">Anzeige</span>':''}${offer?'<span class="chip ok">Angebot</span>':''}${p.kind==='neu'?'<span class="chip">Kurznews</span>':''}${st}</div></header>
     ${m}
     <div class="nf-act"><button class="nf-b${liked?' on':''}" type="button" data-nf="like" aria-label="Gefällt mir (nur auf diesem Gerät)" aria-pressed="${liked}">${svg(I.heart)}</button><button class="nf-b" type="button" data-nf="talk" aria-label="Kommentieren (im Original-Beitrag)">${svg(I.talk)}</button><button class="nf-b" type="button" data-nf="send" aria-label="Teilen">${svg(I.send)}</button>${link?`<a class="nf-x" href="${esc(safeUrl(link))}" target="_blank" rel="noopener nofollow" aria-label="Extern öffnen: ${esc(src(p.source))}">${esc(src(p.source))} ${svg(I.ext)}</a>`:''}</div>
     ${offer&&p.price!=null?`<p class="nf-pr"><b>${eur(p.price)}</b>${p.until?` <span class="muted small">bis ${esc(day(p.until))}</span>`:''}</p>`:''}
     ${capH?`<div class="nf-cap">${capH}</div><button class="nf-more" type="button" hidden aria-expanded="false">mehr</button>`:''}
     ${igu&&!im&&!embed?window.FYFIG.holder(igu):''}
     ${offer||ad||p.until?`<p class="nf-ft">${[offer?'Angebot des Ladens, ohne Gewähr':'',ad?'bezahlte Anzeige, vom Absender gekennzeichnet':'',p.until&&!offer?'bis '+day(p.until):''].filter(Boolean).map(esc).join(' · ')}</p>`:''}</article>`; }
  function say(t){ if(typeof window.toast==='function') return window.toast(t); let e=document.getElementById('fyToast'); if(!e){ e=document.createElement('div'); e.id='fyToast'; e.className='nf-toast'; document.body.appendChild(e); } e.setAttribute('role','status'); e.textContent=t; e.style.opacity='1'; clearTimeout(e._t); e._t=setTimeout(()=>e.style.opacity='0',2200); }
  function like(a,only){ const b=a.querySelector('[data-nf="like"]'), id=a.dataset.nid, L=likes(); if(L[id]&&only) return; if(L[id]) delete L[id]; else { L[id]=1; b.classList.remove('pop'); void b.offsetWidth; b.classList.add('pop'); } try{ localStorage.setItem('fyfpass:newslike',JSON.stringify(L)); }catch(e){} b.classList.toggle('on',!!L[id]); b.setAttribute('aria-pressed',String(!!L[id])); }
  async function share(a){ const x=a.querySelector('.nf-x'), n=(a.querySelector('.nf-who b')||{}).textContent||'Bikey', u=x?x.href:location.origin+location.pathname.replace(/[^/]*$/,'')+'rad.html#news';
    if(navigator.share){ try{ await navigator.share({title:'Beitrag von '+n,url:u}); }catch(e){} return; } try{ await navigator.clipboard.writeText(u); say('Link kopiert'); }catch(e){ say('Teilen geht hier nicht'); } }
  /* „mehr“ nur zeigen, wenn der Text wirklich länger als 3 Zeilen ist */
  function mount(root){ (root||document).querySelectorAll('.nf-cap').forEach(c=>{ const b=c.nextElementSibling; if(b&&b.classList.contains('nf-more')&&!c.classList.contains('open')) b.hidden=c.scrollHeight<=c.clientHeight+2; }); if(window.FYFIG) window.FYFIG.mount(root); }
  document.addEventListener('click',e=>{ const mo=e.target.closest('.nf-more'); if(mo){ const o=mo.previousElementSibling.classList.toggle('open'); mo.textContent=o?'weniger':'mehr'; mo.setAttribute('aria-expanded',String(o)); return; }
    const b=e.target.closest('[data-nf]'); if(!b) return; const a=b.closest('.nf'); if(b.dataset.nf==='like') like(a); if(b.dataset.nf==='send') share(a);
    if(b.dataset.nf==='talk'){ b.classList.remove('pop'); void b.offsetWidth; b.classList.add('pop','hit'); setTimeout(()=>b.classList.remove('hit'),900); const x=a.querySelector('.nf-x'); if(x){ window.open(x.href,'_blank','noopener'); } else say('Kommentare kommen bald'); } });
  document.addEventListener('dblclick',e=>{ const m=e.target.closest('.nf .nf-m'); if(m&&!e.target.closest('video')) { like(m.closest('.nf'),true); const h=document.createElement('i'); h.className='nf-big'; h.setAttribute('aria-hidden','true'); h.innerHTML=svg(I.heart); m.appendChild(h); setTimeout(()=>h.remove(),800); } });
  /* echtes Seitenverhältnis, begrenzt wie bei Instagram: hochkant 4:5 bis quer 1,91:1 */
  const fit=e=>{ const t=e.target; if(!t.closest) return; const m=t.closest('.nf-m'); if(!m) return; const w=t.naturalWidth||t.videoWidth, h=t.naturalHeight||t.videoHeight; if(w>1&&h>1) m.style.aspectRatio=String(Math.max(.8,Math.min(1.91,w/h))); };
  document.addEventListener('load',fit,true); document.addEventListener('loadedmetadata',fit,true);
  const skeleton=n=>Array.from({length:n||2},()=>'<div class="card nf nf-sk" aria-hidden="true"><div class="nf-h"><i class="sk nf-av"></i><div class="nf-who"><i class="sk" style="width:45%"></i><i class="sk" style="width:28%"></i></div></div><div class="sk nf-m"></div><i class="sk" style="width:70%"></i></div>').join('');
  window.FYFCARD={html,mount,skeleton,ago,APPLINK};

  /* ---------- Formulare: Fehler unter dem Feld ---------- */
  function fieldError(f,msg){ if(!f) return; const host=(f.type==='checkbox'||f.type==='radio')?(f.closest('label')||f):(f.closest('.nfs-igf')||f); const id=(f.id||f.name||'f')+'-fe'; let p=document.getElementById(id);
    if(!msg){ if(p) p.remove(); f.removeAttribute('aria-invalid'); const keep=(f.getAttribute('aria-describedby')||'').split(/\s+/).filter(x=>x&&x!==id); if(keep.length) f.setAttribute('aria-describedby',keep.join(' ')); else f.removeAttribute('aria-describedby'); return; }
    if(!p){ p=document.createElement('p'); p.id=id; p.className='fe'; p.setAttribute('role','alert'); host.insertAdjacentElement('afterend',p); }
    p.textContent=msg; f.setAttribute('aria-invalid','true'); const cur=(f.getAttribute('aria-describedby')||'').split(/\s+/).filter(Boolean); if(!cur.includes(id)) cur.push(id); f.setAttribute('aria-describedby',cur.join(' ')); }
  const why=f=>{ const v=f.validity; return v.valueMissing?(f.type==='checkbox'?'Bitte bestätigen.':'Bitte ausfüllen.'):v.tooShort?`Bitte mindestens ${f.minLength} Zeichen eingeben.`:v.rangeUnderflow?`Mindestens ${f.min}.`:v.rangeOverflow?`Höchstens ${f.max}.`:v.typeMismatch?(f.type==='email'?'Bitte eine gültige E-Mail-Adresse eingeben.':'Bitte eine gültige Adresse eingeben (https://…).'):'Bitte die Eingabe prüfen.'; };
  let first=0; document.addEventListener('invalid',e=>{ const f=e.target; if(!f.form||!f.validity) return; e.preventDefault(); let d=f.closest('details:not([open])'); while(d){ d.open=true; d=d.parentElement&&d.parentElement.closest('details:not([open])'); } fieldError(f,why(f)); if(Date.now()-first>300){ first=Date.now(); f.focus({preventScroll:true}); f.scrollIntoView({block:'center'}); } },true);
  const clear=e=>{ if(e.target&&e.target.getAttribute&&e.target.getAttribute('aria-invalid')==='true') fieldError(e.target,''); };
  document.addEventListener('input',clear,true); document.addEventListener('change',clear,true);
  window.fieldError=fieldError;
})();
