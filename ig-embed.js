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
  /* v.336: kein großer Knopf mehr in der Karte – Einbettung nur noch als Fallback zum Aufklappen unter „Extern öffnen“. */
  function holder(u){ return `<details class="igph nf-ig" data-ig="${esc(u)}"><summary>Post hier einblenden</summary><p class="muted small">Erst nach dem Tippen lädt Instagram (Meta) den Post. Dabei erfährt Instagram deine IP-Adresse und kann Daten erheben. Gilt auf diesem Gerät für alle Posts, jederzeit abschaltbar. <a href="datenschutz.html" target="_blank">Datenschutz</a></p><button class="btn ghost" type="button" data-igok>Instagram-Posts anzeigen</button></details>`; }
  let loading=null;
  function load(){ if(window.instgrm&&window.instgrm.Embeds) return Promise.resolve();
    if(loading) return loading;
    loading=new Promise((res,rej)=>{ const s=document.createElement('script'); s.async=true; s.src=SRC; s.onload=()=>res(); s.onerror=()=>{ loading=null; rej(new Error('ig')); }; document.head.appendChild(s); });
    return loading; }
  function process(){ return load().then(()=>{ try{ window.instgrm.Embeds.process(); }catch(e){} }).catch(()=>{}); }
  /* Nach dem Zeichnen einer Seite aufrufen: Knöpfe verdrahten, bei Zustimmung Einbettungen starten. */
  function mount(root){ root=root||document;
    root.querySelectorAll('[data-igok]').forEach(b=>b.onclick=()=>{ set(true);
      document.querySelectorAll('.igph[data-ig]').forEach(h=>{ const w=document.createElement('div'); w.innerHTML=quote(h.dataset.ig); const a=h.closest('.nf'), tl=a&&a.querySelector('.nf-t'); if(tl){ tl.replaceWith(w.firstElementChild); h.remove(); } else h.replaceWith(w.firstElementChild); });
      process(); });
    root.querySelectorAll('[data-igoff]').forEach(b=>b.onclick=()=>{ set(false); location.reload(); });
    if(ok()&&root.querySelector('blockquote.instagram-media')) process(); }
  /* Kleiner Schalter unter dem Feed, nur sichtbar wenn eingeschaltet. */
  function offLink(){ return ok()?'<p class="muted small" style="text-align:center;margin:10px 0 0">Instagram-Posts werden angezeigt. <button type="button" data-igoff style="background:none;border:0;padding:0;color:inherit;text-decoration:underline;font:inherit;cursor:pointer">Ausschalten</button></p>':''; }
  window.FYFIG={url,quote,holder,mount,offLink,ok};
})();
