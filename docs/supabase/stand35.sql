-- FYF – Stand 35 (03.12.2026): Newsfeed im Marktplatz
-- Plan: docs/NEWSFEED-PLAN.md – Schritt 1 „Neu im Marktplatz“, Schritt 2 „Beiträge und Anzeigen“
-- Voraussetzung: start.sql bis stand34.sql wurden schon ausgeführt.
-- Ausführen: Supabase → SQL Editor → diesen Text einfügen → Run. Mehrfach ausführen schadet nicht.
--
-- Es wird nur hinzugefügt: keine Tabelle, keine Spalte, kein Datensatz wird gelöscht oder umbenannt.
-- Neu ist eine Spalte (fyf_products.created_at), eine Tabelle (market_posts) und der Zeitstempel
-- in der vorhandenen Sicht public_products.
--
-- Ehrlich:
--   * „Neu im Marktplatz“ (Schritt 1) sammelt nur, was Läden mit veröffentlichtem Profil und
--     ausgepreistem, öffentlichem Produkt ohnehin schon im Marktplatz zeigen. Kein neuer Preis.
--   * Beiträge und Anzeigen (Schritt 2) erscheinen erst nach der Freigabe durch die Plattform
--     (platform_admins). FYF verwahrt kein Geld; „Anzeige“ ist nur eine Kennzeichnung.

-- ---------- 1 Zeitstempel je Produkt: „neu im Marktplatz“ ----------
-- Bisher wurden die Produkte bei jedem Speichern gelöscht und neu angelegt – damit wäre „neu“
-- immer „gerade eben“. Jetzt bleiben die Produkte stehen und behalten ihren Zeitstempel.
alter table fyf_products add column if not exists created_at timestamptz not null default now();

create or replace function fyf_project() returns trigger
language plpgsql security definer set search_path = public as $$
declare t uuid := new.tenant_id; d jsonb := new.data;
begin
  delete from fyf_customers where tenant_id = t;
  insert into fyf_customers select t, e->>'id', e->>'name', e->>'email', e->>'phone', fyf_d(e->>'since')
    from jsonb_array_elements(coalesce(d->'customers', '[]')) e where e->>'id' is not null on conflict do nothing;
  delete from fyf_bikes where tenant_id = t;
  insert into fyf_bikes select t, e->>'id', e->>'customerId', e->>'brand', e->>'model', e->>'type', e->>'size', e->>'frameNo', fyf_n(e->>'km')
    from jsonb_array_elements(coalesce(d->'bikes', '[]')) e where e->>'id' is not null on conflict do nothing;
  delete from fyf_sessions where tenant_id = t;
  insert into fyf_sessions select t, e->>'id', e->>'customerId', e->>'bikeId', fyf_d(e->>'date'), e->>'type', e->>'status', e->>'fitter'
    from jsonb_array_elements(coalesce(d->'sessions', '[]')) e where e->>'id' is not null on conflict do nothing;
  delete from fyf_invoices where tenant_id = t;
  insert into fyf_invoices select t, e->>'id', e->>'no', fyf_d(e->>'date'), e->>'type', e->>'status', e->>'customerId'
    from jsonb_array_elements(coalesce(d->'invoices', '[]')) e where e->>'id' is not null on conflict do nothing;
  -- Produkte: ergänzen und ändern statt löschen – created_at bleibt dabei stehen.
  insert into fyf_products (tenant_id, id, cat, name, price, pub, note, img, seller, seller_ref)
    select t, e->>'id', e->>'cat', left(e->>'name', 200), fyf_n(e->>'price'),
      coalesce((e->>'pub')::boolean, false), left(e->>'note', 300),
      left(nullif(e->>'img', ''), 300000), left(nullif(e->>'actName', ''), 80), left(nullif(e->>'act', ''), 60)
    from jsonb_array_elements(coalesce(d->'products', '[]')) e where e->>'id' is not null
    on conflict (tenant_id, id) do update set
      cat = excluded.cat, name = excluded.name, price = excluded.price, pub = excluded.pub,
      note = excluded.note, img = excluded.img, seller = excluded.seller, seller_ref = excluded.seller_ref;
  delete from fyf_products p where p.tenant_id = t
    and not exists (select 1 from jsonb_array_elements(coalesce(d->'products', '[]')) e where e->>'id' = p.id);
  return new;
end $$;

drop trigger if exists fyf_project_t on tenant_state;
create trigger fyf_project_t after insert or update of data on tenant_state for each row execute function fyf_project();

drop view if exists public_products;
create view public_products with (security_invoker = false) as
  select d.slug, p.id, p.cat, p.name, p.price, p.note, p.img, p.seller, p.seller_ref, p.created_at
  from fyf_products p join dealer_profiles d on d.tenant_id = p.tenant_id
  where p.pub and d.published and p.price is not null;
grant select on public_products to anon, authenticated;

-- ---------- 2 Beiträge und Anzeigen von Filialen, Marken und Redaktionen ----------
-- Ein Absender ist ein Auftritt aus „Filialen & Marken“ (Filiale oder Marke) oder ein Medium.
-- Geschrieben wird nur über market_post_save(); ein Beitrag startet immer als „offen“ und wird
-- von der Plattform freigegeben oder abgelehnt.
create table if not exists market_posts (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  kind text not null default 'beitrag' check (kind in ('beitrag','neu','anzeige')),
  act text check (act is null or length(act) <= 60),
  title text not null check (length(title) between 3 and 120),
  body text check (body is null or length(body) <= 1500),
  img text check (img is null or length(img) <= 300000),
  link text check (link is null or length(link) <= 300),
  ad boolean not null default false,
  from_date date,
  until_date date,
  status text not null default 'offen' check (status in ('offen','freigegeben','abgelehnt','beendet')),
  checked_at timestamptz
);
create index if not exists market_posts_feed_i on market_posts (status, created_at desc);
create index if not exists market_posts_tenant_i on market_posts (tenant_id, created_at desc);
alter table market_posts enable row level security;
-- Lesen im Laden: der eigene Betrieb und die Plattform. Öffentlich liest nur market_feed().
drop policy if exists post_read on market_posts;
create policy post_read on market_posts for select using (is_member(tenant_id) or is_platform_admin());
grant select on market_posts to authenticated;

-- Öffentlich: nur freigegebene Beiträge geprüfter Läden, ohne Kontaktdaten
create or replace function market_feed() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(j order by at desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', m.id, 'created_at', m.created_at, 'kind', m.kind, 'title', m.title, 'body', m.body,
      'img', m.img, 'link', m.link, 'ad', m.ad, 'until', m.until_date,
      'publisher', coalesce(d.name, t.name), 'city', d.city, 'slug', d.slug) as j,
      m.created_at as at
    from market_posts m
    join tenants t on t.id = m.tenant_id
    left join dealer_profiles d on d.tenant_id = m.tenant_id
    where m.status = 'freigegeben' and t.verified
      and (m.until_date is null or m.until_date >= current_date)
    order by m.created_at desc
    limit 20
  ) q
$$;
grant execute on function market_feed() to anon, authenticated;

-- Der eigene Betrieb sieht seine Beiträge mit Status (auch „offen“ und „abgelehnt“)
create or replace function market_posts_mine() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(j order by at desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', m.id, 'created_at', m.created_at, 'kind', m.kind, 'title', m.title, 'body', m.body,
      'img', m.img, 'link', m.link, 'ad', m.ad, 'status', m.status, 'act', m.act,
      'from_date', m.from_date, 'until', m.until_date) as j,
      m.created_at as at
    from market_posts m where is_member(m.tenant_id) order by m.created_at desc limit 40
  ) q
$$;

-- Die Plattform sieht, was auf Freigabe wartet
create or replace function market_post_list() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  return (select coalesce(jsonb_agg(j order by off desc, at desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', m.id, 'created_at', m.created_at, 'title', m.title, 'body', m.body,
      'img', m.img, 'link', m.link, 'ad', m.ad, 'status', m.status,
      'shop', coalesce(d.name, t.name), 'slug', d.slug) as j,
      (m.status = 'offen') as off,
      m.created_at as at
    from market_posts m
    join tenants t on t.id = m.tenant_id
    left join dealer_profiles d on d.tenant_id = m.tenant_id
    where m.status in ('offen','freigegeben')
    order by m.created_at desc
    limit 60
  ) q);
end $$;

-- Beitrag anlegen oder ändern: nur ein geprüfter Laden, Rolle Admin oder Fitter.
-- Jede Änderung geht zurück auf „offen“ – die Plattform prüft neu.
create or replace function market_post_save(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare t uuid := my_verified_tenant(); i uuid; ti text; b text; l text; k text; im text; a60 text;
begin
  if t is null then raise exception 'FYF_NOT_VERIFIED'; end if;
  if not has_role(t, array['admin','fitter']) then raise exception 'FYF_DENIED'; end if;
  i := nullif(p->>'id', '')::uuid;
  ti := trim(coalesce(p->>'title', ''));
  b := nullif(trim(coalesce(p->>'body', '')), '');
  l := nullif(trim(coalesce(p->>'link', '')), '');
  im := left(nullif(p->>'img', ''), 300000);
  a60 := left(nullif(trim(coalesce(p->>'act', '')), ''), 60);
  k := case when coalesce(p->>'kind', '') in ('beitrag','neu','anzeige') then p->>'kind' else 'beitrag' end;
  if length(ti) < 3 or length(ti) > 120 then raise exception 'FYF_BAD_DATA'; end if;
  if b is not null and length(b) > 1500 then raise exception 'FYF_TOO_LONG'; end if;
  if l is not null and (length(l) > 300 or l not like 'https://%') then raise exception 'FYF_BAD_LINK'; end if;
  if i is null then
    if (select count(*) from market_posts m where m.tenant_id = t and m.created_at > now() - interval '1 day') >= 5
      then raise exception 'FYF_RATE'; end if;
    insert into market_posts (tenant_id, kind, act, title, body, img, link, ad, from_date, until_date, status)
      values (t, k, a60, ti, b, im, l, coalesce((p->>'ad')::boolean, false),
        fyf_d(p->>'from_date'), fyf_d(p->>'until_date'), 'offen')
      returning id into i;
  else
    update market_posts set kind = k, act = a60, title = ti, body = b, img = im, link = l,
      ad = coalesce((p->>'ad')::boolean, false), from_date = fyf_d(p->>'from_date'),
      until_date = fyf_d(p->>'until_date'), status = 'offen', updated_at = now()
      where id = i and tenant_id = t;
    if not found then raise exception 'FYF_DENIED'; end if;
  end if;
  perform fyf_audit(t, 'market_post', jsonb_build_object('title', ti, 'ad', coalesce((p->>'ad')::boolean, false)));
  return i;
end $$;

create or replace function market_post_del(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t uuid;
begin
  select tenant_id into t from market_posts where id = p_id;
  if t is null then raise exception 'FYF_NOT_FOUND'; end if;
  if not is_member(t) then raise exception 'FYF_DENIED'; end if;
  delete from market_posts where id = p_id;
  perform fyf_audit(t, 'market_post_del', jsonb_build_object('id', p_id));
end $$;

-- Freigeben oder ablehnen: nur die Plattform
create or replace function market_post_set(p_id uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare t uuid;
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  if p_status not in ('offen','freigegeben','abgelehnt','beendet') then raise exception 'FYF_BAD_DATA'; end if;
  select tenant_id into t from market_posts where id = p_id;
  if t is null then raise exception 'FYF_NOT_FOUND'; end if;
  update market_posts set status = p_status, checked_at = now(), updated_at = now() where id = p_id;
  perform fyf_audit(t, 'market_post_' || p_status, jsonb_build_object('id', p_id));
end $$;

revoke all on function market_post_save(jsonb) from public, anon;
revoke all on function market_post_del(uuid) from public, anon;
revoke all on function market_post_list() from public, anon;
revoke all on function market_post_set(uuid, text) from public, anon;
revoke all on function market_posts_mine() from public, anon;
revoke all on function market_feed() from public;
grant execute on function market_post_save(jsonb), market_post_del(uuid), market_post_list(),
  market_post_set(uuid, text), market_posts_mine() to authenticated;
grant execute on function market_feed() to anon, authenticated;

-- ---------- 3 Bestehende Stände einmal durchlaufen lassen ----------
-- Der Auslöser läuft jetzt mit den Produkten als Ergänzung; created_at bleibt stehen.
update tenant_state set data = data;

-- Hinweis: Wer in market_posts schreiben darf, entscheidet has_role(tenant, ['admin','fitter']).
-- „Als Anzeige kennzeichnen“ ist nur ein Feld (ad) – FYF verkauft keine Werbung und kassiert nichts.
--
-- Prüfung nach dem Einspielen:
--   select fyf_schema();                                   -- 35
--   select count(*) from fyf_products where created_at is not null;
--   select market_feed();                                  -- [] solange nichts freigegeben ist
--   select market_posts_mine();                            -- nur die eigenen Beiträge
