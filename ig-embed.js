/* v.327 Instagram-Posts in den News mit Bild und Text (offizielle Einbettung von Instagram).
   Plan: docs/NEWSFEED-PLAN.md, Abschnitt „v.327“.
   - Gespeichert wird weiter nur der Link. Bild, Text und Profil kommen direkt von Instagram.
   - Datenschutz (2-Klick-Lösung): Vor der Zustimmung wird NICHTS von Instagram geladen – kein Skript,
     kein Bild. Erst nach „Instagram-Posts anzeigen“ lädt https://www.instagram.com/embed.js.
     Die Zustimmung gilt auf diesem Gerät für alle Posts und lässt sich jederzeit abschalten.
   - Nur öffentliche Posts lassen sich einbetten. Geht es nicht, bleibt der Knopf „Auf Instagram ansehen“.
   Genutzt von rad.html (Pass) und finder.html (öffentliche News). */
(function(){
  const KEY='fyf:igembed';
  const SRC='https://www.instagram.com/embed.js';
  const RX=/^https:\/\/(?:www\.)?instagram\.com\/(?:[A-Za-z0-9_.]{1,30}\/)?(p|reel|reels|tv)\/([A-Za-z0-9_-]{5,40})\/?(?:[?#].*)?$/;
  const esc=s=>String(s==null?'':s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  const ok=()=>{ try{ return localStorage.getItem(KEY)==='1'; }catch(e){ return false; } };
  const set=v=>{ try{ if(v) localStorage.setItem(KEY,'1'); else localStorage.removeItem(KEY); }catch(e){} };
  /* Link → feste Post-Adresse (oder '' wenn kein einbettbarer Post, z. B. Profil-Link). */
  function url(link){ const m=RX.exec(String(link||'').trim()); if(!m) return '';
    const t=(m[1]==='reel'||m[1]==='reels')?'reel':'p'; return 'https://www.instagram.com/'+t+'/'+m[2]+'/'; }
  function quote(u){ return `<blockquote class="instagram-media" data-instgrm-captioned data-instgrm-permalink="${esc(u)}?utm_source=ig_embed" data-instgrm-version="14" style="background:#fff;border:0;border-radius:18px;box-shadow:none;margin:0 0 10px;max-width:540px;min-width:240px;width:100%;padding:0;overflow:hidden"><a href="${esc(u)}" target="_blank" rel="noopener nofollow" style="display:block;padding:18px;color:#262626;font:15px system-ui,sans-serif;text-decoration:none">Instagram-Post lädt … · Auf Instagram ansehen ›</a></blockquote>`; }
  function holder(u,img){ return `<div class="igph" data-ig="${esc(u)}" style="border-radius:18px;overflow:hidden;margin:0 0 10px;border:1px solid color-mix(in srgb,currentColor 14%,transparent);background:color-mix(in srgb,currentColor 5%,transparent)">
     ${img?`<img src="${esc(img)}" alt="" loading="lazy" decoding="async" style="width:100%;max-height:240px;object-fit:cover;display:block">`:''}
     <div style="padding:14px 16px">
      <div style="display:flex;align-items:center;gap:10px;margin:0 0 8px"><svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="1.8" aria-hidden="true"><rect x="3" y="3" width="18" height="18" rx="5"/><circle cx="12" cy="12" r="4"/><circle cx="17.5" cy="6.5" r="1" fill="currentColor"/></svg><b style="font-size:15px">Instagram-Post mit Bild und Text</b></div>
      <button class="btn" type="button" data-igok style="padding:10px 16px;font-size:15px">Instagram-Posts anzeigen</button>
      <p class="muted small" style="margin:8px 0 0">Erst nach dem Tippen lädt Instagram (Meta) den Post. Dabei erfährt Instagram deine IP-Adresse und kann Daten erheben. Gilt auf diesem Gerät für alle Posts, jederzeit abschaltbar. <a href="datenschutz.html" target="_blank">Datenschutz</a></p>
     </div></div>`; }
  /* Karte: Einbettung (mit Zustimmung) oder Platzhalter (ohne). img = eigenes Vorschaubild des Absenders. */
  function box(link,img){ const u=url(link); if(!u) return ''; return ok()?quote(u):holder(u,img); }
  let loading=null;
  function load(){ if(window.instgrm&&window.instgrm.Embeds) return Promise.resolve();
    if(loading) return loading;
    loading=new Promise((res,rej)=>{ const s=document.createElement('script'); s.async=true; s.src=SRC; s.onload=()=>res(); s.onerror=()=>{ loading=null; rej(new Error('ig')); }; document.head.appendChild(s); });
    return loading; }
  function process(){ return load().then(()=>{ try{ window.instgrm.Embeds.process(); }catch(e){} }).catch(()=>{}); }
  /* Nach dem Zeichnen einer Seite aufrufen: Knöpfe verdrahten, bei Zustimmung Einbettungen starten. */
  function mount(root){ root=root||document;
    root.querySelectorAll('[data-igok]').forEach(b=>b.onclick=()=>{ set(true);
      document.querySelectorAll('.igph[data-ig]').forEach(h=>{ const w=document.createElement('div'); w.innerHTML=quote(h.dataset.ig); h.replaceWith(w.firstElementChild); });
      process(); });
    root.querySelectorAll('[data-igoff]').forEach(b=>b.onclick=()=>{ set(false); location.reload(); });
    if(ok()&&root.querySelector('blockquote.instagram-media')) process(); }
  /* Kleiner Schalter unter dem Feed, nur sichtbar wenn eingeschaltet. */
  function offLink(){ return ok()?'<p class="muted small" style="text-align:center;margin:10px 0 0">Instagram-Posts werden angezeigt. <button type="button" data-igoff style="background:none;border:0;padding:0;color:inherit;text-decoration:underline;font:inherit;cursor:pointer">Ausschalten</button></p>':''; }
  window.FYFIG={url,box,mount,offLink,ok};
})();
