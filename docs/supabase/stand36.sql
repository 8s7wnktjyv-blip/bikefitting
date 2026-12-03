-- FYF – Stand 36 (03.12.2026): News – Influencer, Firmen und Läden posten selbst
-- Plan: docs/NEWSFEED-PLAN.md – „News“ im Pass, Posten ohne Konto, Link von Instagram oder Website
-- Voraussetzung: start.sql bis stand35.sql wurden schon ausgeführt.
-- Ausführen: Supabase → SQL Editor → diesen Text einfügen → Run. Mehrfach ausführen schadet nicht.
--
-- Es wird nur hinzugefügt: keine Tabelle, keine Spalte, kein Datensatz wird gelöscht oder umbenannt.
-- Neu an market_posts: creator, handle, source, device, price – Art „Angebot“ (Läden), tenant_id darf
-- leer sein (Influencer haben keinen Laden). Geschrieben wird über creator_post_save() (App) und
-- market_post_save() (Laden in der Software), gelesen über creator_posts_mine() und market_feed().
--
-- Ehrlich:
--   * Posten in der App ist ohne Konto möglich (wie „Wünsch dir was“): je Gerät höchstens 3 am Tag.
--   * Öffentlich erscheint ein Post erst nach der Freigabe durch die Plattform (status).
--   * Der Link ist Pflicht (Instagram, YouTube, TikTok, Facebook oder eigene Website) – es wird
--     nichts von Instagram eingebettet, kein fremdes Skript geladen, nichts nachgeladen.
--   * Angebote (Art „Angebot“ mit Preis) dürfen nur Läden posten; Beschreibung ohne Gewähr,
--     Kauf und Bezahlung laufen direkt beim Laden.
--   * FYF verkauft keine Werbung und verwahrt kein Geld. „Anzeige“ ist nur eine Kennzeichnung.

-- ---------- 1 Felder für Influencer, Firmen und Angebote ----------
alter table market_posts alter column tenant_id drop not null;
alter table market_posts add column if not exists creator text
  check (creator is null or length(creator) <= 80);
alter table market_posts add column if not exists handle text
  check (handle is null or length(handle) <= 60);
alter table market_posts add column if not exists source text
  check (source is null or source in ('instagram','website','youtube','tiktok','facebook'));
alter table market_posts add column if not exists device text
  check (device is null or length(device) <= 64);
alter table market_posts add column if not exists price numeric
  check (price is null or price >= 0);
create index if not exists market_posts_device_i on market_posts (device, created_at desc);

-- Art „Angebot“ zulassen (nur die Prüfregel wird ersetzt, keine Daten)
do $$ declare cn text; cd text;
begin
  if to_regclass('public.market_posts') is null then return; end if;
  select c.conname, pg_get_constraintdef(c.oid) into cn, cd
    from pg_constraint c
    where c.conrelid = 'public.market_posts'::regclass and c.contype = 'c'
      and pg_get_constraintdef(c.oid) ilike '%beitrag%'
    limit 1;
  if cn is null then return; end if;
  if cd ilike '%angebot%' then return; end if;
  execute format('alter table market_posts drop constraint %I', cn);
  execute 'alter table market_posts add constraint market_posts_kind_check check (kind in (''beitrag'',''neu'',''anzeige'',''angebot''))';
end $$;

-- ---------- 2 Öffentlicher Newsfeed: Läden, Marken, Creator und Angebote ----------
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
      and (m.tenant_id is null or t.verified)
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
      'from_date', m.from_date, 'until_date', m.until_date, 'price', m.price) as j,
      m.created_at as at
    from market_posts m where is_member(m.tenant_id) order by m.created_at desc limit 40
  ) q
$$;

-- Die Plattform sieht, was auf Freigabe wartet – auch Beiträge von Creatorn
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
    order by m.created_at desc
    limit 60
  ) q);
end $$;

-- ---------- 3 Laden postet in der Software: Beitrag, Anzeige oder Angebot ----------
-- Beitrag anlegen oder ändern: nur ein geprüfter Laden, Rolle Admin oder Fitter.
-- Jede Änderung geht zurück auf „offen“ – die Plattform prüft neu. „Angebot“ nur mit Preis.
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
  im := left(nullif(p->>'img', ''), 300000);
  a60 := left(nullif(trim(coalesce(p->>'act', '')), ''), 60);
  pr := case when coalesce(p->>'price', '') ~ '^\d+(\.\d+)?$' then (p->>'price')::numeric end;
  k := case when coalesce(p->>'kind', '') in ('beitrag','neu','anzeige','angebot') then p->>'kind' else 'beitrag' end;
  if length(ti) < 3 or length(ti) > 120 then raise exception 'FYF_BAD_DATA'; end if;
  if b is not null and length(b) > 1500 then raise exception 'FYF_TOO_LONG'; end if;
  if l is not null and (length(l) > 300 or l not like 'https://%') then raise exception 'FYF_BAD_LINK'; end if;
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
      until_date = fyf_d(p->>'until_date'), status = 'offen', updated_at = now()
      where id = i and tenant_id = t;
    if not found then raise exception 'FYF_DENIED'; end if;
  end if;
  perform fyf_audit(t, 'market_post', jsonb_build_object('title', ti, 'kind', k));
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
  update market_posts set status = p_status, checked_at = now(), updated_at = now() where id = p_id;
  if not found then raise exception 'FYF_NOT_FOUND'; end if;
  if t is not null then
    perform fyf_audit(t, 'market_post_' || p_status, jsonb_build_object('id', p_id));
  end if;
end $$;

-- ---------- 4 Posten in der App: Influencer und Firmen, ohne Konto ----------
-- Höchstens 3 je Gerät und Tag. Link ist Pflicht und wird geprüft (nur https, keine Skripte).
-- Angebote (mit Preis) posten nur Läden in der Software – hier nur Beitrag oder Kurznews.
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
  im := left(nullif(p->>'img', ''), 300000);
  hd := left(nullif(trim(coalesce(p->>'handle', '')), ''), 60);
  l := nullif(trim(coalesce(p->>'link', '')), '');
  if l is null or length(l) > 300 or l not like 'https://%' then raise exception 'FYF_BAD_LINK'; end if;
  src := case
    when l like 'https://instagram.com/%' or l like 'https://www.instagram.com/%' then 'instagram'
    when l like 'https://youtu.be/%' or l like 'https://www.youtube.com/%' or l like 'https://youtube.com/%' then 'youtube'
    when l like 'https://www.tiktok.com/%' or l like 'https://tiktok.com/%' then 'tiktok'
    when l like 'https://www.facebook.com/%' or l like 'https://facebook.com/%' or l like 'https://fb.com/%' then 'facebook'
    else 'website' end;
  if (select count(*) from market_posts m where m.device = dvc and m.created_at > now() - interval '1 day') >= 3
    then raise exception 'FYF_RATE'; end if;
  insert into market_posts (tenant_id, creator, handle, source, device, kind, title, body, img, link, ad, status)
    values (null, cr, hd, src, dvc,
      case when coalesce(p->>'kind', '') in ('beitrag','neu') then p->>'kind' else 'beitrag' end,
      ti, b, im, l, coalesce((p->>'ad')::boolean, false), 'offen')
    returning id into i;
  return i;
end $$;

-- Eigene Posts auf diesem Gerät – mit Status, damit der Creator „wird geprüft“ sieht
create or replace function creator_posts_mine(p_device text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(j order by at desc), '[]'::jsonb) from (
    select jsonb_build_object('id', m.id, 'created_at', m.created_at, 'title', m.title,
      'status', m.status, 'source', m.source, 'link', m.link, 'ad', m.ad) as j,
      m.created_at as at
    from market_posts m
    where m.tenant_id is null and m.device = nullif(trim(coalesce(p_device, '')), '')
    order by m.created_at desc limit 20
  ) q
$$;

create or replace function creator_post_del(p_id uuid, p_device text) returns void
language plpgsql security definer set search_path = public as $$
declare m record;
begin
  select id, device, tenant_id into m from market_posts where id = p_id;
  if m.id is null then raise exception 'FYF_NOT_FOUND'; end if;
  if m.tenant_id is not null or m.device is distinct from nullif(trim(coalesce(p_device, '')), '')
    then raise exception 'FYF_DENIED'; end if;
  delete from market_posts where id = p_id;
end $$;

revoke all on function creator_post_save(jsonb) from public;
revoke all on function creator_posts_mine(text) from public;
revoke all on function creator_post_del(uuid, text) from public;
grant execute on function creator_post_save(jsonb), creator_posts_mine(text),
  creator_post_del(uuid, text) to anon, authenticated;
revoke all on function market_post_save(jsonb) from public, anon;
revoke all on function market_post_del(uuid) from public, anon;
revoke all on function market_post_list() from public, anon;
revoke all on function market_post_set(uuid, text) from public, anon;
revoke all on function market_posts_mine() from public, anon;
revoke all on function market_feed() from public;
grant execute on function market_post_save(jsonb), market_post_del(uuid), market_post_list(),
  market_post_set(uuid, text), market_posts_mine() to authenticated;
grant execute on function market_feed() to anon, authenticated;

-- Hinweis: Lesen der Tabelle market_posts bleibt Mitgliedern und der Plattform vorbehalten;
-- öffentlich liest nur market_feed(). Creator-Posts haben keine Kontaktdaten und kein Konto.
--
-- Prüfung nach dem Einspielen:
--   select fyf_schema();                                    -- 36
--   select creator_post_save(jsonb_build_object('device','geraet-abc-12','creator','Rennrad Max',
--     'title','Neue Laufräder im Test','link','https://www.instagram.com/p/xyz/'));
--   select creator_posts_mine('geraet-abc-12');             -- ein Eintrag, Status offen
--   select market_feed();                                   -- noch nichts, erst nach Freigabe
