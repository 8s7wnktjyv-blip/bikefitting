-- Bikey – Stand 40 (12.12.2026): Serverseitige Sicherheit härten.
-- Mehrfach ausführen schadet nicht. Es werden keine Daten gelöscht.
-- Ziele: direkte Tabellenrechte schließen, Rollenfilter nicht über REST umgehen,
-- anonyme Creator-Beiträge nicht automatisch freigeben, Rahmennummern-Raten bremsen.

-- 1) Direkte Tabellen-/Spiegelzugriffe schließen.
-- Die App nutzt diese Tabellen nicht direkt per REST; RPCs und Trigger laufen
-- als security definer / Owner weiter. Explizite Revokes machen den Zustand
-- unabhängig von Supabase-Default-Privileges.
do $$
declare t text;
begin
  foreach t in array array[
    'fyf_customers','fyf_bikes','fyf_sessions','fyf_invoices','fyf_products',
    'portal_links','wo_status_links','market_posts',
    'customers','customer_contacts','followups','bikes','work_orders','work_order_items',
    'work_order_checks','labor_items','check_templates','invoices','payments','items',
    'stock_moves','purchase_orders','serials','reservations','locations','subscriptions',
    'customer_accounts','bike_access_log','role_permissions','stock_levels',
    'tenants','tenant_state_history','audit_log','platform_admins','pair_codes','pair_attempts',
    'bike_passes','bike_pass_entries','bike_pass_moved','bike_pass_seen','battery_flags',
    'wear_stats','invoice_archive','app_errors','recalls','usage_daily','cal_feeds',
    'shop_reviews','station_inbox','tenant_closed_backup','pass_buyer_links',
    'fyf_theft_reports','fyf_pass_consent','fyf_shop_suggestions','police_units','police_log',
    'public_routes','route_reports','platform_settings','pass_vault','shop_claims',
    'wish_ideas','wish_votes'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('revoke all on public.%I from anon, authenticated', t);
    end if;
  end loop;
end $$;

-- Defense-in-Depth: alte Select-Policies entfernen, damit ein späteres
-- versehentliches Re-Grant nicht wieder Token/Payloads öffnet.
do $$
begin
  if to_regclass('public.fyf_customers') is not null then drop policy if exists r on fyf_customers; end if;
  if to_regclass('public.fyf_bikes') is not null then drop policy if exists r on fyf_bikes; end if;
  if to_regclass('public.fyf_sessions') is not null then drop policy if exists r on fyf_sessions; end if;
  if to_regclass('public.fyf_invoices') is not null then drop policy if exists r on fyf_invoices; end if;
  if to_regclass('public.fyf_products') is not null then drop policy if exists r on fyf_products; end if;
  if to_regclass('public.portal_links') is not null then drop policy if exists portal_read on portal_links; end if;
  if to_regclass('public.wo_status_links') is not null then drop policy if exists wo_status_read on wo_status_links; end if;
  if to_regclass('public.market_posts') is not null then drop policy if exists post_read on market_posts; end if;
end $$;

-- Anfragen und Kostenvoranschläge liest die App direkt; Buchhaltung bleibt außen vor.
do $$
begin
  if to_regclass('public.inquiries') is not null then
    drop policy if exists inq_read on inquiries;
    create policy inq_read on inquiries for select
      using (has_role(tenant_id, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']));
  end if;
  if to_regclass('public.kva_links') is not null then
    drop policy if exists kva_read on kva_links;
    create policy kva_read on kva_links for select
      using (has_role(tenant_id, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']));
  end if;
end $$;

-- 2) Rechnungsarchiv nur für Rollen mit Rechnungseinsicht.
create or replace function invoice_archive_verify(p_tenant uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r record; prev text := null; n int := 0; bad text := null; first_no text; last_no text;
begin
  if not has_role(p_tenant, array['admin','fitter','filialleitung','verkauf','buchhaltung']) then raise exception 'FYF_DENIED'; end if;
  for r in select * from invoice_archive where tenant_id = p_tenant order by id loop
    n := n + 1; if first_no is null then first_no := r.inv_no; end if; last_no := r.inv_no;
    if coalesce(r.prev_hash, '') <> coalesce(prev, '') or r.hash <> encode(sha256(convert_to(coalesce(prev, '') || '|' || r.inv_id || '|' || r.inv_no || '|' || r.kind || '|' || r.payload::text, 'UTF8')), 'hex') then
      bad := r.inv_no; exit; end if;
    prev := r.hash;
  end loop;
  return jsonb_build_object('count', n, 'ok', bad is null, 'first', first_no, 'last', last_no, 'bad', bad);
end $$;
revoke all on function invoice_archive_verify(uuid) from public, anon;
grant execute on function invoice_archive_verify(uuid) to authenticated;

create or replace function invoice_archive_export(p_tenant uuid, p_from date, p_to date) returns jsonb
language sql security definer set search_path = public stable as $$
  select case when has_role(p_tenant, array['admin','fitter','filialleitung','verkauf','buchhaltung'])
    then coalesce(jsonb_agg(jsonb_build_object('no', inv_no, 'kind', kind, 'created_at', created_at, 'hash', hash, 'prev_hash', prev_hash, 'payload', payload) order by id), '[]'::jsonb)
    else null end
    from invoice_archive where tenant_id = p_tenant and created_at::date between coalesce(p_from, '2000-01-01') and coalesce(p_to, '2999-12-31');
$$;
revoke all on function invoice_archive_export(uuid, date, date) from public, anon;
grant execute on function invoice_archive_export(uuid, date, date) to authenticated;

-- 3) Kunden-/Werkstatt-Links und Kalender: Buchhaltung darf sie nicht erzeugen/lesen.
create or replace function portal_publish(p_tenant uuid, p_customer text, p_payload jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare tk text := replace(gen_random_uuid()::text, '-', '');
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 60000 then raise exception 'FYF_BAD_DATA'; end if;
  update portal_links set revoked = true where tenant_id = p_tenant and customer_id = p_customer and not revoked;
  insert into portal_links(token, tenant_id, customer_id, payload) values (tk, p_tenant, left(p_customer, 60), p_payload);
  perform fyf_audit(p_tenant, 'portal_publish', jsonb_build_object('customer', p_customer));
  return tk;
end $$;
revoke all on function portal_publish(uuid, text, jsonb) from public, anon;
grant execute on function portal_publish(uuid, text, jsonb) to authenticated;

create or replace function portal_revoke(p_tenant uuid, p_customer text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  update portal_links set revoked = true where tenant_id = p_tenant and customer_id = p_customer and not revoked;
  perform fyf_audit(p_tenant, 'portal_revoke', jsonb_build_object('customer', p_customer));
end $$;
revoke all on function portal_revoke(uuid, text) from public, anon;
grant execute on function portal_revoke(uuid, text) to authenticated;

create or replace function kva_publish(p_tenant uuid, p_wo text, p_payload jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare tk text := replace(gen_random_uuid()::text, '-', '');
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 20000 then raise exception 'FYF_BAD_DATA'; end if;
  delete from kva_links where tenant_id = p_tenant and wo_id = p_wo and decision is null;
  insert into kva_links(token, tenant_id, wo_id, payload) values (tk, p_tenant, left(p_wo, 60), p_payload);
  perform fyf_audit(p_tenant, 'kva_publish', jsonb_build_object('wo', p_wo));
  return tk;
end $$;
revoke all on function kva_publish(uuid, text, jsonb) from public, anon;
grant execute on function kva_publish(uuid, text, jsonb) to authenticated;

create or replace function wo_status_publish(p_tenant uuid, p_wo text, p_payload jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare tk text;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 20000 or length(coalesce(p_wo, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  insert into wo_status_links(token, tenant_id, wo_id, payload) values (replace(gen_random_uuid()::text, '-', ''), p_tenant, p_wo, p_payload)
    on conflict (tenant_id, wo_id) do update set payload = excluded.payload, updated_at = now()
    returning token into tk;
  return tk;
end $$;
revoke all on function wo_status_publish(uuid, text, jsonb) from public, anon;
grant execute on function wo_status_publish(uuid, text, jsonb) to authenticated;

create or replace function wo_status_revoke(p_tenant uuid, p_wo text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  delete from wo_status_links where tenant_id = p_tenant and wo_id = p_wo;
end $$;
revoke all on function wo_status_revoke(uuid, text) from public, anon;
grant execute on function wo_status_revoke(uuid, text) to authenticated;

create or replace function cal_feed_token(p_tenant uuid, p_action text default 'get', p_names boolean default null) returns text
language plpgsql security definer set search_path = public as $$
declare t text;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if p_action in ('renew','off') or p_names is not null then
    if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  end if;
  if p_action = 'off' then delete from cal_feeds where tenant_id = p_tenant; return ''; end if;
  if p_action = 'renew' then delete from cal_feeds where tenant_id = p_tenant; end if;
  select token into t from cal_feeds where tenant_id = p_tenant;
  if t is null then
    t := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
    insert into cal_feeds(tenant_id, token, names) values (p_tenant, t, coalesce(p_names, true));
  elsif p_names is not null then
    update cal_feeds set names = p_names where tenant_id = p_tenant;
  end if;
  return t;
end $$;
revoke all on function cal_feed_token(uuid, text, boolean) from public, anon;
grant execute on function cal_feed_token(uuid, text, boolean) to authenticated;

-- 4) Geschlossener Laden: öffentliche Links/Feed liefern nichts mehr.
create or replace function portal_get(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record;
begin
  if length(coalesce(p_token, '')) <> 32 then return null; end if;
  select p.* into k from portal_links p join tenants t on t.id = p.tenant_id
   where p.token = p_token and not p.revoked and p.expires_at > now() and t.closed_at is null;
  if k.token is null then return null; end if;
  if k.opened_at is null then update portal_links set opened_at = now() where token = p_token; end if;
  return k.payload;
end $$;
revoke all on function portal_get(text) from public;
grant execute on function portal_get(text) to anon, authenticated;

create or replace function wo_status_get(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record;
begin
  if length(coalesce(p_token, '')) <> 32 then return null; end if;
  select w.* into k from wo_status_links w join tenants t on t.id = w.tenant_id
   where w.token = p_token and w.updated_at > now() - interval '90 days' and t.closed_at is null;
  if k.token is null then return null; end if;
  if k.opened_at is null then update wo_status_links set opened_at = now() where token = p_token; end if;
  return k.payload || jsonb_build_object('updated_at', k.updated_at);
end $$;
revoke all on function wo_status_get(text) from public;
grant execute on function wo_status_get(text) to anon, authenticated;

create or replace function kva_get(p_token text) returns table(payload jsonb, decision text, decided_at timestamptz, expired boolean)
language sql stable security definer set search_path = public as $$
  select k.payload, k.decision, k.decided_at, k.expires_at < now()
    from kva_links k join tenants t on t.id = k.tenant_id
   where k.token = p_token and length(p_token) = 32 and t.closed_at is null $$;
revoke all on function kva_get(text) from public;
grant execute on function kva_get(text) to anon, authenticated;

-- 5) Storage: Buchhaltung keine Kundenmedien; nur Bilder/Videos im Bucket.
create or replace function public.fyf_media_member(p_folder text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from memberships m
                  where m.user_id = auth.uid() and m.tenant_id::text = p_folder
                    and m.role <> 'buchhaltung');
$$;
revoke all on function public.fyf_media_member(text) from public, anon;
grant execute on function public.fyf_media_member(text) to authenticated;

create or replace function public.fyf_media_can_delete(p_folder text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from memberships m
                  where m.user_id = auth.uid() and m.tenant_id::text = p_folder
                    and m.role in ('admin','fitter','filialleitung'));
$$;
revoke all on function public.fyf_media_can_delete(text) from public, anon;
grant execute on function public.fyf_media_can_delete(text) to authenticated;

do $$
begin
  if to_regclass('storage.buckets') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'storage' and table_name = 'buckets'
                    and column_name = 'allowed_mime_types') then
    update storage.buckets
       set public = false, file_size_limit = 52428800,
           allowed_mime_types = array['image/*','video/*']
     where id = 'media';
  end if;
end $$;

-- 6) Helper-ACL-Hygiene. Rollen-Helper bleiben für RLS ausführbar.
do $$
declare f text;
begin
  foreach f in array array[
    'has_role(uuid,text[])','has_perm(uuid,text)','is_member(uuid)',
    'is_platform_admin()','my_verified_tenant()'
  ] loop
    begin
      execute format('revoke all on function public.%s from public', f);
      execute format('grant execute on function public.%s to anon, authenticated', f);
    exception when undefined_function then null;
    end;
  end loop;
  foreach f in array array[
    'fyf_hidden_keys(text)','fyf_append_keys(text)','fyf_merge_hidden(jsonb,jsonb,text)',
    'fyf_roles()','fyf_d(text)','fyf_n(text)','fyf_int(text)','fyf_ics_txt(text)',
    'fyf_mirror()','fyf_slot_take()','invoices_lock()','fyf_invoice_archive_lock()'
  ] loop
    begin
      execute format('revoke all on function public.%s from public, anon, authenticated', f);
    exception when undefined_function then null;
    end;
  end loop;
end $$;

-- 7) Creator-Beiträge: keine Auto-Freigabe, globale Bremse, Bild/Link validieren.
create or replace function posts_auto_approve_creator() returns boolean
language sql immutable as $$ select false $$;
revoke all on function posts_auto_approve_creator() from public;
grant execute on function posts_auto_approve_creator() to anon, authenticated;

create or replace function market_posts_auto_ok() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- Nur Laden-Beiträge können automatisch erscheinen. Anonyme Creator-Beiträge
  -- bleiben immer zur Prüfung offen. checked_at bleibt leer: nichts wurde geprüft.
  if new.status = 'offen' and new.tenant_id is not null and posts_auto_approve() then
    new.status := 'freigegeben';
  end if;
  return new;
end $$;
revoke all on function market_posts_auto_ok() from public, anon, authenticated;
drop trigger if exists market_posts_auto_ok_t on market_posts;
create trigger market_posts_auto_ok_t before insert on market_posts
  for each row execute function market_posts_auto_ok();

create or replace function fyf_post_img_ok(p_img text) returns boolean
language sql immutable as $$
  select p_img is null or (
    length(p_img) <= 300000 and (
      p_img ~ '^data:image/(jpeg|png|webp|gif);base64,[A-Za-z0-9+/]+={0,2}$'
      or (p_img ~ '^https://[^[:space:]"''<>]+$' and p_img !~ '^https://[^/]*@')
    )
  );
$$;
revoke all on function fyf_post_img_ok(text) from public, anon, authenticated;

create or replace function fyf_post_link_ok(p_link text) returns boolean
language sql immutable as $$
  select p_link is not null and length(p_link) <= 300
     and p_link ~ '^https://[^[:space:]"''<>]+$'
     and p_link !~ '^https://[^/]*@';
$$;
revoke all on function fyf_post_link_ok(text) from public, anon, authenticated;

create or replace function creator_post_save(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare i uuid; ti text; b text; l text; im text; cr text; hd text; dvc text; src text;
begin
  dvc := nullif(trim(coalesce(p->>'device', '')), '');
  if dvc is null or length(dvc) < 8 or length(dvc) > 64 or dvc !~ '^[A-Za-z0-9_-]+$' then
    raise exception 'FYF_BAD_DEVICE'; end if;
  cr := nullif(trim(coalesce(p->>'creator', '')), '');
  if cr is null or length(cr) < 2 or length(cr) > 80 then raise exception 'FYF_BAD_DATA'; end if;
  ti := trim(coalesce(p->>'title', ''));
  if length(ti) < 3 or length(ti) > 120 then raise exception 'FYF_BAD_DATA'; end if;
  b := nullif(trim(coalesce(p->>'body', '')), '');
  if b is not null and length(b) > 1500 then raise exception 'FYF_TOO_LONG'; end if;
  im := nullif(p->>'img', '');
  if not fyf_post_img_ok(im) then raise exception 'FYF_BAD_DATA'; end if;
  hd := left(nullif(trim(coalesce(p->>'handle', '')), ''), 60);
  l := nullif(trim(coalesce(p->>'link', '')), '');
  if not fyf_post_link_ok(l) then raise exception 'FYF_BAD_LINK'; end if;
  src := case
    when l like 'https://instagram.com/%' or l like 'https://www.instagram.com/%' then 'instagram'
    when l like 'https://youtu.be/%' or l like 'https://www.youtube.com/%' or l like 'https://youtube.com/%' then 'youtube'
    when l like 'https://www.tiktok.com/%' or l like 'https://tiktok.com/%' then 'tiktok'
    when l like 'https://www.facebook.com/%' or l like 'https://facebook.com/%' or l like 'https://fb.com/%' then 'facebook'
    else 'website' end;
  if (select count(*) from market_posts m where m.device = dvc and m.created_at > now() - interval '1 day') >= 3
     or (select count(*) from market_posts m where m.tenant_id is null and m.created_at > now() - interval '1 hour') >= 60
     or (select count(*) from market_posts m where m.tenant_id is null and m.created_at > now() - interval '1 day') >= 300
    then raise exception 'FYF_RATE'; end if;
  insert into market_posts (tenant_id, creator, handle, source, device, kind, title, body, img, link, ad, status)
    values (null, cr, hd, src, dvc,
      case when coalesce(p->>'kind', '') in ('beitrag','neu') then p->>'kind' else 'beitrag' end,
      ti, b, im, l, coalesce((p->>'ad')::boolean, false), 'offen')
    returning id into i;
  return i;
end $$;
revoke all on function creator_post_save(jsonb) from public;
grant execute on function creator_post_save(jsonb) to anon, authenticated;

-- Laden-Beiträge: Bild/Link ebenfalls serverseitig validieren, Löschen nur Admin/Fitter.
create or replace function market_post_save(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare t uuid := my_verified_tenant(); i uuid; ti text; b text; l text; k text; im text; a60 text; pr numeric;
begin
  if t is null then raise exception 'FYF_NOT_VERIFIED'; end if;
  if not has_role(t, array['admin','fitter']) then raise exception 'FYF_DENIED'; end if;
  i := nullif(p->>'id', '')::uuid;
  ti := trim(coalesce(p->>'title', ''));
  b := nullif(trim(coalesce(p->>'body', '')), '');
  l := nullif(trim(coalesce(p->>'link', '')), '');
  im := nullif(p->>'img', '');
  if not fyf_post_img_ok(im) then raise exception 'FYF_BAD_DATA'; end if;
  a60 := left(nullif(trim(coalesce(p->>'act', '')), ''), 60);
  pr := case when coalesce(p->>'price', '') ~ '^\d+(\.\d+)?$' then (p->>'price')::numeric end;
  k := case when coalesce(p->>'kind', '') in ('beitrag','neu','anzeige','angebot') then p->>'kind' else 'beitrag' end;
  if length(ti) < 3 or length(ti) > 120 then raise exception 'FYF_BAD_DATA'; end if;
  if b is not null and length(b) > 1500 then raise exception 'FYF_TOO_LONG'; end if;
  if l is not null and not fyf_post_link_ok(l) then raise exception 'FYF_BAD_LINK'; end if;
  if k = 'angebot' and (pr is null or pr <= 0) then raise exception 'FYF_BAD_PRICE'; end if;
  if k <> 'angebot' then pr := null; end if;
  if i is null then
    if (select count(*) from market_posts m where m.tenant_id = t and m.created_at > now() - interval '1 day') >= 5
      then raise exception 'FYF_RATE'; end if;
    insert into market_posts (tenant_id, kind, act, title, body, img, link, ad, price, from_date, until_date, status)
      values (t, k, a60, ti, b, im, l, coalesce((p->>'ad')::boolean, false), pr,
        fyf_d(p->>'from_date'), fyf_d(p->>'until_date'), 'offen')
      returning id into i;
  else
    update market_posts set kind = k, act = a60, title = ti, body = b, img = im, link = l,
      ad = coalesce((p->>'ad')::boolean, false), price = pr, from_date = fyf_d(p->>'from_date'),
      until_date = fyf_d(p->>'until_date'), status = 'offen', checked_at = null, updated_at = now()
      where id = i and tenant_id = t;
    if not found then raise exception 'FYF_DENIED'; end if;
  end if;
  perform fyf_audit(t, 'market_post', jsonb_build_object('title', ti, 'kind', k));
  return i;
end $$;
revoke all on function market_post_save(jsonb) from public, anon;
grant execute on function market_post_save(jsonb) to authenticated;

create or replace function market_post_del(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t uuid;
begin
  select tenant_id into t from market_posts where id = p_id;
  if t is null then raise exception 'FYF_NOT_FOUND'; end if;
  if not has_role(t, array['admin','fitter','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  delete from market_posts where id = p_id;
  perform fyf_audit(t, 'market_post_del', jsonb_build_object('id', p_id));
end $$;
revoke all on function market_post_del(uuid) from public, anon;
grant execute on function market_post_del(uuid) to authenticated;

-- Feed: geschlossene Läden ausblenden. Moderation: offene zuerst, mehr Zeilen.
create or replace function market_feed() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(j order by at desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', m.id, 'created_at', m.created_at, 'kind', m.kind, 'title', m.title, 'body', m.body,
      'img', m.img, 'link', m.link, 'ad', m.ad, 'until', m.until_date, 'price', m.price,
      'publisher', coalesce(m.creator, d.name, t.name), 'city', d.city, 'slug', d.slug,
      'creator', m.creator, 'handle', m.handle, 'source', m.source,
      'byShop', m.tenant_id is not null) as j,
      m.created_at as at
    from market_posts m
    left join tenants t on t.id = m.tenant_id
    left join dealer_profiles d on d.tenant_id = m.tenant_id
    where m.status = 'freigegeben'
      and (m.tenant_id is null or (t.verified and t.closed_at is null))
      and (m.until_date is null or m.until_date >= current_date)
    order by m.created_at desc
    limit 20
  ) q
$$;
revoke all on function market_feed() from public;
grant execute on function market_feed() to anon, authenticated;

create or replace function market_post_list() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  return (select coalesce(jsonb_agg(j order by off desc, at desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', m.id, 'created_at', m.created_at, 'title', m.title, 'body', m.body,
      'img', m.img, 'link', m.link, 'ad', m.ad, 'status', m.status, 'kind', m.kind,
      'shop', coalesce(m.creator, d.name, t.name), 'slug', d.slug,
      'handle', m.handle, 'source', m.source, 'price', m.price, 'byShop', m.tenant_id is not null) as j,
      (m.status = 'offen') as off,
      m.created_at as at
    from market_posts m
    left join tenants t on t.id = m.tenant_id
    left join dealer_profiles d on d.tenant_id = m.tenant_id
    where m.status in ('offen','freigegeben')
    order by (m.status = 'offen') desc, m.created_at desc
    limit 200
  ) q);
end $$;
revoke all on function market_post_list() from public, anon;
grant execute on function market_post_list() to authenticated;

-- 8) Rahmennummern-Raten bremsen.
alter table bike_passes add column if not exists frame_fails int not null default 0;
alter table bike_passes add column if not exists frame_fail_at timestamptz;

create or replace function pass_frame_match(p_code text, p_fh text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  select * into k from bike_passes where code = c for update;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if k.frame_hash is null then return jsonb_build_object('known', false); end if;
  if coalesce(k.frame_fails, 0) >= 20 and k.frame_fail_at > now() - interval '1 day' then
    return jsonb_build_object('error', 'FYF_RATE');
  end if;
  if k.frame_hash = p_fh then
    update bike_passes set frame_fails = 0 where code = c;
    return jsonb_build_object('known', true, 'match', true);
  end if;
  update bike_passes
     set frame_fails = case when frame_fail_at > now() - interval '1 day' then coalesce(frame_fails, 0) + 1 else 1 end,
         frame_fail_at = now()
   where code = c;
  return jsonb_build_object('known', true, 'match', false);
end $$;
revoke all on function pass_frame_match(text, text) from public;
grant execute on function pass_frame_match(text, text) to anon, authenticated;

create or replace function pass_owner_reissue(p_tenant uuid, p_code text, p_fh text, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); t text; sh text;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if not exists (select 1 from tenants where id = p_tenant and verified and closed_at is null) then return jsonb_build_object('error', 'FYF_NOT_VERIFIED'); end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if (select count(*) from audit_log where tenant_id = p_tenant and action in ('pass_owner_reissue','pass_owner_reissue_fail') and at > now() - interval '1 day') >= 20 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if coalesce(k.owner_stolen, k.stolen) then return jsonb_build_object('error', 'FYF_STOLEN'); end if;
  if k.frame_hash is null or k.frame_hash <> p_fh then
    perform fyf_audit(p_tenant, 'pass_owner_reissue_fail', jsonb_build_object('code', c));
    return jsonb_build_object('error', 'FYF_FRAME_MISMATCH');
  end if;
  t := fyf_transfer_code();
  update bike_passes set transfer_hash = encode(sha256(convert_to(t, 'UTF8')), 'hex'), owner_fails = 0, frame_fails = 0, updated_at = now() where code = c;
  select name into sh from tenants where id = p_tenant;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (c, p_tenant, coalesce(sh, 'Werkstatt'), 'Übergabe-Code neu', 'Neuer Übergabe-Code (Teil II) nach Eigentumsprüfung vor Ort ausgestellt' || coalesce(' – ' || nullif(left(trim(coalesce(p_note, '')), 120), ''), ''), current_date, 'verified');
  perform fyf_audit(p_tenant, 'pass_owner_reissue', jsonb_build_object('code', c));
  return jsonb_build_object('code', c, 'transfer', t);
end $$;
revoke all on function pass_owner_reissue(uuid, text, text, text) from public, anon;
grant execute on function pass_owner_reissue(uuid, text, text, text) to authenticated;

-- Prüfung (nach dem Einspielen):
--   select fyf_schema();
--   select posts_auto_approve_creator();
--   select grantee, table_name, privilege_type from information_schema.role_table_grants
--    where table_schema = 'public' and grantee in ('anon','authenticated')
--      and table_name in ('fyf_customers','portal_links','market_posts','payments');
