-- Bikey – Stand 41: Token-Hashing, Eigentums-Streit, Rahmen-HMAC (Pepper),
-- Kundenlöschung (DSGVO) und progressive Besitzer-Sperre.
-- Mehrfach ausführen schadet nicht (alles.sql läuft komplett erneut):
-- Basisdateien legen Token-Spalten/Policies/Funktionen zwischendurch wieder
-- im Klartext-Stand an, diese Datei stellt danach den Stand 41 wieder her.
-- Die Klartext-Spalten (token/code) werden deshalb NICHT gelöscht, nur genullt.
-- Reihenfolge beim Ausrollen: erst neuer Client, dann diese Datenbank
-- (siehe docs/DATENBANK-UPDATE.md, Abschnitt Stand 41).

-- =====================================================================
-- 1) Token nur noch als Hash speichern
--    portal_links, kva_links, wo_status_links, cal_feeds,
--    portal_feedback, pair_codes.
--    Alte Links bleiben gültig: vorhandene Klartext-Token werden
--    gehasht, danach wird die Klartext-Spalte genullt.
-- =====================================================================

create or replace function fyf_token_hash(p_token text) returns text
language sql immutable as $$
  select case when p_token is null then null
              else encode(sha256(convert_to(p_token, 'UTF8')), 'hex') end;
$$;
revoke all on function fyf_token_hash(text) from public, anon, authenticated;

do $$
declare
  r record; plain text; hcol text; pk_name text; pk_cols text; con_name text;
begin
  for r in select * from (values
      ('portal_links',    'token', 'token_hash', true),
      ('kva_links',       'token', 'token_hash', true),
      ('wo_status_links', 'token', 'token_hash', true),
      ('pair_codes',      'code',  'code_hash',  true),
      ('cal_feeds',       'token', 'token_hash', false),
      ('portal_feedback', 'token', 'token_hash', false)
    ) as v(tbl, plain, hcol, pk_swap)
  loop
    plain := r.plain; hcol := r.hcol;
    execute format('alter table public.%I add column if not exists %I text', r.tbl, hcol);
    -- Vorhandene Klartext-Token hashen (alte Links bleiben gültig).
    execute format('update public.%I set %I = fyf_token_hash(%I) where %I is null and %I is not null',
                   r.tbl, hcol, plain, hcol, plain);
    if r.pk_swap then
      -- Zeilen ganz ohne Token sind unbrauchbar und würden den PK verhindern.
      execute format('delete from public.%I where %I is null', r.tbl, hcol);
      select c.conname,
             (select string_agg(a.attname, ',' order by k.ord)
                from unnest(c.conkey) with ordinality as k(attnum, ord)
                join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.attnum)
        into pk_name, pk_cols
        from pg_constraint c
       where c.conrelid = ('public.' || r.tbl)::regclass and c.contype = 'p';
      if pk_cols is distinct from hcol then
        if pk_name is not null then
          execute format('alter table public.%I drop constraint %I', r.tbl, pk_name);
        end if;
        execute format('alter table public.%I alter column %I drop not null', r.tbl, plain);
        execute format('update public.%I set %I = null where %I is not null', r.tbl, plain, plain);
        -- PK auf dem Hash = eindeutiger Index auf dem Hash.
        execute format('alter table public.%I add primary key (%I)', r.tbl, hcol);
      else
        execute format('update public.%I set %I = null where %I is not null', r.tbl, plain, plain);
      end if;
    elsif r.tbl = 'cal_feeds' then
      execute 'delete from public.cal_feeds where token_hash is null';
      -- Unique-Regel auf der Klartext-Spalte entfernen, Hash wird eindeutig.
      select c.conname into con_name
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
       where c.conrelid = 'public.cal_feeds'::regclass and c.contype = 'u'
         and a.attname = 'token' and cardinality(c.conkey) = 1;
      if con_name is not null then
        execute format('alter table public.cal_feeds drop constraint %I', con_name);
      end if;
      alter table public.cal_feeds alter column token drop not null;
      update public.cal_feeds set token = null where token is not null;
      create unique index if not exists cal_feeds_token_hash_uq
        on public.cal_feeds (token_hash) where token_hash is not null;
    else -- portal_feedback: Token ist nicht eindeutig, nur Index.
      alter table public.portal_feedback alter column token drop not null;
      update public.portal_feedback set token = null where token is not null;
      create index if not exists portal_feedback_token_hash_idx
        on public.portal_feedback (token_hash);
    end if;
  end loop;
end $$;

-- Direkte Tabellenrechte schließen (Basisdateien vergeben sie bei jedem
-- alles.sql-Lauf neu; kva_links/portal_feedback waren in Stand 40 noch offen,
-- der Laden liest Antworten jetzt über kva_status/portal_feedback_take).
do $$
declare t text;
begin
  foreach t in array array['portal_links','kva_links','wo_status_links',
                           'cal_feeds','portal_feedback','pair_codes'] loop
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
  drop policy if exists portal_read on portal_links;
  drop policy if exists kva_read on kva_links;
  drop policy if exists wo_status_read on wo_status_links;
  drop policy if exists portal_feedback_read on portal_feedback;
end $$;

-- ---------- Kundenportal ----------
-- Publish gibt den Klartext-Token genau einmal zurück, gespeichert wird
-- nur der Hash. Buchhaltung bleibt außen vor (wie Stand 40).
create or replace function portal_publish(p_tenant uuid, p_customer text, p_payload jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare tk text := replace(gen_random_uuid()::text, '-', '');
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 60000 then raise exception 'FYF_BAD_DATA'; end if;
  -- Opportunistisch aufräumen: abgelaufene/widerrufene Links > 30 Tage.
  delete from portal_links where tenant_id = p_tenant
     and ((expires_at < now() - interval '30 days')
          or (revoked and created_at < now() - interval '30 days'));
  update portal_links set revoked = true where tenant_id = p_tenant and customer_id = p_customer and not revoked;
  insert into portal_links(token_hash, tenant_id, customer_id, payload)
    values (fyf_token_hash(tk), p_tenant, left(p_customer, 60), p_payload);
  perform fyf_audit(p_tenant, 'portal_publish', jsonb_build_object('customer', p_customer));
  return tk;
end $$;
revoke all on function portal_publish(uuid, text, jsonb) from public, anon;
grant execute on function portal_publish(uuid, text, jsonb) to authenticated;

create or replace function portal_get(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; h text := fyf_token_hash(p_token);
begin
  if length(coalesce(p_token, '')) <> 32 then return null; end if;
  select p.* into k from portal_links p join tenants t on t.id = p.tenant_id
   where p.token_hash = h and not p.revoked and p.expires_at > now() and t.closed_at is null;
  if k.token_hash is null then return null; end if;
  if k.opened_at is null then update portal_links set opened_at = now() where token_hash = h; end if;
  return k.payload;
end $$;
revoke all on function portal_get(text) from public;
grant execute on function portal_get(text) to anon, authenticated;

-- ---------- Portal-Feedback ----------
create or replace function portal_feedback_send(p_token text, p_score int, p_text text) returns boolean
language plpgsql security definer set search_path = public as $$
declare k record; h text := fyf_token_hash(p_token);
begin
  if length(coalesce(p_token, '')) <> 32 then return false; end if;
  select p.* into k from portal_links p join tenants t on t.id = p.tenant_id
   where p.token_hash = h and not p.revoked and p.expires_at > now() and t.closed_at is null;
  if k.token_hash is null then return false; end if;
  if p_score is null or p_score < 0 or p_score > 10 then raise exception 'FYF_BAD_DATA'; end if;
  if length(coalesce(p_text, '')) > 1500 then raise exception 'FYF_TOO_LONG'; end if;
  if (select count(*) from portal_feedback where token_hash = h and created_at > now() - interval '1 day') >= 3 then raise exception 'FYF_RATE'; end if;
  insert into portal_feedback(token_hash, tenant_id, customer_id, score, body)
    values (h, k.tenant_id, k.customer_id, p_score, nullif(trim(coalesce(p_text, '')), ''));
  return true;
end $$;
revoke all on function portal_feedback_send(text, int, text) from public;
grant execute on function portal_feedback_send(text, int, text) to anon, authenticated;

-- Rückgabetyp bleibt setof portal_feedback (feedback.sql legt die Funktion
-- bei jedem alles.sql-Lauf neu an, ein Typwechsel würde den Lauf brechen),
-- aber token/token_hash werden in der Rückgabe genullt.
create or replace function portal_feedback_take(p_tenant uuid) returns setof portal_feedback
language plpgsql security definer set search_path = public as $$
declare rec portal_feedback;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  delete from portal_feedback f where f.tenant_id = p_tenant
     and f.imported and f.created_at < now() - interval '30 days';
  for rec in update portal_feedback f set imported = true
    where f.tenant_id = p_tenant and not f.imported returning f.*
  loop
    rec.token := null; rec.token_hash := null;
    return next rec;
  end loop;
end $$;
revoke all on function portal_feedback_take(uuid) from public, anon;
grant execute on function portal_feedback_take(uuid) to authenticated;

-- ---------- Kostenvoranschlag (KVA) ----------
create or replace function kva_publish(p_tenant uuid, p_wo text, p_payload jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare tk text := replace(gen_random_uuid()::text, '-', '');
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 20000 then raise exception 'FYF_BAD_DATA'; end if;
  delete from kva_links where tenant_id = p_tenant and expires_at < now() - interval '30 days';
  delete from kva_links where tenant_id = p_tenant and wo_id = p_wo and decision is null;
  insert into kva_links(token_hash, tenant_id, wo_id, payload)
    values (fyf_token_hash(tk), p_tenant, left(p_wo, 60), p_payload);
  perform fyf_audit(p_tenant, 'kva_publish', jsonb_build_object('wo', p_wo));
  return tk;
end $$;
revoke all on function kva_publish(uuid, text, jsonb) from public, anon;
grant execute on function kva_publish(uuid, text, jsonb) to authenticated;

-- Abgelaufen: kein Payload mehr, nur noch Status.
create or replace function kva_get(p_token text) returns table(payload jsonb, decision text, decided_at timestamptz, expired boolean)
language sql stable security definer set search_path = public as $$
  select case when k.expires_at < now() then null else k.payload end,
         k.decision, k.decided_at, k.expires_at < now()
    from kva_links k join tenants t on t.id = k.tenant_id
   where k.token_hash = fyf_token_hash(p_token) and length(p_token) = 32 and t.closed_at is null $$;
revoke all on function kva_get(text) from public;
grant execute on function kva_get(text) to anon, authenticated;

create or replace function kva_answer(p_token text, p_decision text, p_name text, p_note text default null) returns boolean
language plpgsql security definer set search_path = public as $$
declare k record; h text := fyf_token_hash(p_token);
begin
  if p_decision not in ('freigegeben','abgelehnt') then raise exception 'FYF_BAD_DATA'; end if;
  if length(trim(coalesce(p_name, ''))) < 2 or length(p_name) > 100 or length(coalesce(p_note, '')) > 1000 then raise exception 'FYF_BAD_DATA'; end if;
  select l.* into k from kva_links l join tenants t on t.id = l.tenant_id
   where l.token_hash = h and t.closed_at is null for update of l;
  if k.token_hash is null or k.expires_at < now() then raise exception 'FYF_NOT_FOUND'; end if;
  if k.decision is not null then raise exception 'FYF_ALREADY'; end if;
  update kva_links set decision = p_decision, decided_at = now(), decided_name = trim(p_name),
         note = nullif(trim(coalesce(p_note, '')), '') where token_hash = h;
  return true;
end $$;
revoke all on function kva_answer(text, text, text, text) from public;
grant execute on function kva_answer(text, text, text, text) to anon, authenticated;

-- Ersatz für das bisherige direkte Lesen von kva_links im Laden.
create or replace function kva_status(p_tenant uuid, p_wo text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  select * into k from kva_links where tenant_id = p_tenant and wo_id = p_wo
   order by created_at desc limit 1;
  if k.token_hash is null then return jsonb_build_object('exists', false); end if;
  return jsonb_build_object('exists', true, 'decision', k.decision,
    'decided_at', k.decided_at, 'decided_name', k.decided_name, 'note', k.note,
    'created_at', k.created_at, 'expires_at', k.expires_at,
    'expired', k.expires_at < now());
end $$;
revoke all on function kva_status(uuid, text) from public, anon;
grant execute on function kva_status(uuid, text) to authenticated;

-- ---------- Werkstatt-Status-Link ----------
-- Publish bei bestehendem Link gibt '' zurück (Token ist nicht mehr
-- rekonstruierbar); neuen Token gibt es nur bei Erstanlage oder
-- ausdrücklich über wo_status_rotate.
create or replace function wo_status_publish(p_tenant uuid, p_wo text, p_payload jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare tk text := replace(gen_random_uuid()::text, '-', ''); res text;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 20000 or length(coalesce(p_wo, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  delete from wo_status_links where tenant_id = p_tenant and updated_at < now() - interval '120 days';
  insert into wo_status_links(token_hash, tenant_id, wo_id, payload)
    values (fyf_token_hash(tk), p_tenant, p_wo, p_payload)
    on conflict (tenant_id, wo_id) do update set payload = excluded.payload, updated_at = now()
    returning case when xmax = 0 then tk else '' end into res;
  return res;
end $$;
revoke all on function wo_status_publish(uuid, text, jsonb) from public, anon;
grant execute on function wo_status_publish(uuid, text, jsonb) to authenticated;

-- Neuer Status-Link (alter wird ungültig). Gibt den Token einmal zurück.
-- Existiert noch kein Link, wird einer mit leerem Payload angelegt;
-- der Client schickt danach per wo_status_publish den echten Stand.
create or replace function wo_status_rotate(p_tenant uuid, p_wo text) returns text
language plpgsql security definer set search_path = public as $$
declare tk text := replace(gen_random_uuid()::text, '-', '');
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if length(coalesce(p_wo, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  insert into wo_status_links(token_hash, tenant_id, wo_id, payload)
    values (fyf_token_hash(tk), p_tenant, p_wo, '{}'::jsonb)
    on conflict (tenant_id, wo_id) do update
      set token_hash = excluded.token_hash, updated_at = now(), opened_at = null;
  perform fyf_audit(p_tenant, 'wo_status_rotate', jsonb_build_object('wo', p_wo));
  return tk;
end $$;
revoke all on function wo_status_rotate(uuid, text) from public, anon;
grant execute on function wo_status_rotate(uuid, text) to authenticated;

create or replace function wo_status_info(p_tenant uuid, p_wo text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  select * into k from wo_status_links where tenant_id = p_tenant and wo_id = p_wo;
  if k.token_hash is null then return jsonb_build_object('exists', false); end if;
  return jsonb_build_object('exists', true, 'created_at', k.created_at,
    'updated_at', k.updated_at, 'opened_at', k.opened_at,
    'expired', k.updated_at <= now() - interval '90 days');
end $$;
revoke all on function wo_status_info(uuid, text) from public, anon;
grant execute on function wo_status_info(uuid, text) to authenticated;

create or replace function wo_status_get(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; h text := fyf_token_hash(p_token);
begin
  if length(coalesce(p_token, '')) <> 32 then return null; end if;
  select w.* into k from wo_status_links w join tenants t on t.id = w.tenant_id
   where w.token_hash = h and w.updated_at > now() - interval '90 days' and t.closed_at is null;
  if k.token_hash is null then return null; end if;
  if k.opened_at is null then update wo_status_links set opened_at = now() where token_hash = h; end if;
  return k.payload || jsonb_build_object('updated_at', k.updated_at);
end $$;
revoke all on function wo_status_get(text) from public;
grant execute on function wo_status_get(text) to anon, authenticated;

-- ---------- Kalender-Abo ----------
-- 'get' gibt keinen Token mehr zurück (nur ''), Status über cal_feed_status.
-- Token gibt es einmal bei Erstanlage und bei 'renew'.
create or replace function cal_feed_token(p_tenant uuid, p_action text default 'get', p_names boolean default null) returns text
language plpgsql security definer set search_path = public as $$
declare tk text; ex boolean;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if p_action in ('renew','off') or p_names is not null then
    if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  end if;
  if p_action = 'off' then delete from cal_feeds where tenant_id = p_tenant; return ''; end if;
  if p_action = 'renew' then delete from cal_feeds where tenant_id = p_tenant; end if;
  select true into ex from cal_feeds where tenant_id = p_tenant;
  if ex is null then
    tk := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
    insert into cal_feeds(tenant_id, token_hash, names)
      values (p_tenant, fyf_token_hash(tk), coalesce(p_names, true));
    return tk;
  end if;
  if p_names is not null then
    update cal_feeds set names = p_names where tenant_id = p_tenant;
  end if;
  return '';
end $$;
revoke all on function cal_feed_token(uuid, text, boolean) from public, anon;
grant execute on function cal_feed_token(uuid, text, boolean) to authenticated;

create or replace function cal_feed_status(p_tenant uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare f record;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  select names, created_at into f from cal_feeds where tenant_id = p_tenant;
  if f.names is null then return jsonb_build_object('exists', false, 'names', null); end if;
  return jsonb_build_object('exists', true, 'names', f.names, 'created_at', f.created_at);
end $$;
revoke all on function cal_feed_status(uuid) from public, anon;
grant execute on function cal_feed_status(uuid) to authenticated;

-- cal_feed wie Stand 23, nur Lookup per Hash.
create or replace function cal_feed(t text) returns "*/*"
language plpgsql security definer stable set search_path = public as $$
declare f record; d jsonb; a jsonb; c jsonb; out text; nm text; st timestamptz; dur int; shop text; sumtxt text; desctxt text;
begin
  perform set_config('response.headers', '[{"Content-Type":"text/calendar; charset=utf-8"},{"Content-Disposition":"inline; filename=\"fyf-termine.ics\""},{"Cache-Control":"no-store"}]', true);
  out := 'BEGIN:VCALENDAR' || chr(13) || chr(10) || 'VERSION:2.0' || chr(13) || chr(10) || 'PRODID:-//FYF Fit your Frame//Termine//DE' || chr(13) || chr(10)
      || 'CALSCALE:GREGORIAN' || chr(13) || chr(10) || 'METHOD:PUBLISH' || chr(13) || chr(10) || 'REFRESH-INTERVAL;VALUE=DURATION:PT15M' || chr(13) || chr(10)
      || 'X-PUBLISHED-TTL:PT15M' || chr(13) || chr(10);
  select * into f from cal_feeds where token_hash = fyf_token_hash(t) and length(coalesce(t, '')) >= 32;
  if f.tenant_id is not null then
    select data into d from tenant_state where tenant_id = f.tenant_id;
    shop := coalesce(d #>> '{shop,name}', 'FYF');
    out := out || 'X-WR-CALNAME:' || fyf_ics_txt(shop || ' – Termine') || chr(13) || chr(10) || 'X-WR-TIMEZONE:Europe/Berlin' || chr(13) || chr(10);
    for a in select x from jsonb_array_elements(coalesce(d -> 'appts', '[]'::jsonb)) x
      where x ->> 'date' ~ '^\d{4}-\d{2}-\d{2}$' and (x ->> 'date')::date between current_date - 90 and current_date + 400 loop
      begin
        st := ((a ->> 'date') || ' ' || coalesce(nullif(a ->> 'start', ''), '09:00'))::timestamp at time zone 'Europe/Berlin';
      exception when others then continue; end;
      dur := greatest(5, least(1440, coalesce(nullif(a ->> 'dur', '')::numeric, 60)::int));
      nm := '';
      if f.names then
        select x into c from jsonb_array_elements(coalesce(d -> 'customers', '[]'::jsonb)) x where x ->> 'id' = a ->> 'customerId' limit 1;
        nm := coalesce(c ->> 'name', a ->> 'name', '');
      end if;
      sumtxt := coalesce(a ->> 'kind', 'Termin') || case when nm <> '' then ' · ' || nm else '' end;
      desctxt := concat_ws(chr(10),
        case when f.names then nullif(coalesce(c ->> 'phone', ''), '') end,
        case when f.names then nullif(coalesce(c ->> 'email', ''), '') end,
        case when f.names and c is null then nullif(a ->> 'contact', '') end,
        case when nullif(a ->> 'staff', '') is not null then 'Mitarbeiter: ' || (a ->> 'staff') end,
        case when f.names then nullif(a ->> 'note', '') end,
        'In FYF öffnen: Kalender');
      out := out || 'BEGIN:VEVENT' || chr(13) || chr(10)
        || 'UID:' || fyf_ics_txt(coalesce(a ->> 'id', md5(a::text))) || '@fyf' || chr(13) || chr(10)
        || 'DTSTAMP:' || to_char(now() at time zone 'UTC', 'YYYYMMDD"T"HH24MISS"Z"') || chr(13) || chr(10)
        || 'DTSTART:' || to_char(st at time zone 'UTC', 'YYYYMMDD"T"HH24MISS"Z"') || chr(13) || chr(10)
        || 'DTEND:' || to_char((st + make_interval(mins => dur)) at time zone 'UTC', 'YYYYMMDD"T"HH24MISS"Z"') || chr(13) || chr(10)
        || 'SUMMARY:' || fyf_ics_txt(left(sumtxt, 200)) || chr(13) || chr(10)
        || 'DESCRIPTION:' || fyf_ics_txt(left(desctxt, 800)) || chr(13) || chr(10)
        || case when coalesce(d #>> '{shop,addr}', '') <> '' then 'LOCATION:' || fyf_ics_txt(d #>> '{shop,addr}') || chr(13) || chr(10) else '' end
        || 'BEGIN:VALARM' || chr(13) || chr(10) || 'ACTION:DISPLAY' || chr(13) || chr(10) || 'DESCRIPTION:' || fyf_ics_txt(left(sumtxt, 200)) || chr(13) || chr(10)
        || 'TRIGGER:-PT30M' || chr(13) || chr(10) || 'END:VALARM' || chr(13) || chr(10)
        || 'END:VEVENT' || chr(13) || chr(10);
    end loop;
  end if;
  out := out || 'END:VCALENDAR' || chr(13) || chr(10);
  return convert_to(out, 'UTF8');
end $$;
revoke all on function cal_feed(text) from public;
grant execute on function cal_feed(text) to anon, authenticated;

-- ---------- Geräte koppeln (pair_codes.code ebenfalls nur als Hash) ----------
-- Achtung: 8 Zeichen = ca. 40 Bit. Der Hash schützt vor direktem Ablesen,
-- bei einem DB-Leak wäre ein noch gültiger Code (10 Minuten, einmalig)
-- offline durchprobierbar. Ablauf/Einmaligkeit bleiben der Hauptschutz.
create or replace function pair_create() returns text
language plpgsql security definer set search_path = public as $$
declare m record; a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea; c text; i int; ins text; tries int := 0;
begin
  select tenant_id, role into m from memberships where user_id = auth.uid() limit 1;
  if m.tenant_id is null then raise exception 'FYF_DENIED'; end if;
  delete from pair_codes where created_by = auth.uid() and used_at is null;
  delete from pair_codes where expires_at < now() - interval '1 day';
  loop
    tries := tries + 1;
    b := decode(replace(gen_random_uuid()::text, '-', ''), 'hex'); c := '';
    for i in 0..7 loop c := c || substr(a, (get_byte(b, i) % 32) + 1, 1); end loop;
    insert into pair_codes(code_hash, tenant_id, role, created_by)
      values (fyf_token_hash(c), m.tenant_id, m.role, auth.uid())
      on conflict (code_hash) do nothing returning code_hash into ins;
    exit when ins is not null or tries >= 5;
  end loop;
  if ins is null then raise exception 'FYF_RATE'; end if;
  perform fyf_audit(m.tenant_id, 'pair_create', jsonb_build_object('role', m.role));
  return c;
end $$;
revoke all on function pair_create() from public, anon;
grant execute on function pair_create() to authenticated;

create or replace function pair_redeem(p_code text, p_label text) returns uuid
language plpgsql security definer set search_path = public as $$
declare c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); p record; t uuid;
begin
  if auth.uid() is null then raise exception 'FYF_DENIED'; end if;
  select tenant_id into t from memberships where user_id = auth.uid() limit 1;
  if t is not null then return t; end if;
  if (select count(*) from pair_attempts where user_id = auth.uid() and at > now() - interval '10 minutes') >= 5 then raise exception 'FYF_RATE'; end if;
  select * into p from pair_codes where code_hash = fyf_token_hash(c) and used_at is null and expires_at > now() for update;
  if p.code_hash is null then insert into pair_attempts(user_id) values (auth.uid()); return null; end if;
  insert into memberships(user_id, tenant_id, role, label) values (auth.uid(), p.tenant_id, p.role, left(coalesce(nullif(trim(p_label), ''), 'Gerät'), 40));
  update pair_codes set used_at = now(), used_by = auth.uid() where code_hash = p.code_hash;
  perform fyf_audit(p.tenant_id, 'pair_join', jsonb_build_object('role', p.role, 'label', p_label));
  return p.tenant_id;
end $$;
revoke all on function pair_redeem(text, text) from public, anon;
grant execute on function pair_redeem(text, text) to authenticated;

-- =====================================================================
-- 2) Fahrradpass: Herkunft, Besitzer-Sperre, Rahmen-HMAC
-- =====================================================================

alter table bike_passes add column if not exists reg_source text;
alter table bike_passes add column if not exists owner_verified_at timestamptz;
alter table bike_passes add column if not exists frame_hash_v int not null default 1;
alter table bike_passes add column if not exists owner_locked_until timestamptz;
alter table bike_passes add column if not exists claim_fails int not null default 0;
alter table bike_passes add column if not exists claim_fail_at timestamptz;
alter table bike_passes add column if not exists claim_locked_until timestamptz;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'bike_passes_reg_source_chk') then
    alter table bike_passes add constraint bike_passes_reg_source_chk
      check (reg_source is null or reg_source in ('shop','self'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'bike_passes_frame_hash_v_chk') then
    alter table bike_passes add constraint bike_passes_frame_hash_v_chk
      check (frame_hash_v in (1,2));
  end if;
end $$;
-- Bestand: Pass mit Laden = vom Laden registriert, ohne Laden = selbst.
update bike_passes set reg_source = case when tenant_id is not null then 'shop' else 'self' end
 where reg_source is null;

-- ---------- Zentrale Besitzer-Prüfung mit progressiver Sperre ----------
-- Rückgabe: 'ok' | 'bad' | 'locked:<Sekunden>'.
-- Ab 5 Fehlern (innerhalb von 24 h): Sperre 1, 2, 4, 8, ... max. 60 Minuten.
-- Während der Sperre zählt nichts weiter hoch (kein Verlängern durch Raten),
-- auch der richtige Code wird abgelehnt. Erfolg setzt alles zurück.
-- Entsperren kann ein verifizierter Laden: pass_owner_unlock.
create or replace function fyf_owner_check(p_code text, p_transfer text) returns text
language plpgsql security definer set search_path = public as $$
declare k bike_passes;
        c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
        t text := upper(regexp_replace(coalesce(p_transfer, ''), '[^A-Za-z0-9]', '', 'g'));
        fails int; mins int;
begin
  select * into k from bike_passes where code = c for update;
  if k.code is null then return 'bad'; end if;
  if k.owner_locked_until is not null and k.owner_locked_until > now() then
    return 'locked:' || greatest(1, ceil(extract(epoch from k.owner_locked_until - now()))::int);
  end if;
  if k.transfer_hash is not null and encode(sha256(convert_to(t, 'UTF8')), 'hex') = k.transfer_hash then
    if coalesce(k.owner_fails, 0) <> 0 or k.owner_locked_until is not null then
      update bike_passes set owner_fails = 0, owner_fail_at = null, owner_locked_until = null
       where code = c;
    end if;
    return 'ok';
  end if;
  fails := case when k.owner_fail_at > now() - interval '1 day'
                then coalesce(k.owner_fails, 0) + 1 else 1 end;
  if fails >= 5 then
    mins := least(60, (2 ^ least(fails - 5, 6))::int);
    update bike_passes set owner_fails = fails, owner_fail_at = now(),
           owner_locked_until = now() + make_interval(mins => mins)
     where code = c;
    return 'locked:' || (mins * 60);
  end if;
  update bike_passes set owner_fails = fails, owner_fail_at = now() where code = c;
  return 'bad';
end $$;
revoke all on function fyf_owner_check(text, text) from public, anon, authenticated;

-- Eigener Zähler für den Käufer-Übergabe-Link (pass_claim), gleiche Logik.
create or replace function fyf_claim_check(p_code text, p_token text) returns text
language plpgsql security definer set search_path = public as $$
declare k bike_passes;
        c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
        t text := upper(regexp_replace(coalesce(p_token, ''), '[^A-Za-z0-9]', '', 'g'));
        fails int; mins int;
begin
  select * into k from bike_passes where code = c for update;
  if k.code is null or k.claim_hash is null then return 'bad'; end if;
  if k.claim_locked_until is not null and k.claim_locked_until > now() then
    return 'locked:' || greatest(1, ceil(extract(epoch from k.claim_locked_until - now()))::int);
  end if;
  if encode(sha256(convert_to(t, 'UTF8')), 'hex') = k.claim_hash then
    if coalesce(k.claim_fails, 0) <> 0 or k.claim_locked_until is not null then
      update bike_passes set claim_fails = 0, claim_fail_at = null, claim_locked_until = null
       where code = c;
    end if;
    return 'ok';
  end if;
  fails := case when k.claim_fail_at > now() - interval '1 day'
                then coalesce(k.claim_fails, 0) + 1 else 1 end;
  if fails >= 5 then
    mins := least(60, (2 ^ least(fails - 5, 6))::int);
    update bike_passes set claim_fails = fails, claim_fail_at = now(),
           claim_locked_until = now() + make_interval(mins => mins)
     where code = c;
    return 'locked:' || (mins * 60);
  end if;
  update bike_passes set claim_fails = fails, claim_fail_at = now() where code = c;
  return 'bad';
end $$;
revoke all on function fyf_claim_check(text, text) from public, anon, authenticated;

-- Alter Helfer bleibt für alle nicht umgestellten Aufrufer gültig,
-- läuft jetzt über die zentrale Prüfung (inkl. Sperre).
create or replace function fyf_owner_ok(k bike_passes, p_transfer text) returns boolean
language sql security definer set search_path = public as $$
  select fyf_owner_check(k.code, p_transfer) = 'ok';
$$;
revoke all on function fyf_owner_ok(bike_passes, text) from public, anon, authenticated;

-- ---------- Rahmennummer: HMAC mit Pepper aus dem Vault (v2) ----------
-- Der Client schickt weiter v1 = sha256(Rahmennummer) als 64 Hex-Zeichen.
-- Gespeichert wird, sobald der Betreiber das Secret 'frame_pepper_v2'
-- im Supabase Vault angelegt hat, v2 = HMAC-SHA256(Pepper, v1).
-- Ohne Pepper bleibt alles bei v1 (kein Fehler). Der Pepper darf danach
-- nie gelöscht/geändert werden, sonst passen v2-Pässe nicht mehr.
-- Anleitung für den Betreiber: docs/DATENBANK-UPDATE.md, Stand 41.
create or replace function fyf_frame_hmac(p_fh text) returns text
language plpgsql security definer set search_path = public as $$
declare pep text; sch text; res text;
begin
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return null; end if;
  if to_regclass('vault.decrypted_secrets') is null then return null; end if;
  begin
    execute 'select decrypted_secret from vault.decrypted_secrets where name = ''frame_pepper_v2'''
      into pep;
  exception when others then return null;
  end;
  if pep is null or length(pep) < 16 then return null; end if;
  -- pgcrypto liegt bei Supabase im Schema extensions, lokal oft in public.
  select n.nspname into sch
    from pg_extension e join pg_namespace n on n.oid = e.extnamespace
   where e.extname = 'pgcrypto';
  if sch is null then return null; end if;
  begin
    execute format('select encode(%I.hmac(convert_to($1, ''UTF8''), convert_to($2, ''UTF8''), ''sha256''), ''hex'')', sch)
      into res using p_fh, pep;
  exception when others then return null;
  end;
  return res;
end $$;
revoke all on function fyf_frame_hmac(text) from public, anon, authenticated;

-- Vergleich gespeicherter Wert (v1/v2) gegen v1 vom Client.
create or replace function fyf_frame_eq(p_stored text, p_v int, p_fh text) returns boolean
language plpgsql security definer set search_path = public as $$
declare hm text;
begin
  if p_stored is null or coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return false; end if;
  if coalesce(p_v, 1) = 2 then
    hm := fyf_frame_hmac(p_fh);
    return hm is not null and hm = p_stored;
  end if;
  return p_stored = p_fh;
end $$;
revoke all on function fyf_frame_eq(text, int, text) from public, anon, authenticated;

-- Einmalige, idempotente Migration v1 -> v2, sobald ein Pepper da ist.
-- Läuft bei jedem alles.sql-Lauf mit; ohne Pepper passiert nichts.
do $$
declare pep text; sch text;
begin
  if to_regclass('vault.decrypted_secrets') is null then return; end if;
  begin
    execute 'select decrypted_secret from vault.decrypted_secrets where name = ''frame_pepper_v2'''
      into pep;
  exception when others then return;
  end;
  if pep is null or length(pep) < 16 then return; end if;
  select n.nspname into sch
    from pg_extension e join pg_namespace n on n.oid = e.extnamespace
   where e.extname = 'pgcrypto';
  if sch is null then return; end if;
  execute format(
    'update public.bike_passes
        set frame_hash = encode(%I.hmac(convert_to(frame_hash, ''UTF8''), convert_to($1, ''UTF8''), ''sha256''), ''hex''),
            frame_hash_v = 2
      where frame_hash is not null and frame_hash_v = 1', sch)
    using pep;
end $$;

-- Maskierung nachschärfen: kurze Rahmen-/Akku-Nummern (<= 10 Zeichen)
-- ohne ••• standen bisher im Klartext im Payload. Scrubben.
create or replace function fyf_scrub_frame_payload(p jsonb) returns jsonb
language plpgsql immutable as $$
declare r jsonb := p; f text;
begin
  if r is null or jsonb_typeof(r) <> 'object' then return r; end if;
  f := r -> 'bike' ->> 'frame';
  if f is not null and f <> '' and position('•••' in f) = 0 and length(f) <= 10 then
    r := jsonb_set(r, '{bike,frame}', '""'::jsonb);
  end if;
  f := r -> 'bike' ->> 'bat';
  if f is not null and f <> '' and position('•••' in f) = 0 and length(f) <= 10 then
    r := jsonb_set(r, '{bike,bat}', '""'::jsonb);
  end if;
  return r;
end $$;
revoke all on function fyf_scrub_frame_payload(jsonb) from public, anon, authenticated;

update bike_passes set payload = fyf_scrub_frame_payload(payload)
 where (payload -> 'bike' ->> 'frame' is not null
        and payload -> 'bike' ->> 'frame' <> ''
        and position('•••' in payload -> 'bike' ->> 'frame') = 0
        and length(payload -> 'bike' ->> 'frame') <= 10)
    or (payload -> 'bike' ->> 'bat' is not null
        and payload -> 'bike' ->> 'bat' <> ''
        and position('•••' in payload -> 'bike' ->> 'bat') = 0
        and length(payload -> 'bike' ->> 'bat') <= 10);

-- Globales Stunden-Budget für pass_find_frame (600/h über alle Aufrufer).
-- Bremst Rahmennummern-Raten ohne Konto; Nachteil: ein Angreifer kann das
-- Budget für alle verbrauchen (dann FYF_RATE bis zur nächsten Stunde).
create table if not exists fyf_frame_find_budget (
  hour timestamptz primary key,
  n int not null default 0
);
alter table fyf_frame_find_budget enable row level security;
revoke all on fyf_frame_find_budget from anon, authenticated;

-- =====================================================================
-- 3) Eigentums-Streit
--    Ein verifizierter Laden attestiert (Kaufbeleg/Ausweis+Kaufbeleg/
--    Polizei), dass die Person vor Ort Eigentümer ist. Nach 14 Tagen
--    ohne Einspruch des bisherigen Besitzers darf der Laden einem
--    selbst registrierten, nie verifizierten Pass stattgeben.
--    In allen anderen Fällen entscheidet nur die Plattform.
-- =====================================================================

create table if not exists pass_disputes (
  id uuid primary key default gen_random_uuid(),
  code text not null references bike_passes(code) on delete cascade,
  tenant_id uuid not null references tenants(id) on delete cascade,
  attest text not null check (attest in ('kaufbeleg','ausweis_kaufbeleg','polizei')),
  note text check (note is null or length(note) <= 300),
  state text not null default 'offen'
    check (state in ('offen','stattgegeben','abgelehnt','zurueckgezogen')),
  created_at timestamptz not null default now(),
  decide_after timestamptz not null default now() + interval '14 days',
  objected_at timestamptz,
  decided_at timestamptz,
  decided_by uuid
);
create unique index if not exists pass_disputes_open_uq
  on pass_disputes (code) where state = 'offen';
create index if not exists pass_disputes_tenant_idx
  on pass_disputes (tenant_id, created_at desc);
alter table pass_disputes enable row level security;
revoke all on pass_disputes from anon, authenticated;

create or replace function fyf_dispute_until(p_code text) returns timestamptz
language sql stable security definer set search_path = public as $$
  select decide_after from pass_disputes where code = p_code and state = 'offen';
$$;
revoke all on function fyf_dispute_until(text) from public, anon, authenticated;

-- =====================================================================
-- 4) Pass-Funktionen auf Stand 41 (Sperre, HMAC, Streit-Blockaden)
--    Während eines offenen Streits blockiert: Diebstahl-Aktion des
--    Besitzers, pass_claim_start, pass_claim, pass_handover,
--    pass_owner_reissue, pass_transfer_new, pass_publish (Update),
--    pass_delete. Fehlercode FYF_DISPUTE (+ dispute_until).
-- =====================================================================

create or replace function pass_publish(p_tenant uuid, p_bike text, p_payload jsonb, p_visibility text, p_stolen boolean) returns text
language plpgsql security definer set search_path = public as $$
declare c text; fh text; hm text; pl jsonb;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 40000 or length(coalesce(p_bike, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  if p_visibility not in ('public','shops') then raise exception 'FYF_BAD_DATA'; end if;
  if exists (select 1 from bike_pass_moved where tenant_id = p_tenant and bike_ref = p_bike) then raise exception 'FYF_PASS_MOVED'; end if;
  fh := nullif(p_payload->>'fh', ''); if fh is not null and fh !~ '^[0-9a-f]{64}$' then raise exception 'FYF_BAD_DATA'; end if;
  pl := fyf_scrub_frame_payload(p_payload - 'fh');
  if fh is not null then perform pg_advisory_xact_lock(hashtext('fyf_fh:' || fh)); end if;
  hm := fyf_frame_hmac(fh);
  select code into c from bike_passes where tenant_id = p_tenant and bike_ref = p_bike;
  if c is not null and fyf_dispute_until(c) is not null then raise exception 'FYF_DISPUTE'; end if;
  if fh is not null and exists (select 1 from bike_passes
      where withdrawn_at is null and code is distinct from c
        and ((frame_hash_v = 1 and frame_hash = fh)
             or (hm is not null and frame_hash_v = 2 and frame_hash = hm)))
    then raise exception 'FYF_FRAME_EXISTS'; end if;
  if c is null then
    if (select count(*) from bike_passes where tenant_id = p_tenant and created_at > now() - interval '1 day') >= 200 then raise exception 'FYF_RATE'; end if;
    c := fyf_pass_code();
    insert into bike_passes(code, tenant_id, bike_ref, visibility, stolen, payload,
                            frame_hash, frame_hash_v, reg_source, owner_verified_at)
      values (c, p_tenant, p_bike, p_visibility, coalesce(p_stolen, false), pl,
              coalesce(hm, fh), case when hm is null then 1 else 2 end, 'shop', now());
    perform fyf_audit(p_tenant, 'pass_create', jsonb_build_object('bike', p_bike, 'code', c));
  else
    update bike_passes set payload = pl,
      frame_hash = case when fh is null then frame_hash else coalesce(hm, fh) end,
      frame_hash_v = case when fh is null then frame_hash_v
                          when hm is null then 1 else 2 end,
      owner_vis = case when p_visibility is distinct from visibility then null else owner_vis end,
      owner_stolen = case when coalesce(p_stolen, false) is distinct from stolen then null else owner_stolen end,
      visibility = p_visibility, stolen = coalesce(p_stolen, false), withdrawn_at = null,
      reg_source = 'shop', owner_verified_at = now(), updated_at = now()
     where code = c;
  end if;
  return c;
end $$;
revoke all on function pass_publish(uuid, text, jsonb, text, boolean) from public, anon;
grant execute on function pass_publish(uuid, text, jsonb, text, boolean) to authenticated;

create or replace function pass_register(p_payload jsonb, p_fh text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c text; t text; hm text;
begin
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 6000 or length(coalesce(p_payload->'bike'->>'name', '')) not between 2 and 120 then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  perform pg_advisory_xact_lock(hashtext('fyf_fh:' || p_fh));
  hm := fyf_frame_hmac(p_fh);
  -- Zurückgezogene Pässe blockieren die Rahmennummer nicht mehr.
  if exists (select 1 from bike_passes
      where withdrawn_at is null
        and ((frame_hash_v = 1 and frame_hash = p_fh)
             or (hm is not null and frame_hash_v = 2 and frame_hash = hm)))
    then return jsonb_build_object('error', 'FYF_FRAME_EXISTS'); end if;
  if (select count(*) from bike_passes where tenant_id is null and created_at > now() - interval '1 day') >= 300 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  c := fyf_pass_code(); t := fyf_transfer_code();
  insert into bike_passes(code, tenant_id, bike_ref, visibility, stolen, payload,
                          frame_hash, frame_hash_v, transfer_hash, reg_source, owner_verified_at)
    values (c, null, null, 'shops', false,
            fyf_scrub_frame_payload(p_payload - 'fh') || jsonb_build_object('self', true, 'shop', jsonb_build_object('name', '')),
            coalesce(hm, p_fh), case when hm is null then 1 else 2 end,
            encode(sha256(convert_to(t, 'UTF8')), 'hex'), 'self', null);
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust) values (c, null, 'Besitzer', 'Registrierung', 'Rad vom Besitzer registriert', current_date, 'self');
  return jsonb_build_object('code', c, 'transfer', t);
end $$;
revoke all on function pass_register(jsonb, text) from public;
grant execute on function pass_register(jsonb, text) to anon, authenticated;

-- „Löschen“ zieht zurück (wie bisher), aber nicht während eines Streits.
create or replace function pass_delete(p_tenant uuid, p_bike text) returns void
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  select code into c from bike_passes where tenant_id = p_tenant and bike_ref = p_bike;
  if c is not null and fyf_dispute_until(c) is not null then raise exception 'FYF_DISPUTE'; end if;
  update bike_passes set withdrawn_at = now(), updated_at = now() where tenant_id = p_tenant and bike_ref = p_bike;
  perform fyf_audit(p_tenant, 'pass_withdraw', jsonb_build_object('bike', p_bike));
end $$;
revoke all on function pass_delete(uuid, text) from public, anon;
grant execute on function pass_delete(uuid, text) to authenticated;

-- Neuer Übergabe-Code durch den Laden: nicht während eines Streits,
-- offene Käufer-Übergabe und Sperren werden zurückgesetzt.
create or replace function pass_transfer_new(p_tenant uuid, p_bike text) returns text
language plpgsql security definer set search_path = public as $$
declare c text; t text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  select code into c from bike_passes where tenant_id = p_tenant and bike_ref = p_bike and withdrawn_at is null;
  if c is null then raise exception 'FYF_NOT_FOUND'; end if;
  if fyf_dispute_until(c) is not null then raise exception 'FYF_DISPUTE'; end if;
  t := fyf_transfer_code();
  update bike_passes set transfer_hash = encode(sha256(convert_to(t, 'UTF8')), 'hex'),
         claim_hash = null, claim_until = null, claim_fails = 0, claim_fail_at = null,
         claim_locked_until = null, owner_fails = 0, owner_fail_at = null,
         owner_locked_until = null, updated_at = now()
   where code = c;
  perform fyf_audit(p_tenant, 'pass_transfer_new', jsonb_build_object('code', c));
  return t;
end $$;
revoke all on function pass_transfer_new(uuid, text) from public, anon;
grant execute on function pass_transfer_new(uuid, text) to authenticated;

create or replace function pass_get(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); full_view boolean; sh text; du timestamptz;
begin
  if c !~ '^[A-HJ-NP-Z2-9]{8}$' then return null; end if;
  select * into k from bike_passes where code = c;
  if k.code is null then return null; end if;
  select name into sh from tenants where id = k.tenant_id;
  du := fyf_dispute_until(c);
  k.stolen := coalesce(k.owner_stolen, k.stolen); k.visibility := coalesce(k.owner_vis, k.visibility);
  if k.withdrawn_at is not null and not is_member(k.tenant_id) then
    return jsonb_build_object('code', c, 'limited', true, 'withdrawn', true, 'stolen', k.stolen,
      'dispute_until', du, 'bike', jsonb_build_object('name', k.payload->'bike'->>'name'),
      'shop', jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh), 'phone', k.payload->'shop'->>'phone'));
  end if;
  full_view := k.visibility = 'public' or is_member(k.tenant_id) or my_verified_tenant() is not null;
  if not full_view then
    return jsonb_build_object('code', c, 'limited', true, 'stolen', k.stolen, 'owner_no', k.owner_no,
      'self', k.tenant_id is null, 'dispute_until', du,
      'bike', jsonb_build_object('name', k.payload->'bike'->>'name'),
      'shop', jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh), 'phone', k.payload->'shop'->>'phone'));
  end if;
  return k.payload || jsonb_build_object('shop', coalesce(k.payload->'shop', '{}'::jsonb) || jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh)),
    'code', c, 'limited', false, 'stolen', k.stolen, 'visibility', k.visibility, 'updated_at', k.updated_at, 'created_at', k.created_at,
    'owner_no', k.owner_no, 'owner_since', k.owner_since, 'withdrawn', k.withdrawn_at is not null, 'has_transfer', k.transfer_hash is not null,
    'mine', is_member(k.tenant_id), 'dispute_until', du,
    'reg_source', k.reg_source, 'owner_verified', k.owner_verified_at is not null,
    'entries', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'shop', e.shop, 'kind', e.kind, 'text', e.body, 'km', e.km, 'date', e.done_on,
                           'trust', e.trust, 'receipt', e.receipt, 'corrects', e.corrects, 'at', e.created_at) order by e.done_on desc, e.id desc)
                         from bike_pass_entries e where e.code = c), '[]'::jsonb));
end $$;
revoke all on function pass_get(text) from public;
grant execute on function pass_get(text) to anon, authenticated;

create or replace function pass_get_owner(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); sh text; chk text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  select * into k from bike_passes where code = c;
  select name into sh from tenants where id = k.tenant_id;
  return k.payload || jsonb_build_object('shop', coalesce(k.payload->'shop', '{}'::jsonb) || jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh)),
    'code', c, 'limited', false, 'owner_view', true, 'stolen', coalesce(k.owner_stolen, k.stolen), 'visibility', coalesce(k.owner_vis, k.visibility), 'updated_at', k.updated_at, 'created_at', k.created_at,
    'owner_no', k.owner_no, 'owner_since', k.owner_since, 'withdrawn', false, 'self', k.tenant_id is null,
    'dispute_until', fyf_dispute_until(c),
    'dispute_objected', exists (select 1 from pass_disputes where code = c and state = 'offen' and objected_at is not null),
    'reg_source', k.reg_source, 'owner_verified', k.owner_verified_at is not null,
    'entries', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'shop', e.shop, 'kind', e.kind, 'text', e.body, 'km', e.km, 'date', e.done_on,
                           'trust', e.trust, 'receipt', e.receipt, 'corrects', e.corrects, 'at', e.created_at) order by e.done_on desc, e.id desc)
                         from bike_pass_entries e where e.code = c), '[]'::jsonb),
    'workshop', fyf_pass_workshop(c));
end $$;
revoke all on function pass_get_owner(text, text) from public;
grant execute on function pass_get_owner(text, text) to anon, authenticated;

create or replace function pass_owner(p_code text, p_transfer text, p_action text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); n bigint; d date; km int; txt text; kind text; chk text; du timestamptz;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  if p_action = 'vis' then
    if p_value->>'v' not in ('public','shops') then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
    update bike_passes set owner_vis = p_value->>'v', updated_at = now() where code = c;
  elsif p_action = 'stolen' then
    du := fyf_dispute_until(c);
    if du is not null then return jsonb_build_object('error', 'FYF_DISPUTE', 'dispute_until', du); end if;
    update bike_passes set owner_stolen = coalesce((p_value->>'v')::boolean, false), updated_at = now() where code = c;
    insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
      values (c, null, 'Besitzer', case when coalesce((p_value->>'v')::boolean, false) then 'Diebstahl gemeldet' else 'Diebstahlmeldung aufgehoben' end,
              case when coalesce((p_value->>'v')::boolean, false) then 'Vom Besitzer als gestohlen gemeldet' else 'Vom Besitzer aufgehoben – Rad ist wieder da' end, current_date, 'self');
  elsif p_action = 'entry' then
    kind := trim(coalesce(p_value->>'kind', '')); txt := trim(coalesce(p_value->>'text', ''));
    km := nullif(p_value->>'km', '')::int; d := coalesce(nullif(p_value->>'date', '')::date, current_date);
    if length(txt) < 3 or length(txt) > 500 or length(kind) not between 2 and 40 or (km is not null and (km < 0 or km > 1000000)) or d > current_date + 1 or d < current_date - 7300 then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
    if (select count(*) from bike_pass_entries where code = c and trust = 'self' and created_at > now() - interval '1 day') >= 20 then return jsonb_build_object('error', 'FYF_RATE'); end if;
    insert into bike_pass_entries(code, tenant_id, shop, kind, body, km, done_on, trust) values (c, null, 'Besitzer', kind, txt, km, d, 'self') returning id into n;
  elsif p_action <> 'check' then
    return jsonb_build_object('error', 'FYF_BAD_DATA');
  end if;
  select * into k from bike_passes where code = c;
  return jsonb_build_object('ok', true, 'visibility', coalesce(k.owner_vis, k.visibility),
    'stolen', coalesce(k.owner_stolen, k.stolen), 'owner_no', k.owner_no,
    'dispute_until', fyf_dispute_until(c));
exception when invalid_text_representation or datetime_field_overflow or numeric_value_out_of_range then
  return jsonb_build_object('error', 'FYF_BAD_DATA');
end $$;
revoke all on function pass_owner(text, text, text, jsonb) from public;
grant execute on function pass_owner(text, text, text, jsonb) to anon, authenticated;

create or replace function pass_seen_list(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); chk text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not (k.tenant_id is not null and is_member(k.tenant_id)) then
    chk := fyf_owner_check(c, p_transfer);
    if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
    if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  end if;
  return jsonb_build_object('ok', true, 'stolen', coalesce(k.owner_stolen, k.stolen),
    'seen', coalesce((select jsonb_agg(jsonb_build_object('at', s.at, 'note', s.note, 'lat', s.lat, 'lon', s.lon, 'acc', s.acc, 'contact', s.contact) order by s.at desc)
                      from (select * from bike_pass_seen where code = c order by at desc limit 50) s), '[]'::jsonb));
end $$;
revoke all on function pass_seen_list(text, text) from public;
grant execute on function pass_seen_list(text, text) to anon, authenticated;

-- Verkäufer: private Übergabe starten/abbrechen, Käufer: bestätigen.
create or replace function pass_claim_start(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); tok text; chk text; du timestamptz;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  du := fyf_dispute_until(c);
  if du is not null then return jsonb_build_object('error', 'FYF_DISPUTE', 'dispute_until', du); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  select * into k from bike_passes where code = c;
  if coalesce(k.owner_stolen, k.stolen) then return jsonb_build_object('error', 'FYF_STOLEN'); end if;
  tok := fyf_transfer_code();
  update bike_passes set claim_hash = encode(sha256(convert_to(tok, 'UTF8')), 'hex'),
         claim_until = now() + interval '7 days',
         claim_fails = 0, claim_fail_at = null, claim_locked_until = null
   where code = c;
  return jsonb_build_object('token', tok, 'until', now() + interval '7 days');
end $$;
revoke all on function pass_claim_start(text, text) from public;
grant execute on function pass_claim_start(text, text) to anon, authenticated;

create or replace function pass_claim_cancel(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); chk text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  update bike_passes set claim_hash = null, claim_until = null,
         claim_fails = 0, claim_fail_at = null, claim_locked_until = null
   where code = c;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function pass_claim_cancel(text, text) from public;
grant execute on function pass_claim_cancel(text, text) to anon, authenticated;

create or replace function pass_claim(p_code text, p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); t text; chk text; du timestamptz;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  du := fyf_dispute_until(c);
  if du is not null then return jsonb_build_object('error', 'FYF_DISPUTE', 'dispute_until', du); end if;
  if k.claim_hash is null or k.claim_until < now() then return jsonb_build_object('error', 'FYF_CLAIM_EXPIRED'); end if;
  chk := fyf_claim_check(c, p_token);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  select * into k from bike_passes where code = c;
  if coalesce(k.owner_stolen, k.stolen) then return jsonb_build_object('error', 'FYF_STOLEN'); end if;
  t := fyf_transfer_code();
  update bike_passes set transfer_hash = encode(sha256(convert_to(t, 'UTF8')), 'hex'),
         claim_hash = null, claim_until = null, claim_fails = 0, claim_fail_at = null,
         claim_locked_until = null, owner_no = coalesce(owner_no, 1) + 1,
         owner_since = current_date, owner_vis = null, owner_fails = 0,
         owner_fail_at = null, owner_locked_until = null, owner_verified_at = null,
         updated_at = now()
   where code = c;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (c, null, 'FYF', 'Besitzerwechsel', 'Privater Besitzerwechsel – vom bisherigen Besitzer freigegeben und vom neuen Besitzer bestätigt', current_date, 'self');
  return jsonb_build_object('code', c, 'transfer', t, 'owner_no', coalesce(k.owner_no, 1) + 1);
end $$;
revoke all on function pass_claim(text, text) from public;
grant execute on function pass_claim(text, text) to anon, authenticated;

-- Besitzerwechsel / Werkstattwechsel mit Teil II im Laden.
create or replace function pass_handover(p_tenant uuid, p_code text, p_transfer text, p_bike text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; nt text; sh text; v boolean; chk text; du timestamptz;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if length(coalesce(p_bike, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  if (select count(*) from audit_log where tenant_id = p_tenant and action = 'pass_handover_fail' and at > now() - interval '1 day') >= 20 then raise exception 'FYF_RATE'; end if;
  select * into k from bike_passes where code = upper(coalesce(p_code, ''));
  if k.code is null then raise exception 'FYF_NOT_FOUND'; end if;
  if k.withdrawn_at is not null then raise exception 'FYF_WITHDRAWN'; end if;
  if coalesce(k.owner_stolen, k.stolen) then raise exception 'FYF_STOLEN'; end if;
  du := fyf_dispute_until(k.code);
  if du is not null then return jsonb_build_object('error', 'FYF_DISPUTE', 'dispute_until', du); end if;
  chk := fyf_owner_check(k.code, p_transfer);
  if chk like 'locked:%' then
    perform fyf_audit(p_tenant, 'pass_handover_fail', jsonb_build_object('code', k.code));
    return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int);
  end if;
  if chk <> 'ok' then
    perform fyf_audit(p_tenant, 'pass_handover_fail', jsonb_build_object('code', k.code));
    return jsonb_build_object('error', 'FYF_BAD_TRANSFER');
  end if;
  select * into k from bike_passes where code = k.code;
  if (k.tenant_id is distinct from p_tenant or k.bike_ref is distinct from p_bike) and exists (select 1 from bike_passes where tenant_id = p_tenant and bike_ref = p_bike) then raise exception 'FYF_BIKE_HAS_PASS'; end if;
  if k.tenant_id is not null and (k.tenant_id <> p_tenant or k.bike_ref <> p_bike) then
    insert into bike_pass_moved(tenant_id, bike_ref, code) values (k.tenant_id, k.bike_ref, k.code) on conflict (tenant_id, bike_ref) do update set code = excluded.code, moved_at = now();
    delete from bike_pass_moved where tenant_id = p_tenant and bike_ref = p_bike;
  end if;
  nt := fyf_transfer_code();
  update bike_passes set tenant_id = p_tenant, bike_ref = p_bike, owner_no = owner_no + 1, owner_since = current_date,
    transfer_hash = encode(sha256(convert_to(nt, 'UTF8')), 'hex'), owner_vis = null, owner_stolen = null,
    claim_hash = null, claim_until = null, claim_fails = 0, claim_fail_at = null,
    claim_locked_until = null, owner_verified_at = null, updated_at = now() where code = k.code;
  select name, verified into sh, v from tenants where id = p_tenant;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (k.code, p_tenant, coalesce(sh, 'Werkstatt'), 'Besitzerwechsel', 'Besitzer ' || (k.owner_no + 1) || ' übernimmt das Rad (Übergabe-Code geprüft)', current_date, case when coalesce(v, false) then 'verified' else 'shop' end);
  perform fyf_audit(p_tenant, 'pass_handover', jsonb_build_object('code', k.code, 'owner_no', k.owner_no + 1));
  return jsonb_build_object('code', k.code, 'transfer', nt, 'owner_no', k.owner_no + 1, 'payload', k.payload, 'was_stolen', false);
end $$;
revoke all on function pass_handover(uuid, text, text, text) from public, anon;
grant execute on function pass_handover(uuid, text, text, text) to authenticated;

-- Käufer-Link, Akku, Bewertungen: Besitzer-Prüfung über fyf_owner_check.
create or replace function buyer_link_create(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); k bike_passes; tok text; a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea; i int; ex timestamptz := now() + interval '14 days'; chk text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  if (select count(*) from pass_buyer_links where code = c and created_at > now() - interval '1 day') >= 10 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  update pass_buyer_links set revoked_at = now() where code = c and revoked_at is null;
  b := decode(replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''), 'hex'); tok := '';
  for i in 0..19 loop tok := tok || substr(a, (get_byte(b, i) % 32) + 1, 1); end loop;
  insert into pass_buyer_links(code, token_hash, expires_at) values (c, encode(sha256(convert_to(tok, 'UTF8')), 'hex'), ex);
  return jsonb_build_object('token', tok, 'expires_at', ex);
end $$;
revoke all on function buyer_link_create(text, text) from public;
grant execute on function buyer_link_create(text, text) to anon, authenticated;

create or replace function buyer_link_revoke(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); k bike_passes; n int; chk text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  update pass_buyer_links set revoked_at = now() where code = c and revoked_at is null and expires_at > now();
  get diagnostics n = row_count;
  return jsonb_build_object('ok', true, 'revoked', n);
end $$;
revoke all on function buyer_link_revoke(text, text) from public;
grant execute on function buyer_link_revoke(text, text) to anon, authenticated;

create or replace function buyer_link_status(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); k bike_passes; ex timestamptz; chk text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  select max(expires_at) into ex from pass_buyer_links where code = c and revoked_at is null and expires_at > now();
  return jsonb_build_object('active', ex is not null, 'expires_at', ex);
end $$;
revoke all on function buyer_link_status(text, text) from public;
grant execute on function buyer_link_status(text, text) to anon, authenticated;

create or replace function pass_battery_set(p_code text, p_transfer text, p_bh text, p_stolen boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); chk text;
begin
  if coalesce(p_bh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  if exists (select 1 from battery_flags where bat_hash = p_bh and code <> c) then return jsonb_build_object('error', 'FYF_BAT_OTHER'); end if;
  insert into battery_flags(bat_hash, code, stolen) values (p_bh, c, coalesce(p_stolen, false))
    on conflict (bat_hash) do update set stolen = excluded.stolen, updated_at = now();
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (c, null, 'Besitzer', case when coalesce(p_stolen, false) then 'Diebstahl gemeldet' else 'Diebstahlmeldung aufgehoben' end,
            case when coalesce(p_stolen, false) then 'Akku vom Besitzer als gestohlen gemeldet' else 'Akku-Meldung aufgehoben' end, current_date, 'self');
  return jsonb_build_object('ok', true, 'stolen', coalesce(p_stolen, false));
end $$;
revoke all on function pass_battery_set(text, text, text, boolean) from public;
grant execute on function pass_battery_set(text, text, text, boolean) to anon, authenticated;

create or replace function review_submit(p_code text, p_transfer text, p_entry bigint, p_stars int, p_text text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); e record; txt text := nullif(trim(coalesce(p_text, '')), ''); n bigint; chk text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  if p_stars is null or p_stars not between 1 and 5 or length(coalesce(txt, '')) > 600 then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  select * into e from bike_pass_entries where id = p_entry and code = c;
  if e.id is null or e.tenant_id is null or coalesce(e.trust, 'shop') = 'self' then return jsonb_build_object('error', 'FYF_NOT_SHOP'); end if;
  if e.done_on < current_date - 120 then return jsonb_build_object('error', 'FYF_TOO_OLD'); end if;
  if exists (select 1 from shop_reviews where entry_id = e.id) then return jsonb_build_object('error', 'FYF_DONE'); end if;
  if exists (select 1 from shop_reviews where code = c and tenant_id = e.tenant_id and created_at > now() - interval '180 days') then return jsonb_build_object('error', 'FYF_RATE'); end if;
  insert into shop_reviews(tenant_id, code, entry_id, stars, body) values (e.tenant_id, c, e.id, p_stars, txt) returning id into n;
  return jsonb_build_object('ok', true, 'id', n);
end $$;
revoke all on function review_submit(text, text, bigint, int, text) from public;
grant execute on function review_submit(text, text, bigint, int, text) to anon, authenticated;

-- Rückgabe bleibt eine Liste ([] bei Fehler/Sperre), kein retry_after möglich.
create or replace function review_done(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  select * into k from bike_passes where code = c;
  if k.code is null or fyf_owner_check(c, p_transfer) <> 'ok' then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('entry', entry_id, 'stars', stars, 'reply', case when hidden then null else reply end)) from shop_reviews where code = c), '[]'::jsonb);
end $$;
revoke all on function review_done(text, text) from public;
grant execute on function review_done(text, text) to anon, authenticated;

-- ---------- Rahmennummern-Prüfungen (v1/v2) ----------
create or replace function frame_check(p_tenant uuid, p_fh text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; sh text; hm text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('found', false); end if;
  if (select count(*) from audit_log where tenant_id = p_tenant and action = 'frame_check' and at > now() - interval '1 day') >= 300 then raise exception 'FYF_RATE'; end if;
  perform fyf_audit(p_tenant, 'frame_check', null);
  hm := fyf_frame_hmac(p_fh);
  select * into k from bike_passes
   where withdrawn_at is null
     and ((frame_hash_v = 1 and frame_hash = p_fh)
          or (hm is not null and frame_hash_v = 2 and frame_hash = hm))
   order by coalesce(owner_stolen, stolen) desc, updated_at desc limit 1;
  if k.code is null then return jsonb_build_object('found', false); end if;
  select name into sh from tenants where id = k.tenant_id;
  if coalesce(k.owner_stolen, k.stolen) then
    perform fyf_audit(p_tenant, 'frame_check_stolen', jsonb_build_object('code', k.code));
    return jsonb_build_object('found', true, 'stolen', true, 'code', k.code, 'mine', is_member(k.tenant_id),
      'shop', coalesce(nullif(k.payload->'shop'->>'name', ''), sh, 'vom Besitzer registriert'), 'phone', k.payload->'shop'->>'phone');
  end if;
  return jsonb_build_object('found', true, 'stolen', false, 'mine', is_member(k.tenant_id));
end $$;
revoke all on function frame_check(uuid, text) from public, anon;
grant execute on function frame_check(uuid, text) to authenticated;

create or replace function pass_find_frame(p_fh text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; hm text; cnt int;
begin
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  delete from fyf_frame_find_budget where hour < date_trunc('hour', now()) - interval '2 hours';
  insert into fyf_frame_find_budget(hour, n) values (date_trunc('hour', now()), 1)
    on conflict (hour) do update set n = fyf_frame_find_budget.n + 1
    returning n into cnt;
  if cnt > 600 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  hm := fyf_frame_hmac(p_fh);
  select code, coalesce(owner_stolen, stolen) as st into k from bike_passes
   where withdrawn_at is null
     and ((frame_hash_v = 1 and frame_hash = p_fh)
          or (hm is not null and frame_hash_v = 2 and frame_hash = hm))
   order by coalesce(owner_stolen, stolen) desc, updated_at desc limit 1;
  if k.code is null then return jsonb_build_object('found', false); end if;
  return jsonb_build_object('found', true, 'code', k.code, 'stolen', k.st);
end $$;
revoke all on function pass_find_frame(text) from public;
grant execute on function pass_find_frame(text) to anon, authenticated;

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
  if fyf_frame_eq(k.frame_hash, k.frame_hash_v, p_fh) then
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

-- Neuer Übergabe-Code durch verifizierten Laden (wie Stand 40, plus
-- HMAC-Vergleich, Streit-Blockade, Sperren/Claim zurücksetzen).
create or replace function pass_owner_reissue(p_tenant uuid, p_code text, p_fh text, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); t text; sh text; du timestamptz;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if not exists (select 1 from tenants where id = p_tenant and verified and closed_at is null) then return jsonb_build_object('error', 'FYF_NOT_VERIFIED'); end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if (select count(*) from audit_log where tenant_id = p_tenant and action in ('pass_owner_reissue','pass_owner_reissue_fail') and at > now() - interval '1 day') >= 20 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  du := fyf_dispute_until(c);
  if du is not null then return jsonb_build_object('error', 'FYF_DISPUTE', 'dispute_until', du); end if;
  if coalesce(k.owner_stolen, k.stolen) then return jsonb_build_object('error', 'FYF_STOLEN'); end if;
  if not fyf_frame_eq(k.frame_hash, k.frame_hash_v, p_fh) then
    perform fyf_audit(p_tenant, 'pass_owner_reissue_fail', jsonb_build_object('code', c));
    return jsonb_build_object('error', 'FYF_FRAME_MISMATCH');
  end if;
  t := fyf_transfer_code();
  update bike_passes set transfer_hash = encode(sha256(convert_to(t, 'UTF8')), 'hex'),
         owner_fails = 0, owner_fail_at = null, owner_locked_until = null,
         claim_hash = null, claim_until = null, claim_fails = 0, claim_fail_at = null,
         claim_locked_until = null, frame_fails = 0, owner_verified_at = now(),
         updated_at = now()
   where code = c;
  select name into sh from tenants where id = p_tenant;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (c, p_tenant, coalesce(sh, 'Werkstatt'), 'Übergabe-Code neu', 'Neuer Übergabe-Code (Teil II) nach Eigentumsprüfung vor Ort ausgestellt' || coalesce(' – ' || nullif(left(trim(coalesce(p_note, '')), 120), ''), ''), current_date, 'verified');
  perform fyf_audit(p_tenant, 'pass_owner_reissue', jsonb_build_object('code', c));
  return jsonb_build_object('code', c, 'transfer', t);
end $$;
revoke all on function pass_owner_reissue(uuid, text, text, text) from public, anon;
grant execute on function pass_owner_reissue(uuid, text, text, text) to authenticated;

-- Besitzer-Sperre aufheben: verifizierter Laden, Rahmennummer muss passen.
-- Auch bei gestohlen gemeldetem Rad erlaubt (Sperre ist kein Eigentumswechsel).
create or replace function pass_owner_unlock(p_tenant uuid, p_code text, p_fh text, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); sh text;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if not exists (select 1 from tenants where id = p_tenant and verified and closed_at is null) then return jsonb_build_object('error', 'FYF_NOT_VERIFIED'); end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if (select count(*) from audit_log where tenant_id = p_tenant and action in ('pass_owner_unlock','pass_owner_unlock_fail') and at > now() - interval '1 day') >= 20 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not fyf_frame_eq(k.frame_hash, k.frame_hash_v, p_fh) then
    perform fyf_audit(p_tenant, 'pass_owner_unlock_fail', jsonb_build_object('code', c));
    return jsonb_build_object('error', 'FYF_FRAME_MISMATCH');
  end if;
  update bike_passes set owner_fails = 0, owner_fail_at = null, owner_locked_until = null,
         claim_fails = 0, claim_fail_at = null, claim_locked_until = null,
         frame_fails = 0, updated_at = now()
   where code = c;
  select name into sh from tenants where id = p_tenant;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (c, p_tenant, coalesce(sh, 'Werkstatt'), 'Sperre aufgehoben', 'Besitzer-Sperre nach Prüfung vor Ort aufgehoben' || coalesce(' – ' || nullif(left(trim(coalesce(p_note, '')), 120), ''), ''), current_date, 'verified');
  perform fyf_audit(p_tenant, 'pass_owner_unlock', jsonb_build_object('code', c));
  return jsonb_build_object('ok', true, 'code', c);
end $$;
revoke all on function pass_owner_unlock(uuid, text, text, text) from public, anon;
grant execute on function pass_owner_unlock(uuid, text, text, text) to authenticated;

-- =====================================================================
-- 5) Eigentums-Streit: RPCs
-- =====================================================================

create or replace function pass_dispute_start(p_tenant uuid, p_code text, p_fh text, p_attest text, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
        sh text; did uuid; da timestamptz;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if not exists (select 1 from tenants where id = p_tenant and verified and closed_at is null) then return jsonb_build_object('error', 'FYF_NOT_VERIFIED'); end if;
  if coalesce(p_attest, '') not in ('kaufbeleg','ausweis_kaufbeleg','polizei') then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if length(coalesce(p_note, '')) > 300 then return jsonb_build_object('error', 'FYF_TOO_LONG'); end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if (select count(*) from audit_log where tenant_id = p_tenant and action in ('pass_dispute_start','pass_dispute_start_fail') and at > now() - interval '1 day') >= 20 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  select * into k from bike_passes where code = c for update;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not fyf_frame_eq(k.frame_hash, k.frame_hash_v, p_fh) then
    perform fyf_audit(p_tenant, 'pass_dispute_start_fail', jsonb_build_object('code', c));
    return jsonb_build_object('error', 'FYF_FRAME_MISMATCH');
  end if;
  if exists (select 1 from pass_disputes where code = c and state = 'offen') then
    return jsonb_build_object('error', 'FYF_DISPUTE_EXISTS', 'dispute_until', fyf_dispute_until(c));
  end if;
  begin
    insert into pass_disputes(code, tenant_id, attest, note)
      values (c, p_tenant, p_attest, nullif(trim(coalesce(p_note, '')), ''))
      returning id, decide_after into did, da;
  exception when unique_violation then
    return jsonb_build_object('error', 'FYF_DISPUTE_EXISTS', 'dispute_until', fyf_dispute_until(c));
  end;
  select name into sh from tenants where id = p_tenant;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (c, p_tenant, coalesce(sh, 'Werkstatt'), 'Eigentumsprüfung',
            'Ein geprüfter Betrieb hat eine Eigentumsprüfung eingeleitet (Beleg vor Ort gesehen). Der bisherige Besitzer kann bis zum ' ||
            to_char(da, 'DD.MM.YYYY') || ' Einspruch einlegen.', current_date, 'verified');
  perform fyf_audit(p_tenant, 'pass_dispute_start',
    jsonb_build_object('code', c, 'attest', p_attest, 'dispute', did));
  return jsonb_build_object('ok', true, 'id', did, 'code', c, 'state', 'offen',
    'decide_after', da,
    'auto_possible', k.reg_source = 'self' and k.owner_verified_at is null);
end $$;
revoke all on function pass_dispute_start(uuid, text, text, text, text) from public, anon;
grant execute on function pass_dispute_start(uuid, text, text, text, text) to authenticated;

-- Entscheiden. p_grant=true (Standard): stattgeben.
--   * Attestierender Laden: nur nach decide_after, ohne Einspruch und nur
--     bei reg_source='self' + nie verifiziertem Besitzer.
--   * Plattform-Admin: jederzeit, auch sonst (z. B. nach Einspruch).
-- p_grant=false: Plattform-Admin lehnt ab ('abgelehnt'), der attestierende
-- Laden zieht zurück ('zurueckgezogen').
-- Stattgeben gibt einen neuen Übergabe-Code zurück (wie Reissue) – der
-- Laden händigt ihn der nachgewiesenen Person aus.
create or replace function pass_dispute_decide(p_tenant uuid, p_id uuid, p_grant boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d record; k record; sh text; t text;
        is_admin boolean := is_platform_admin(); is_shop boolean := false;
begin
  select * into d from pass_disputes where id = p_id;
  if d.id is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  -- Sperr-Reihenfolge wie pass_dispute_object: erst Pass, dann Streit.
  select * into k from bike_passes where code = d.code for update;
  select * into d from pass_disputes where id = p_id for update;
  if d.state <> 'offen' then
    return jsonb_build_object('error', 'FYF_ALREADY', 'state', d.state);
  end if;
  is_shop := d.tenant_id = p_tenant
    and has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung'])
    and exists (select 1 from tenants where id = p_tenant and verified and closed_at is null);
  if not is_admin and not is_shop then raise exception 'FYF_DENIED'; end if;
  select name into sh from tenants where id = d.tenant_id;

  if not coalesce(p_grant, true) then
    update pass_disputes
       set state = case when is_admin then 'abgelehnt' else 'zurueckgezogen' end,
           decided_at = now(), decided_by = auth.uid()
     where id = p_id;
    insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
      values (d.code, d.tenant_id, coalesce(sh, 'Werkstatt'), 'Eigentumsprüfung',
              case when is_admin then 'Eigentumsprüfung abgeschlossen – bisheriger Besitzer bleibt.'
                   else 'Eigentumsprüfung vom Betrieb zurückgezogen.' end,
              current_date, 'verified');
    perform fyf_audit(d.tenant_id, 'pass_dispute_decide',
      jsonb_build_object('code', d.code, 'dispute', p_id, 'grant', false,
                         'by', case when is_admin then 'platform' else 'shop' end));
    return jsonb_build_object('ok', true, 'code', d.code,
      'state', case when is_admin then 'abgelehnt' else 'zurueckgezogen' end);
  end if;

  if not is_admin then
    if now() < d.decide_after then
      return jsonb_build_object('error', 'FYF_TOO_EARLY', 'decide_after', d.decide_after);
    end if;
    if d.objected_at is not null then
      return jsonb_build_object('error', 'FYF_OBJECTED', 'objected_at', d.objected_at);
    end if;
    if k.reg_source is distinct from 'self' or k.owner_verified_at is not null then
      return jsonb_build_object('error', 'FYF_ADMIN_ONLY');
    end if;
  end if;

  t := fyf_transfer_code();
  update bike_passes set transfer_hash = encode(sha256(convert_to(t, 'UTF8')), 'hex'),
         owner_no = coalesce(owner_no, 1) + 1, owner_since = current_date,
         stolen = false, owner_stolen = false, owner_vis = null,
         claim_hash = null, claim_until = null, claim_fails = 0, claim_fail_at = null,
         claim_locked_until = null, owner_fails = 0, owner_fail_at = null,
         owner_locked_until = null, owner_verified_at = now(), updated_at = now()
   where code = d.code;
  update pass_disputes set state = 'stattgegeben', decided_at = now(),
         decided_by = auth.uid()
   where id = p_id;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (d.code, d.tenant_id, coalesce(sh, 'Werkstatt'), 'Eigentum übertragen',
            'Nach Eigentumsprüfung an den nachgewiesenen Besitzer übertragen (Besitzer ' ||
            (coalesce(k.owner_no, 1) + 1) || ').', current_date, 'verified');
  perform fyf_audit(d.tenant_id, 'pass_dispute_decide',
    jsonb_build_object('code', d.code, 'dispute', p_id, 'grant', true,
                       'by', case when is_admin then 'platform' else 'shop' end));
  return jsonb_build_object('ok', true, 'code', d.code, 'state', 'stattgegeben',
    'transfer', t, 'owner_no', coalesce(k.owner_no, 1) + 1);
end $$;
revoke all on function pass_dispute_decide(uuid, uuid, boolean) from public, anon;
grant execute on function pass_dispute_decide(uuid, uuid, boolean) to authenticated;

-- Einspruch des bisherigen Besitzers (Teil-II-Code): stoppt die Automatik,
-- danach entscheidet nur noch die Plattform.
create or replace function pass_dispute_object(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; d record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); chk text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  chk := fyf_owner_check(c, p_transfer);
  if chk like 'locked:%' then return jsonb_build_object('error', 'FYF_RATE', 'retry_after', split_part(chk, ':', 2)::int); end if;
  if chk <> 'ok' then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  select * into d from pass_disputes where code = c and state = 'offen' for update;
  if d.id is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if d.objected_at is null then
    update pass_disputes set objected_at = now() where id = d.id
      returning * into d;
    insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
      values (c, null, 'Besitzer', 'Eigentumsprüfung',
              'Der bisherige Besitzer hat Einspruch eingelegt – die Plattform entscheidet.',
              current_date, 'self');
    perform fyf_audit(d.tenant_id, 'pass_dispute_object', jsonb_build_object('code', c, 'dispute', d.id));
  end if;
  return jsonb_build_object('ok', true, 'code', c, 'objected_at', d.objected_at,
    'decide_after', d.decide_after);
end $$;
revoke all on function pass_dispute_object(text, text) from public;
grant execute on function pass_dispute_object(text, text) to anon, authenticated;

-- Liste für die Laden-UI. Plattform-Admin mit p_tenant=null sieht alle.
create or replace function pass_dispute_list(p_tenant uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if p_tenant is null then
    if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  elsif not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then
    raise exception 'FYF_DENIED';
  end if;
  return coalesce((select jsonb_agg(j order by created_at desc) from (
    select jsonb_build_object(
      'id', d.id, 'code', d.code, 'tenant_id', d.tenant_id, 'attest', d.attest,
      'note', d.note, 'state', d.state, 'created_at', d.created_at,
      'decide_after', d.decide_after, 'objected_at', d.objected_at,
      'decided_at', d.decided_at, 'bike', k.payload -> 'bike' ->> 'name',
      'reg_source', k.reg_source, 'owner_verified', k.owner_verified_at is not null,
      'auto_possible', d.state = 'offen' and d.objected_at is null
        and k.reg_source = 'self' and k.owner_verified_at is null) as j,
      d.created_at as created_at
      from pass_disputes d join bike_passes k on k.code = d.code
     where p_tenant is null or d.tenant_id = p_tenant
     order by d.created_at desc limit 100) q), '[]'::jsonb);
end $$;
revoke all on function pass_dispute_list(uuid) from public, anon;
grant execute on function pass_dispute_list(uuid) to authenticated;

-- =====================================================================
-- 6) Kundenlöschung (DSGVO), serverseitig und vollständig
--    Nur Admin. Versions-Check wie save_state (FYF_CONFLICT <Version>).
--    Rechnungen bleiben (Beträge/Nummern), Käufer wird anonymisiert.
--    Das Rechnungsarchiv (invoice_archive, Hash-Kette/GoBD) wird NICHT
--    angefasst – Aufbewahrungspflicht, siehe DATENBANK-UPDATE.md.
-- =====================================================================

-- State-JSON eines Kunden scrubben (Struktur wie deleteCustomer im Client).
-- Wird für tenant_state und jede Zeile in tenant_state_history benutzt;
-- IDs werden je Stand neu abgeleitet.
create or replace function fyf_scrub_customer(p_data jsonb, p_customer text) returns jsonb
language plpgsql immutable as $$
declare d jsonb := p_data; bs text[]; ss text[]; nm text; arr jsonb; k text;
begin
  if d is null or jsonb_typeof(d) <> 'object' then return d; end if;
  select coalesce(array_agg(e ->> 'id'), '{}') into bs
    from jsonb_array_elements(case when jsonb_typeof(d -> 'bikes') = 'array' then d -> 'bikes' else '[]'::jsonb end) e
   where e ->> 'customerId' = p_customer and e ->> 'id' is not null;
  select coalesce(array_agg(e ->> 'id'), '{}') into ss
    from jsonb_array_elements(case when jsonb_typeof(d -> 'sessions') = 'array' then d -> 'sessions' else '[]'::jsonb end) e
   where e ->> 'customerId' = p_customer and e ->> 'id' is not null;
  select e ->> 'name' into nm
    from jsonb_array_elements(case when jsonb_typeof(d -> 'customers') = 'array' then d -> 'customers' else '[]'::jsonb end) e
   where e ->> 'id' = p_customer limit 1;

  foreach k in array array['customers','bikes','sessions','sales','workshop',
                           'handovers','appts','warranty','offers','reservations'] loop
    if jsonb_typeof(d -> k) = 'array' then
      select coalesce(jsonb_agg(e order by ord), '[]'::jsonb) into arr
        from jsonb_array_elements(d -> k) with ordinality as x(e, ord)
       where (case when k = 'customers' then e ->> 'id' else e ->> 'customerId' end)
             is distinct from p_customer;
      d := jsonb_set(d, array[k], arr);
    end if;
  end loop;

  foreach k in array array['services','suspension'] loop
    if jsonb_typeof(d -> k) = 'array' then
      select coalesce(jsonb_agg(e order by ord), '[]'::jsonb) into arr
        from jsonb_array_elements(d -> k) with ordinality as x(e, ord)
       where not coalesce(e ->> 'bikeId' = any(bs), false);
      d := jsonb_set(d, array[k], arr);
    end if;
  end loop;

  -- Leihräder gehören dem Laden; nur falls ein Eintrag je einen Kunden
  -- referenziert, fliegt er raus.
  if jsonb_typeof(d -> 'loaners') = 'array' then
    select coalesce(jsonb_agg(e order by ord), '[]'::jsonb) into arr
      from jsonb_array_elements(d -> 'loaners') with ordinality as x(e, ord)
     where e ->> 'customerId' is distinct from p_customer;
    d := jsonb_set(d, '{loaners}', arr);
  end if;

  if jsonb_typeof(d -> 'media') = 'array' then
    select coalesce(jsonb_agg(e order by ord), '[]'::jsonb) into arr
      from jsonb_array_elements(d -> 'media') with ordinality as x(e, ord)
     where coalesce(e ->> 'owner', '') <> 'c:' || p_customer
       and not coalesce(e ->> 'owner' = any(select 'b:' || x from unnest(bs) x), false)
       and not coalesce(e ->> 'owner' = any(select 's:' || x from unnest(ss) x), false);
    d := jsonb_set(d, '{media}', arr);
  end if;

  -- Rechnungen: Beträge/Nummern bleiben, Kunde/Käufer/Session anonymisiert.
  if jsonb_typeof(d -> 'invoices') = 'array' then
    select coalesce(jsonb_agg(
             case when e ->> 'customerId' = p_customer
                       or coalesce(e ->> 'sessionId' = any(ss), false)
                  then e || jsonb_build_object('customerId', null, 'sessionId', null,
                                               'buyer', '{}'::jsonb)
                  else e end order by ord), '[]'::jsonb) into arr
      from jsonb_array_elements(d -> 'invoices') with ordinality as x(e, ord);
    d := jsonb_set(d, '{invoices}', arr);
  end if;

  if jsonb_typeof(d -> 'audit') = 'array' then
    select coalesce(jsonb_agg(
             case when e ->> 'ref' = p_customer
                       or coalesce(e ->> 'ref' = any(ss), false)
                       or (coalesce(nm, '') <> ''
                           and position(nm in coalesce(e ->> 'what', '')) > 0)
                  then e || jsonb_build_object('what', '[Eintrag zu gelöschtem Kunden]',
                                               'ref', '')
                  else e end order by ord), '[]'::jsonb) into arr
      from jsonb_array_elements(d -> 'audit') with ordinality as x(e, ord);
    d := jsonb_set(d, '{audit}', arr);
  end if;

  if jsonb_typeof(d -> 'messages') = 'object' then
    d := jsonb_set(d, '{messages}', (d -> 'messages') - p_customer);
  end if;
  if jsonb_typeof(d -> 'shared') = 'object' then
    select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into arr
      from jsonb_each(d -> 'shared') where key <> all(ss);
    d := jsonb_set(d, '{shared}', arr);
  end if;
  return d;
end $$;
revoke all on function fyf_scrub_customer(jsonb, text) from public, anon, authenticated;

-- Rechnungssperre (Spiegel invoices): schmale DSGVO-Ausnahme.
-- Erlaubt bleibt: nur customer_id ändert sich (wie bisher).
-- Neu erlaubt: customer_id -> null und in data nur customerId/sessionId
-- -> null und buyer -> {} ; alles andere muss identisch bleiben.
create or replace function invoices_lock() returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' then
    if (to_jsonb(new) - 'customer_id') = (to_jsonb(old) - 'customer_id') then
      return new;
    end if;
    if new.customer_id is null
       and (to_jsonb(new) - 'customer_id' - 'data')
           = (to_jsonb(old) - 'customer_id' - 'data')
       and (new.data - 'customerId' - 'sessionId' - 'buyer')
           = (old.data - 'customerId' - 'sessionId' - 'buyer')
       and new.data -> 'customerId' = 'null'::jsonb
       and new.data -> 'buyer' = '{}'::jsonb
       and (new.data -> 'sessionId' is null
            or new.data -> 'sessionId' = 'null'::jsonb) then
      return new;
    end if;
  end if;
  raise exception 'FYF_INVOICE_LOCKED';
end; $$;
revoke all on function invoices_lock() from public, anon, authenticated;

-- Medien im Storage kann SQL nicht löschen: Warteschlange für den Client.
create table if not exists pending_media_deletions (
  id bigserial primary key,
  tenant_id uuid not null references tenants(id) on delete cascade,
  media_id text not null,
  created_at timestamptz not null default now(),
  done_at timestamptz,
  unique (tenant_id, media_id)
);
alter table pending_media_deletions enable row level security;
revoke all on pending_media_deletions from anon, authenticated;

-- Offene Medien-Löschungen melden (Client löscht im Storage, hakt ab).
create or replace function media_delete_pending(p_tenant uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', id, 'media_id', media_id, 'created_at', created_at) order by created_at)
    from pending_media_deletions
   where tenant_id = p_tenant and done_at is null), '[]'::jsonb);
end $$;
revoke all on function media_delete_pending(uuid) from public, anon;
grant execute on function media_delete_pending(uuid) to authenticated;

create or replace function media_delete_done(p_tenant uuid, p_media text[]) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if p_media is null or cardinality(p_media) > 500 then raise exception 'FYF_BAD_DATA'; end if;
  update pending_media_deletions set done_at = now()
   where tenant_id = p_tenant and media_id = any(p_media) and done_at is null;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function media_delete_done(uuid, text[]) from public, anon;
grant execute on function media_delete_done(uuid, text[]) to authenticated;

-- Löschung melden (z. B. wenn der Client eine Storage-Datei nicht
-- loswurde); reaktiviert einen schon abgehakten Eintrag.
create or replace function media_delete_report(p_tenant uuid, p_media text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not has_role(p_tenant, array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung']) then raise exception 'FYF_DENIED'; end if;
  if length(coalesce(p_media, '')) not between 1 and 120 then raise exception 'FYF_BAD_DATA'; end if;
  insert into pending_media_deletions(tenant_id, media_id) values (p_tenant, p_media)
    on conflict (tenant_id, media_id)
    do update set done_at = null, created_at = now();
end $$;
revoke all on function media_delete_report(uuid, text) from public, anon;
grant execute on function media_delete_report(uuid, text) to authenticated;

create or replace function customer_delete(p_tenant uuid, p_customer text, p_expected int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v int; d jsonb; scrubbed jsonb;
  bike_ids text[]; session_ids text[]; wo_ids text[]; media_ids text[];
  pass_codes text[]; retained int; counts jsonb; n int;
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  if length(coalesce(p_customer, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  select version, data into v, d from tenant_state where tenant_id = p_tenant for update;
  if v is null then raise exception 'FYF_NOT_FOUND'; end if;
  if p_expected is distinct from v then raise exception 'FYF_CONFLICT %', v; end if;
  if not exists (select 1
      from jsonb_array_elements(case when jsonb_typeof(d -> 'customers') = 'array'
                                     then d -> 'customers' else '[]'::jsonb end) e
     where e ->> 'id' = p_customer) then
    raise exception 'FYF_NOT_FOUND';
  end if;

  select coalesce(array_agg(e ->> 'id'), '{}') into bike_ids
    from jsonb_array_elements(coalesce(d -> 'bikes', '[]'::jsonb)) e
   where e ->> 'customerId' = p_customer and e ->> 'id' is not null;
  select coalesce(array_agg(e ->> 'id'), '{}') into session_ids
    from jsonb_array_elements(coalesce(d -> 'sessions', '[]'::jsonb)) e
   where e ->> 'customerId' = p_customer and e ->> 'id' is not null;
  select coalesce(array_agg(e ->> 'id'), '{}') into wo_ids
    from jsonb_array_elements(coalesce(d -> 'workshop', '[]'::jsonb)) e
   where e ->> 'customerId' = p_customer and e ->> 'id' is not null;
  select coalesce(array_agg(e ->> 'id'), '{}') into media_ids
    from jsonb_array_elements(coalesce(d -> 'media', '[]'::jsonb)) e
   where e ->> 'id' is not null
     and (coalesce(e ->> 'owner', '') = 'c:' || p_customer
          or coalesce(e ->> 'owner' = any(select 'b:' || x from unnest(bike_ids) x), false)
          or coalesce(e ->> 'owner' = any(select 's:' || x from unnest(session_ids) x), false));
  select count(*) into retained
    from jsonb_array_elements(coalesce(d -> 'invoices', '[]'::jsonb)) e
   where e ->> 'customerId' = p_customer
      or coalesce(e ->> 'sessionId' = any(session_ids), false);

  counts := jsonb_build_object(
    'customers', 1,
    'bikes', cardinality(bike_ids),
    'sessions', cardinality(session_ids),
    'workshop', cardinality(wo_ids),
    'media', cardinality(media_ids),
    'sales', (select count(*) from jsonb_array_elements(coalesce(d -> 'sales', '[]'::jsonb)) e
               where e ->> 'customerId' = p_customer),
    'services', (select count(*) from jsonb_array_elements(coalesce(d -> 'services', '[]'::jsonb)) e
                  where coalesce(e ->> 'bikeId' = any(bike_ids), false)),
    'handovers', (select count(*) from jsonb_array_elements(coalesce(d -> 'handovers', '[]'::jsonb)) e
                   where e ->> 'customerId' = p_customer),
    'suspension', (select count(*) from jsonb_array_elements(coalesce(d -> 'suspension', '[]'::jsonb)) e
                    where coalesce(e ->> 'bikeId' = any(bike_ids), false)),
    'appts', (select count(*) from jsonb_array_elements(coalesce(d -> 'appts', '[]'::jsonb)) e
               where e ->> 'customerId' = p_customer),
    'messages', case when jsonb_typeof(d -> 'messages' -> p_customer) = 'array'
                     then jsonb_array_length(d -> 'messages' -> p_customer) else 0 end,
    'shared', (select count(*) from jsonb_each(
                 case when jsonb_typeof(d -> 'shared') = 'object'
                      then d -> 'shared' else '{}'::jsonb end) s
                where s.key = any(session_ids)),
    'invoices_retained', retained);

  scrubbed := fyf_scrub_customer(d, p_customer);

  -- Verlauf: alter Stand wie bei save_state sichern, dann ALLE
  -- Verlaufsstände scrubben (sonst bliebe der Kunde in der Sicherung).
  insert into tenant_state_history(tenant_id, version, data, saved_by)
    select tenant_id, version, data, updated_by from tenant_state where tenant_id = p_tenant;
  update tenant_state_history set data = fyf_scrub_customer(data, p_customer)
   where tenant_id = p_tenant;
  delete from tenant_state_history h where h.tenant_id = p_tenant
    and h.id not in (select id from tenant_state_history
                      where tenant_id = p_tenant order by version desc limit 30);

  -- Neuer Stand; Spiegel-Trigger (fyf_project/fyf_mirror) bauen die
  -- Spiegel-Tabellen daraus neu (Kunde/Räder/Aufträge fallen weg).
  update tenant_state set data = scrubbed, version = v + 1,
         updated_at = now(), updated_by = auth.uid()
   where tenant_id = p_tenant;

  -- Links und Feedback des Kunden löschen.
  delete from portal_links where tenant_id = p_tenant and customer_id = p_customer;
  delete from portal_feedback where tenant_id = p_tenant and customer_id = p_customer;
  delete from kva_links where tenant_id = p_tenant and wo_id = any(wo_ids);
  delete from wo_status_links where tenant_id = p_tenant and wo_id = any(wo_ids);

  -- Pässe der Räder zurückziehen (Geschichte bleibt, Zugang endet).
  with upd as (
    update bike_passes set withdrawn_at = coalesce(withdrawn_at, now()),
           transfer_hash = null, claim_hash = null, claim_until = null,
           updated_at = now()
     where tenant_id = p_tenant and bike_ref = any(bike_ids)
     returning code)
  select coalesce(array_agg(code), '{}') into pass_codes from upd;
  delete from pass_buyer_links where code = any(pass_codes);
  delete from battery_flags where code = any(pass_codes);
  delete from bike_pass_seen where code = any(pass_codes);
  delete from shop_reviews where code = any(pass_codes);

  -- Rechnungs-Spiegel anonymisieren (schmale Lock-Ausnahme oben).
  update invoices set customer_id = null,
         data = data || jsonb_build_object('customerId', null, 'sessionId', null,
                                           'buyer', '{}'::jsonb)
   where tenant_id = p_tenant
     and (data ->> 'customerId' = p_customer
          or coalesce(data ->> 'sessionId' = any(session_ids), false));

  -- Protokoll anonymisieren (Kunden-/Rad-/Auftrags-IDs aus detail).
  update audit_log
     set detail = (detail - 'customer' - 'bike' - 'wo')
                  || jsonb_build_object('anonymized', true)
   where tenant_id = p_tenant and detail is not null
     and (detail ->> 'customer' = p_customer
          or coalesce(detail ->> 'bike' = any(bike_ids), false)
          or coalesce(detail ->> 'wo' = any(wo_ids), false));

  -- Storage-Medien für den Client vormerken (alle, auch ohne cloud-Flag:
  -- Löschen eines nicht vorhandenen Objekts ist harmlos).
  insert into pending_media_deletions(tenant_id, media_id)
    select p_tenant, x from unnest(media_ids) x
    on conflict (tenant_id, media_id)
    do update set done_at = null, created_at = now();

  perform fyf_audit(p_tenant, 'customer_delete',
    jsonb_build_object('version', v + 1, 'counts', counts));
  return jsonb_build_object('version', v + 1,
    'media_ids', to_jsonb(media_ids),
    'counts', counts,
    'retained_invoices', retained,
    'pass_codes', to_jsonb(pass_codes));
end $$;
revoke all on function customer_delete(uuid, text, int) from public, anon;
grant execute on function customer_delete(uuid, text, int) to authenticated;

-- Prüfung (nach dem Einspielen):
--   select fyf_schema();
--   select count(*) from portal_links where token is not null;  -- muss 0 sein
--   select count(*) from bike_passes where frame_hash_v = 2;   -- >0 nur mit Pepper
