-- FYF – Stand 37 (06.12.2026): Community-Touren – Touren veröffentlichen, finden, laden, melden
-- Voraussetzung: start.sql bis stand36.sql wurden schon ausgeführt.
-- Ausführen: GitHub → Actions → „Datenbank aktualisieren“ (oder Supabase → SQL Editor). Mehrfach ausführen schadet nicht.
--
-- Es wird nur hinzugefügt: neue Tabellen public_routes und route_reports, keine bestehenden Daten werden geändert.
-- Datenschutz:
--   * Ohne Konto, ohne Namen: Besitzer ist nur eine zufällige Geräte-Kennung (wie bei den News-Posts).
--   * Die Geräte-Kennung wird nie ausgegeben. Löschen kann nur dasselbe Gerät.
--   * Start und Ziel kürzt die App vor dem Hochladen um ca. 500 m (Wohnort schützen) – voreingestellt.
--   * Direkt sichtbar (kein Freigabe-Warten); 3 Meldungen von verschiedenen Geräten blenden eine Tour aus.
--     Die Plattform kann Touren in Supabase → Table editor → public_routes → hidden wieder ein- oder ausblenden.
--   * Je Gerät höchstens 20 Veröffentlichungen am Tag.

create table if not exists public_routes (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  device text not null check (length(device) between 8 and 64),
  name text not null check (length(name) between 1 and 80),
  descr text check (descr is null or length(descr) <= 500),
  prof text not null default 'trekking' check (prof in ('fastbike','fastbike-lowtraffic','gravel','mtb','trekking','safety')),
  km numeric not null check (km > 0 and km < 2000),
  up integer not null default 0 check (up >= 0 and up < 60000),
  asph smallint check (asph is null or (asph >= 0 and asph <= 100)),
  pts jsonb not null,
  lat double precision not null check (lat between -90 and 90),
  lon double precision not null check (lon between -180 and 180),
  dl integer not null default 0,
  reports integer not null default 0,
  hidden boolean not null default false
);
create index if not exists public_routes_pos_i on public_routes (lat, lon) where not hidden;
create index if not exists public_routes_dev_i on public_routes (device, created_at desc);
alter table public_routes enable row level security;   -- keine Policies: Zugriff nur über die Funktionen unten

create table if not exists route_reports (
  route_id uuid not null references public_routes(id) on delete cascade,
  device text not null check (length(device) between 8 and 64),
  created_at timestamptz not null default now(),
  primary key (route_id, device)
);
alter table route_reports enable row level security;

-- Tour veröffentlichen. pts = [[lat,lon,höhe|null], …], 2 bis 3000 Punkte.
create or replace function route_publish(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare dv text := trim(coalesce(p->>'device','')); nm text := trim(coalesce(p->>'name',''));
  pr text := coalesce(nullif(p->>'prof',''),'trekking'); pt jsonb := p->'pts'; n int; i uuid; f jsonb;
begin
  if dv !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'FYF_DEVICE'; end if;
  if length(nm) < 1 or length(nm) > 80 then raise exception 'FYF_NAME'; end if;
  if jsonb_typeof(pt) <> 'array' then raise exception 'FYF_PTS'; end if;
  n := jsonb_array_length(pt);
  if n < 2 or n > 3000 or length(pt::text) > 250000 then raise exception 'FYF_PTS'; end if;
  if exists (select 1 from jsonb_array_elements(pt) e
             where jsonb_typeof(e) <> 'array' or jsonb_typeof(e->0) <> 'number' or jsonb_typeof(e->1) <> 'number'
                or (e->>0)::float8 not between -90 and 90 or (e->>1)::float8 not between -180 and 180) then
    raise exception 'FYF_PTS'; end if;
  if (select count(*) from public_routes where device = dv and created_at > now() - interval '1 day') >= 20 then
    raise exception 'FYF_LIMIT'; end if;
  f := pt->0;
  insert into public_routes (device, name, descr, prof, km, up, asph, pts, lat, lon)
  values (dv, nm, nullif(left(trim(coalesce(p->>'descr','')),500),''), pr,
          round(least(greatest(coalesce((p->>'km')::numeric,0),0.1),1999),1),
          least(greatest(coalesce((p->>'up')::int,0),0),59999),
          case when p ? 'asph' and jsonb_typeof(p->'asph') = 'number' then least(greatest((p->>'asph')::int,0),100) end,
          pt, (f->>0)::float8, (f->>1)::float8)
  returning id into i;
  return i;
end $$;

-- Touren in der Nähe (ohne Punkte, ohne Gerät). r_km Umkreis, optional Profil.
create or replace function route_feed(p_lat float8, p_lon float8, p_r_km float8 default 50, p_prof text default null) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(j order by d), '[]'::jsonb) from (
    select jsonb_build_object('id', r.id, 'created_at', r.created_at, 'name', r.name, 'descr', r.descr, 'prof', r.prof,
             'km', r.km, 'up', r.up, 'asph', r.asph, 'lat', r.lat, 'lon', r.lon, 'dl', r.dl) as j,
           ((r.lat - p_lat)^2 + ((r.lon - p_lon) * cos(radians(p_lat)))^2) as d
    from public_routes r
    where not r.hidden
      and r.lat between p_lat - least(greatest(p_r_km,1),300) / 111.0 and p_lat + least(greatest(p_r_km,1),300) / 111.0
      and r.lon between p_lon - least(greatest(p_r_km,1),300) / (111.0 * greatest(cos(radians(p_lat)),0.2))
                    and p_lon + least(greatest(p_r_km,1),300) / (111.0 * greatest(cos(radians(p_lat)),0.2))
      and (p_prof is null or p_prof = '' or r.prof = p_prof)
    order by d
    limit 60
  ) q
$$;

-- Eine Tour mit allen Punkten laden (zählt Downloads)
create or replace function route_get(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare j jsonb;
begin
  update public_routes set dl = dl + 1 where id = p_id and not hidden;
  select jsonb_build_object('id', id, 'created_at', created_at, 'name', name, 'descr', descr, 'prof', prof,
           'km', km, 'up', up, 'asph', asph, 'pts', pts, 'dl', dl) into j
    from public_routes where id = p_id and not hidden;
  return j;
end $$;

-- Eigene veröffentlichte Touren (nur über die Geräte-Kennung)
create or replace function route_mine(p_device text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'created_at', created_at, 'name', name, 'km', km, 'dl', dl,
           'hidden', hidden, 'reports', reports) order by created_at desc), '[]'::jsonb)
    from public_routes where device = trim(coalesce(p_device,'')) and length(trim(coalesce(p_device,''))) >= 8
$$;

create or replace function route_del(p_id uuid, p_device text) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public_routes where id = p_id and device = trim(coalesce(p_device,'')) and length(trim(coalesce(p_device,''))) >= 8;
  if not found then raise exception 'FYF_DENIED'; end if;
end $$;

-- Melden: je Gerät einmal; ab 3 Meldungen ausgeblendet
create or replace function route_report(p_id uuid, p_device text) returns void
language plpgsql security definer set search_path = public as $$
declare dv text := trim(coalesce(p_device,''));
begin
  if dv !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'FYF_DEVICE'; end if;
  if not exists (select 1 from public_routes where id = p_id) then raise exception 'FYF_NOT_FOUND'; end if;
  insert into route_reports (route_id, device) values (p_id, dv) on conflict do nothing;
  if found then
    update public_routes set reports = reports + 1, hidden = (reports + 1 >= 3) or hidden where id = p_id;
  end if;
end $$;

revoke all on function route_publish(jsonb) from public;
revoke all on function route_feed(float8, float8, float8, text) from public;
revoke all on function route_get(uuid) from public;
revoke all on function route_mine(text) from public;
revoke all on function route_del(uuid, text) from public;
revoke all on function route_report(uuid, text) from public;
grant execute on function route_publish(jsonb) to anon, authenticated;
grant execute on function route_feed(float8, float8, float8, text) to anon, authenticated;
grant execute on function route_get(uuid) to anon, authenticated;
grant execute on function route_mine(text) to anon, authenticated;
grant execute on function route_del(uuid, text) to anon, authenticated;
grant execute on function route_report(uuid, text) to anon, authenticated;
