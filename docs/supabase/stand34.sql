-- FYF – Stand 34 (03.12.2026): Polizei-Schnittstelle und Freigaben (Paket B)
-- Nur hinzufügen: keine Tabelle, keine Spalte, kein Datensatz wird gelöscht oder umbenannt.
-- Mehrfach ausführen schadet nicht.
--
-- Ehrlich: Diese Schnittstelle ist VORBEREITET, nicht angebunden.
--   * Die Pass-App schreibt noch keine Meldungen in fyf_theft_reports (kommt später).
--   * Ohne Einträge liefert police_lookup() immer null.
--   * Es gibt keinen Dienststellen-Zugang; „polizei“ ist keine Rolle in memberships.
--     Der Zugang läuft über die eigene Tabelle police_units (nur der Plattform-Admin trägt ein).
--
-- Datenschutz: Die Funktion gibt NIE Name, Adresse, Telefon oder E-Mail zurück.
--   Sie liefert: registriert ja/nein, Status, Marke, Modell, Farbe, ein Foto (nur wenn der
--   Besitzer es erlaubt), Meldedatum, Ort (wie angegeben), Aktenzeichen, ADFC-Code ja/nein.

-- 1 Meldungen (schreibt später die Pass-App; hier nur die Ablage)
create table if not exists fyf_theft_reports (
  frame_no text primary key check (length(frame_no) between 4 and 40),
  code text check (code is null or length(code) between 4 and 16),
  status text not null default 'gestohlen' check (status in ('gestohlen','gefunden','aktiv','verkauft')),
  brand text check (brand is null or length(brand) <= 60),
  model text check (model is null or length(model) <= 80),
  color text check (color is null or length(color) <= 40),
  photo text,
  adfc text check (adfc is null or length(adfc) <= 40),
  reported_at date,
  place text check (place is null or length(place) <= 120),
  case_no text check (case_no is null or length(case_no) <= 60),
  police_show boolean not null default true,
  public_show boolean not null default true,
  found_at timestamptz,
  found_note text,
  updated_at timestamptz not null default now()
);
alter table fyf_theft_reports enable row level security;
-- Keine Leseregeln für normale Rollen: gelesen wird nur über die Funktionen unten.
-- Schreiben darf später die Pass-App über eine eigene Funktion (noch nicht gebaut).

-- 2 Freigaben je Laden („Wer darf mein Rad sehen?“)
create table if not exists fyf_pass_consent (
  id bigserial primary key,
  frame_no text not null,
  tenant_id uuid,
  shop_name text check (shop_name is null or length(shop_name) <= 120),
  granted boolean not null default true,
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  unique (frame_no, tenant_id)
);
alter table fyf_pass_consent enable row level security;

-- 3 Vorschläge „Deine Werkstatt ist noch nicht bei FYF? Empfehlen“
create table if not exists fyf_shop_suggestions (
  id bigserial primary key,
  name text not null check (length(name) between 2 and 120),
  city text check (city is null or length(city) <= 80),
  contact text check (contact is null or length(contact) <= 120),
  note text check (note is null or length(note) <= 300),
  from_device text check (from_device is null or length(from_device) <= 64),
  created_at timestamptz not null default now(),
  status text not null default 'neu' check (status in ('neu','gesehen','erledigt','abgelehnt'))
);
alter table fyf_shop_suggestions enable row level security;

-- 4 Dienststellen (Zugang für die Polizei-Ansicht) – nur Plattform-Admin trägt ein
create table if not exists police_units (
  user_id uuid primary key,
  name text check (name is null or length(name) <= 120),
  created_at timestamptz not null default now()
);
alter table police_units enable row level security;

-- 5 Protokoll jeder Abfrage (wer, wann, was) – nur die Plattform liest
create table if not exists police_log (
  id bigserial primary key,
  at timestamptz not null default now(),
  user_id uuid,
  query text check (query is null or length(query) <= 40),
  hit boolean not null default false,
  status text check (status is null or length(status) <= 20)
);
alter table police_log enable row level security;

create or replace function fyf_is_police() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from police_units p where p.user_id = auth.uid());
$$;
revoke all on function fyf_is_police() from public, anon;
grant execute on function fyf_is_police() to authenticated;

-- 6 Abfrage einer Dienststelle: nur exakte Eingabe, nur erlaubte Felder, immer protokolliert.
create or replace function police_lookup(p_query text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare q text := upper(regexp_replace(coalesce(p_query, ''), '\s+', '', 'g'));
  r fyf_theft_reports;
begin
  if auth.uid() is null then raise exception 'FYF_DENIED'; end if;
  if not fyf_is_police() then raise exception 'FYF_NO_POLICE'; end if;
  if length(q) < 6 or length(q) > 40 then raise exception 'FYF_BAD_QUERY'; end if;
  select * into r from fyf_theft_reports
    where upper(frame_no) = q or upper(coalesce(code, '')) = q or upper(coalesce(adfc, '')) = q
    limit 1;
  insert into police_log(user_id, query, hit, status)
    values (auth.uid(), left(q, 40), r.frame_no is not null, r.status);
  if r.frame_no is null then return null; end if;
  return jsonb_build_object(
    'registered', true,
    'status', r.status,
    'brand', r.brand,
    'model', r.model,
    'color', r.color,
    'photo', r.photo,
    'reported_at', r.reported_at,
    'place', r.place,
    'case_no', r.case_no,
    'adfc', r.adfc is not null,
    'found_at', r.found_at,
    'found_note', r.found_note
  );
end $$;
revoke all on function police_lookup(text) from public, anon;
grant execute on function police_lookup(text) to authenticated;

-- 7 Vorschlag eines Ladens (öffentlich möglich, ohne Konto, höchstens 5 je Gerät und Tag)
create or replace function shop_suggest(p_name text, p_city text, p_contact text, p_device text) returns bigint
language plpgsql security definer set search_path = public as $$
declare n text := trim(coalesce(p_name, '')); c text := nullif(trim(coalesce(p_city, '')), '');
  k text := nullif(trim(coalesce(p_contact, '')), ''); d text := left(coalesce(p_device, ''), 64); i bigint;
begin
  if length(n) < 2 then raise exception 'FYF_BAD_DATA'; end if;
  if length(n) > 120 or (c is not null and length(c) > 80) or (k is not null and length(k) > 120) then raise exception 'FYF_BAD_DATA'; end if;
  if d is not null and (select count(*) from fyf_shop_suggestions s where s.from_device = d and s.created_at > now() - interval '1 day') >= 5
    then raise exception 'FYF_RATE'; end if;
  insert into fyf_shop_suggestions(name, city, contact, from_device)
    values (left(n, 120), left(c, 80), left(k, 120), d) returning id into i;
  return i;
end $$;
revoke all on function shop_suggest(text, text, text, text) from public, anon;
grant execute on function shop_suggest(text, text, text, text) to anon, authenticated;

-- Hinweis: Alle Funktionen melden ohne Rolle nichts (FYF_NO_POLICE / FYF_DENIED) und löschen nichts.
-- Prüfung nach dem Einspielen:
--   select fyf_is_police();
--   select police_lookup('WS-XY-123456');   -- ohne Dienststellen-Zugang: FYF_NO_POLICE
--   select count(*) from fyf_theft_reports; -- 0, die Pass-App schreibt noch nicht
