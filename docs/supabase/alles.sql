-- FYF – Fit your Frame · KOMPLETTE Datenbank (Stand 41). Automatisch erzeugt aus: start.sql media.sql team.sql netz.sql freigabe.sql pair.sql ausbau.sql feedback.sql werkstatt.sql pass.sql passport.sql funde.sql besitz.sql plattform.sql plattform2.sql stand18.sql stand19.sql stand20.sql stand21.sql stand22.sql stand23.sql stand24.sql stand25.sql station.sql stand26.sql stand27.sql stand28.sql stand29.sql stand30.sql stand31.sql stand32.sql stand33.sql stand34.sql stand35.sql stand36.sql stand37.sql stand38.sql stand39.sql stand40.sql stand41.sql
-- Nicht von Hand ändern – stattdessen die Einzeldatei ändern und tools/build-alles.sh ausführen.
-- Mehrfach ausführen schadet nicht: es wird nur ergänzt und ersetzt, keine Daten gelöscht.
-- Normal läuft das über GitHub → Actions → „Datenbank aktualisieren“ → Run workflow.

-- ===================== start.sql =====================
-- FYF – Fit your Frame · Cloud-Start (Schritt 1) für Supabase
-- STATUS: VORBEREITET, lokal mit Postgres 16 getestet, in Supabase noch NICHT ausgeführt.
--
-- Was das macht
-- * Jeder Laden (Betrieb) speichert seinen kompletten FYF-Stand als einen Datensatz (tenant_state).
-- * Jede Änderung erhöht die Versionsnummer. Wer mit einem veralteten Stand speichern will,
--   bekommt einen Konflikt statt fremde Änderungen zu überschreiben.
-- * Die letzten 30 Stände je Laden bleiben im Verlauf (tenant_state_history) als Sicherung.
-- * Zugriff nur für angemeldete Mitglieder des Ladens (Row Level Security).
--   Schreiben geht nur über die Funktionen create_tenant und save_state.
--
-- Ausführen: Supabase → SQL Editor → diesen Text einfügen → Run.
-- Schritt 2 (später): Aufteilung auf einzelne Tabellen laut schema.sql. tenants/memberships sind dort gleich aufgebaut.

create extension if not exists pgcrypto;

create table if not exists tenants (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists memberships (
  user_id uuid not null references auth.users(id) on delete cascade,
  tenant_id uuid not null references tenants(id) on delete cascade,
  role text not null check (role in ('admin','fitter','mitarbeiter')),
  primary key (user_id, tenant_id)
);

create or replace function is_member(t uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from memberships m where m.user_id = auth.uid() and m.tenant_id = t);
$$;

create or replace function has_role(t uuid, roles text[]) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from memberships m where m.user_id = auth.uid() and m.tenant_id = t and m.role = any(roles));
$$;

create table if not exists tenant_state (
  tenant_id uuid primary key references tenants(id) on delete cascade,
  data jsonb not null,
  version int not null default 1,
  updated_at timestamptz not null default now(),
  updated_by uuid
);

create table if not exists tenant_state_history (
  id bigserial primary key,
  tenant_id uuid not null references tenants(id) on delete cascade,
  version int not null,
  data jsonb not null,
  saved_at timestamptz not null default now(),
  saved_by uuid
);
create index if not exists tenant_state_history_t on tenant_state_history (tenant_id, version desc);

alter table tenants enable row level security;
alter table memberships enable row level security;
alter table tenant_state enable row level security;
alter table tenant_state_history enable row level security;

drop policy if exists tenant_read on tenants;
create policy tenant_read on tenants for select using (is_member(id));
drop policy if exists own_membership on memberships;
create policy own_membership on memberships for select using (user_id = auth.uid() or has_role(tenant_id, array['admin']));
drop policy if exists state_read on tenant_state;
create policy state_read on tenant_state for select using (is_member(tenant_id));
drop policy if exists history_read on tenant_state_history;
create policy history_read on tenant_state_history for select using (has_role(tenant_id, array['admin']));
-- Keine insert/update/delete-Regeln: direkte Schreibzugriffe sind damit gesperrt.

-- Ersten Laden anlegen: der angemeldete Nutzer wird Admin. Hat er schon einen Laden, kommt dessen id zurück.
create or replace function create_tenant(p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare t uuid;
begin
  if auth.uid() is null then raise exception 'FYF_NOT_AUTHENTICATED'; end if;
  select tenant_id into t from memberships where user_id = auth.uid() limit 1;
  if t is not null then return t; end if;
  insert into tenants(name) values (coalesce(nullif(trim(p_name), ''), 'Mein Laden')) returning id into t;
  insert into memberships(user_id, tenant_id, role) values (auth.uid(), t, 'admin');
  return t;
end $$;

-- Stand speichern. p_expected = Version, auf der die Änderung beruht (0 = noch nichts in der Cloud).
-- Gibt die neue Version zurück oder bricht mit FYF_CONFLICT <aktuelle Version> ab.
create or replace function save_state(p_tenant uuid, p_data jsonb, p_expected int) returns int
language plpgsql security definer set search_path = public as $$
declare v int;
begin
  if auth.uid() is null or not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'FYF_BAD_DATA'; end if;
  select version into v from tenant_state where tenant_id = p_tenant for update;
  if v is null then
    if coalesce(p_expected, 0) <> 0 then raise exception 'FYF_CONFLICT 0'; end if;
    insert into tenant_state(tenant_id, data, version, updated_by) values (p_tenant, p_data, 1, auth.uid());
    return 1;
  end if;
  if p_expected is distinct from v then raise exception 'FYF_CONFLICT %', v; end if;
  insert into tenant_state_history(tenant_id, version, data, saved_by)
    select tenant_id, version, data, updated_by from tenant_state where tenant_id = p_tenant;
  delete from tenant_state_history h where h.tenant_id = p_tenant
    and h.id not in (select id from tenant_state_history where tenant_id = p_tenant order by version desc limit 30);
  update tenant_state set data = p_data, version = v + 1, updated_at = now(), updated_by = auth.uid() where tenant_id = p_tenant;
  return v + 1;
end $$;

revoke all on function create_tenant(text) from public, anon;
revoke all on function save_state(uuid, jsonb, int) from public, anon;
grant execute on function create_tenant(text) to authenticated;
grant execute on function save_state(uuid, jsonb, int) to authenticated;

-- Leserechte für angemeldete Nutzer. Neue Supabase-Projekte vergeben diese nicht mehr automatisch.
-- Was jemand tatsächlich sieht, begrenzen weiterhin die Regeln (RLS) oben.
grant usage on schema public to authenticated;
grant select on tenants, memberships, tenant_state, tenant_state_history to authenticated;

-- ===================== media.sql =====================
-- FYF – Fit your Frame · Cloud-Speicher für Fotos und Videos (Schritt 2)
-- Voraussetzung: start.sql wurde schon ausgeführt.
-- Ausführen: Supabase → SQL Editor → diesen Text einfügen → Run. Mehrfach ausführen schadet nicht.
--
-- Was das macht
-- * Legt den privaten Speicher „media“ an (nicht öffentlich, max. 50 MB je Datei – Grenze im Free-Plan).
-- * Dateien liegen unter <Laden-ID>/<Datei-ID>. Zugriff nur für angemeldete Mitglieder dieses Ladens.
-- * Löschen dürfen nur Admin und Fitter (wie in der App).

insert into storage.buckets (id, name, public, file_size_limit)
values ('media', 'media', false, 52428800)
on conflict (id) do update set public = false, file_size_limit = 52428800;

create or replace function public.fyf_media_member(p_folder text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from memberships m where m.user_id = auth.uid() and m.tenant_id::text = p_folder);
$$;

create or replace function public.fyf_media_can_delete(p_folder text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from memberships m where m.user_id = auth.uid() and m.tenant_id::text = p_folder and m.role in ('admin','fitter'));
$$;

revoke all on function public.fyf_media_member(text) from public, anon;
revoke all on function public.fyf_media_can_delete(text) from public, anon;
grant execute on function public.fyf_media_member(text) to authenticated;
grant execute on function public.fyf_media_can_delete(text) to authenticated;

drop policy if exists fyf_media_read on storage.objects;
create policy fyf_media_read on storage.objects for select to authenticated
  using (bucket_id = 'media' and public.fyf_media_member((storage.foldername(name))[1]));

drop policy if exists fyf_media_insert on storage.objects;
create policy fyf_media_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and public.fyf_media_member((storage.foldername(name))[1]));

drop policy if exists fyf_media_update on storage.objects;
create policy fyf_media_update on storage.objects for update to authenticated
  using (bucket_id = 'media' and public.fyf_media_member((storage.foldername(name))[1]))
  with check (bucket_id = 'media' and public.fyf_media_member((storage.foldername(name))[1]));

drop policy if exists fyf_media_delete on storage.objects;
create policy fyf_media_delete on storage.objects for delete to authenticated
  using (bucket_id = 'media' and public.fyf_media_can_delete((storage.foldername(name))[1]));

-- ===================== team.sql =====================
-- FYF – Fit your Frame · Team und Rechte auf dem Server (Schritt 3)
-- Voraussetzung: start.sql (und media.sql) wurden schon ausgeführt.
-- Ausführen: Supabase → SQL Editor → diesen Text einfügen → Run. Mehrfach ausführen schadet nicht.
-- Wird start.sql später noch einmal ausgeführt, danach auch diese Datei erneut ausführen
-- (start.sql setzt save_state sonst auf die Version ohne Rechteprüfung zurück).
--
-- Was das macht
-- * Admins laden Mitarbeiter per E-Mail ein und vergeben die Rolle (admin, fitter, mitarbeiter).
--   Meldet sich die eingeladene Person mit dieser E-Mail an, ist sie automatisch im Laden.
-- * Rollen ändern und Mitglieder entfernen darf nur ein Admin. Der letzte Admin kann nicht entfernt werden.
-- * Der Server prüft beim Speichern:
--     - Ausgestellte Rechnungen dürfen von niemandem gelöscht oder inhaltlich geändert werden
--       (nur Status „bezahlt/offen/storniert“ darf sich ändern).
--     - Nur Admins dürfen Kunden und Messmittel löschen.
--     - Mitarbeiter dürfen keine Rechnungen anlegen, stornieren oder als bezahlt markieren.
--   Grenzen: Weitere Rechte (z. B. Produktliste, Einstellungen) prüft weiter nur die App.
--   Feinere Rechte je Datensatz kommen mit der Aufteilung in einzelne Tabellen.
-- * Protokoll (audit_log): Einladungen, Rollenwechsel, Entfernen und jede gespeicherte Version.
--   Lesen dürfen nur Admins. Niemand kann Einträge ändern oder löschen.

create table if not exists invitations (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  email text not null check (email = lower(trim(email)) and position('@' in email) > 1),
  role text not null check (role in ('admin','fitter','mitarbeiter')),
  invited_by uuid,
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  accepted_by uuid,
  unique (tenant_id, email)
);

create table if not exists audit_log (
  id bigserial primary key,
  tenant_id uuid not null references tenants(id) on delete cascade,
  at timestamptz not null default now(),
  user_id uuid,
  action text not null,
  detail jsonb
);
create index if not exists audit_log_t on audit_log (tenant_id, at desc);

alter table invitations enable row level security;
alter table audit_log enable row level security;
drop policy if exists invite_read on invitations;
create policy invite_read on invitations for select using (has_role(tenant_id, array['admin']));
drop policy if exists audit_read on audit_log;
create policy audit_read on audit_log for select using (has_role(tenant_id, array['admin']));
grant select on invitations, audit_log to authenticated;
-- Keine insert/update/delete-Regeln: geschrieben wird nur über die Funktionen unten.

create or replace function fyf_audit(p_tenant uuid, p_action text, p_detail jsonb) returns void
language sql security definer set search_path = public as $$
  insert into audit_log(tenant_id, user_id, action, detail) values (p_tenant, auth.uid(), p_action, p_detail);
$$;

create or replace function fyf_my_email() returns text
language sql stable security definer set search_path = public, auth as $$
  select lower(email) from auth.users where id = auth.uid();
$$;

-- Mitarbeiter einladen (nur Admin). Gibt die Einladungs-ID zurück.
create or replace function invite_member(p_tenant uuid, p_email text, p_role text) returns uuid
language plpgsql security definer set search_path = public, auth as $$
declare e text := lower(trim(coalesce(p_email, ''))); i uuid;
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  if p_role not in ('admin','fitter','mitarbeiter') then raise exception 'FYF_BAD_ROLE'; end if;
  if e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'FYF_BAD_EMAIL'; end if;
  if exists (select 1 from memberships m join auth.users u on u.id = m.user_id where m.tenant_id = p_tenant and lower(u.email) = e)
    then raise exception 'FYF_ALREADY_MEMBER'; end if;
  insert into invitations(tenant_id, email, role, invited_by) values (p_tenant, e, p_role, auth.uid())
    on conflict (tenant_id, email) do update set role = excluded.role, invited_by = excluded.invited_by, created_at = now(), accepted_at = null, accepted_by = null
    returning id into i;
  perform fyf_audit(p_tenant, 'invite', jsonb_build_object('email', e, 'role', p_role));
  return i;
end $$;

create or replace function revoke_invite(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t uuid; e text;
begin
  select tenant_id, email into t, e from invitations where id = p_id and accepted_at is null;
  if t is null or not has_role(t, array['admin']) then raise exception 'FYF_DENIED'; end if;
  delete from invitations where id = p_id;
  perform fyf_audit(t, 'invite_revoke', jsonb_build_object('email', e));
end $$;

-- Nach der Anmeldung aufrufen: nimmt offene Einladungen für die eigene E-Mail an.
-- Eine Person gehört (vorerst) zu genau einem Laden. Ist sie schon Mitglied, bleibt die Einladung offen.
create or replace function accept_invites() returns uuid
language plpgsql security definer set search_path = public as $$
declare e text := fyf_my_email(); inv record;
begin
  if auth.uid() is null or e is null then return null; end if;
  if exists (select 1 from memberships where user_id = auth.uid()) then return null; end if;
  select * into inv from invitations where email = e and accepted_at is null order by created_at desc limit 1;
  if inv.id is null then return null; end if;
  insert into memberships(user_id, tenant_id, role) values (auth.uid(), inv.tenant_id, inv.role);
  update invitations set accepted_at = now(), accepted_by = auth.uid() where id = inv.id;
  perform fyf_audit(inv.tenant_id, 'join', jsonb_build_object('email', e, 'role', inv.role));
  return inv.tenant_id;
end $$;

-- Team-Liste: alle Mitglieder sehen ihre Kollegen (E-Mail und Rolle).
create or replace function list_members(p_tenant uuid) returns table(user_id uuid, email text, role text, is_me boolean)
language sql stable security definer set search_path = public, auth as $$
  select m.user_id, u.email::text, m.role, m.user_id = auth.uid()
  from memberships m join auth.users u on u.id = m.user_id
  where m.tenant_id = p_tenant and is_member(p_tenant)
  order by (m.role = 'admin') desc, u.email;
$$;

create or replace function set_member_role(p_tenant uuid, p_user uuid, p_role text) returns void
language plpgsql security definer set search_path = public as $$
declare old text;
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  if p_role not in ('admin','fitter','mitarbeiter') then raise exception 'FYF_BAD_ROLE'; end if;
  select role into old from memberships where tenant_id = p_tenant and user_id = p_user for update;
  if old is null then raise exception 'FYF_NOT_FOUND'; end if;
  if old = 'admin' and p_role <> 'admin' and (select count(*) from memberships where tenant_id = p_tenant and role = 'admin') <= 1
    then raise exception 'FYF_LAST_ADMIN'; end if;
  update memberships set role = p_role where tenant_id = p_tenant and user_id = p_user;
  perform fyf_audit(p_tenant, 'role', jsonb_build_object('user', p_user, 'from', old, 'to', p_role));
end $$;

create or replace function remove_member(p_tenant uuid, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare old text;
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  select role into old from memberships where tenant_id = p_tenant and user_id = p_user for update;
  if old is null then raise exception 'FYF_NOT_FOUND'; end if;
  if old = 'admin' and (select count(*) from memberships where tenant_id = p_tenant and role = 'admin') <= 1
    then raise exception 'FYF_LAST_ADMIN'; end if;
  delete from memberships where tenant_id = p_tenant and user_id = p_user;
  perform fyf_audit(p_tenant, 'remove', jsonb_build_object('user', p_user, 'role', old));
end $$;

-- Prüft eine Änderung am Laden-Stand. Gibt null zurück, wenn sie erlaubt ist, sonst den Grund.
create or replace function fyf_guard(p_role text, o jsonb, n jsonb) returns text
language plpgsql immutable as $$
declare x jsonb; y jsonb;
begin
  if o is null then return null; end if;
  -- Rechnungen: für alle Rollen unveränderlich (außer Status)
  for x in select * from jsonb_array_elements(coalesce(o->'invoices', '[]'::jsonb)) loop
    select e into y from jsonb_array_elements(coalesce(n->'invoices', '[]'::jsonb)) e where e->>'id' = x->>'id' limit 1;
    if y is null then return 'Rechnung ' || coalesce(x->>'no', '?') || ' darf nicht gelöscht werden'; end if;
    if (x - 'status' - 'paidAt') <> (y - 'status' - 'paidAt') then return 'Rechnung ' || coalesce(x->>'no', '?') || ' darf nicht geändert werden'; end if;
  end loop;
  if p_role = 'admin' then return null; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(o->'customers', '[]'::jsonb)) a
             where not exists (select 1 from jsonb_array_elements(coalesce(n->'customers', '[]'::jsonb)) b where b->>'id' = a->>'id'))
    then return 'Kunden löschen darf nur ein Admin'; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(o->'tools', '[]'::jsonb)) a
             where not exists (select 1 from jsonb_array_elements(coalesce(n->'tools', '[]'::jsonb)) b where b->>'id' = a->>'id'))
    then return 'Messmittel löschen darf nur ein Admin'; end if;
  if p_role = 'mitarbeiter' and coalesce(o->'invoices', '[]'::jsonb) <> coalesce(n->'invoices', '[]'::jsonb)
    then return 'Rechnungen anlegen oder ändern darf ein Mitarbeiter nicht'; end if;
  return null;
end $$;

-- save_state wie in start.sql, zusätzlich mit Rechteprüfung und Protokoll.
create or replace function save_state(p_tenant uuid, p_data jsonb, p_expected int) returns int
language plpgsql security definer set search_path = public as $$
declare v int; r text; old jsonb; why text;
begin
  if auth.uid() is null then raise exception 'FYF_DENIED'; end if;
  select role into r from memberships where user_id = auth.uid() and tenant_id = p_tenant;
  if r is null then raise exception 'FYF_DENIED'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'FYF_BAD_DATA'; end if;
  select version, data into v, old from tenant_state where tenant_id = p_tenant for update;
  if v is null then
    if coalesce(p_expected, 0) <> 0 then raise exception 'FYF_CONFLICT 0'; end if;
    insert into tenant_state(tenant_id, data, version, updated_by) values (p_tenant, p_data, 1, auth.uid());
    perform fyf_audit(p_tenant, 'save', jsonb_build_object('version', 1));
    return 1;
  end if;
  if p_expected is distinct from v then raise exception 'FYF_CONFLICT %', v; end if;
  why := fyf_guard(r, old, p_data);
  if why is not null then raise exception 'FYF_ROLE %', why; end if;
  insert into tenant_state_history(tenant_id, version, data, saved_by)
    select tenant_id, version, data, updated_by from tenant_state where tenant_id = p_tenant;
  delete from tenant_state_history h where h.tenant_id = p_tenant
    and h.id not in (select id from tenant_state_history where tenant_id = p_tenant order by version desc limit 30);
  update tenant_state set data = p_data, version = v + 1, updated_at = now(), updated_by = auth.uid() where tenant_id = p_tenant;
  perform fyf_audit(p_tenant, 'save', jsonb_build_object('version', v + 1));
  return v + 1;
end $$;

revoke all on function fyf_audit(uuid, text, jsonb) from public, anon, authenticated;
revoke all on function fyf_my_email() from public, anon, authenticated;
revoke all on function fyf_guard(text, jsonb, jsonb) from public, anon;
revoke all on function invite_member(uuid, text, text) from public, anon;
revoke all on function revoke_invite(uuid) from public, anon;
revoke all on function accept_invites() from public, anon;
revoke all on function list_members(uuid) from public, anon;
revoke all on function set_member_role(uuid, uuid, text) from public, anon;
revoke all on function remove_member(uuid, uuid) from public, anon;
revoke all on function save_state(uuid, jsonb, int) from public, anon;
grant execute on function invite_member(uuid, text, text) to authenticated;
grant execute on function revoke_invite(uuid) to authenticated;
grant execute on function accept_invites() to authenticated;
grant execute on function list_members(uuid) to authenticated;
grant execute on function set_member_role(uuid, uuid, text) to authenticated;
grant execute on function remove_member(uuid, uuid) to authenticated;
grant execute on function save_state(uuid, jsonb, int) to authenticated;

-- ===================== netz.sql =====================
-- FYF – Fit your Frame · Händlernetzwerk (Schritt 4)
-- Voraussetzung: start.sql und team.sql wurden schon ausgeführt.
-- Ausführen: Supabase → SQL Editor → diesen Text einfügen → Run. Mehrfach ausführen schadet nicht.
--
-- Was das macht
-- 1. Lesekopie in Tabellen: Kunden, Räder, Fittings, Rechnungen und Produkte jedes Ladens werden bei jedem
--    Speichern automatisch in einzelne Tabellen kopiert (fyf_customers, fyf_bikes, fyf_sessions, fyf_invoices,
--    fyf_products). Geschrieben wird weiter nur über save_state. Lesen nur Mitglieder des Ladens.
-- 2. Händlerprofil (dealer_profiles): öffentlich sichtbar, sobald der Admin es veröffentlicht.
--    Öffentlich sind nur die Felder dieses Profils und Produkte, die ausdrücklich „öffentlich“ markiert sind.
-- 3. Anfragen (inquiries): Endkunden schicken ohne Konto eine Anfrage an einen Laden. Spam-Schutz:
--    verstecktes Feld, Längenbegrenzung, höchstens 20 Anfragen je Laden und Stunde und 3 je Absender und Tag.
--    Kontaktdaten sieht nur der Laden.
-- 4. Händlerbörse (trade_offers, trade_requests): nur für Läden, die von der Plattform geprüft wurden.
--    Kein Bezahlen, nur Angebot und Anfrage.
-- 5. Plattform-Verwaltung: Wer in platform_admins steht, prüft Läden (verified) und vergibt
--    „FYF Certified Fitter“ (certified) – nur nach echter Prüfung.
--    Dich selbst einmal eintragen (E-Mail anpassen, dann Run):
--      insert into platform_admins(user_id) select id from auth.users where lower(email) = 'deine@email.de' on conflict do nothing;

-- ---------- 1. Lesekopie ----------
create table if not exists fyf_customers (tenant_id uuid not null references tenants(id) on delete cascade, id text not null, name text, email text, phone text, since date, primary key (tenant_id, id));
create table if not exists fyf_bikes (tenant_id uuid not null references tenants(id) on delete cascade, id text not null, customer_id text, brand text, model text, type text, size text, frame_no text, km numeric, primary key (tenant_id, id));
create table if not exists fyf_sessions (tenant_id uuid not null references tenants(id) on delete cascade, id text not null, customer_id text, bike_id text, date date, type text, status text, fitter text, primary key (tenant_id, id));
create table if not exists fyf_invoices (tenant_id uuid not null references tenants(id) on delete cascade, id text not null, no text, date date, type text, status text, customer_id text, primary key (tenant_id, id));
create table if not exists fyf_products (tenant_id uuid not null references tenants(id) on delete cascade, id text not null, cat text, name text, price numeric, pub boolean not null default false, note text, primary key (tenant_id, id));

create or replace function fyf_d(t text) returns date language sql immutable as $$
  select case when t ~ '^\d{4}-\d{2}-\d{2}' then substr(t, 1, 10)::date end $$;
create or replace function fyf_n(t text) returns numeric language sql immutable as $$
  select case when t ~ '^-?\d+(\.\d+)?$' then t::numeric end $$;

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
  delete from fyf_products where tenant_id = t;
  insert into fyf_products select t, e->>'id', e->>'cat', left(e->>'name', 200), fyf_n(e->>'price'), coalesce((e->>'pub')::boolean, false), left(e->>'note', 300)
    from jsonb_array_elements(coalesce(d->'products', '[]')) e where e->>'id' is not null on conflict do nothing;
  return new;
end $$;

drop trigger if exists fyf_project_t on tenant_state;
create trigger fyf_project_t after insert or update of data on tenant_state for each row execute function fyf_project();

alter table fyf_customers enable row level security;
alter table fyf_bikes enable row level security;
alter table fyf_sessions enable row level security;
alter table fyf_invoices enable row level security;
alter table fyf_products enable row level security;
drop policy if exists r on fyf_customers; create policy r on fyf_customers for select using (is_member(tenant_id));
drop policy if exists r on fyf_bikes; create policy r on fyf_bikes for select using (is_member(tenant_id));
drop policy if exists r on fyf_sessions; create policy r on fyf_sessions for select using (is_member(tenant_id));
drop policy if exists r on fyf_invoices; create policy r on fyf_invoices for select using (is_member(tenant_id));
drop policy if exists r on fyf_products; create policy r on fyf_products for select using (is_member(tenant_id));
grant select on fyf_customers, fyf_bikes, fyf_sessions, fyf_invoices, fyf_products to authenticated;

-- Bestehende Stände einmal kopieren
update tenant_state set data = data;

-- ---------- 5. Plattform ----------
create table if not exists platform_admins (user_id uuid primary key references auth.users(id) on delete cascade);
alter table platform_admins enable row level security;
alter table tenants add column if not exists verified boolean not null default false;

create or replace function is_platform_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from platform_admins where user_id = auth.uid()) $$;

-- ---------- 2. Händlerprofil ----------
create table if not exists dealer_profiles (
  tenant_id uuid primary key references tenants(id) on delete cascade,
  slug text unique not null check (slug ~ '^[a-z0-9][a-z0-9-]{2,60}$'),
  published boolean not null default false,
  name text not null check (length(name) between 2 and 120),
  street text, zip text, city text,
  phone text, email text, web text,
  about text check (length(about) <= 1500),
  services text[] not null default '{}',
  hours text check (length(hours) <= 500),
  partner boolean not null default false,
  certified boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table dealer_profiles enable row level security;
drop policy if exists pub_read on dealer_profiles;
create policy pub_read on dealer_profiles for select using (published or is_member(tenant_id) or is_platform_admin());
grant select on dealer_profiles to anon, authenticated;

create or replace function save_profile(p_tenant uuid, p jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare s text := lower(regexp_replace(coalesce(p->>'slug', ''), '[^a-zA-Z0-9-]+', '-', 'g')); sv text[];
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  s := trim(both '-' from s);
  if s !~ '^[a-z0-9][a-z0-9-]{2,60}$' then raise exception 'FYF_BAD_SLUG'; end if;
  if exists (select 1 from dealer_profiles where slug = s and tenant_id <> p_tenant) then raise exception 'FYF_SLUG_TAKEN'; end if;
  select coalesce(array_agg(left(x, 60)), '{}') into sv from (select jsonb_array_elements_text(coalesce(p->'services', '[]')) x limit 20) q;
  insert into dealer_profiles(tenant_id, slug, published, name, street, zip, city, phone, email, web, about, services, hours, partner, updated_at)
  values (p_tenant, s, coalesce((p->>'published')::boolean, false), left(trim(p->>'name'), 120), left(p->>'street', 120), left(p->>'zip', 10), left(p->>'city', 80),
          left(p->>'phone', 40), left(p->>'email', 120), left(p->>'web', 200), left(p->>'about', 1500), sv, left(p->>'hours', 500), true, now())
  on conflict (tenant_id) do update set slug = excluded.slug, published = excluded.published, name = excluded.name, street = excluded.street, zip = excluded.zip,
    city = excluded.city, phone = excluded.phone, email = excluded.email, web = excluded.web, about = excluded.about, services = excluded.services,
    hours = excluded.hours, partner = true, updated_at = now();
  perform fyf_audit(p_tenant, 'profile', jsonb_build_object('published', coalesce((p->>'published')::boolean, false)));
  return s;
end $$;

-- Öffentliche Produkte: nur „pub“ markierte Produkte veröffentlichter Läden
-- Ansicht vorher entfernen (enthält keine Daten): stand32 erweitert sie um Spalten, sonst scheitert ein zweiter Lauf.
drop view if exists public_products;
create view public_products with (security_invoker = false) as
  select d.slug, p.id, p.cat, p.name, p.price, p.note from fyf_products p join dealer_profiles d on d.tenant_id = p.tenant_id
  where p.pub and d.published and p.price is not null;
grant select on public_products to anon, authenticated;

-- ---------- 3. Anfragen ----------
create table if not exists inquiries (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  created_at timestamptz not null default now(),
  topic text not null,
  product_id text,
  name text not null,
  contact text not null,
  message text not null,
  status text not null default 'neu' check (status in ('neu','in Arbeit','erledigt','Spam'))
);
create index if not exists inquiries_t on inquiries (tenant_id, created_at desc);
alter table inquiries enable row level security;
drop policy if exists inq_read on inquiries;
create policy inq_read on inquiries for select using (is_member(tenant_id));
grant select on inquiries to authenticated;

create or replace function submit_inquiry(p_slug text, p_topic text, p_name text, p_contact text, p_message text, p_product text default null, p_hp text default '') returns boolean
language plpgsql security definer set search_path = public as $$
declare t uuid; c text := lower(trim(coalesce(p_contact, '')));
begin
  if coalesce(p_hp, '') <> '' then return true; end if;  -- verstecktes Feld ausgefüllt: still verwerfen
  select tenant_id into t from dealer_profiles where slug = p_slug and published;
  if t is null then raise exception 'FYF_NOT_FOUND'; end if;
  if length(trim(coalesce(p_name, ''))) < 2 or length(c) < 5 or length(trim(coalesce(p_message, ''))) < 5 then raise exception 'FYF_BAD_DATA'; end if;
  if length(p_name) > 100 or length(c) > 120 or length(p_message) > 2000 or length(coalesce(p_topic, '')) > 60 then raise exception 'FYF_TOO_LONG'; end if;
  if (select count(*) from inquiries where tenant_id = t and created_at > now() - interval '1 hour') >= 20 then raise exception 'FYF_RATE'; end if;
  if (select count(*) from inquiries where tenant_id = t and lower(contact) = c and created_at > now() - interval '1 day') >= 3 then raise exception 'FYF_RATE'; end if;
  insert into inquiries(tenant_id, topic, product_id, name, contact, message)
    values (t, coalesce(nullif(trim(p_topic), ''), 'Allgemein'), left(p_product, 60), trim(p_name), trim(p_contact), trim(p_message));
  return true;
end $$;

create or replace function set_inquiry_status(p_id uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare t uuid;
begin
  select tenant_id into t from inquiries where id = p_id;
  if t is null or not is_member(t) then raise exception 'FYF_DENIED'; end if;
  update inquiries set status = p_status where id = p_id;
end $$;

-- ---------- 4. Händlerbörse ----------
create table if not exists trade_offers (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  created_at timestamptz not null default now(),
  title text not null check (length(title) between 3 and 120),
  category text not null,
  qty int not null check (qty > 0),
  price_net numeric check (price_net >= 0),
  condition text not null default 'neu' check (condition in ('neu','neu ohne OVP','Vorführware','gebraucht')),
  note text check (length(note) <= 1000),
  status text not null default 'aktiv' check (status in ('aktiv','reserviert','verkauft','beendet'))
);
create table if not exists trade_requests (
  id uuid primary key default gen_random_uuid(),
  offer_id uuid not null references trade_offers(id) on delete cascade,
  from_tenant uuid not null references tenants(id) on delete cascade,
  created_at timestamptz not null default now(),
  qty int not null check (qty > 0),
  price_net numeric check (price_net >= 0),
  message text check (length(message) <= 1000),
  status text not null default 'offen' check (status in ('offen','angenommen','abgelehnt','zurückgezogen'))
);
alter table trade_offers enable row level security;
alter table trade_requests enable row level security;

create or replace function my_verified_tenant() returns uuid
language sql stable security definer set search_path = public as $$
  select m.tenant_id from memberships m join tenants t on t.id = m.tenant_id where m.user_id = auth.uid() and t.verified limit 1 $$;

drop policy if exists offer_read on trade_offers;
create policy offer_read on trade_offers for select using (my_verified_tenant() is not null and (status in ('aktiv','reserviert') or is_member(tenant_id)));
drop policy if exists req_read on trade_requests;
create policy req_read on trade_requests for select using (is_member(from_tenant) or exists (select 1 from trade_offers o where o.id = offer_id and is_member(o.tenant_id)));
grant select on trade_offers, trade_requests to authenticated;

create or replace function trade_offer_save(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare t uuid := my_verified_tenant(); i uuid := nullif(p->>'id', '')::uuid;
begin
  if t is null or not has_role(t, array['admin','fitter']) then raise exception 'FYF_NOT_VERIFIED'; end if;
  if i is null then
    insert into trade_offers(tenant_id, title, category, qty, price_net, condition, note)
      values (t, trim(p->>'title'), coalesce(p->>'category', 'Sonstiges'), (p->>'qty')::int, fyf_n(p->>'price_net'), coalesce(p->>'condition', 'neu'), p->>'note') returning id into i;
  else
    update trade_offers set title = trim(p->>'title'), category = coalesce(p->>'category', category), qty = (p->>'qty')::int, price_net = fyf_n(p->>'price_net'),
      condition = coalesce(p->>'condition', condition), note = p->>'note', status = coalesce(p->>'status', status) where id = i and tenant_id = t;
    if not found then raise exception 'FYF_DENIED'; end if;
  end if;
  return i;
end $$;

create or replace function trade_request_send(p_offer uuid, p_qty int, p_price numeric, p_message text) returns uuid
language plpgsql security definer set search_path = public as $$
declare t uuid := my_verified_tenant(); o record; i uuid;
begin
  if t is null then raise exception 'FYF_NOT_VERIFIED'; end if;
  select * into o from trade_offers where id = p_offer and status = 'aktiv';
  if o.id is null then raise exception 'FYF_NOT_FOUND'; end if;
  if o.tenant_id = t then raise exception 'FYF_OWN_OFFER'; end if;
  insert into trade_requests(offer_id, from_tenant, qty, price_net, message) values (p_offer, t, greatest(1, p_qty), p_price, left(p_message, 1000)) returning id into i;
  return i;
end $$;

create or replace function trade_request_answer(p_id uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  select q.*, o.tenant_id as owner into r from trade_requests q join trade_offers o on o.id = q.offer_id where q.id = p_id;
  if r.id is null then raise exception 'FYF_NOT_FOUND'; end if;
  if p_status in ('angenommen','abgelehnt') and is_member(r.owner) then
    update trade_requests set status = p_status where id = p_id;
    if p_status = 'angenommen' then update trade_offers set status = 'reserviert' where id = r.offer_id and status = 'aktiv'; end if;
  elsif p_status = 'zurückgezogen' and is_member(r.from_tenant) then
    update trade_requests set status = p_status where id = p_id;
  else raise exception 'FYF_DENIED'; end if;
end $$;

-- Kontaktdaten des Gegenübers: nur wenn eine Anfrage zwischen beiden Läden besteht
create or replace function trade_contact(p_request uuid) returns table(name text, city text, phone text, email text)
language sql stable security definer set search_path = public as $$
  select coalesce(d.name, t.name), d.city, d.phone, d.email
  from trade_requests q join trade_offers o on o.id = q.offer_id
  join tenants t on t.id = case when is_member(o.tenant_id) then q.from_tenant else o.tenant_id end
  left join dealer_profiles d on d.tenant_id = t.id
  where q.id = p_request and (is_member(o.tenant_id) or is_member(q.from_tenant)) $$;

create or replace function trade_names() returns table(tenant_id uuid, name text, city text)
language sql stable security definer set search_path = public as $$
  select t.id, coalesce(d.name, t.name), d.city from tenants t left join dealer_profiles d on d.tenant_id = t.id
  where my_verified_tenant() is not null and t.verified $$;

-- ---------- 5. Plattform-Verwaltung ----------
create or replace function platform_tenants() returns table(id uuid, name text, verified boolean, certified boolean, published boolean, slug text, members int, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select t.id, t.name, t.verified, coalesce(d.certified, false), coalesce(d.published, false), d.slug,
         (select count(*)::int from memberships m where m.tenant_id = t.id), t.created_at
  from tenants t left join dealer_profiles d on d.tenant_id = t.id where is_platform_admin() order by t.created_at desc $$;

create or replace function platform_set(p_tenant uuid, p_field text, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  if p_field = 'verified' then update tenants set verified = p_on where id = p_tenant;
  elsif p_field = 'certified' then update dealer_profiles set certified = p_on where tenant_id = p_tenant;
  else raise exception 'FYF_BAD_DATA'; end if;
  perform fyf_audit(p_tenant, 'platform_' || p_field, jsonb_build_object('on', p_on));
end $$;

create or replace function my_platform_state() returns table(verified boolean, platform_admin boolean)
language sql stable security definer set search_path = public as $$
  select coalesce((select t.verified from memberships m join tenants t on t.id = m.tenant_id where m.user_id = auth.uid() limit 1), false), is_platform_admin() $$;

-- ---------- Rechte ----------
revoke all on function fyf_project() from public, anon, authenticated;
revoke all on function save_profile(uuid, jsonb) from public, anon;
revoke all on function set_inquiry_status(uuid, text) from public, anon;
revoke all on function trade_offer_save(jsonb) from public, anon;
revoke all on function trade_request_send(uuid, int, numeric, text) from public, anon;
revoke all on function trade_request_answer(uuid, text) from public, anon;
revoke all on function trade_contact(uuid) from public, anon;
revoke all on function trade_names() from public, anon;
revoke all on function platform_tenants() from public, anon;
revoke all on function platform_set(uuid, text, boolean) from public, anon;
revoke all on function my_platform_state() from public, anon;
grant execute on function submit_inquiry(text, text, text, text, text, text, text) to anon, authenticated;
grant execute on function save_profile(uuid, jsonb), set_inquiry_status(uuid, text), trade_offer_save(jsonb),
  trade_request_send(uuid, int, numeric, text), trade_request_answer(uuid, text), trade_contact(uuid), trade_names(),
  platform_tenants(), platform_set(uuid, text, boolean), my_platform_state() to authenticated;
grant execute on function is_member(uuid), is_platform_admin(), my_verified_tenant() to anon, authenticated;

-- ===================== freigabe.sql =====================
-- FYF – Fit your Frame · Kostenvoranschlag per Link freigeben (Schritt 5)
-- Voraussetzung: start.sql, team.sql und netz.sql wurden schon ausgeführt.
-- Ausführen: Supabase → SQL Editor → diesen Text einfügen → Run. Mehrfach ausführen schadet nicht.
--
-- Was das macht
-- * Der Laden stellt einen Kostenvoranschlag als Link bereit (kva_publish). Der Link enthält einen zufälligen,
--   nicht erratbaren Schlüssel (32 Zeichen) und gilt 30 Tage.
-- * Der Kunde öffnet den Link ohne Konto, sieht Laden, Fahrrad und Positionen und tippt „Freigeben“ oder „Ablehnen“.
--   Eine Antwort ist nur einmal möglich.
-- * Im Link stehen keine Telefonnummer und keine E-Mail des Kunden.
-- * Die Antworten liest nur der Laden (RLS).

create table if not exists kva_links (
  token text primary key,
  tenant_id uuid not null references tenants(id) on delete cascade,
  wo_id text not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '30 days',
  decision text check (decision in ('freigegeben','abgelehnt')),
  decided_at timestamptz,
  decided_name text,
  note text
);
create index if not exists kva_links_t on kva_links (tenant_id, created_at desc);
alter table kva_links enable row level security;
drop policy if exists kva_read on kva_links;
create policy kva_read on kva_links for select using (is_member(tenant_id));
grant select on kva_links to authenticated;

create or replace function kva_publish(p_tenant uuid, p_wo text, p_payload jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare tk text := replace(gen_random_uuid()::text, '-', '');
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 20000 then raise exception 'FYF_BAD_DATA'; end if;
  delete from kva_links where tenant_id = p_tenant and wo_id = p_wo and decision is null;
  insert into kva_links(token, tenant_id, wo_id, payload) values (tk, p_tenant, left(p_wo, 60), p_payload);
  perform fyf_audit(p_tenant, 'kva_publish', jsonb_build_object('wo', p_wo));
  return tk;
end $$;

create or replace function kva_get(p_token text) returns table(payload jsonb, decision text, decided_at timestamptz, expired boolean)
language sql stable security definer set search_path = public as $$
  select k.payload, k.decision, k.decided_at, k.expires_at < now() from kva_links k where k.token = p_token and length(p_token) = 32 $$;

create or replace function kva_answer(p_token text, p_decision text, p_name text, p_note text default null) returns boolean
language plpgsql security definer set search_path = public as $$
declare k record;
begin
  if p_decision not in ('freigegeben','abgelehnt') then raise exception 'FYF_BAD_DATA'; end if;
  if length(trim(coalesce(p_name, ''))) < 2 or length(p_name) > 100 or length(coalesce(p_note, '')) > 1000 then raise exception 'FYF_BAD_DATA'; end if;
  select * into k from kva_links where token = p_token for update;
  if k.token is null or k.expires_at < now() then raise exception 'FYF_NOT_FOUND'; end if;
  if k.decision is not null then raise exception 'FYF_ALREADY'; end if;
  update kva_links set decision = p_decision, decided_at = now(), decided_name = trim(p_name), note = nullif(trim(coalesce(p_note, '')), '') where token = p_token;
  return true;
end $$;

revoke all on function kva_publish(uuid, text, jsonb) from public, anon;
grant execute on function kva_publish(uuid, text, jsonb) to authenticated;
grant execute on function kva_get(text), kva_answer(text, text, text, text) to anon, authenticated;

-- ===================== pair.sql =====================
-- FYF – Fit your Frame · Geräte per Code koppeln (Schritt 6)
-- Voraussetzung: start.sql und team.sql wurden schon ausgeführt.
-- Zusätzlich in Supabase einschalten: Authentication → Sign In / Providers → „Allow anonymous sign-ins“.
-- Ausführen: Supabase → SQL Editor → diesen Text einfügen → Run. Mehrfach ausführen schadet nicht.
--
-- Was das macht
-- * Ein angemeldetes Gerät erzeugt einen Kopplungscode (8 Zeichen, 10 Minuten gültig, nur einmal nutzbar).
-- * Das neue Gerät meldet sich ohne E-Mail als „Gerät“ an und löst den Code ein. Es wird Mitglied des Ladens
--   mit derselben Rolle wie das Gerät, das den Code erzeugt hat.
-- * Geräte erscheinen im Team als „Gerät: …“ und können vom Admin entfernt werden.
-- * Schutz: höchstens 5 falsche Versuche je Gerät in 10 Minuten. Falscher Code liefert null.

alter table memberships add column if not exists label text;

create table if not exists pair_codes (
  code text primary key,
  tenant_id uuid not null references tenants(id) on delete cascade,
  role text not null,
  created_by uuid,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '10 minutes',
  used_at timestamptz,
  used_by uuid
);
create table if not exists pair_attempts (user_id uuid not null, at timestamptz not null default now());
alter table pair_codes enable row level security;
alter table pair_attempts enable row level security;

create or replace function pair_create() returns text
language plpgsql security definer set search_path = public as $$
declare m record; a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea := decode(replace(gen_random_uuid()::text, '-', ''), 'hex'); c text := ''; i int;
begin
  select tenant_id, role into m from memberships where user_id = auth.uid() limit 1;
  if m.tenant_id is null then raise exception 'FYF_DENIED'; end if;
  for i in 0..7 loop c := c || substr(a, (get_byte(b, i) % 32) + 1, 1); end loop;
  delete from pair_codes where created_by = auth.uid() and used_at is null;
  delete from pair_codes where expires_at < now() - interval '1 day';
  insert into pair_codes(code, tenant_id, role, created_by) values (c, m.tenant_id, m.role, auth.uid());
  perform fyf_audit(m.tenant_id, 'pair_create', jsonb_build_object('role', m.role));
  return c;
end $$;

create or replace function pair_redeem(p_code text, p_label text) returns uuid
language plpgsql security definer set search_path = public as $$
declare c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); p record; t uuid;
begin
  if auth.uid() is null then raise exception 'FYF_DENIED'; end if;
  select tenant_id into t from memberships where user_id = auth.uid() limit 1;
  if t is not null then return t; end if;
  if (select count(*) from pair_attempts where user_id = auth.uid() and at > now() - interval '10 minutes') >= 5 then raise exception 'FYF_RATE'; end if;
  select * into p from pair_codes where code = c and used_at is null and expires_at > now() for update;
  if p.code is null then insert into pair_attempts(user_id) values (auth.uid()); return null; end if;  -- falscher Code: null (Versuch bleibt gezählt)
  insert into memberships(user_id, tenant_id, role, label) values (auth.uid(), p.tenant_id, p.role, left(coalesce(nullif(trim(p_label), ''), 'Gerät'), 40));
  update pair_codes set used_at = now(), used_by = auth.uid() where code = c;
  perform fyf_audit(p.tenant_id, 'pair_join', jsonb_build_object('role', p.role, 'label', p_label));
  return p.tenant_id;
end $$;

-- Team-Liste: Geräte ohne E-Mail mit ihrem Namen zeigen
create or replace function list_members(p_tenant uuid) returns table(user_id uuid, email text, role text, is_me boolean)
language sql stable security definer set search_path = public, auth as $$
  select m.user_id, coalesce(u.email::text, 'Gerät: ' || coalesce(m.label, 'ohne Namen')), m.role, m.user_id = auth.uid()
  from memberships m join auth.users u on u.id = m.user_id
  where m.tenant_id = p_tenant and is_member(p_tenant)
  order by (m.role = 'admin') desc, u.email nulls last;
$$;

revoke all on function pair_create() from public, anon;
revoke all on function pair_redeem(text, text) from public, anon;
grant execute on function pair_create(), pair_redeem(text, text) to authenticated;

-- ===================== ausbau.sql =====================
-- FYF – Fit your Frame · Terminwünsche und Kundenportal per Link (Schritt 7)
-- Voraussetzung: start.sql, team.sql, netz.sql wurden schon ausgeführt.
-- Ausführen: Supabase → SQL Editor → diesen Text einfügen → Run. Mehrfach ausführen schadet nicht.
--
-- Was das macht
-- 1. Anfragen bekommen einen Wunschtermin (Feld „preferred“). Die öffentliche Seite schickt ihn mit.
-- 2. Kundenportal per persönlichem Link: Der Laden stellt für einen Kunden eine Übersicht bereit
--    (Fahrräder, Einstellungen, Fitting-Ergebnisse, Empfehlungen, nächste Termine). Zufälliger Schlüssel,
--    180 Tage gültig, jederzeit widerrufbar. Ohne Kunden-Konto.

alter table inquiries add column if not exists preferred text;

drop function if exists submit_inquiry(text, text, text, text, text, text, text);
create or replace function submit_inquiry(p_slug text, p_topic text, p_name text, p_contact text, p_message text, p_product text default null, p_hp text default '', p_pref text default null) returns boolean
language plpgsql security definer set search_path = public as $$
declare t uuid; c text := lower(trim(coalesce(p_contact, '')));
begin
  if coalesce(p_hp, '') <> '' then return true; end if;
  select tenant_id into t from dealer_profiles where slug = p_slug and published;
  if t is null then raise exception 'FYF_NOT_FOUND'; end if;
  if length(trim(coalesce(p_name, ''))) < 2 or length(c) < 5 or length(trim(coalesce(p_message, ''))) < 5 then raise exception 'FYF_BAD_DATA'; end if;
  if length(p_name) > 100 or length(c) > 120 or length(p_message) > 2000 or length(coalesce(p_topic, '')) > 60 or length(coalesce(p_pref, '')) > 200 then raise exception 'FYF_TOO_LONG'; end if;
  if (select count(*) from inquiries where tenant_id = t and created_at > now() - interval '1 hour') >= 20 then raise exception 'FYF_RATE'; end if;
  if (select count(*) from inquiries where tenant_id = t and lower(contact) = c and created_at > now() - interval '1 day') >= 3 then raise exception 'FYF_RATE'; end if;
  insert into inquiries(tenant_id, topic, product_id, name, contact, message, preferred)
    values (t, coalesce(nullif(trim(p_topic), ''), 'Allgemein'), left(p_product, 60), trim(p_name), trim(p_contact), trim(p_message), nullif(trim(coalesce(p_pref, '')), ''));
  return true;
end $$;
grant execute on function submit_inquiry(text, text, text, text, text, text, text, text) to anon, authenticated;

create table if not exists portal_links (
  token text primary key,
  tenant_id uuid not null references tenants(id) on delete cascade,
  customer_id text not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '180 days',
  revoked boolean not null default false,
  opened_at timestamptz
);
create index if not exists portal_links_t on portal_links (tenant_id, customer_id);
alter table portal_links enable row level security;
drop policy if exists portal_read on portal_links;
create policy portal_read on portal_links for select using (is_member(tenant_id));
grant select on portal_links to authenticated;

create or replace function portal_publish(p_tenant uuid, p_customer text, p_payload jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare tk text := replace(gen_random_uuid()::text, '-', '');
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 60000 then raise exception 'FYF_BAD_DATA'; end if;
  update portal_links set revoked = true where tenant_id = p_tenant and customer_id = p_customer and not revoked;
  insert into portal_links(token, tenant_id, customer_id, payload) values (tk, p_tenant, left(p_customer, 60), p_payload);
  perform fyf_audit(p_tenant, 'portal_publish', jsonb_build_object('customer', p_customer));
  return tk;
end $$;

create or replace function portal_revoke(p_tenant uuid, p_customer text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  update portal_links set revoked = true where tenant_id = p_tenant and customer_id = p_customer and not revoked;
  perform fyf_audit(p_tenant, 'portal_revoke', jsonb_build_object('customer', p_customer));
end $$;

create or replace function portal_get(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record;
begin
  if length(coalesce(p_token, '')) <> 32 then return null; end if;
  select * into k from portal_links where token = p_token and not revoked and expires_at > now();
  if k.token is null then return null; end if;
  if k.opened_at is null then update portal_links set opened_at = now() where token = p_token; end if;
  return k.payload;
end $$;

revoke all on function portal_publish(uuid, text, jsonb) from public, anon;
revoke all on function portal_revoke(uuid, text) from public, anon;
grant execute on function portal_publish(uuid, text, jsonb), portal_revoke(uuid, text) to authenticated;
grant execute on function portal_get(text) to anon, authenticated;

-- ===================== feedback.sql =====================
-- FYF – Fit your Frame · Kunden-Feedback über den Kundenportal-Link (Stand 8)
-- Der Kunde bewertet sein Fitting (0–10) und schreibt kurz, wie es sich fährt – ohne Konto, über seinen persönlichen Link.
-- Die App holt neue Rückmeldungen ab und hängt sie an das letzte Fitting des Kunden.

create table if not exists portal_feedback (
  id bigserial primary key,
  token text not null,
  tenant_id uuid not null references tenants(id) on delete cascade,
  customer_id text not null,
  score int not null check (score between 0 and 10),
  body text,
  created_at timestamptz not null default now(),
  imported boolean not null default false
);
create index if not exists portal_feedback_t on portal_feedback (tenant_id, imported);
alter table portal_feedback enable row level security;
drop policy if exists portal_feedback_read on portal_feedback;
create policy portal_feedback_read on portal_feedback for select using (is_member(tenant_id));

create or replace function portal_feedback_send(p_token text, p_score int, p_text text) returns boolean
language plpgsql security definer set search_path = public as $$
declare k record;
begin
  if length(coalesce(p_token, '')) <> 32 then return false; end if;
  select * into k from portal_links where token = p_token and not revoked and expires_at > now();
  if k.token is null then return false; end if;
  if p_score is null or p_score < 0 or p_score > 10 then raise exception 'FYF_BAD_DATA'; end if;
  if length(coalesce(p_text, '')) > 1500 then raise exception 'FYF_TOO_LONG'; end if;
  if (select count(*) from portal_feedback where token = p_token and created_at > now() - interval '1 day') >= 3 then raise exception 'FYF_RATE'; end if;
  insert into portal_feedback(token, tenant_id, customer_id, score, body) values (p_token, k.tenant_id, k.customer_id, p_score, nullif(trim(coalesce(p_text, '')), ''));
  return true;
end $$;

create or replace function portal_feedback_take(p_tenant uuid) returns setof portal_feedback
language plpgsql security definer set search_path = public as $$
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  return query update portal_feedback set imported = true where tenant_id = p_tenant and not imported returning *;
end $$;

revoke all on function portal_feedback_take(uuid) from public, anon;
grant execute on function portal_feedback_take(uuid) to authenticated;
grant execute on function portal_feedback_send(text, int, text) to anon, authenticated;

-- ===================== werkstatt.sql =====================
-- FYF – Fit your Frame · Freie Werkstatt-/Fitting-Termine auf der öffentlichen Profilseite (Stand 9)
-- Die App rechnet freie Zeiten aus Öffnungszeiten, Kapazität und Terminen aus und stellt sie hier ein.
-- Kunden schicken darüber eine Terminanfrage mit fester Uhrzeit; der Laden bestätigt sie.

alter table dealer_profiles add column if not exists slots jsonb not null default '[]'::jsonb;
alter table dealer_profiles add column if not exists slots_at timestamptz;

create or replace function profile_slots(p_tenant uuid, p_slots jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_slots is null or jsonb_typeof(p_slots) <> 'array' or jsonb_array_length(p_slots) > 31 or length(p_slots::text) > 8000 then raise exception 'FYF_BAD_DATA'; end if;
  update dealer_profiles set slots = p_slots, slots_at = now() where tenant_id = p_tenant;
end $$;

revoke all on function profile_slots(uuid, jsonb) from public, anon;
grant execute on function profile_slots(uuid, jsonb) to authenticated;

-- ===================== pass.sql =====================
-- FYF – Fit your Frame · Live-Status für Werkstattaufträge und QR-Fahrradpass über alle Läden (Stand 10)
--
-- 1. Live-Status: Der Laden schickt dem Kunden einen Link. Der Kunde sieht, wo sein Rad steht
--    (Angenommen → In Arbeit → Abholbereit). Die App aktualisiert den Stand bei jedem Statuswechsel.
--    Zufälliger Schlüssel (32 Zeichen), gilt 90 Tage ab der letzten Änderung. Ohne Kunden-Konto.
-- 2. QR-Fahrradpass: Ein Aufkleber mit 8-stelligem Code am Rahmen. Der Laden stellt den Pass ein
--    (Fahrzeugdaten, Services, Teile, Gebrauchtrad-Check), ohne Name und Kontakt des Besitzers.
--    Sichtbarkeit wählt der Besitzer:
--      'public' – jeder, der den Code scannt, sieht den Pass (gut beim Verkauf)
--      'shops'  – voll sichtbar nur für geprüfte FYF-Läden und den ausstellenden Laden;
--                 alle anderen sehen nur, dass es einen Pass gibt, welcher Laden ihn führt und ob das Rad als gestohlen gemeldet ist.
--    Geprüfte FYF-Läden (tenants.verified) können Einträge ergänzen (z. B. „Kette getauscht“).
--    Der ausstellende Laden sieht diese Einträge und übernimmt sie in seinen Fahrradpass.

create table if not exists wo_status_links (
  token text primary key,
  tenant_id uuid not null references tenants(id) on delete cascade,
  wo_id text not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  opened_at timestamptz,
  unique (tenant_id, wo_id)
);
alter table wo_status_links enable row level security;
drop policy if exists wo_status_read on wo_status_links;
create policy wo_status_read on wo_status_links for select using (is_member(tenant_id));
grant select on wo_status_links to authenticated;

create or replace function wo_status_publish(p_tenant uuid, p_wo text, p_payload jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare tk text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 20000 or length(coalesce(p_wo, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  insert into wo_status_links(token, tenant_id, wo_id, payload) values (replace(gen_random_uuid()::text, '-', ''), p_tenant, p_wo, p_payload)
    on conflict (tenant_id, wo_id) do update set payload = excluded.payload, updated_at = now()
    returning token into tk;
  return tk;
end $$;

create or replace function wo_status_revoke(p_tenant uuid, p_wo text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  delete from wo_status_links where tenant_id = p_tenant and wo_id = p_wo;
end $$;

create or replace function wo_status_get(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record;
begin
  if length(coalesce(p_token, '')) <> 32 then return null; end if;
  select * into k from wo_status_links where token = p_token and updated_at > now() - interval '90 days';
  if k.token is null then return null; end if;
  if k.opened_at is null then update wo_status_links set opened_at = now() where token = p_token; end if;
  return k.payload || jsonb_build_object('updated_at', k.updated_at);
end $$;

revoke all on function wo_status_publish(uuid, text, jsonb) from public, anon;
revoke all on function wo_status_revoke(uuid, text) from public, anon;
grant execute on function wo_status_publish(uuid, text, jsonb), wo_status_revoke(uuid, text) to authenticated;
grant execute on function wo_status_get(text) to anon, authenticated;

-- ---------- QR-Fahrradpass ----------
create table if not exists bike_passes (
  code text primary key check (code ~ '^[A-HJ-NP-Z2-9]{8}$'),
  tenant_id uuid not null references tenants(id) on delete cascade,
  bike_ref text not null,
  visibility text not null default 'shops' check (visibility in ('public','shops')),
  stolen boolean not null default false,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id, bike_ref)
);
create table if not exists bike_pass_entries (
  id bigserial primary key,
  code text not null references bike_passes(code) on delete cascade,
  tenant_id uuid not null references tenants(id) on delete cascade,
  shop text not null,
  kind text not null,
  body text not null,
  km int,
  done_on date not null default current_date,
  created_at timestamptz not null default now()
);
create index if not exists bike_pass_entries_c on bike_pass_entries (code, created_at);
-- Kein direkter Zugriff: nur über die Funktionen unten.
alter table bike_passes enable row level security;
alter table bike_pass_entries enable row level security;

create or replace function fyf_pass_code() returns text
language plpgsql volatile set search_path = public as $$
declare a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea; c text; i int;
begin
  loop
    b := decode(md5(gen_random_uuid()::text || clock_timestamp()::text), 'hex'); c := '';
    for i in 0..7 loop c := c || substr(a, 1 + (get_byte(b, i) % 32), 1); end loop;
    exit when not exists (select 1 from bike_passes where code = c);
  end loop;
  return c;
end $$;

create or replace function pass_publish(p_tenant uuid, p_bike text, p_payload jsonb, p_visibility text, p_stolen boolean) returns text
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 40000 or length(coalesce(p_bike, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  if p_visibility not in ('public','shops') then raise exception 'FYF_BAD_DATA'; end if;
  select code into c from bike_passes where tenant_id = p_tenant and bike_ref = p_bike;
  if c is null then
    if (select count(*) from bike_passes where tenant_id = p_tenant and created_at > now() - interval '1 day') >= 200 then raise exception 'FYF_RATE'; end if;
    c := fyf_pass_code();
    insert into bike_passes(code, tenant_id, bike_ref, visibility, stolen, payload) values (c, p_tenant, p_bike, p_visibility, coalesce(p_stolen, false), p_payload);
    perform fyf_audit(p_tenant, 'pass_create', jsonb_build_object('bike', p_bike, 'code', c));
  else
    update bike_passes set payload = p_payload, visibility = p_visibility, stolen = coalesce(p_stolen, false), updated_at = now() where code = c;
  end if;
  return c;
end $$;

create or replace function pass_delete(p_tenant uuid, p_bike text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  delete from bike_passes where tenant_id = p_tenant and bike_ref = p_bike;
  perform fyf_audit(p_tenant, 'pass_delete', jsonb_build_object('bike', p_bike));
end $$;

create or replace function pass_get(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); full_view boolean; sh text;
begin
  if c !~ '^[A-HJ-NP-Z2-9]{8}$' then return null; end if;
  select * into k from bike_passes where code = c;
  if k.code is null then return null; end if;
  select name into sh from tenants where id = k.tenant_id;
  full_view := k.visibility = 'public' or is_member(k.tenant_id) or my_verified_tenant() is not null;
  if not full_view then
    return jsonb_build_object('code', c, 'limited', true, 'stolen', k.stolen,
      'bike', jsonb_build_object('name', k.payload->'bike'->>'name'),
      'shop', jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh), 'phone', k.payload->'shop'->>'phone'));
  end if;
  return k.payload || jsonb_build_object('shop', coalesce(k.payload->'shop', '{}'::jsonb) || jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh)), 'code', c, 'limited', false, 'stolen', k.stolen, 'visibility', k.visibility, 'updated_at', k.updated_at,
    'mine', is_member(k.tenant_id),
    'entries', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'shop', e.shop, 'kind', e.kind, 'text', e.body, 'km', e.km, 'date', e.done_on) order by e.done_on desc, e.id desc)
                         from bike_pass_entries e where e.code = c), '[]'::jsonb));
end $$;

create or replace function pass_add(p_tenant uuid, p_code text, p_kind text, p_text text, p_km int, p_date date) returns bigint
language plpgsql security definer set search_path = public as $$
declare k record; sh text; v boolean; n bigint;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  select * into k from bike_passes where code = upper(coalesce(p_code, ''));
  if k.code is null then raise exception 'FYF_NOT_FOUND'; end if;
  select name, verified into sh, v from tenants where id = p_tenant;
  if k.tenant_id <> p_tenant and not coalesce(v, false) then raise exception 'FYF_NOT_VERIFIED'; end if;
  if length(trim(coalesce(p_text, ''))) < 3 or length(p_text) > 500 or length(coalesce(p_kind, '')) not between 2 and 40 then raise exception 'FYF_BAD_DATA'; end if;
  if p_km is not null and (p_km < 0 or p_km > 1000000) then raise exception 'FYF_BAD_DATA'; end if;
  if p_date is not null and (p_date > current_date + 1 or p_date < current_date - 3650) then raise exception 'FYF_BAD_DATA'; end if;
  if (select count(*) from bike_pass_entries where tenant_id = p_tenant and created_at > now() - interval '1 day') >= 100 then raise exception 'FYF_RATE'; end if;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, km, done_on) values (k.code, p_tenant, coalesce(sh, 'Werkstatt'), trim(p_kind), trim(p_text), p_km, coalesce(p_date, current_date)) returning id into n;
  perform fyf_audit(p_tenant, 'pass_add', jsonb_build_object('code', k.code));
  return n;
end $$;

revoke all on function fyf_pass_code() from public, anon, authenticated;
revoke all on function pass_publish(uuid, text, jsonb, text, boolean) from public, anon;
revoke all on function pass_delete(uuid, text) from public, anon;
revoke all on function pass_add(uuid, text, text, text, int, date) from public, anon;
grant execute on function pass_publish(uuid, text, jsonb, text, boolean), pass_delete(uuid, text), pass_add(uuid, text, text, text, int, date) to authenticated;
grant execute on function pass_get(text) to anon, authenticated;

-- ---------- Partner-Seite: welche FYF-Funktionen ein Laden anbietet ----------
-- Die App meldet automatisch, was der Laden wirklich nutzt (z. B. 'fitting', 'pass', 'status', 'usedcheck').
-- Die Händlersuche zeigt das als Abzeichen und Filter.
alter table dealer_profiles add column if not exists features text[] not null default '{}';

create or replace function profile_features(p_tenant uuid, p_features text[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if coalesce(array_length(p_features, 1), 0) > 12 or exists (select 1 from unnest(coalesce(p_features, '{}')) f where f !~ '^[a-z]{2,20}$') then raise exception 'FYF_BAD_DATA'; end if;
  update dealer_profiles set features = coalesce(p_features, '{}') where tenant_id = p_tenant;
end $$;
revoke all on function profile_features(uuid, text[]) from public, anon;
grant execute on function profile_features(uuid, text[]) to authenticated;

-- ===================== passport.sql =====================
-- FYF – Fit your Frame · FYF Passport, Kern (Stand 11)
--
-- 1. Einträge im Fahrradpass sind unveränderlich. Korrekturen sind neue Einträge mit Verweis (corrects).
--    Jeder Eintrag hat Herkunft (Betrieb), Zeitstempel und Vertrauensstufe:
--      'verified' – eingetragen von einem geprüften Betrieb (tenants.verified), egal ob mit FYF-Abo
--      'shop'     – eingetragen von einem Betrieb, der noch nicht geprüft ist
--      'self'     – Selbstauskunft des Besitzers (folgt mit dem Besitzer-Konto)
--    receipt = Beleg vorhanden (folgt mit der Beleg-Ablage).
-- 2. Fahrradschein nach dem Fahrzeugbrief-Prinzip: Der QR-Aufkleber (Teil I) ist öffentlich.
--    Teil II ist eine Karte mit einem geheimen Übergabe-Code. Gespeichert wird nur sein Hash.
--    Wer Teil II vorlegt, kann den Pass in einer Werkstatt auf den neuen Besitzer bzw. die neue Werkstatt übertragen.
--    Danach gilt der alte Code nicht mehr. Namen von Besitzern werden nie gespeichert – nur die Nummer (1., 2., …).
-- 3. Ein Laden kann seinen Pass nicht mehr löschen, nur zurückziehen (nicht mehr öffentlich). Die Geschichte bleibt erhalten.

alter table bike_pass_entries add column if not exists trust text not null default 'shop';
alter table bike_pass_entries add column if not exists receipt boolean not null default false;
alter table bike_pass_entries add column if not exists ref text;
alter table bike_pass_entries add column if not exists corrects bigint references bike_pass_entries(id);
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'bike_pass_entries_trust_chk') then
    alter table bike_pass_entries add constraint bike_pass_entries_trust_chk check (trust in ('verified','shop','self'));
  end if;
end $$;
-- Löscht ein Betrieb sein Konto, bleiben seine Einträge in fremden Pässen erhalten (Name des Betriebs steht im Eintrag).
alter table bike_pass_entries alter column tenant_id drop not null;
do $$ begin
  if exists (select 1 from pg_constraint where conname = 'bike_pass_entries_tenant_id_fkey' and confdeltype = 'c') then
    alter table bike_pass_entries drop constraint bike_pass_entries_tenant_id_fkey;
    alter table bike_pass_entries add constraint bike_pass_entries_tenant_id_fkey foreign key (tenant_id) references tenants(id) on delete set null;
  end if;
end $$;
create unique index if not exists bike_pass_entries_ref on bike_pass_entries (code, tenant_id, ref) where ref is not null;

alter table bike_passes add column if not exists transfer_hash text;
alter table bike_passes add column if not exists owner_no int not null default 1;
alter table bike_passes add column if not exists owner_since date not null default current_date;
alter table bike_passes add column if not exists withdrawn_at timestamptz;
-- Was der Besitzer selbst (mit Teil II) eingestellt hat, gilt vor der Einstellung des Ladens – bis einer von beiden es wieder ändert.
alter table bike_passes add column if not exists owner_vis text check (owner_vis in ('public','shops'));
alter table bike_passes add column if not exists owner_stolen boolean;
-- Selbst registrierte Räder (ohne Laden): tenant_id/bike_ref leer, bis eine Werkstatt den Pass mit Teil II übernimmt.
alter table bike_passes alter column tenant_id drop not null;
alter table bike_passes alter column bike_ref drop not null;
-- Diebstahl-Abgleich: nur der Hash der Rahmennummer (nie die Nummer selbst)
alter table bike_passes add column if not exists frame_hash text check (frame_hash ~ '^[0-9a-f]{64}$');
create index if not exists bike_passes_fh on bike_passes (frame_hash) where frame_hash is not null;
alter table bike_passes add column if not exists owner_fails int not null default 0;
alter table bike_passes add column if not exists owner_fail_at timestamptz;

-- Räder, deren Pass an einen anderen Besitzer / eine andere Werkstatt übergeben wurde (der alte Laden darf nicht mehr schreiben)
create table if not exists bike_pass_moved (
  tenant_id uuid not null references tenants(id) on delete cascade,
  bike_ref text not null,
  code text not null references bike_passes(code) on delete cascade,
  moved_at timestamptz not null default now(),
  primary key (tenant_id, bike_ref)
);
alter table bike_pass_moved enable row level security;

-- Unveränderlich: kein Ändern, kein Löschen (außer automatisch, wenn ein ganzer Betrieb gelöscht wird)
create or replace function fyf_pass_entries_lock() returns trigger
language plpgsql as $$
begin
  if pg_trigger_depth() < 2 then raise exception 'FYF_LOCKED'; end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
drop trigger if exists bike_pass_entries_lock on bike_pass_entries;
create trigger bike_pass_entries_lock before update or delete on bike_pass_entries for each row execute function fyf_pass_entries_lock();

create or replace function pass_entry(p_tenant uuid, p_code text, p_kind text, p_text text, p_km int, p_date date, p_ref text, p_corrects bigint) returns bigint
language plpgsql security definer set search_path = public as $$
declare k record; sh text; v boolean; n bigint;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  select * into k from bike_passes where code = upper(coalesce(p_code, ''));
  if k.code is null then raise exception 'FYF_NOT_FOUND'; end if;
  if k.withdrawn_at is not null then raise exception 'FYF_WITHDRAWN'; end if;
  select name, verified into sh, v from tenants where id = p_tenant;
  if k.tenant_id is distinct from p_tenant and not coalesce(v, false) then raise exception 'FYF_NOT_VERIFIED'; end if;
  if p_ref is not null then
    if length(p_ref) > 60 then raise exception 'FYF_BAD_DATA'; end if;
    select id into n from bike_pass_entries where code = k.code and tenant_id = p_tenant and ref = p_ref;
    if n is not null then return n; end if;
  end if;
  if length(trim(coalesce(p_text, ''))) < 3 or length(p_text) > 500 or length(coalesce(p_kind, '')) not between 2 and 40 then raise exception 'FYF_BAD_DATA'; end if;
  if p_km is not null and (p_km < 0 or p_km > 1000000) then raise exception 'FYF_BAD_DATA'; end if;
  if p_date is not null and (p_date > current_date + 1 or p_date < current_date - 7300) then raise exception 'FYF_BAD_DATA'; end if;
  if p_corrects is not null and not exists (select 1 from bike_pass_entries where id = p_corrects and code = k.code) then raise exception 'FYF_BAD_DATA'; end if;
  if (select count(*) from bike_pass_entries where tenant_id = p_tenant and created_at > now() - interval '1 day') >= 500 then raise exception 'FYF_RATE'; end if;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, km, done_on, trust, ref, corrects)
    values (k.code, p_tenant, coalesce(sh, 'Werkstatt'), trim(p_kind), trim(p_text), p_km, coalesce(p_date, current_date), case when coalesce(v, false) then 'verified' else 'shop' end, p_ref, p_corrects)
    returning id into n;
  return n;
end $$;

-- Alte Funktion bleibt (App v.79), läuft jetzt über pass_entry
create or replace function pass_add(p_tenant uuid, p_code text, p_kind text, p_text text, p_km int, p_date date) returns bigint
language plpgsql security definer set search_path = public as $$
begin
  return pass_entry(p_tenant, p_code, p_kind, p_text, p_km, p_date, null, null);
end $$;

create or replace function pass_publish(p_tenant uuid, p_bike text, p_payload jsonb, p_visibility text, p_stolen boolean) returns text
language plpgsql security definer set search_path = public as $$
declare c text; fh text; pl jsonb;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 40000 or length(coalesce(p_bike, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  if p_visibility not in ('public','shops') then raise exception 'FYF_BAD_DATA'; end if;
  if exists (select 1 from bike_pass_moved where tenant_id = p_tenant and bike_ref = p_bike) then raise exception 'FYF_PASS_MOVED'; end if;
  fh := nullif(p_payload->>'fh', ''); if fh is not null and fh !~ '^[0-9a-f]{64}$' then raise exception 'FYF_BAD_DATA'; end if; pl := p_payload - 'fh';
  select code into c from bike_passes where tenant_id = p_tenant and bike_ref = p_bike;
  if c is null then
    if (select count(*) from bike_passes where tenant_id = p_tenant and created_at > now() - interval '1 day') >= 200 then raise exception 'FYF_RATE'; end if;
    c := fyf_pass_code();
    insert into bike_passes(code, tenant_id, bike_ref, visibility, stolen, payload, frame_hash) values (c, p_tenant, p_bike, p_visibility, coalesce(p_stolen, false), pl, fh);
    perform fyf_audit(p_tenant, 'pass_create', jsonb_build_object('bike', p_bike, 'code', c));
  else
    update bike_passes set payload = pl, frame_hash = coalesce(fh, frame_hash),
      owner_vis = case when p_visibility is distinct from visibility then null else owner_vis end,
      owner_stolen = case when coalesce(p_stolen, false) is distinct from stolen then null else owner_stolen end,
      visibility = p_visibility, stolen = coalesce(p_stolen, false), withdrawn_at = null, updated_at = now() where code = c;
  end if;
  return c;
end $$;

-- „Löschen“ zieht den Pass nur zurück: nicht mehr sichtbar, keine neuen Einträge, Geschichte bleibt.
create or replace function pass_delete(p_tenant uuid, p_bike text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  update bike_passes set withdrawn_at = now(), updated_at = now() where tenant_id = p_tenant and bike_ref = p_bike;
  perform fyf_audit(p_tenant, 'pass_withdraw', jsonb_build_object('bike', p_bike));
end $$;

create or replace function fyf_transfer_code() returns text
language plpgsql volatile set search_path = public as $$
declare a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea := decode(md5(gen_random_uuid()::text) || md5(gen_random_uuid()::text), 'hex'); c text := ''; i int;
begin
  for i in 0..11 loop c := c || substr(a, 1 + (get_byte(b, i) % 32), 1); end loop;
  return c;
end $$;

-- Neuer Übergabe-Code (Teil II). Gilt ab sofort; eine früher gedruckte Karte wird ungültig.
create or replace function pass_transfer_new(p_tenant uuid, p_bike text) returns text
language plpgsql security definer set search_path = public as $$
declare c text; t text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  select code into c from bike_passes where tenant_id = p_tenant and bike_ref = p_bike and withdrawn_at is null;
  if c is null then raise exception 'FYF_NOT_FOUND'; end if;
  t := fyf_transfer_code();
  update bike_passes set transfer_hash = encode(sha256(convert_to(t, 'UTF8')), 'hex'), updated_at = now() where code = c;
  perform fyf_audit(p_tenant, 'pass_transfer_new', jsonb_build_object('code', c));
  return t;
end $$;

-- Besitzerwechsel / Werkstattwechsel mit Teil II. Der Pass hängt danach an p_bike des Ladens p_tenant.
create or replace function pass_handover(p_tenant uuid, p_code text, p_transfer text, p_bike text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; t text := upper(regexp_replace(coalesce(p_transfer, ''), '[^A-Za-z0-9]', '', 'g')); nt text; sh text; v boolean;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if length(coalesce(p_bike, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  if (select count(*) from audit_log where tenant_id = p_tenant and action = 'pass_handover_fail' and at > now() - interval '1 day') >= 20 then raise exception 'FYF_RATE'; end if;
  select * into k from bike_passes where code = upper(coalesce(p_code, ''));
  if k.code is null then raise exception 'FYF_NOT_FOUND'; end if;
  if k.withdrawn_at is not null then raise exception 'FYF_WITHDRAWN'; end if;
  -- Ein als gestohlen gemeldetes Rad kann nicht übergeben werden (sonst ließe sich die Meldung „waschen“).
  if coalesce(k.owner_stolen, k.stolen) then raise exception 'FYF_STOLEN'; end if;
  if k.transfer_hash is null or encode(sha256(convert_to(t, 'UTF8')), 'hex') <> k.transfer_hash then
    perform fyf_audit(p_tenant, 'pass_handover_fail', jsonb_build_object('code', k.code));
    return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); -- kein raise, damit der Fehlversuch gezählt bleibt
  end if;
  if (k.tenant_id is distinct from p_tenant or k.bike_ref is distinct from p_bike) and exists (select 1 from bike_passes where tenant_id = p_tenant and bike_ref = p_bike) then raise exception 'FYF_BIKE_HAS_PASS'; end if;
  if k.tenant_id is not null and (k.tenant_id <> p_tenant or k.bike_ref <> p_bike) then
    insert into bike_pass_moved(tenant_id, bike_ref, code) values (k.tenant_id, k.bike_ref, k.code) on conflict (tenant_id, bike_ref) do update set code = excluded.code, moved_at = now();
    delete from bike_pass_moved where tenant_id = p_tenant and bike_ref = p_bike;
  end if;
  nt := fyf_transfer_code();
  update bike_passes set tenant_id = p_tenant, bike_ref = p_bike, owner_no = owner_no + 1, owner_since = current_date,
    transfer_hash = encode(sha256(convert_to(nt, 'UTF8')), 'hex'), owner_vis = null, owner_stolen = null, updated_at = now() where code = k.code;
  select name, verified into sh, v from tenants where id = p_tenant;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (k.code, p_tenant, coalesce(sh, 'Werkstatt'), 'Besitzerwechsel', 'Besitzer ' || (k.owner_no + 1) || ' übernimmt das Rad (Übergabe-Code geprüft)', current_date, case when coalesce(v, false) then 'verified' else 'shop' end);
  perform fyf_audit(p_tenant, 'pass_handover', jsonb_build_object('code', k.code, 'owner_no', k.owner_no + 1));
  return jsonb_build_object('code', k.code, 'transfer', nt, 'owner_no', k.owner_no + 1, 'payload', k.payload, 'was_stolen', false);
end $$;

create or replace function pass_get(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); full_view boolean; sh text;
begin
  if c !~ '^[A-HJ-NP-Z2-9]{8}$' then return null; end if;
  select * into k from bike_passes where code = c;
  if k.code is null then return null; end if;
  select name into sh from tenants where id = k.tenant_id;
  k.stolen := coalesce(k.owner_stolen, k.stolen); k.visibility := coalesce(k.owner_vis, k.visibility);
  if k.withdrawn_at is not null and not is_member(k.tenant_id) then
    return jsonb_build_object('code', c, 'limited', true, 'withdrawn', true, 'stolen', k.stolen, 'bike', jsonb_build_object('name', k.payload->'bike'->>'name'),
      'shop', jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh), 'phone', k.payload->'shop'->>'phone'));
  end if;
  full_view := k.visibility = 'public' or is_member(k.tenant_id) or my_verified_tenant() is not null;
  if not full_view then
    return jsonb_build_object('code', c, 'limited', true, 'stolen', k.stolen, 'owner_no', k.owner_no, 'self', k.tenant_id is null,
      'bike', jsonb_build_object('name', k.payload->'bike'->>'name'),
      'shop', jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh), 'phone', k.payload->'shop'->>'phone'));
  end if;
  return k.payload || jsonb_build_object('shop', coalesce(k.payload->'shop', '{}'::jsonb) || jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh)),
    'code', c, 'limited', false, 'stolen', k.stolen, 'visibility', k.visibility, 'updated_at', k.updated_at, 'created_at', k.created_at,
    'owner_no', k.owner_no, 'owner_since', k.owner_since, 'withdrawn', k.withdrawn_at is not null, 'has_transfer', k.transfer_hash is not null,
    'mine', is_member(k.tenant_id),
    'entries', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'shop', e.shop, 'kind', e.kind, 'text', e.body, 'km', e.km, 'date', e.done_on,
                           'trust', e.trust, 'receipt', e.receipt, 'corrects', e.corrects, 'at', e.created_at) order by e.done_on desc, e.id desc)
                         from bike_pass_entries e where e.code = c), '[]'::jsonb));
end $$;

revoke all on function fyf_pass_entries_lock() from public, anon, authenticated;
revoke all on function fyf_transfer_code() from public, anon, authenticated;
revoke all on function pass_entry(uuid, text, text, text, int, date, text, bigint) from public, anon;
revoke all on function pass_transfer_new(uuid, text) from public, anon;
revoke all on function pass_handover(uuid, text, text, text) from public, anon;
grant execute on function pass_entry(uuid, text, text, text, int, date, text, bigint), pass_transfer_new(uuid, text), pass_handover(uuid, text, text, text) to authenticated;
grant execute on function pass_get(text) to anon, authenticated;


-- ---------- Besitzer-Funktionen mit Teil II (ohne Konto) ----------
-- Wer den Übergabe-Code kennt, ist der Besitzer: Sichtbarkeit wählen, Diebstahl melden/aufheben, Selbstauskunft eintragen.
-- Nach 10 falschen Codes pro Pass und Tag ist für 24 Stunden Schluss.
create or replace function pass_owner(p_code text, p_transfer text, p_action text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); t text := upper(regexp_replace(coalesce(p_transfer, ''), '[^A-Za-z0-9]', '', 'g')); n bigint; d date; km int; txt text; kind text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if k.owner_fails >= 10 and k.owner_fail_at > now() - interval '1 day' then return jsonb_build_object('error', 'FYF_RATE'); end if;
  if k.transfer_hash is null or encode(sha256(convert_to(t, 'UTF8')), 'hex') <> k.transfer_hash then
    update bike_passes set owner_fails = case when owner_fail_at > now() - interval '1 day' then owner_fails + 1 else 1 end, owner_fail_at = now() where code = c;
    return jsonb_build_object('error', 'FYF_BAD_TRANSFER');
  end if;
  if p_action = 'vis' then
    if p_value->>'v' not in ('public','shops') then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
    update bike_passes set owner_vis = p_value->>'v', updated_at = now() where code = c;
  elsif p_action = 'stolen' then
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
  return jsonb_build_object('ok', true, 'visibility', coalesce(k.owner_vis, k.visibility), 'stolen', coalesce(k.owner_stolen, k.stolen), 'owner_no', k.owner_no);
exception when invalid_text_representation or datetime_field_overflow or numeric_value_out_of_range then
  return jsonb_build_object('error', 'FYF_BAD_DATA');
end $$;
revoke all on function pass_owner(text, text, text, jsonb) from public;
grant execute on function pass_owner(text, text, text, jsonb) to anon, authenticated;


-- ---------- Rad selbst registrieren (Besitzer, ohne Laden) ----------
-- Gibt Pass-Code und Übergabe-Code zurück. Eine bereits registrierte Rahmennummer wird abgelehnt (auch gegen das „Neuanmelden“ gestohlener Räder).
create or replace function pass_register(p_payload jsonb, p_fh text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c text; t text;
begin
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 6000 or length(coalesce(p_payload->'bike'->>'name', '')) not between 2 and 120 then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if exists (select 1 from bike_passes where frame_hash = p_fh) then return jsonb_build_object('error', 'FYF_FRAME_EXISTS'); end if;
  if (select count(*) from bike_passes where tenant_id is null and created_at > now() - interval '1 day') >= 300 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  c := fyf_pass_code(); t := fyf_transfer_code();
  insert into bike_passes(code, tenant_id, bike_ref, visibility, stolen, payload, frame_hash, transfer_hash)
    values (c, null, null, 'shops', false, (p_payload - 'fh') || jsonb_build_object('self', true, 'shop', jsonb_build_object('name', '')), p_fh, encode(sha256(convert_to(t, 'UTF8')), 'hex'));
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust) values (c, null, 'Besitzer', 'Registrierung', 'Rad vom Besitzer registriert', current_date, 'self');
  return jsonb_build_object('code', c, 'transfer', t);
end $$;

-- ---------- Diebstahl-Abgleich bei der Annahme (nur Werkstätten) ----------
create or replace function frame_check(p_tenant uuid, p_fh text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; sh text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('found', false); end if;
  if (select count(*) from audit_log where tenant_id = p_tenant and action = 'frame_check' and at > now() - interval '1 day') >= 300 then raise exception 'FYF_RATE'; end if;
  perform fyf_audit(p_tenant, 'frame_check', null);
  select * into k from bike_passes where frame_hash = p_fh and withdrawn_at is null order by coalesce(owner_stolen, stolen) desc, updated_at desc limit 1;
  if k.code is null then return jsonb_build_object('found', false); end if;
  select name into sh from tenants where id = k.tenant_id;
  if coalesce(k.owner_stolen, k.stolen) then
    perform fyf_audit(p_tenant, 'frame_check_stolen', jsonb_build_object('code', k.code));
    return jsonb_build_object('found', true, 'stolen', true, 'code', k.code, 'mine', is_member(k.tenant_id),
      'shop', coalesce(nullif(k.payload->'shop'->>'name', ''), sh, 'vom Besitzer registriert'), 'phone', k.payload->'shop'->>'phone');
  end if;
  return jsonb_build_object('found', true, 'stolen', false, 'mine', is_member(k.tenant_id));
end $$;
revoke all on function pass_register(jsonb, text) from public;
grant execute on function pass_register(jsonb, text) to anon, authenticated;
revoke all on function frame_check(uuid, text) from public, anon;
grant execute on function frame_check(uuid, text) to authenticated;

-- ===================== funde.sql =====================
-- FYF – Stand 14: Fundmeldungen zu gestohlenen Rädern + Rahmennummer-Abgleich für Käufer
-- Wer den QR-Code an einem als gestohlen gemeldeten Rad scannt, kann „Ich habe dieses Rad gesehen“ melden (anonym, optional mit Standort).
-- Nur der Besitzer (Code von Karte Teil II) oder die betreuende Werkstatt sieht die Meldungen.
-- Mehrfach ausführen schadet nicht.

create table if not exists bike_pass_seen (
  id bigserial primary key,
  code text not null references bike_passes(code) on delete cascade,
  at timestamptz not null default now(),
  note text check (note is null or length(note) <= 300),
  lat numeric(8,5) check (lat is null or lat between -90 and 90),
  lon numeric(8,5) check (lon is null or lon between -180 and 180),
  acc int check (acc is null or acc between 0 and 100000)
);
create index if not exists bike_pass_seen_code on bike_pass_seen(code, at desc);
alter table bike_pass_seen enable row level security;
revoke all on bike_pass_seen from anon, authenticated;

-- Freiwillige Kontaktangabe des Finders (sieht nur der Besitzer)
alter table bike_pass_seen add column if not exists contact text check (contact is null or length(contact) <= 120);
drop function if exists pass_seen_add(text, text, numeric, numeric, int);

-- Fundmeldung abgeben (jeder, ohne Konto) – nur für Räder, die gerade als gestohlen gemeldet sind
create or replace function pass_seen_add(p_code text, p_note text, p_lat numeric, p_lon numeric, p_acc int, p_contact text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); n text := nullif(trim(coalesce(p_note, '')), ''); ct text := nullif(trim(coalesce(p_contact, '')), '');
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if ct is not null and length(ct) > 120 then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if not coalesce(k.owner_stolen, k.stolen) then return jsonb_build_object('error', 'FYF_NOT_STOLEN'); end if;
  if n is not null and length(n) > 300 then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if (p_lat is null) <> (p_lon is null) or (p_lat is not null and (p_lat not between -90 and 90 or p_lon not between -180 and 180)) then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if (select count(*) from bike_pass_seen where code = c and at > now() - interval '1 hour') >= 10 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  if (select count(*) from bike_pass_seen where at > now() - interval '1 hour') >= 500 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  insert into bike_pass_seen(code, note, lat, lon, acc, contact) values (c, n, round(p_lat, 5), round(p_lon, 5), case when p_acc is null then null else least(greatest(p_acc, 0), 100000) end, ct);
  return jsonb_build_object('ok', true);
end $$;

-- Fundmeldungen lesen: Besitzer mit Teil II oder die Werkstatt, die den Pass führt
create or replace function pass_seen_list(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); t text := upper(regexp_replace(coalesce(p_transfer, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not (k.tenant_id is not null and is_member(k.tenant_id)) then
    if k.owner_fails >= 10 and k.owner_fail_at > now() - interval '1 day' then return jsonb_build_object('error', 'FYF_RATE'); end if;
    if k.transfer_hash is null or encode(sha256(convert_to(t, 'UTF8')), 'hex') <> k.transfer_hash then
      update bike_passes set owner_fails = case when owner_fail_at > now() - interval '1 day' then owner_fails + 1 else 1 end, owner_fail_at = now() where code = c;
      return jsonb_build_object('error', 'FYF_BAD_TRANSFER');
    end if;
  end if;
  return jsonb_build_object('ok', true, 'stolen', coalesce(k.owner_stolen, k.stolen),
    'seen', coalesce((select jsonb_agg(jsonb_build_object('at', s.at, 'note', s.note, 'lat', s.lat, 'lon', s.lon, 'acc', s.acc, 'contact', s.contact) order by s.at desc)
                      from (select * from bike_pass_seen where code = c order by at desc limit 50) s), '[]'::jsonb));
end $$;

-- Käufer prüft: Passt die Rahmennummer am Rad zum Pass? (Nummer wird nur als Hash übertragen, nichts wird gespeichert)
create or replace function pass_frame_match(p_code text, p_fh text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if k.frame_hash is null then return jsonb_build_object('known', false); end if;
  return jsonb_build_object('known', true, 'match', k.frame_hash = p_fh);
end $$;

revoke all on function pass_seen_add(text, text, numeric, numeric, int, text) from public;
revoke all on function pass_seen_list(text, text) from public;
revoke all on function pass_frame_match(text, text) from public;
grant execute on function pass_seen_add(text, text, numeric, numeric, int, text), pass_seen_list(text, text), pass_frame_match(text, text) to anon, authenticated;

-- Besitzer sieht seinen Pass immer vollständig (auch bei „Nur Werkstätten“) – mit dem Code von Karte Teil II
create or replace function pass_get_owner(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); t text := upper(regexp_replace(coalesce(p_transfer, ''), '[^A-Za-z0-9]', '', 'g')); sh text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if k.owner_fails >= 10 and k.owner_fail_at > now() - interval '1 day' then return jsonb_build_object('error', 'FYF_RATE'); end if;
  if k.transfer_hash is null or encode(sha256(convert_to(t, 'UTF8')), 'hex') <> k.transfer_hash then
    update bike_passes set owner_fails = case when owner_fail_at > now() - interval '1 day' then owner_fails + 1 else 1 end, owner_fail_at = now() where code = c;
    return jsonb_build_object('error', 'FYF_BAD_TRANSFER');
  end if;
  select name into sh from tenants where id = k.tenant_id;
  return k.payload || jsonb_build_object('shop', coalesce(k.payload->'shop', '{}'::jsonb) || jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh)),
    'code', c, 'limited', false, 'owner_view', true, 'stolen', coalesce(k.owner_stolen, k.stolen), 'visibility', coalesce(k.owner_vis, k.visibility), 'updated_at', k.updated_at, 'created_at', k.created_at,
    'owner_no', k.owner_no, 'owner_since', k.owner_since, 'withdrawn', false, 'self', k.tenant_id is null,
    'entries', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'shop', e.shop, 'kind', e.kind, 'text', e.body, 'km', e.km, 'date', e.done_on,
                           'trust', e.trust, 'receipt', e.receipt, 'corrects', e.corrects, 'at', e.created_at) order by e.done_on desc, e.id desc)
                         from bike_pass_entries e where e.code = c), '[]'::jsonb));
end $$;
revoke all on function pass_get_owner(text, text) from public;
grant execute on function pass_get_owner(text, text) to anon, authenticated;


-- Teil II verloren? Eine VERIFIZIERTE FYF-Werkstatt stellt nach Prüfung vor Ort einen neuen Übergabe-Code aus.
-- Voraussetzungen: Rahmennummer am Rad passt zum Pass (Hash), Rad nicht als gestohlen gemeldet. Der alte Code wird ungültig.
-- Wird unveränderlich im Pass vermerkt und im Protokoll der Werkstatt festgehalten.
create or replace function pass_owner_reissue(p_tenant uuid, p_code text, p_fh text, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); t text; sh text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if not exists (select 1 from tenants where id = p_tenant and verified) then return jsonb_build_object('error', 'FYF_NOT_VERIFIED'); end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if (select count(*) from audit_log where tenant_id = p_tenant and action = 'pass_owner_reissue' and at > now() - interval '1 day') >= 20 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if coalesce(k.owner_stolen, k.stolen) then return jsonb_build_object('error', 'FYF_STOLEN'); end if;
  if k.frame_hash is null or k.frame_hash <> p_fh then return jsonb_build_object('error', 'FYF_FRAME_MISMATCH'); end if;
  t := fyf_transfer_code();
  update bike_passes set transfer_hash = encode(sha256(convert_to(t, 'UTF8')), 'hex'), owner_fails = 0, updated_at = now() where code = c;
  select name into sh from tenants where id = p_tenant;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (c, p_tenant, coalesce(sh, 'Werkstatt'), 'Übergabe-Code neu', 'Neuer Übergabe-Code (Teil II) nach Eigentumsprüfung vor Ort ausgestellt' || coalesce(' – ' || nullif(left(trim(coalesce(p_note, '')), 120), ''), ''), current_date, 'verified');
  perform fyf_audit(p_tenant, 'pass_owner_reissue', jsonb_build_object('code', c));
  return jsonb_build_object('code', c, 'transfer', t);
end $$;
revoke all on function pass_owner_reissue(uuid, text, text, text) from public, anon;
grant execute on function pass_owner_reissue(uuid, text, text, text) to authenticated;

-- Pass über die Rahmennummer finden (z. B. Hersteller-QR am Rahmen wie bei Canyon). Übertragen wird nur der Hash.
-- Gibt nur Pass-Code und Diebstahl-Status zurück; was danach sichtbar ist, regelt wie immer pass_get.
create or replace function pass_find_frame(p_fh text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record;
begin
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  select code, coalesce(owner_stolen, stolen) as st into k from bike_passes where frame_hash = p_fh and withdrawn_at is null order by coalesce(owner_stolen, stolen) desc, updated_at desc limit 1;
  if k.code is null then return jsonb_build_object('found', false); end if;
  return jsonb_build_object('found', true, 'code', k.code, 'stolen', k.st);
end $$;
revoke all on function pass_find_frame(text) from public;
grant execute on function pass_find_frame(text) to anon, authenticated;

-- ===================== besitz.sql =====================
-- FYF – Stand 15: Privater Besitzerwechsel ohne Werkstatt
-- Verkäufer startet die Übergabe (mit Code von Teil II) und bekommt einen Übergabe-Link (7 Tage gültig).
-- Käufer öffnet den Link und bestätigt. Danach gilt ein NEUER Teil-II-Code (nur der Käufer kennt ihn), die Geschichte bleibt erhalten.
-- Über den Vorbesitzer wird nichts gespeichert. Mehrfach ausführen schadet nicht.

alter table bike_passes add column if not exists claim_hash text;
alter table bike_passes add column if not exists claim_until timestamptz;

create or replace function fyf_owner_ok(k bike_passes, p_transfer text) returns boolean
language plpgsql security definer set search_path = public as $$
declare t text := upper(regexp_replace(coalesce(p_transfer, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if k.owner_fails >= 10 and k.owner_fail_at > now() - interval '1 day' then return false; end if;
  if k.transfer_hash is not null and encode(sha256(convert_to(t, 'UTF8')), 'hex') = k.transfer_hash then return true; end if;
  update bike_passes set owner_fails = case when owner_fail_at > now() - interval '1 day' then owner_fails + 1 else 1 end, owner_fail_at = now() where code = k.code;
  return false;
end $$;
revoke all on function fyf_owner_ok(bike_passes, text) from public, anon, authenticated;

-- Verkäufer: Übergabe starten
create or replace function pass_claim_start(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); tok text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if k.owner_fails >= 10 and k.owner_fail_at > now() - interval '1 day' then return jsonb_build_object('error', 'FYF_RATE'); end if;
  if not fyf_owner_ok(k, p_transfer) then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  if coalesce(k.owner_stolen, k.stolen) then return jsonb_build_object('error', 'FYF_STOLEN'); end if;
  tok := fyf_transfer_code();
  update bike_passes set claim_hash = encode(sha256(convert_to(tok, 'UTF8')), 'hex'), claim_until = now() + interval '7 days' where code = c;
  return jsonb_build_object('token', tok, 'until', now() + interval '7 days');
end $$;

-- Verkäufer: Übergabe abbrechen
create or replace function pass_claim_cancel(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not fyf_owner_ok(k, p_transfer) then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  update bike_passes set claim_hash = null, claim_until = null where code = c;
  return jsonb_build_object('ok', true);
end $$;

-- Käufer: Übernahme bestätigen
create or replace function pass_claim(p_code text, p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); tk text := upper(regexp_replace(coalesce(p_token, ''), '[^A-Za-z0-9]', '', 'g')); t text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if k.owner_fails >= 10 and k.owner_fail_at > now() - interval '1 day' then return jsonb_build_object('error', 'FYF_RATE'); end if;
  if k.claim_hash is null or k.claim_until < now() then return jsonb_build_object('error', 'FYF_CLAIM_EXPIRED'); end if;
  if encode(sha256(convert_to(tk, 'UTF8')), 'hex') <> k.claim_hash then
    update bike_passes set owner_fails = case when owner_fail_at > now() - interval '1 day' then owner_fails + 1 else 1 end, owner_fail_at = now() where code = c;
    return jsonb_build_object('error', 'FYF_BAD_TRANSFER');
  end if;
  if coalesce(k.owner_stolen, k.stolen) then return jsonb_build_object('error', 'FYF_STOLEN'); end if;
  t := fyf_transfer_code();
  update bike_passes set transfer_hash = encode(sha256(convert_to(t, 'UTF8')), 'hex'), claim_hash = null, claim_until = null,
    owner_no = coalesce(owner_no, 1) + 1, owner_since = current_date, owner_vis = null, owner_fails = 0, updated_at = now() where code = c;
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust)
    values (c, null, 'FYF', 'Besitzerwechsel', 'Privater Besitzerwechsel – vom bisherigen Besitzer freigegeben und vom neuen Besitzer bestätigt', current_date, 'self');
  return jsonb_build_object('code', c, 'transfer', t, 'owner_no', coalesce(k.owner_no, 1) + 1);
end $$;

-- Käufer: Vorschau vor dem Bestätigen (nur Name des Rads, ob Link gültig)
create or replace function pass_claim_info(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  return jsonb_build_object('name', k.payload->'bike'->>'name', 'open', k.claim_hash is not null and k.claim_until > now(), 'until', k.claim_until, 'stolen', coalesce(k.owner_stolen, k.stolen), 'owner_no', k.owner_no);
end $$;

revoke all on function pass_claim_start(text, text) from public;
revoke all on function pass_claim_cancel(text, text) from public;
revoke all on function pass_claim(text, text) from public;
revoke all on function pass_claim_info(text) from public;
grant execute on function pass_claim_start(text, text), pass_claim_cancel(text, text), pass_claim(text, text), pass_claim_info(text) to anon, authenticated;

-- ===================== plattform.sql =====================
-- FYF Plattform – relationaler Kern (Stand 16, Freigabe Dominik 15.11.2026). Nur neue Tabellen; Bestehendes bleibt.
-- Entscheidung vom 15.11.2026: Speicher „ein Datensatz je Laden“ (tenant_state) schrittweise auf Tabellen umstellen.
-- Regeln:
--  * Nur NEUE Tabellen und Funktionen. tenant_state, Pass-, Netzwerk- und alle bestehenden Tabellen bleiben unverändert.
--  * Jede Zeile hat tenant_id. Zugriff nur für Mitglieder des Ladens (RLS). Schreiben je nach Recht (has_perm).
--  * legacy_id = ID aus dem bisherigen Speicher, damit Doppelschreiben und Abgleich möglich sind.
--  * Lokal mit Postgres 16 getestet (Test: docs/supabase/tests/plattform_test.sql). Noch nicht von der App genutzt.

-- ---------- Rollen: bestehende 3 Rollen bleiben, 4 kommen dazu (Freigabe 15.11.2026) ----------
alter table memberships drop constraint if exists memberships_role_check;
alter table memberships add constraint memberships_role_check
  check (role in ('admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung','buchhaltung'));

create table if not exists role_permissions (
  role text not null,
  perm text not null,
  primary key (role, perm)
);
alter table role_permissions enable row level security;
drop policy if exists rp_read on role_permissions;
create policy rp_read on role_permissions for select using (auth.uid() is not null);

-- Startbelegung: admin darf alles (wird in has_perm geprüft), Rest nach Aufgabe
insert into role_permissions(role, perm) values
  ('fitter','kunden.schreiben'),('fitter','fitting.schreiben'),('fitter','gesundheit.lesen'),('fitter','werkstatt.schreiben'),('fitter','verkauf.schreiben'),
  ('mitarbeiter','kunden.schreiben'),('mitarbeiter','werkstatt.schreiben'),
  ('werkstattleitung','kunden.schreiben'),('werkstattleitung','werkstatt.schreiben'),('werkstattleitung','werkstatt.preise'),('werkstattleitung','lager.schreiben'),
  ('verkauf','kunden.schreiben'),('verkauf','verkauf.schreiben'),('verkauf','lager.schreiben'),
  ('filialleitung','kunden.schreiben'),('filialleitung','werkstatt.schreiben'),('filialleitung','werkstatt.preise'),('filialleitung','verkauf.schreiben'),('filialleitung','lager.schreiben'),('filialleitung','organisation.schreiben'),('filialleitung','auswertung.lesen'),
  ('buchhaltung','rechnung.lesen'),('buchhaltung','rechnung.schreiben'),('buchhaltung','auswertung.lesen')
on conflict do nothing;

create or replace function has_perm(t uuid, p text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from memberships m
    where m.user_id = auth.uid() and m.tenant_id = t
      and (m.role = 'admin' or exists (select 1 from role_permissions r where r.role = m.role and r.perm = p))
  );
$$;

-- ---------- Standorte und Abo (Preis pro Standort, Freigabe 15.11.2026) ----------
create table if not exists locations (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  legacy_id text,
  name text not null,
  address text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists subscriptions (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  location_id uuid not null references locations(id) on delete cascade,
  plan text not null check (plan in ('standard','professional')),   -- 99 € / 149 € je Standort und Monat (netto, Stand Nov. 2026)
  valid_from date not null default current_date,
  valid_until date,
  ended_reason text,
  unique (location_id, valid_from)
);

-- ---------- Kunden (B) ----------
create table if not exists customers (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  legacy_id text,
  kind text not null default 'privat' check (kind in ('privat','firma')),
  name text not null,
  company text, vat_id text, leitweg_id text,
  email text, phone text, address jsonb,
  consent jsonb not null default '{}'::jsonb,          -- Einwilligungen inkl. Gesundheitsdaten (Art. 9 DSGVO)
  health jsonb,                                        -- Körper-/Beschwerdedaten, nur mit Recht gesundheit.lesen
  extra jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id, legacy_id)
);
create table if not exists customer_contacts (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  customer_id uuid not null references customers(id) on delete cascade,
  name text not null, role text, email text, phone text
);
create table if not exists followups (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  customer_id uuid references customers(id) on delete cascade,
  due date not null, text text not null, done_at timestamptz,
  assigned_to uuid references auth.users(id) on delete set null
);
-- Endkunden-Konto (Freigabe 15.11.2026): freiwillig, Pass bleibt ohne Konto nutzbar
create table if not exists customer_accounts (
  user_id uuid not null references auth.users(id) on delete cascade,
  tenant_id uuid not null references tenants(id) on delete cascade,
  customer_id uuid not null references customers(id) on delete cascade,
  linked_at timestamptz not null default now(),
  primary key (user_id, customer_id)
);

-- ---------- Fahrräder (Verknüpfung zum bestehenden Pass über pass_code) ----------
create table if not exists bikes (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  legacy_id text,
  customer_id uuid references customers(id) on delete set null,
  pass_code text,                                      -- = bike_passes.code (bestehend, unverändert)
  brand text, model text, type text, size text, year int, color text,
  frame_hash text,                                     -- nur Hash, wie im Pass
  km int,
  data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id, legacy_id)
);

-- ---------- Werkstatt (D) ----------
create table if not exists labor_items (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  legacy_id text, cat text, name text not null, price numeric(10,2) not null default 0, checklist text, sort int default 0
);
create table if not exists check_templates (
  tenant_id uuid not null references tenants(id) on delete cascade,
  name text not null, items text[] not null default '{}',
  primary key (tenant_id, name)
);
create table if not exists work_orders (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  location_id uuid references locations(id) on delete set null,
  legacy_id text,                                      -- z. B. WO-1042
  customer_id uuid references customers(id) on delete set null,
  bike_id uuid references bikes(id) on delete set null,
  title text not null, status text not null,
  due date, assigned_to uuid references auth.users(id) on delete set null, mechanic text,
  intake jsonb, approval jsonb, qc jsonb, lease jsonb,
  created_at timestamptz not null default now(), done_at timestamptz,
  unique (tenant_id, legacy_id)
);
create table if not exists work_order_items (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  work_order_id uuid not null references work_orders(id) on delete cascade,
  kind text not null check (kind in ('Arbeit','Teil')), text text not null,
  qty numeric(10,2) not null default 1, price numeric(10,2) not null default 0,
  item_id uuid, booked boolean not null default false, sort int default 0
);
create table if not exists work_order_checks (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  work_order_id uuid not null references work_orders(id) on delete cascade,
  text text not null, source text, ok boolean not null default false, done_at timestamptz, done_by uuid, sort int default 0
);
create table if not exists time_entries (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  work_order_id uuid references work_orders(id) on delete cascade,
  user_id uuid references auth.users(id) on delete set null,
  started_at timestamptz not null, ended_at timestamptz, hours numeric(6,2)
);

-- ---------- Warenwirtschaft (G) ----------
create table if not exists items (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  legacy_id text, sku text, ean text, name text not null, maker text, supplier text,
  buy numeric(10,2), sell numeric(10,2), min_stock numeric(10,2) default 0, serial_required boolean not null default false,
  unique (tenant_id, legacy_id)
);
create table if not exists stock_moves (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  item_id uuid not null references items(id) on delete cascade,
  location_id uuid references locations(id) on delete set null,
  qty numeric(10,2) not null, reason text not null, ref text,
  created_at timestamptz not null default now(), created_by uuid default auth.uid()
);
-- Bestand ergibt sich nur aus Buchungen (nie direkt änderbar)
create or replace view stock_levels with (security_invoker = true) as
  select tenant_id, item_id, location_id, sum(qty) as qty from stock_moves group by tenant_id, item_id, location_id;
create table if not exists purchase_orders (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  supplier text not null, status text not null default 'Entwurf' check (status in ('Entwurf','Bestellt','Teilweise geliefert','Geliefert','Storniert')),
  lines jsonb not null default '[]'::jsonb, created_at timestamptz not null default now()
);
create table if not exists serials (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  item_id uuid references items(id) on delete set null, serial text not null, status text not null default 'Lager',
  unique (tenant_id, serial)
);

-- ---------- Verkauf (F) ----------
create table if not exists invoices (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  legacy_id text, number text not null, kind text not null default 'Rechnung' check (kind in ('Rechnung','Gutschrift','Storno')),
  customer_id uuid references customers(id) on delete set null,
  issued_at date not null, data jsonb not null,           -- vollständige Rechnung wie ausgestellt
  corrects uuid references invoices(id),
  created_at timestamptz not null default now(),
  unique (tenant_id, number)
);
-- Ausgestellte Rechnungen sind unveränderlich (GoBD). Korrektur nur per Storno/Gutschrift.
create or replace function invoices_lock() returns trigger language plpgsql as $$
begin raise exception 'FYF_INVOICE_LOCKED'; end; $$;
drop trigger if exists invoices_no_update on invoices;
create trigger invoices_no_update before update or delete on invoices for each row execute function invoices_lock();
create table if not exists payments (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  invoice_id uuid not null references invoices(id) on delete restrict,
  amount numeric(10,2) not null, method text, paid_at date not null default current_date
);
create table if not exists reservations (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  item_id uuid references items(id) on delete cascade, customer_id uuid references customers(id) on delete cascade,
  qty numeric(10,2) not null default 1, until date, note text
);

-- ---------- Zugriffsprotokoll Fahrraddaten (C) ----------
create table if not exists bike_access_log (
  id bigserial primary key,
  pass_code text not null, tenant_id uuid, user_id uuid default auth.uid(),
  action text not null, at timestamptz not null default now()
);

-- ---------- Zeilen-Sicherheit: Lesen = Mitglied; Schreiben = Recht ----------
do $$
declare t record;
begin
  for t in select * from (values
    ('locations','organisation.schreiben'),('subscriptions','abo.verwalten'),('customers','kunden.schreiben'),('customer_contacts','kunden.schreiben'),
    ('followups','kunden.schreiben'),('bikes','kunden.schreiben'),('labor_items','werkstatt.preise'),('check_templates','werkstatt.preise'),
    ('work_orders','werkstatt.schreiben'),('work_order_items','werkstatt.schreiben'),('work_order_checks','werkstatt.schreiben'),('time_entries','werkstatt.schreiben'),
    ('items','lager.schreiben'),('stock_moves','lager.schreiben'),('purchase_orders','lager.schreiben'),('serials','lager.schreiben'),
    ('invoices','rechnung.schreiben'),('payments','rechnung.schreiben'),('reservations','verkauf.schreiben')
  ) as v(tbl, perm) loop
    execute format('alter table %I enable row level security', t.tbl);
    execute format('drop policy if exists r_%1$s on %1$I', t.tbl);
    execute format('create policy r_%1$s on %1$I for select using (is_member(tenant_id))', t.tbl);
    execute format('drop policy if exists i_%1$s on %1$I', t.tbl);
    execute format('create policy i_%1$s on %1$I for insert with check (has_perm(tenant_id, %2$L))', t.tbl, t.perm);
    execute format('drop policy if exists u_%1$s on %1$I', t.tbl);
    execute format('create policy u_%1$s on %1$I for update using (has_perm(tenant_id, %2$L)) with check (has_perm(tenant_id, %2$L))', t.tbl, t.perm);
    execute format('drop policy if exists d_%1$s on %1$I', t.tbl);
    execute format('create policy d_%1$s on %1$I for delete using (has_perm(tenant_id, %2$L))', t.tbl, t.perm);
  end loop;
end $$;
-- Rechnungen und Zahlungen nur für Rollen mit Rechnungsrecht lesbar (nicht für jeden Mitarbeiter)
drop policy if exists r_invoices on invoices;
create policy r_invoices on invoices for select using (has_perm(tenant_id, 'rechnung.lesen') or has_perm(tenant_id, 'rechnung.schreiben') or has_perm(tenant_id, 'verkauf.schreiben'));
-- Endkunden-Konten: Kunde sieht nur seine Verknüpfung
alter table customer_accounts enable row level security;
drop policy if exists ca_own on customer_accounts;
create policy ca_own on customer_accounts for select using (user_id = auth.uid() or has_perm(tenant_id, 'kunden.schreiben'));
-- Zugriffsprotokoll: nur lesen für Admin des Ladens, schreiben nur über Server-Funktionen
alter table bike_access_log enable row level security;
drop policy if exists bal_read on bike_access_log;
create policy bal_read on bike_access_log for select using (tenant_id is not null and has_role(tenant_id, array['admin']));

-- Indizes
create index if not exists customers_tenant on customers(tenant_id);
create index if not exists bikes_tenant on bikes(tenant_id);
create index if not exists bikes_pass on bikes(pass_code);
create index if not exists wo_tenant_status on work_orders(tenant_id, status);
create index if not exists woi_wo on work_order_items(work_order_id);
create index if not exists woc_wo on work_order_checks(work_order_id);
create index if not exists moves_item on stock_moves(tenant_id, item_id);
create index if not exists inv_tenant on invoices(tenant_id, issued_at);

-- ===================== plattform2.sql =====================
-- FYF Plattform – Stand 17: Doppelschreiben (Freigabe Dominik 15.11.2026)
-- Bei jedem Speichern der bisherigen App (tenant_state) werden die neuen Tabellen automatisch mitgeschrieben.
-- Regeln:
--  * Quelle bleibt der bisherige Speicher. Die Tabellen sind ein Spiegel, bis umgeschaltet wird.
--  * Fehler beim Spiegeln dürfen das Speichern NIE verhindern (Ausnahmebehandlung, nur Warnung).
--  * Gesundheitsdaten (Körpercheck, Beschwerden) werden NICHT gespiegelt – Spalte health bleibt leer,
--    bis es ein Recht pro Spalte gibt (gesundheit.lesen).
--  * Ausgestellte Rechnungen werden nur ergänzt, nie geändert oder gelöscht.

-- Rechnungssperre: Verknüpfung zum Kunden darf beim Löschen eines Kunden entfallen, sonst nichts.
create or replace function invoices_lock() returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' and (to_jsonb(new) - 'customer_id') = (to_jsonb(old) - 'customer_id') then return new; end if;
  raise exception 'FYF_INVOICE_LOCKED';
end; $$;

create or replace function fyf_int(t text) returns int language sql immutable as $$
  select case when t ~ '^-?\d{1,9}(\.\d+)?$' then round(t::numeric)::int end $$;

create or replace function fyf_mirror() returns trigger
language plpgsql security definer set search_path = public as $$
declare t uuid := new.tenant_id; d jsonb := new.data;
begin
  begin
    -- Kunden
    insert into customers(tenant_id, legacy_id, kind, name, company, vat_id, leitweg_id, email, phone, address, consent, extra, updated_at)
    select t, e->>'id',
           case when e->>'kind' = 'firma' or (coalesce(e->>'kind','') = '' and coalesce(e->'invAddr'->>'company','') <> '') then 'firma' else 'privat' end,
           coalesce(nullif(e->>'name',''), 'Ohne Namen'),
           coalesce(nullif(e->>'company',''), e->'invAddr'->>'company'),
           e->>'vatId', coalesce(nullif(e->>'leitweg',''), e->'invAddr'->>'ref'),
           e->>'email', e->>'phone',
           jsonb_strip_nulls(jsonb_build_object('text', e->>'address', 'street', e->'invAddr'->>'street', 'zip', e->'invAddr'->>'zip', 'city', e->'invAddr'->>'city')),
           jsonb_strip_nulls(jsonb_build_object('consent', e->'consent', 'info', e->'consentInfo')),
           jsonb_strip_nulls(jsonb_build_object('since', e->>'since', 'discipline', e->>'discipline', 'tags', e->'tags')),
           now()
      from jsonb_array_elements(coalesce(d->'customers','[]')) e where e->>'id' is not null
    on conflict (tenant_id, legacy_id) do update set kind = excluded.kind, name = excluded.name, company = excluded.company, vat_id = excluded.vat_id,
      leitweg_id = excluded.leitweg_id, email = excluded.email, phone = excluded.phone, address = excluded.address, consent = excluded.consent,
      extra = excluded.extra, updated_at = now();
    delete from customers c where c.tenant_id = t and c.legacy_id is not null
      and not exists (select 1 from jsonb_array_elements(coalesce(d->'customers','[]')) e where e->>'id' = c.legacy_id);

    delete from customer_contacts where tenant_id = t;
    insert into customer_contacts(tenant_id, customer_id, name, role, email, phone)
    select t, c.id, coalesce(nullif(p->>'name',''), '–'), p->>'role', p->>'email', p->>'phone'
      from jsonb_array_elements(coalesce(d->'customers','[]')) e
      join customers c on c.tenant_id = t and c.legacy_id = e->>'id'
      cross join lateral jsonb_array_elements(case when jsonb_typeof(e->'contacts') = 'array' then e->'contacts' else '[]'::jsonb end) p;

    delete from followups where tenant_id = t;
    insert into followups(tenant_id, customer_id, due, text, done_at)
    select t, c.id, fyf_d(w->>'due'), left(coalesce(w->>'text',''), 160), case when fyf_d(w->>'done') is not null then fyf_d(w->>'done')::timestamptz end
      from jsonb_array_elements(coalesce(d->'customers','[]')) e
      join customers c on c.tenant_id = t and c.legacy_id = e->>'id'
      cross join lateral jsonb_array_elements(case when jsonb_typeof(e->'wv') = 'array' then e->'wv' else '[]'::jsonb end) w
     where fyf_d(w->>'due') is not null;

    -- Fahrräder
    insert into bikes(tenant_id, legacy_id, customer_id, pass_code, brand, model, type, size, year, color, km, data, updated_at)
    select t, e->>'id', c.id, e->'qr'->>'code', e->>'brand', e->>'model', e->>'type', e->>'size', fyf_int(e->>'year'), e->>'color', fyf_int(e->>'km'),
           jsonb_strip_nulls(jsonb_build_object('parts', e->'parts', 'saddle', e->>'saddle', 'pedal', e->>'pedal', 'lease', e->'lease', 'purchase', e->'purchase')), now()
      from jsonb_array_elements(coalesce(d->'bikes','[]')) e
      left join customers c on c.tenant_id = t and c.legacy_id = e->>'customerId'
     where e->>'id' is not null
    on conflict (tenant_id, legacy_id) do update set customer_id = excluded.customer_id, pass_code = excluded.pass_code, brand = excluded.brand, model = excluded.model,
      type = excluded.type, size = excluded.size, year = excluded.year, color = excluded.color, km = excluded.km, data = excluded.data, updated_at = now();
    delete from bikes b where b.tenant_id = t and b.legacy_id is not null
      and not exists (select 1 from jsonb_array_elements(coalesce(d->'bikes','[]')) e where e->>'id' = b.legacy_id);

    -- Werkstatt
    insert into work_orders(tenant_id, legacy_id, customer_id, bike_id, title, status, due, mechanic, intake, approval, qc, lease, created_at, done_at)
    select t, e->>'id', c.id, b.id, coalesce(nullif(e->>'title',''), 'Werkstattauftrag'), coalesce(nullif(e->>'status',''), 'Angenommen'), fyf_d(e->>'due'), e->>'mechanic',
           e->'intake', e->'approval', e->'qc', e->'lease', coalesce(fyf_d(e->>'created')::timestamptz, now()), fyf_d(e->>'doneAt')::timestamptz
      from jsonb_array_elements(coalesce(d->'workshop','[]')) e
      left join customers c on c.tenant_id = t and c.legacy_id = e->>'customerId'
      left join bikes b on b.tenant_id = t and b.legacy_id = e->>'bikeId'
     where e->>'id' is not null
    on conflict (tenant_id, legacy_id) do update set customer_id = excluded.customer_id, bike_id = excluded.bike_id, title = excluded.title, status = excluded.status,
      due = excluded.due, mechanic = excluded.mechanic, intake = excluded.intake, approval = excluded.approval, qc = excluded.qc, lease = excluded.lease, done_at = excluded.done_at;
    delete from work_orders w where w.tenant_id = t and w.legacy_id is not null
      and not exists (select 1 from jsonb_array_elements(coalesce(d->'workshop','[]')) e where e->>'id' = w.legacy_id);

    delete from work_order_items where tenant_id = t;
    insert into work_order_items(tenant_id, work_order_id, kind, text, qty, price, booked, sort)
    select t, w.id, case when p->>'kind' = 'Teil' then 'Teil' else 'Arbeit' end, left(coalesce(p->>'t',''), 200),
           coalesce(fyf_n(p->>'qty'), 1), coalesce(fyf_n(p->>'price'), 0), coalesce((p->>'booked')::boolean, false), (o - 1)::int
      from jsonb_array_elements(coalesce(d->'workshop','[]')) e
      join work_orders w on w.tenant_id = t and w.legacy_id = e->>'id'
      cross join lateral jsonb_array_elements(case when jsonb_typeof(e->'positions') = 'array' then e->'positions' else '[]'::jsonb end) with ordinality as x(p, o);

    delete from work_order_checks where tenant_id = t;
    insert into work_order_checks(tenant_id, work_order_id, text, source, ok, sort)
    select t, w.id, left(coalesce(k->>'t',''), 200), k->>'src', coalesce((k->>'ok')::boolean, false), (o - 1)::int
      from jsonb_array_elements(coalesce(d->'workshop','[]')) e
      join work_orders w on w.tenant_id = t and w.legacy_id = e->>'id'
      cross join lateral jsonb_array_elements(case when jsonb_typeof(e->'checklist') = 'array' then e->'checklist' else '[]'::jsonb end) with ordinality as x(k, o);

    -- Preisliste und Checklisten
    delete from labor_items where tenant_id = t;
    insert into labor_items(tenant_id, legacy_id, cat, name, price, checklist, sort)
    select t, e->>'id', e->>'cat', left(coalesce(e->>'name',''), 120), coalesce(fyf_n(e->>'price'), 0), nullif(e->>'tpl',''), (o - 1)::int
      from jsonb_array_elements(case when jsonb_typeof(d->'labor') = 'array' then d->'labor' else '[]'::jsonb end) with ordinality as x(e, o);
    delete from check_templates where tenant_id = t;
    insert into check_templates(tenant_id, name, items)
    select t, k, array(select jsonb_array_elements_text(v))
      from jsonb_each(case when jsonb_typeof(d->'checkTpl') = 'object' then d->'checkTpl' else '{}'::jsonb end) as y(k, v)
     where jsonb_typeof(v) = 'array';

    -- Rechnungen: nur neue ergänzen (ausgestellt = unveränderlich)
    insert into invoices(tenant_id, legacy_id, number, kind, customer_id, issued_at, data)
    select t, e->>'id', e->>'no', case when e->>'type' = 'storno' then 'Storno' else 'Rechnung' end, c.id, fyf_d(e->>'date'), e
      from jsonb_array_elements(coalesce(d->'invoices','[]')) e
      left join customers c on c.tenant_id = t and c.legacy_id = e->>'customerId'
     where coalesce(e->>'no','') <> '' and fyf_d(e->>'date') is not null
    on conflict (tenant_id, number) do nothing;
  exception when others then
    raise warning 'FYF Spiegel übersprungen (%): %', sqlstate, sqlerrm;
  end;
  return new;
end $$;

drop trigger if exists fyf_mirror_t on tenant_state;
create trigger fyf_mirror_t after insert or update of data on tenant_state for each row execute function fyf_mirror();

-- Einmal für alle vorhandenen Läden spiegeln (ändert tenant_state nicht)
do $$ declare r record; begin
  for r in select tenant_id, data from tenant_state loop
    update tenant_state set data = data where tenant_id = r.tenant_id;
  end loop;
end $$;

-- ===================== stand18.sql =====================
-- FYF – Stand 18 (Freigabe Dominik 15.11.2026)
-- 1) Cloud-Sicherung für die Pass-App ohne E-Mail: Der Kunde bekommt einen Sicherungscode. Die Daten werden IM HANDY
--    damit verschlüsselt (AES-GCM). Der Server sieht nur verschlüsselten Text und einen Prüfwert – nie den Code.
-- 2) Werkstatt-Status im Pass: Der Besitzer (mit Teil-II-Code) sieht laufende Werkstattaufträge zu seinem Rad.
--    Nur Status, Titel, Termin und Laden – keine Preise, keine Mitarbeiternamen.
-- Mehrfach ausführen schadet nicht.

create table if not exists pass_vault (
  id_hash text primary key check (id_hash ~ '^[0-9a-f]{64}$'),
  blob text not null,
  size int not null,
  ver int not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table pass_vault enable row level security;   -- keine Policy: nur über die Funktionen unten
revoke all on pass_vault from anon, authenticated;

-- p_id = Prüfwert aus dem Handy (64 hex). Gespeichert wird nur sha256(p_id).
create or replace function vault_get(p_id text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v pass_vault; h text;
begin
  if p_id !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_ID'); end if;
  h := encode(sha256(convert_to(p_id, 'UTF8')), 'hex');
  select * into v from pass_vault where id_hash = h;
  if v.id_hash is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  return jsonb_build_object('blob', v.blob, 'ver', v.ver, 'updated_at', v.updated_at);
end $$;

create or replace function vault_head(p_id text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v pass_vault; h text;
begin
  if p_id !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_ID'); end if;
  h := encode(sha256(convert_to(p_id, 'UTF8')), 'hex');
  select * into v from pass_vault where id_hash = h;
  if v.id_hash is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  return jsonb_build_object('ver', v.ver, 'updated_at', v.updated_at, 'size', v.size);
end $$;

-- p_ver = Version, auf der das Handy aufbaut (0 = neu). Passt sie nicht, wurde inzwischen woanders gespeichert → FYF_CONFLICT.
create or replace function vault_put(p_id text, p_blob text, p_ver int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v pass_vault; h text; n int := length(coalesce(p_blob, ''));
begin
  if p_id !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_ID'); end if;
  if n < 20 or n > 4000000 then return jsonb_build_object('error', 'FYF_TOO_BIG'); end if;
  if p_blob !~ '^v1\.[A-Za-z0-9+/=]+\.[A-Za-z0-9+/=]+$' then return jsonb_build_object('error', 'FYF_BAD_BLOB'); end if;
  h := encode(sha256(convert_to(p_id, 'UTF8')), 'hex');
  select * into v from pass_vault where id_hash = h for update;
  if v.id_hash is null then
    if (select coalesce(sum(size), 0) from pass_vault) > 400000000 then return jsonb_build_object('error', 'FYF_FULL'); end if;
    if (select count(*) from pass_vault where created_at > now() - interval '1 hour') > 300 then return jsonb_build_object('error', 'FYF_RATE'); end if;
    insert into pass_vault(id_hash, blob, size) values (h, p_blob, n);
    return jsonb_build_object('ver', 1, 'updated_at', now());
  end if;
  if coalesce(p_ver, 0) <> v.ver then return jsonb_build_object('error', 'FYF_CONFLICT', 'ver', v.ver, 'updated_at', v.updated_at); end if;
  update pass_vault set blob = p_blob, size = n, ver = v.ver + 1, updated_at = now() where id_hash = h;
  return jsonb_build_object('ver', v.ver + 1, 'updated_at', now());
end $$;

create or replace function vault_delete(p_id text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if p_id !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_ID'); end if;
  delete from pass_vault where id_hash = encode(sha256(convert_to(p_id, 'UTF8')), 'hex');
  return jsonb_build_object('ok', true);
end $$;
revoke all on function vault_get(text), vault_head(text), vault_put(text, text, int), vault_delete(text) from public;
grant execute on function vault_get(text), vault_head(text), vault_put(text, text, int), vault_delete(text) to anon, authenticated;

-- Werkstattaufträge zu einem Pass (aus dem Spiegel work_orders/bikes, Stand 17)
create or replace function fyf_pass_workshop(c text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('shop', t.name, 'title', w.title, 'status', w.status, 'due', w.due,
           'since', w.created_at, 'done', w.done_at, 'approval', w.status = 'Freigabe ausstehend') order by w.created_at desc), '[]'::jsonb)
    from work_orders w join bikes b on b.id = w.bike_id join tenants t on t.id = w.tenant_id
   where b.pass_code = c and w.status <> 'Storniert'
     and (w.done_at is null or w.done_at > now() - interval '14 days') and w.created_at > now() - interval '120 days';
$$;
revoke all on function fyf_pass_workshop(text) from public, anon, authenticated;

create or replace function pass_get_owner(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k record; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); t text := upper(regexp_replace(coalesce(p_transfer, ''), '[^A-Za-z0-9]', '', 'g')); sh text;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if k.owner_fails >= 10 and k.owner_fail_at > now() - interval '1 day' then return jsonb_build_object('error', 'FYF_RATE'); end if;
  if k.transfer_hash is null or encode(sha256(convert_to(t, 'UTF8')), 'hex') <> k.transfer_hash then
    update bike_passes set owner_fails = case when owner_fail_at > now() - interval '1 day' then owner_fails + 1 else 1 end, owner_fail_at = now() where code = c;
    return jsonb_build_object('error', 'FYF_BAD_TRANSFER');
  end if;
  select name into sh from tenants where id = k.tenant_id;
  return k.payload || jsonb_build_object('shop', coalesce(k.payload->'shop', '{}'::jsonb) || jsonb_build_object('name', coalesce(nullif(k.payload->'shop'->>'name', ''), sh)),
    'code', c, 'limited', false, 'owner_view', true, 'stolen', coalesce(k.owner_stolen, k.stolen), 'visibility', coalesce(k.owner_vis, k.visibility), 'updated_at', k.updated_at, 'created_at', k.created_at,
    'owner_no', k.owner_no, 'owner_since', k.owner_since, 'withdrawn', false, 'self', k.tenant_id is null,
    'entries', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'shop', e.shop, 'kind', e.kind, 'text', e.body, 'km', e.km, 'date', e.done_on,
                           'trust', e.trust, 'receipt', e.receipt, 'corrects', e.corrects, 'at', e.created_at) order by e.done_on desc, e.id desc)
                         from bike_pass_entries e where e.code = c), '[]'::jsonb),
    'workshop', fyf_pass_workshop(c));
end $$;
revoke all on function pass_get_owner(text, text) from public;
grant execute on function pass_get_owner(text, text) to anon, authenticated;

-- ===================== stand19.sql =====================
-- FYF – Stand 19 (16.11.2026): Gebuchte freie Zeit sofort sperren.
-- Wählt jemand in der Händlersuche eine „freie Zeit“, wird sie beim Absenden aus den veröffentlichten Zeiten entfernt.
-- So kann dieselbe Uhrzeit nicht zweimal angefragt werden, auch bevor der Laden die App öffnet.
-- Format von preferred (aus finder.html): "Fr., 20.11.2026 09:00 (freie Zeit)". Mehrfach ausführen schadet nicht.

create or replace function fyf_slot_take() returns trigger
language plpgsql security definer set search_path = public as $$
declare m text[]; d text; t text;
begin
  begin
    if new.preferred is null or new.preferred not like '%(freie Zeit)%' then return new; end if;
    m := regexp_match(new.preferred, '(\d{2})\.(\d{2})\.(\d{4})\D+(\d{2}:\d{2})');
    if m is null then return new; end if;
    d := m[3] || '-' || m[2] || '-' || m[1]; t := m[4];
    update dealer_profiles p
       set slots = coalesce((
             select jsonb_agg(case when e->>'d' = d
                                   then jsonb_set(e, '{t}', coalesce((select jsonb_agg(x) from jsonb_array_elements(e->'t') x where x #>> '{}' <> t), '[]'::jsonb))
                                   else e end)
               from jsonb_array_elements(p.slots) e), '[]'::jsonb)
     where p.tenant_id = new.tenant_id and jsonb_typeof(p.slots) = 'array';
  exception when others then
    raise warning 'FYF Slot nicht gesperrt (%): %', sqlstate, sqlerrm;
  end;
  return new;
end $$;

drop trigger if exists fyf_slot_take_t on inquiries;
create trigger fyf_slot_take_t after insert on inquiries for each row execute function fyf_slot_take();

-- ===================== stand20.sql =====================
-- FYF – Stand 20 (16.11.2026): Akku-Diebstahl und anonyme Laufleistungen.
-- 1. Akku als gestohlen melden: nur der Besitzer (Übergabe-Code, Teil II). Gespeichert wird nur ein Prüfwert (SHA-256) der Akku-Seriennummer.
--    Jeder kann einen Prüfwert abfragen (Käufer, Werkstatt) und erfährt nur: gestohlen ja/nein.
-- 2. Laufleistungen beim Teiletausch (Modell, Teil, Kilometer), freiwillig und ohne Pass-Code. Auswertung erst ab 5 Rädern je Modell und Teil.
-- Mehrfach ausführen schadet nicht.

create table if not exists battery_flags (
  bat_hash text primary key check (bat_hash ~ '^[0-9a-f]{64}$'),
  code text not null references bike_passes(code) on delete cascade,
  stolen boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table battery_flags enable row level security;

create or replace function pass_battery_set(p_code text, p_transfer text, p_bh text, p_stolen boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if coalesce(p_bh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not fyf_owner_ok(k, p_transfer) then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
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

create or replace function battery_check(p_bh text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(p_bh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  return jsonb_build_object('stolen', exists (select 1 from battery_flags f join bike_passes p on p.code = f.code where f.bat_hash = p_bh and f.stolen and p.withdrawn_at is null));
end $$;
revoke all on function battery_check(text) from public;
grant execute on function battery_check(text) to anon, authenticated;

create table if not exists wear_stats (
  id bigserial primary key,
  model text not null check (length(model) between 3 and 60),
  part text not null check (part in ('chain','cassette','chainring','pads','rotors','tires')),
  km int not null check (km between 50 and 100000),
  ref text not null unique check (ref ~ '^[0-9a-f]{32}$'),
  created_at timestamptz not null default now()
);
create index if not exists wear_stats_mp on wear_stats (model, part);
alter table wear_stats enable row level security;

create or replace function wear_submit(p_model text, p_part text, p_km int, p_ref text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m text := lower(regexp_replace(trim(coalesce(p_model, '')), '\s+', ' ', 'g'));
begin
  if length(m) not between 3 and 60 or coalesce(p_part, '') not in ('chain','cassette','chainring','pads','rotors','tires') or p_km is null or p_km not between 50 and 100000 or coalesce(p_ref, '') !~ '^[0-9a-f]{32}$' then
    return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if (select count(*) from wear_stats where created_at > now() - interval '1 hour') >= 500 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  insert into wear_stats(model, part, km, ref) values (m, p_part, p_km, p_ref) on conflict (ref) do nothing;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function wear_submit(text, text, int, text) from public;
grant execute on function wear_submit(text, text, int, text) to anon, authenticated;

-- Nur zusammengefasst und erst ab 5 Einträgen je Modell und Teil
create or replace function wear_stats(p_model text) returns jsonb
language sql security definer set search_path = public stable as $$
  select coalesce(jsonb_agg(jsonb_build_object('part', part, 'n', n, 'median', med, 'p25', p25, 'p75', p75)), '[]'::jsonb) from (
    select part, count(*) as n,
           round(percentile_cont(0.5) within group (order by km))::int as med,
           round(percentile_cont(0.25) within group (order by km))::int as p25,
           round(percentile_cont(0.75) within group (order by km))::int as p75
      from wear_stats where model = lower(regexp_replace(trim(coalesce(p_model, '')), '\s+', ' ', 'g'))
     group by part having count(*) >= 5) s;
$$;
revoke all on function wear_stats(text) from public;
grant execute on function wear_stats(text) to anon, authenticated;

-- ===================== stand21.sql =====================
-- FYF – Stand 21 (16.11.2026): Rechnungsarchiv (GoBD), Fehlerberichte, Rückrufliste in der Datenbank.
-- 1. invoice_archive: Jede Rechnung und jede Stornorechnung wird beim Erstellen unveränderbar abgelegt.
--    Kein Ändern, kein Löschen (Trigger). Jeder Eintrag enthält den Hash des vorherigen (Kette je Laden),
--    so fällt jede nachträgliche Manipulation bei der Prüfung auf. Nur Admin und Fitter dürfen ablegen.
-- 2. app_errors: Programmfehler aus den Apps (ohne Kundendaten, gekürzt, Rate-Limit). Lesen nur Plattform-Admins.
-- 3. recalls: Rückrufliste, gepflegt von Plattform-Admins in der App; jeder darf lesen.
-- Mehrfach ausführen schadet nicht.

create table if not exists invoice_archive (
  id bigserial primary key,
  tenant_id uuid not null references tenants(id) on delete restrict,
  inv_id text not null,
  inv_no text not null,
  kind text not null check (kind in ('rechnung','storno')),
  payload jsonb not null,
  xml text,
  prev_hash text,
  hash text not null,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (tenant_id, inv_id)
);
alter table invoice_archive enable row level security;
create or replace function fyf_invoice_archive_lock() returns trigger language plpgsql as $$
begin raise exception 'FYF_LOCKED'; end $$;
drop trigger if exists invoice_archive_lock on invoice_archive;
create trigger invoice_archive_lock before update or delete on invoice_archive for each row execute function fyf_invoice_archive_lock();

create or replace function invoice_archive_put(p_tenant uuid, p_inv_id text, p_no text, p_kind text, p_payload jsonb, p_xml text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare prev text; h text; ex record;
begin
  if not has_role(p_tenant, array['admin','fitter']) then raise exception 'FYF_DENIED'; end if;
  if coalesce(p_inv_id, '') = '' or length(p_inv_id) > 60 or coalesce(p_no, '') = '' or length(p_no) > 40 or p_kind not in ('rechnung','storno')
     or p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 200000 or length(coalesce(p_xml, '')) > 400000 then
    return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  select * into ex from invoice_archive where tenant_id = p_tenant and inv_id = p_inv_id;
  if ex.id is not null then return jsonb_build_object('ok', true, 'hash', ex.hash, 'existing', true, 'same', ex.payload = p_payload); end if;
  perform pg_advisory_xact_lock(hashtext('fyf_inv_' || p_tenant::text));
  select hash into prev from invoice_archive where tenant_id = p_tenant order by id desc limit 1;
  h := encode(sha256(convert_to(coalesce(prev, '') || '|' || p_inv_id || '|' || p_no || '|' || p_kind || '|' || p_payload::text, 'UTF8')), 'hex');
  insert into invoice_archive(tenant_id, inv_id, inv_no, kind, payload, xml, prev_hash, hash) values (p_tenant, p_inv_id, p_no, p_kind, p_payload, nullif(p_xml, ''), prev, h);
  return jsonb_build_object('ok', true, 'hash', h);
end $$;
revoke all on function invoice_archive_put(uuid, text, text, text, jsonb, text) from public, anon;
grant execute on function invoice_archive_put(uuid, text, text, text, jsonb, text) to authenticated;

-- Prüfen: Kette vollständig und unverändert? Gibt Anzahl, ersten/letzten Eintrag und die erste Abweichung zurück.
create or replace function invoice_archive_verify(p_tenant uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r record; prev text := null; n int := 0; bad text := null; first_no text; last_no text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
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

-- Export für Steuerberater / Betriebsprüfung (alle Rechnungen mit Hash)
create or replace function invoice_archive_export(p_tenant uuid, p_from date, p_to date) returns jsonb
language sql security definer set search_path = public stable as $$
  select case when is_member(p_tenant) then coalesce(jsonb_agg(jsonb_build_object('no', inv_no, 'kind', kind, 'created_at', created_at, 'hash', hash, 'prev_hash', prev_hash, 'payload', payload) order by id), '[]'::jsonb) else null end
    from invoice_archive where tenant_id = p_tenant and created_at::date between coalesce(p_from, '2000-01-01') and coalesce(p_to, '2999-12-31');
$$;
revoke all on function invoice_archive_export(uuid, date, date) from public, anon;
grant execute on function invoice_archive_export(uuid, date, date) to authenticated;

-- ---------- Fehlerberichte ----------
create table if not exists app_errors (
  id bigserial primary key,
  at timestamptz not null default now(),
  app text not null check (app in ('laden','pass','finder','status')),
  ver text check (length(ver) <= 40),
  msg text not null check (length(msg) <= 400),
  src text check (length(src) <= 300),
  ua text check (length(ua) <= 160),
  n int not null default 1
);
create index if not exists app_errors_at on app_errors (at desc);
alter table app_errors enable row level security;
create or replace function app_error_log(p_app text, p_ver text, p_msg text, p_src text, p_ua text) returns void
language plpgsql security definer set search_path = public as $$
declare m text := left(coalesce(p_msg, ''), 400); s text := left(coalesce(p_src, ''), 300);
begin
  if coalesce(p_app, '') not in ('laden','pass','finder','status') or length(m) < 3 then return; end if;
  if (select count(*) from app_errors where at > now() - interval '1 hour') >= 300 then return; end if;
  update app_errors set n = n + 1, at = now() where msg = m and coalesce(src, '') = s and app = p_app and coalesce(ver, '') = coalesce(left(p_ver, 40), '') and at > now() - interval '1 day';
  if not found then insert into app_errors(app, ver, msg, src, ua) values (p_app, left(p_ver, 40), m, s, left(coalesce(p_ua, ''), 160)); end if;
  delete from app_errors where at < now() - interval '90 days';
end $$;
revoke all on function app_error_log(text, text, text, text, text) from public;
grant execute on function app_error_log(text, text, text, text, text) to anon, authenticated;
create or replace function app_errors_list() returns jsonb
language sql security definer set search_path = public stable as $$
  select case when is_platform_admin() then coalesce((select jsonb_agg(to_jsonb(e) order by e.at desc) from (select * from app_errors order by at desc limit 200) e), '[]'::jsonb) else null end;
$$;
revoke all on function app_errors_list() from public, anon;
grant execute on function app_errors_list() to authenticated;

-- ---------- Rückrufliste ----------
create table if not exists recalls (
  id text primary key check (id ~ '^[a-z0-9-]{3,80}$'),
  data jsonb not null,
  active boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table recalls enable row level security;
create or replace function recalls_list() returns jsonb
language sql security definer set search_path = public stable as $$
  select coalesce(jsonb_agg(data || jsonb_build_object('id', id) order by (data->>'date') desc), '[]'::jsonb) from recalls where active;
$$;
revoke all on function recalls_list() from public;
grant execute on function recalls_list() to anon, authenticated;
create or replace function recalls_put(p_id text, p_data jsonb, p_active boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  if coalesce(p_id, '') !~ '^[a-z0-9-]{3,80}$' or p_data is null or jsonb_typeof(p_data) <> 'object' or length(p_data::text) > 4000
     or coalesce(p_data->>'brand', '') = '' or coalesce(p_data->>'title', '') = '' or coalesce(p_data->>'url', '') !~ '^https://' then
    return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  insert into recalls(id, data, active) values (p_id, p_data - 'id', coalesce(p_active, true))
    on conflict (id) do update set data = excluded.data, active = excluded.active, updated_at = now();
  return jsonb_build_object('ok', true);
end $$;
revoke all on function recalls_put(text, jsonb, boolean) from public, anon;
grant execute on function recalls_put(text, jsonb, boolean) to authenticated;

-- ===================== stand22.sql =====================
-- FYF – Stand 22 (16.11.2026): anonyme Nutzungszählung.
-- Gezählt wird nur: Tag, App, Ereignis (z. B. „tool_svc“), Anzahl. Keine Codes, keine Nutzer-IDs, keine IP-Adressen in der Tabelle.
-- Die Apps senden jedes Ereignis höchstens einmal pro Gerät und Tag. Lesen nur Plattform-Admins.
create table if not exists usage_daily (
  day date not null default current_date,
  app text not null check (app in ('pass','laden','finder')),
  event text not null check (event ~ '^[a-z0-9_]{2,40}$'),
  n int not null default 0,
  primary key (day, app, event)
);
alter table usage_daily enable row level security;
create or replace function usage_hit(p_app text, p_event text) returns void
language plpgsql security definer set search_path = public as $$
declare e text := lower(regexp_replace(coalesce(p_event, ''), '[^a-zA-Z0-9_]', '_', 'g'));
begin
  if coalesce(p_app, '') not in ('pass','laden','finder') or e !~ '^[a-z0-9_]{2,40}$' then return; end if;
  if (select count(*) from usage_daily where day = current_date) >= 400 and not exists (select 1 from usage_daily where day = current_date and app = p_app and event = e) then return; end if;
  insert into usage_daily(day, app, event, n) values (current_date, p_app, e, 1) on conflict (day, app, event) do update set n = usage_daily.n + 1;
  delete from usage_daily where day < current_date - 400;
end $$;
revoke all on function usage_hit(text, text) from public;
grant execute on function usage_hit(text, text) to anon, authenticated;
create or replace function usage_stats(p_days int) returns jsonb
language sql security definer set search_path = public stable as $$
  select case when is_platform_admin() then coalesce((select jsonb_agg(jsonb_build_object('app', app, 'event', event, 'n', s, 'days', d, 'today', t) order by app, s desc) from (
    select app, event, sum(n) as s, count(*) as d, sum(n) filter (where day = current_date) as t from usage_daily where day > current_date - greatest(1, least(coalesce(p_days, 30), 400)) group by app, event) x), '[]'::jsonb) else null end;
$$;
revoke all on function usage_stats(int) from public, anon;
grant execute on function usage_stats(int) to authenticated;

-- ===================== stand23.sql =====================
-- FYF – Stand 23 (16.11.2026): Kalender-Abo für iPhone, Google und Outlook.
-- Der Laden bekommt einen geheimen Link. Kalender-Apps rufen ihn regelmäßig ab und zeigen die Termine (S.appts) an.
-- Kein Login im Kalender nötig. Wer den Link hat, sieht die Termine – deshalb: Link nur ins eigene Gerät, bei Verdacht „neuer Link“.
-- Antwort ist eine .ics-Datei (text/calendar). Unbekannter Link → leerer Kalender (verrät nichts).
create table if not exists cal_feeds (
  tenant_id uuid primary key references tenants(id) on delete cascade,
  token text not null unique,
  names boolean not null default true,
  created_at timestamptz not null default now()
);
alter table cal_feeds enable row level security;

-- Link holen (Mitglied) oder neu erzeugen/abschalten (nur Admin). Gibt den Token zurück, '' wenn abgeschaltet.
create or replace function cal_feed_token(p_tenant uuid, p_action text default 'get', p_names boolean default null) returns text
language plpgsql security definer set search_path = public as $$
declare t text;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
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

create or replace function fyf_ics_txt(s text) returns text language sql immutable as $$
  select replace(replace(replace(replace(replace(coalesce(s, ''), '\', '\\'), ';', '\;'), ',', '\,'), chr(13), ''), chr(10), '\n');
$$;

-- PostgREST: Rückgabetyp "*/*" = Antwort in beliebigem Format, egal welchen Accept-Header die Kalender-App schickt.
do $$ begin create domain "*/*" as bytea; exception when duplicate_object then null; end $$;

create or replace function cal_feed(t text) returns "*/*"
language plpgsql security definer stable set search_path = public as $$
declare f record; d jsonb; a jsonb; c jsonb; out text; nm text; st timestamptz; dur int; shop text; sumtxt text; desctxt text;
begin
  perform set_config('response.headers', '[{"Content-Type":"text/calendar; charset=utf-8"},{"Content-Disposition":"inline; filename=\"fyf-termine.ics\""},{"Cache-Control":"no-store"}]', true);
  out := 'BEGIN:VCALENDAR' || chr(13) || chr(10) || 'VERSION:2.0' || chr(13) || chr(10) || 'PRODID:-//FYF Fit your Frame//Termine//DE' || chr(13) || chr(10)
      || 'CALSCALE:GREGORIAN' || chr(13) || chr(10) || 'METHOD:PUBLISH' || chr(13) || chr(10) || 'REFRESH-INTERVAL;VALUE=DURATION:PT15M' || chr(13) || chr(10)
      || 'X-PUBLISHED-TTL:PT15M' || chr(13) || chr(10);
  select * into f from cal_feeds where token = t and length(coalesce(t, '')) >= 32;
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

-- ===================== stand24.sql =====================
-- FYF – Stand 24 (21.11.2026): Werkstatt-Bewertungen.
-- Regeln:
--  * Bewerten kann nur der Besitzer eines Fahrradpasses (Nachweis: Übergabe-Code), und nur einen Service,
--    den eine FYF-Werkstatt selbst in den Pass eingetragen hat (kein Eintrag „Besitzer“), höchstens 120 Tage alt.
--  * Eine Bewertung je Service-Eintrag, höchstens eine je Pass und Werkstatt in 180 Tagen.
--  * Öffentlich sind nur Sterne, Text, Monat und Antwort der Werkstatt – keine Namen, kein Pass-Code.
--  * Die Werkstatt kann antworten und eine Bewertung melden. Ausblenden kann nur die Plattform (nach Prüfung).
create table if not exists shop_reviews (
  id bigserial primary key,
  tenant_id uuid not null references tenants(id) on delete cascade,
  code text not null,
  entry_id bigint not null unique,
  stars int not null check (stars between 1 and 5),
  body text check (length(body) <= 600),
  created_at timestamptz not null default now(),
  reply text check (length(reply) <= 600),
  reply_at timestamptz,
  reported text check (length(reported) <= 300),
  hidden boolean not null default false
);
create index if not exists shop_reviews_t on shop_reviews (tenant_id, created_at desc);
alter table shop_reviews enable row level security;

-- Besitzer: bewerten
create or replace function review_submit(p_code text, p_transfer text, p_entry bigint, p_stars int, p_text text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); e record; txt text := nullif(trim(coalesce(p_text, '')), ''); n bigint;
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not fyf_owner_ok(k, p_transfer) then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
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

-- Besitzer: welche Einträge sind schon bewertet?
create or replace function review_done(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k bike_passes; c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  select * into k from bike_passes where code = c;
  if k.code is null or not fyf_owner_ok(k, p_transfer) then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('entry', entry_id, 'stars', stars, 'reply', case when hidden then null else reply end)) from shop_reviews where code = c), '[]'::jsonb);
end $$;
revoke all on function review_done(text, text) from public;
grant execute on function review_done(text, text) to anon, authenticated;

-- Öffentlich: Bewertungen eines veröffentlichten Ladens
create or replace function review_public(p_slug text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'n', count(r.id), 'avg', round(avg(r.stars)::numeric, 1),
    'list', coalesce(jsonb_agg(jsonb_build_object('stars', r.stars, 'text', r.body, 'month', to_char(r.created_at, 'YYYY-MM'), 'reply', r.reply) order by r.created_at desc) filter (where r.id is not null), '[]'::jsonb))
  from dealer_profiles d left join shop_reviews r on r.tenant_id = d.tenant_id and not r.hidden
  where d.slug = lower(p_slug) and d.published;
$$;
revoke all on function review_public(text) from public;
grant execute on function review_public(text) to anon, authenticated;

-- Öffentlich: Übersicht für die Händlersuche (Durchschnitt erst ab 3 Bewertungen)
create or replace function review_stats() returns table(slug text, n int, avg numeric)
language sql stable security definer set search_path = public as $$
  select d.slug, count(r.id)::int, case when count(r.id) >= 3 then round(avg(r.stars)::numeric, 1) end
  from dealer_profiles d join shop_reviews r on r.tenant_id = d.tenant_id and not r.hidden
  where d.published group by d.slug;
$$;
revoke all on function review_stats() from public;
grant execute on function review_stats() to anon, authenticated;

-- Laden: eigene Bewertungen lesen, antworten, melden
create or replace function review_mine(p_tenant uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'stars', stars, 'text', body, 'at', created_at, 'reply', reply, 'reply_at', reply_at, 'reported', reported, 'hidden', hidden) order by created_at desc)
    from shop_reviews where tenant_id = p_tenant), '[]'::jsonb);
end $$;
revoke all on function review_mine(uuid) from public, anon;
grant execute on function review_mine(uuid) to authenticated;

create or replace function review_reply(p_tenant uuid, p_id bigint, p_text text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not has_role(p_tenant, array['admin','fitter']) then raise exception 'FYF_DENIED'; end if;
  if length(coalesce(p_text, '')) > 600 then raise exception 'FYF_BAD_DATA'; end if;
  update shop_reviews set reply = nullif(trim(p_text), ''), reply_at = now() where id = p_id and tenant_id = p_tenant;
end $$;
revoke all on function review_reply(uuid, bigint, text) from public, anon;
grant execute on function review_reply(uuid, bigint, text) to authenticated;

create or replace function review_report(p_tenant uuid, p_id bigint, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  update shop_reviews set reported = left(coalesce(nullif(trim(p_reason), ''), 'gemeldet'), 300) where id = p_id and tenant_id = p_tenant;
end $$;
revoke all on function review_report(uuid, bigint, text) from public, anon;
grant execute on function review_report(uuid, bigint, text) to authenticated;

-- Plattform: gemeldete Bewertungen prüfen
create or replace function review_reported() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'shop', d.name, 'stars', r.stars, 'text', r.body, 'reported', r.reported, 'hidden', r.hidden, 'at', r.created_at) order by r.created_at desc)
    from shop_reviews r left join dealer_profiles d on d.tenant_id = r.tenant_id where r.reported is not null), '[]'::jsonb);
end $$;
revoke all on function review_reported() from public, anon;
grant execute on function review_reported() to authenticated;

create or replace function review_moderate(p_id bigint, p_hide boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  update shop_reviews set hidden = coalesce(p_hide, false), reported = case when p_hide then reported else null end where id = p_id;
end $$;
revoke all on function review_moderate(bigint, boolean) from public, anon;
grant execute on function review_moderate(bigint, boolean) to authenticated;

-- ===================== stand25.sql =====================
-- FYF – Stand 25 (21.11.2026): Rechte auf dem Server (Weg A „Rollen-Filter“).
-- Problem bisher: Jedes Team-Mitglied konnte den kompletten Datenblock des Ladens lesen.
-- Jetzt:
--  * Lesen nur noch über state_get(). Die Rolle „mitarbeiter“ bekommt keine Rechnungen, Zahlungen, Verkäufe,
--    Bestellungen, Lieferanten, DATEV- und Mahn-Einstellungen. Körper-/Gesundheitsdaten der Kunden bleiben sichtbar
--    (Entscheidung Inhaber 21.11.2026).
--  * Direktes Lesen der Tabelle tenant_state nur noch für Admin und Fitter.
--  * save_state(): Für „mitarbeiter“ bleiben die verborgenen Teile auf dem Server unverändert. Neue Zahlungen und
--    Verkäufe (z. B. Kasse bei Abholung) werden angehängt, alte kann ein Mitarbeiter weder ändern noch löschen.
--  * Rückweg: fyf_hidden_keys() leer zurückgeben lassen → Verhalten wie vorher.
create or replace function fyf_hidden_keys(p_role text) returns text[]
language sql immutable as $$
  select case when p_role = 'mitarbeiter'
    then array['invoices','invSeq','payments','sales','purchaseOrders','suppliers','datev','dunCfg']
    else array[]::text[] end;
$$;
-- Teile, an die ein Mitarbeiter nur anhängen darf (Einträge mit neuer id)
create or replace function fyf_append_keys() returns text[] language sql immutable as $$ select array['payments','sales']; $$;

create or replace function state_get(p_tenant uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r text; t tenant_state; h text[];
begin
  if auth.uid() is null then raise exception 'FYF_DENIED'; end if;
  select role into r from memberships where user_id = auth.uid() and tenant_id = p_tenant;
  if r is null then raise exception 'FYF_DENIED'; end if;
  select * into t from tenant_state where tenant_id = p_tenant;
  if t.tenant_id is null then return null; end if;
  h := fyf_hidden_keys(r);
  return jsonb_build_object('version', t.version, 'updated_at', t.updated_at, 'role', r, 'hidden', to_jsonb(h), 'data', t.data - h);
end $$;
revoke all on function state_get(uuid) from public, anon;
grant execute on function state_get(uuid) to authenticated;

-- Verborgene Teile aus dem alten Stand übernehmen; bei Anhäng-Teilen neue Einträge (neue id) ergänzen.
create or replace function fyf_merge_hidden(p_role text, p_old jsonb, p_new jsonb) returns jsonb
language plpgsql immutable as $$
declare k text; n jsonb := p_new; oldarr jsonb; add jsonb;
begin
  foreach k in array fyf_hidden_keys(p_role) loop
    if k = any(fyf_append_keys()) then
      oldarr := coalesce(p_old -> k, '[]'::jsonb);
      if jsonb_typeof(oldarr) <> 'array' then oldarr := '[]'::jsonb; end if;
      select coalesce(jsonb_agg(x), '[]'::jsonb) into add
        from jsonb_array_elements(case when jsonb_typeof(p_new -> k) = 'array' then p_new -> k else '[]'::jsonb end) x
        where x ? 'id' and not exists (select 1 from jsonb_array_elements(oldarr) o where o ->> 'id' = x ->> 'id');
      n := jsonb_set(n, array[k], add || oldarr);
    elsif p_old ? k then
      n := jsonb_set(n, array[k], p_old -> k);
    else
      n := n - k;
    end if;
  end loop;
  return n;
end $$;

create or replace function save_state(p_tenant uuid, p_data jsonb, p_expected int) returns int
language plpgsql security definer set search_path = public as $$
declare v int; r text; old jsonb; why text; d jsonb := p_data;
begin
  if auth.uid() is null then raise exception 'FYF_DENIED'; end if;
  select role into r from memberships where user_id = auth.uid() and tenant_id = p_tenant;
  if r is null then raise exception 'FYF_DENIED'; end if;
  if d is null or jsonb_typeof(d) <> 'object' then raise exception 'FYF_BAD_DATA'; end if;
  select version, data into v, old from tenant_state where tenant_id = p_tenant for update;
  if v is null then
    if coalesce(p_expected, 0) <> 0 then raise exception 'FYF_CONFLICT 0'; end if;
    if r = 'mitarbeiter' then raise exception 'FYF_ROLE Den ersten Stand legt Admin oder Fitter an'; end if;
    insert into tenant_state(tenant_id, data, version, updated_by) values (p_tenant, d, 1, auth.uid());
    perform fyf_audit(p_tenant, 'save', jsonb_build_object('version', 1));
    return 1;
  end if;
  if p_expected is distinct from v then raise exception 'FYF_CONFLICT %', v; end if;
  d := fyf_merge_hidden(r, old, d);
  why := fyf_guard(r, old, d);
  if why is not null then raise exception 'FYF_ROLE %', why; end if;
  insert into tenant_state_history(tenant_id, version, data, saved_by)
    select tenant_id, version, data, updated_by from tenant_state where tenant_id = p_tenant;
  delete from tenant_state_history h where h.tenant_id = p_tenant
    and h.id not in (select id from tenant_state_history where tenant_id = p_tenant order by version desc limit 30);
  update tenant_state set data = d, version = v + 1, updated_at = now(), updated_by = auth.uid() where tenant_id = p_tenant;
  perform fyf_audit(p_tenant, 'save', jsonb_build_object('version', v + 1));
  return v + 1;
end $$;
revoke all on function save_state(uuid, jsonb, int) from public, anon;
grant execute on function save_state(uuid, jsonb, int) to authenticated;

drop policy if exists state_read on tenant_state;
create policy state_read on tenant_state for select using (has_role(tenant_id, array['admin','fitter']));

-- ===================== station.sql =====================
-- FYF – Tab5-Station (Entwurf, 20.11.2026)
-- STATUS: eingespielt mit alles.sql ab 21.11.2026 (Grenze je Eintrag 64 kB wegen Unterschrift ab Station v0.4.6). Mit Postgres lokal getestet: siehe tests/station_test.sql.
-- Voraussetzung: start.sql, team.sql und pair.sql sind eingespielt (Geräte-Kopplung mit Code).
--
-- Was das macht
-- * Die „FYF Station“ auf dem M5Stack-Tab5 ist ein gekoppeltes Gerät (Mitglied des Ladens, ohne E-Mail).
-- * station_customers: das Tab5 holt NUR Kundennummer, Name, Körpergröße und Schrittlänge – keine Kontaktdaten.
-- * station_push: das Tab5 legt ein Fitting (Messwerte vorher/nachher, Beobachtungen) in einen Eingangskorb.
-- * station_list / station_take: die FYF-App zeigt den Eingangskorb und markiert übernommene Einträge.
-- * Schutz: nur Mitglieder des Ladens, höchstens 64 kB je Eintrag (Platz für die Unterschrift als Bild), höchstens 300 Einträge je Laden und Tag,
--   Einträge werden nach 30 Tagen gelöscht. Keine direkten Tabellenrechte, nur über die Funktionen.

create table if not exists station_inbox (
  id bigserial primary key,
  tenant_id uuid not null references tenants(id) on delete cascade,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  created_by uuid,
  taken_at timestamptz,
  taken_by uuid
);
create index if not exists station_inbox_t on station_inbox (tenant_id, created_at desc);
alter table station_inbox enable row level security;
-- Keine Policies: direkte Zugriffe gesperrt, alles über die Funktionen unten.

create or replace function station_push(p_tenant uuid, p_payload jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare i bigint;
begin
  if auth.uid() is null or not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or octet_length(p_payload::text) > 64000 then raise exception 'FYF_BAD_DATA'; end if;
  if (select count(*) from station_inbox where tenant_id = p_tenant and created_at > now() - interval '1 day') >= 300 then raise exception 'FYF_RATE'; end if;
  delete from station_inbox where tenant_id = p_tenant and created_at < now() - interval '30 days';
  insert into station_inbox(tenant_id, payload, created_by) values (p_tenant, p_payload, auth.uid()) returning id into i;
  perform fyf_audit(p_tenant, 'station_push', jsonb_build_object('id', i));
  return i;
end $$;

create or replace function station_list(p_tenant uuid) returns table(id bigint, payload jsonb, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select s.id, s.payload, s.created_at from station_inbox s
  where s.tenant_id = p_tenant and s.taken_at is null and is_member(p_tenant)
  order by s.created_at desc limit 50;
$$;

create or replace function station_take(p_tenant uuid, p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  update station_inbox set taken_at = now(), taken_by = auth.uid() where tenant_id = p_tenant and id = p_id and taken_at is null;
end $$;

-- Nur Name und Körpermaße, keine Kontaktdaten. Werte aus dem gespeicherten FYF-Stand (tenant_state.data.customers).
create or replace function station_customers(p_tenant uuid) returns table(id text, name text, height numeric, inseam numeric)
language sql stable security definer set search_path = public as $$
  select c->>'id', left(c->>'name', 60),
         case when jsonb_typeof(c->'body'->'height') = 'number' then (c->'body'->>'height')::numeric end,
         case when jsonb_typeof(c->'body'->'inseam') = 'number' then (c->'body'->>'inseam')::numeric end
  from tenant_state t, jsonb_array_elements(case when jsonb_typeof(t.data->'customers') = 'array' then t.data->'customers' else '[]'::jsonb end) c
  where t.tenant_id = p_tenant and is_member(p_tenant) and coalesce(c->>'id', '') <> '' and coalesce(c->>'name', '') <> ''
  order by 2 limit 500;
$$;

revoke all on function station_push(uuid, jsonb), station_list(uuid), station_take(uuid, bigint), station_customers(uuid) from public, anon;
grant execute on function station_push(uuid, jsonb), station_list(uuid), station_take(uuid, bigint), station_customers(uuid) to authenticated;

-- ===================== stand26.sql =====================
-- FYF – Stand 26 (21.11.2026): Die vier weiteren Rollen sind jetzt vergebbar und auf dem Server gefiltert (Weg A).
-- Bisher: Werkstattleitung, Verkauf, Filialleitung und Buchhaltung gab es nur in der Tabelle memberships (plattform.sql),
-- Einladen und Rolle-Ändern ließen aber nur admin/fitter/mitarbeiter zu.
-- Jetzt:
--  * invite_member() und set_member_role() nehmen alle 7 Rollen an; die Einladungs-Tabelle ebenfalls.
--  * fyf_hidden_keys(): was der Server je Rolle NICHT ausliefert (state_get) und beim Speichern unverändert lässt (save_state):
--      mitarbeiter       – wie bisher: Rechnungen, Nummernkreis, Zahlungen, Verkäufe, Bestellungen, Lieferanten, DATEV, Mahnwesen
--      werkstattleitung  – Rechnungen, Nummernkreis, Zahlungen, Verkäufe, DATEV, Mahnwesen (Lager, Bestellungen, Lieferanten sichtbar)
--      verkauf           – DATEV, Mahnwesen (Rechnungen sichtbar, damit Neurad-Verkauf und Kasse gehen)
--      filialleitung, buchhaltung, fitter, admin – nichts verborgen
--  * Den ersten Datenstand eines Ladens legt nur eine Rolle ohne verborgene Teile an.
--  * Bestehende Rechnungen bleiben für alle Rollen unveränderlich (fyf_guard aus team.sql, unverändert).
-- Körper-/Gesundheitsdaten: werden in diesem Schritt für keine Rolle ausgeblendet (wie Entscheidung „Mitarbeiter sieht sie“).
-- Rückweg: fyf_hidden_keys() wie in stand25.sql zurücksetzen → neue Rollen sehen dann alles; Rollen bleiben vergebbar.

alter table invitations drop constraint if exists invitations_role_check;
alter table invitations add constraint invitations_role_check
  check (role in ('admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung','buchhaltung'));

create or replace function fyf_roles() returns text[] language sql immutable as $$
  select array['admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung','buchhaltung'];
$$;

create or replace function fyf_hidden_keys(p_role text) returns text[]
language sql immutable as $$
  select case p_role
    when 'mitarbeiter' then array['invoices','invSeq','payments','sales','purchaseOrders','suppliers','datev','dunCfg']
    when 'werkstattleitung' then array['invoices','invSeq','payments','sales','datev','dunCfg']
    when 'verkauf' then array['datev','dunCfg']
    else array[]::text[] end;
$$;

create or replace function invite_member(p_tenant uuid, p_email text, p_role text) returns uuid
language plpgsql security definer set search_path = public, auth as $$
declare e text := lower(trim(coalesce(p_email, ''))); i uuid;
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  if p_role is null or not (p_role = any(fyf_roles())) then raise exception 'FYF_BAD_ROLE'; end if;
  if e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'FYF_BAD_EMAIL'; end if;
  if exists (select 1 from memberships m join auth.users u on u.id = m.user_id where m.tenant_id = p_tenant and lower(u.email) = e)
    then raise exception 'FYF_ALREADY_MEMBER'; end if;
  insert into invitations(tenant_id, email, role, invited_by) values (p_tenant, e, p_role, auth.uid())
    on conflict (tenant_id, email) do update set role = excluded.role, invited_by = excluded.invited_by, created_at = now(), accepted_at = null, accepted_by = null
    returning id into i;
  perform fyf_audit(p_tenant, 'invite', jsonb_build_object('email', e, 'role', p_role));
  return i;
end $$;

create or replace function set_member_role(p_tenant uuid, p_user uuid, p_role text) returns void
language plpgsql security definer set search_path = public as $$
declare old text;
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  if p_role is null or not (p_role = any(fyf_roles())) then raise exception 'FYF_BAD_ROLE'; end if;
  select role into old from memberships where tenant_id = p_tenant and user_id = p_user for update;
  if old is null then raise exception 'FYF_NOT_FOUND'; end if;
  if old = 'admin' and p_role <> 'admin' and (select count(*) from memberships where tenant_id = p_tenant and role = 'admin') <= 1
    then raise exception 'FYF_LAST_ADMIN'; end if;
  update memberships set role = p_role where tenant_id = p_tenant and user_id = p_user;
  perform fyf_audit(p_tenant, 'role', jsonb_build_object('user', p_user, 'from', old, 'to', p_role));
end $$;

-- save_state wie in stand25.sql; einzige Änderung: ersten Stand legt nur eine Rolle ohne verborgene Teile an.
create or replace function save_state(p_tenant uuid, p_data jsonb, p_expected int) returns int
language plpgsql security definer set search_path = public as $$
declare v int; r text; old jsonb; why text; d jsonb := p_data;
begin
  if auth.uid() is null then raise exception 'FYF_DENIED'; end if;
  select role into r from memberships where user_id = auth.uid() and tenant_id = p_tenant;
  if r is null then raise exception 'FYF_DENIED'; end if;
  if d is null or jsonb_typeof(d) <> 'object' then raise exception 'FYF_BAD_DATA'; end if;
  select version, data into v, old from tenant_state where tenant_id = p_tenant for update;
  if v is null then
    if coalesce(p_expected, 0) <> 0 then raise exception 'FYF_CONFLICT 0'; end if;
    if cardinality(fyf_hidden_keys(r)) > 0 then raise exception 'FYF_ROLE Den ersten Stand legt Admin oder Fitter an'; end if;
    insert into tenant_state(tenant_id, data, version, updated_by) values (p_tenant, d, 1, auth.uid());
    perform fyf_audit(p_tenant, 'save', jsonb_build_object('version', 1));
    return 1;
  end if;
  if p_expected is distinct from v then raise exception 'FYF_CONFLICT %', v; end if;
  d := fyf_merge_hidden(r, old, d);
  why := fyf_guard(r, old, d);
  if why is not null then raise exception 'FYF_ROLE %', why; end if;
  insert into tenant_state_history(tenant_id, version, data, saved_by)
    select tenant_id, version, data, updated_by from tenant_state where tenant_id = p_tenant;
  delete from tenant_state_history h where h.tenant_id = p_tenant
    and h.id not in (select id from tenant_state_history where tenant_id = p_tenant order by version desc limit 30);
  update tenant_state set data = d, version = v + 1, updated_at = now(), updated_by = auth.uid() where tenant_id = p_tenant;
  perform fyf_audit(p_tenant, 'save', jsonb_build_object('version', v + 1));
  return v + 1;
end $$;
revoke all on function save_state(uuid, jsonb, int) from public, anon;
grant execute on function save_state(uuid, jsonb, int) to authenticated;
revoke all on function invite_member(uuid, text, text) from public, anon;
grant execute on function invite_member(uuid, text, text) to authenticated;
revoke all on function set_member_role(uuid, uuid, text) from public, anon;
grant execute on function set_member_role(uuid, uuid, text) to authenticated;

-- ===================== stand27.sql =====================
-- FYF – Stand 27 (21.11.2026): Kündigung eines Ladens (Freigabe Dominik 21.11.2026, Plan docs/KUENDIGUNG-PLAN.md).
-- Regel: Kündigt ein Laden, bleiben die Pass-Einträge erhalten. Der Laden sieht danach nichts mehr.
-- 1. Pässe schützen: Wird ein Laden gelöscht, bleibt jeder von ihm ausgestellte Pass mit allen Einträgen erhalten
--    (bisher löschte die Datenbank Pass und Einträge mit). Der Pass hat dann keinen ausstellenden Laden mehr.
-- 2. Kündigung als Status: tenant_close() (nur Plattform-Admin) schließt den Laden statt ihn zu löschen:
--    Mitgliedschaften, offene Einladungen und Kopplungscodes werden gesichert und entfernt → jede Rechteprüfung
--    (is_member, has_role, state_get, …) sagt „nein“. Öffentliches Profil aus, aktive Börsen-Angebote beendet.
--    Neue Mitgliedschaften in einem geschlossenen Laden sind gesperrt. Daten des Ladens bleiben auf dem Server
--    (Aufbewahrungspflicht, Wiederöffnung). tenant_reopen() stellt alles wieder her.
-- Mehrfach ausführen schadet nicht.

-- ---------- 1. Pässe bleiben, wenn ein Laden gelöscht wird ----------
do $$ begin
  if exists (select 1 from pg_constraint where conname = 'bike_passes_tenant_id_fkey' and confdeltype = 'c') then
    alter table bike_passes drop constraint bike_passes_tenant_id_fkey;
    alter table bike_passes add constraint bike_passes_tenant_id_fkey foreign key (tenant_id) references tenants(id) on delete set null;
  end if;
end $$;

-- ---------- 2. Laden schließen / wieder öffnen ----------
alter table tenants add column if not exists closed_at timestamptz;
alter table tenants add column if not exists closed_reason text;

create table if not exists tenant_closed_backup (
  tenant_id uuid primary key references tenants(id) on delete cascade,
  members jsonb not null default '[]'::jsonb,
  invites jsonb not null default '[]'::jsonb,
  was_published boolean not null default false,
  offers jsonb not null default '[]'::jsonb,
  closed_by uuid,
  closed_at timestamptz not null default now()
);
alter table tenant_closed_backup enable row level security;   -- keine Policy: nur über die Funktionen unten

create or replace function fyf_block_closed_member() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from tenants where id = new.tenant_id and closed_at is not null) then raise exception 'FYF_CLOSED'; end if;
  return new;
end $$;
drop trigger if exists memberships_block_closed on memberships;
create trigger memberships_block_closed before insert or update on memberships for each row execute function fyf_block_closed_member();
drop trigger if exists invitations_block_closed on invitations;
create trigger invitations_block_closed before insert or update on invitations for each row execute function fyf_block_closed_member();

create or replace function tenant_close(p_tenant uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare m jsonb; i jsonb; pub boolean; o jsonb;
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  if not exists (select 1 from tenants where id = p_tenant) then raise exception 'FYF_NOT_FOUND'; end if;
  if (select closed_at from tenants where id = p_tenant) is not null then raise exception 'FYF_ALREADY_CLOSED'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('user_id', user_id, 'role', role, 'label', label)), '[]'::jsonb) into m from memberships where tenant_id = p_tenant;
  select coalesce(jsonb_agg(jsonb_build_object('email', email, 'role', role)), '[]'::jsonb) into i from invitations where tenant_id = p_tenant and accepted_at is null;
  select coalesce(published, false) into pub from dealer_profiles where tenant_id = p_tenant;
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'status', status)), '[]'::jsonb) into o from trade_offers where tenant_id = p_tenant and status in ('aktiv','reserviert');
  insert into tenant_closed_backup(tenant_id, members, invites, was_published, offers, closed_by, closed_at)
    values (p_tenant, m, i, coalesce(pub, false), o, auth.uid(), now())
    on conflict (tenant_id) do update set members = excluded.members, invites = excluded.invites, was_published = excluded.was_published,
      offers = excluded.offers, closed_by = excluded.closed_by, closed_at = excluded.closed_at;
  update tenants set closed_at = now(), closed_reason = left(nullif(trim(coalesce(p_reason, '')), ''), 300) where id = p_tenant;
  delete from memberships where tenant_id = p_tenant;
  delete from invitations where tenant_id = p_tenant and accepted_at is null;
  delete from pair_codes where tenant_id = p_tenant and used_at is null;
  update dealer_profiles set published = false where tenant_id = p_tenant;
  update trade_offers set status = 'beendet' where tenant_id = p_tenant and status in ('aktiv','reserviert');
  perform fyf_audit(p_tenant, 'tenant_close', jsonb_build_object('members', jsonb_array_length(m), 'reason', p_reason));
end $$;

create or replace function tenant_reopen(p_tenant uuid) returns int
language plpgsql security definer set search_path = public as $$
declare b tenant_closed_backup; x jsonb; n int := 0;
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  if (select closed_at from tenants where id = p_tenant) is null then raise exception 'FYF_NOT_CLOSED'; end if;
  select * into b from tenant_closed_backup where tenant_id = p_tenant;
  update tenants set closed_at = null, closed_reason = null where id = p_tenant;
  if b.tenant_id is not null then
    for x in select * from jsonb_array_elements(b.members) loop
      -- eine Person gehört zu genau einem Laden: ist sie inzwischen woanders, bleibt sie dort
      if not exists (select 1 from memberships where user_id = (x->>'user_id')::uuid) and exists (select 1 from auth.users where id = (x->>'user_id')::uuid) then
        insert into memberships(user_id, tenant_id, role, label) values ((x->>'user_id')::uuid, p_tenant, x->>'role', x->>'label'); n := n + 1;
      end if;
    end loop;
    for x in select * from jsonb_array_elements(b.invites) loop
      insert into invitations(tenant_id, email, role) values (p_tenant, x->>'email', x->>'role') on conflict (tenant_id, email) do nothing;
    end loop;
    if b.was_published then update dealer_profiles set published = true where tenant_id = p_tenant; end if;
    for x in select * from jsonb_array_elements(b.offers) loop
      update trade_offers set status = x->>'status' where id = (x->>'id')::uuid and status = 'beendet';
    end loop;
    delete from tenant_closed_backup where tenant_id = p_tenant;
  end if;
  perform fyf_audit(p_tenant, 'tenant_reopen', jsonb_build_object('members', n));
  return n;
end $$;

-- Für die Plattform-Verwaltung: welche Läden sind geschlossen
create or replace function platform_closed() returns table(id uuid, closed_at timestamptz, closed_reason text)
language sql stable security definer set search_path = public as $$
  select t.id, t.closed_at, t.closed_reason from tenants t where t.closed_at is not null and is_platform_admin() $$;

-- Für die App: War ich Mitglied eines Ladens, der geschlossen wurde?
create or replace function my_closed_shop() returns table(name text, closed_at timestamptz)
language sql stable security definer set search_path = public as $$
  select t.name, t.closed_at from tenant_closed_backup b join tenants t on t.id = b.tenant_id
  where t.closed_at is not null and b.members @> jsonb_build_array(jsonb_build_object('user_id', auth.uid()::text))
  order by t.closed_at desc limit 1 $$;

revoke all on function tenant_close(uuid, text), tenant_reopen(uuid), platform_closed(), my_closed_shop() from public, anon;
grant execute on function tenant_close(uuid, text), tenant_reopen(uuid), platform_closed(), my_closed_shop() to authenticated;
revoke all on function fyf_block_closed_member() from public, anon, authenticated;

-- ===================== stand28.sql =====================
-- FYF – Stand 28 (21.11.2026): Auftragsstatus im Pass (Punkt 7, Freigabe 21.11.2026).
-- Der Besitzer (mit Besitzer-Code, pass_get_owner) sieht seine laufenden Werkstattaufträge schon seit Stand 18.
-- Lücke: „Wartet auf Teile“ kam nie an (das steht nur im Laden-Stand, nicht in work_orders.status).
-- Jetzt: fyf_pass_workshop liest diesen Merker zusätzlich aus dem Laden-Stand. Nur lesend, kein Tabellen-Umbau.
-- Weiterhin nur für den Besitzer sichtbar, ohne Preise.
create or replace function fyf_pass_workshop(c text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('shop', t.name, 'title', w.title,
           'status', case when w.status not in ('Übergeben','Storniert','Abholbereit') and exists (
                 select 1 from tenant_state s, jsonb_array_elements(case when jsonb_typeof(s.data->'workshop') = 'array' then s.data->'workshop' else '[]'::jsonb end) e
                 where s.tenant_id = w.tenant_id and e->>'id' = w.legacy_id and jsonb_typeof(e->'wait') = 'object')
               then 'Wartet auf Teile' else w.status end,
           'due', w.due, 'since', w.created_at, 'done', w.done_at, 'approval', w.status = 'Freigabe ausstehend') order by w.created_at desc), '[]'::jsonb)
    from work_orders w join bikes b on b.id = w.bike_id join tenants t on t.id = w.tenant_id
   where b.pass_code = c and w.status <> 'Storniert'
     and (w.done_at is null or w.done_at > now() - interval '14 days') and w.created_at > now() - interval '120 days';
$$;
revoke all on function fyf_pass_workshop(text) from public, anon, authenticated;

-- ===================== stand29.sql =====================
-- FYF – Stand 29 (21.11.2026): Käufer-Link auf Zeit (Punkt 11, Freigabe Dominik 21.11.2026, Plan docs/KAEUFER-LINK-PLAN.md).
-- Der Besitzer (mit Besitzer-Code) erzeugt einen Link, der 14 Tage lang nur die von Werkstätten eingetragene Geschichte zeigt –
-- ohne Belege, Preise, Fotos, Besitzerdaten und ohne selbst eingetragene Einträge. Der Pass selbst bleibt unverändert
-- (kann auf „nur Werkstätten“ bleiben). Zurückziehen jederzeit. Nur neue Tabelle und neue Funktionen.
create table if not exists pass_buyer_links (
  id bigserial primary key,
  code text not null references bike_passes(code) on delete cascade,
  token_hash text not null unique,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  revoked_at timestamptz
);
create index if not exists pass_buyer_links_code on pass_buyer_links(code);
alter table pass_buyer_links enable row level security;   -- keine Policy: nur über die Funktionen

create or replace function buyer_link_create(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); k bike_passes; tok text; a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea; i int; ex timestamptz := now() + interval '14 days';
begin
  select * into k from bike_passes where code = c;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not fyf_owner_ok(k, p_transfer) then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  if (select count(*) from pass_buyer_links where code = c and created_at > now() - interval '1 day') >= 10 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  update pass_buyer_links set revoked_at = now() where code = c and revoked_at is null;
  b := decode(replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''), 'hex'); tok := '';
  for i in 0..19 loop tok := tok || substr(a, (get_byte(b, i) % 32) + 1, 1); end loop;
  insert into pass_buyer_links(code, token_hash, expires_at) values (c, encode(sha256(convert_to(tok, 'UTF8')), 'hex'), ex);
  return jsonb_build_object('token', tok, 'expires_at', ex);
end $$;

create or replace function buyer_link_revoke(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); k bike_passes; n int;
begin
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not fyf_owner_ok(k, p_transfer) then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  update pass_buyer_links set revoked_at = now() where code = c and revoked_at is null and expires_at > now();
  get diagnostics n = row_count;
  return jsonb_build_object('ok', true, 'revoked', n);
end $$;

create or replace function buyer_link_status(p_code text, p_transfer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); k bike_passes; ex timestamptz;
begin
  select * into k from bike_passes where code = c;
  if k.code is null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  if not fyf_owner_ok(k, p_transfer) then return jsonb_build_object('error', 'FYF_BAD_TRANSFER'); end if;
  select max(expires_at) into ex from pass_buyer_links where code = c and revoked_at is null and expires_at > now();
  return jsonb_build_object('active', ex is not null, 'expires_at', ex);
end $$;

-- Käufer liest mit dem Token: nur werkstattbestätigte Geschichte
create or replace function buyer_view(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t text := upper(regexp_replace(coalesce(p_token, ''), '[^A-Za-z0-9]', '', 'g')); l pass_buyer_links; k bike_passes; sh text;
begin
  if length(t) <> 20 then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  select * into l from pass_buyer_links where token_hash = encode(sha256(convert_to(t, 'UTF8')), 'hex');
  if l.id is null or l.revoked_at is not null or l.expires_at < now() then return jsonb_build_object('error', 'FYF_EXPIRED'); end if;
  select * into k from bike_passes where code = l.code;
  if k.code is null or k.withdrawn_at is not null then return jsonb_build_object('error', 'FYF_NOT_FOUND'); end if;
  select name into sh from tenants where id = k.tenant_id;
  return jsonb_build_object(
    'expires_at', l.expires_at,
    'stolen', coalesce(k.owner_stolen, k.stolen),
    'owner_no', k.owner_no, 'owner_since', k.owner_since, 'created_at', k.created_at,
    'shop', coalesce(nullif(k.payload->'shop'->>'name', ''), sh),
    'bike', jsonb_build_object('name', k.payload->'bike'->>'name', 'type', k.payload->'bike'->>'type', 'size', k.payload->'bike'->>'size',
                               'year', k.payload->'bike'->'year', 'km', k.payload->'bike'->'km', 'frame', k.payload->'bike'->>'frame'),
    'svc', coalesce((select jsonb_agg(jsonb_build_object('date', s->>'date', 'km', s->'km', 'title', s->>'title', 'parts', s->'parts', 'ins', s->'ins'))
                     from jsonb_array_elements(case when jsonb_typeof(k.payload->'svc') = 'array' then k.payload->'svc' else '[]'::jsonb end) s), '[]'::jsonb),
    'entries', coalesce((select jsonb_agg(jsonb_build_object('shop', e.shop, 'kind', e.kind, 'text', e.body, 'km', e.km, 'date', e.done_on, 'trust', e.trust) order by e.done_on desc, e.id desc)
                         from bike_pass_entries e where e.code = k.code and e.trust in ('verified', 'shop')), '[]'::jsonb));
end $$;

revoke all on function buyer_link_create(text, text), buyer_link_revoke(text, text), buyer_link_status(text, text), buyer_view(text) from public;
grant execute on function buyer_link_create(text, text), buyer_link_revoke(text, text), buyer_link_status(text, text), buyer_view(text) to anon, authenticated;

-- ===================== stand30.sql =====================
-- FYF – Stand 30 (22.11.2026): Eine Rahmennummer = ein Fahrradpass (Wunsch Dominik 22.11.2026).
-- Bisher: Selbst-Registrierung lehnte doppelte Rahmennummern schon ab. Neu:
-- * Auch Läden (pass_publish) können für eine Rahmennummer, die schon einen aktiven Pass hat, keinen zweiten Pass anlegen
--   und keinem Pass eine Rahmennummer geben, die schon ein anderer aktiver Pass hat (Fehler FYF_FRAME_EXISTS).
--   Der Weg für den neuen Laden bleibt die Übernahme mit der Karte „Teil II“.
-- * Zwei gleichzeitige Anmeldungen derselben Nummer können nicht beide durchrutschen (Sperre je Rahmennummer).
-- * Zusätzlich eine eindeutige Datenbank-Regel – aber nur, wenn es heute keine Doppelten gibt. Gibt es welche,
--   bleibt alles wie es ist (keine Daten werden gelöscht oder geändert), die Funktionen verhindern neue Doppelte trotzdem.
-- Nur Funktionen ersetzt, keine Daten geändert.

create or replace function pass_publish(p_tenant uuid, p_bike text, p_payload jsonb, p_visibility text, p_stolen boolean) returns text
language plpgsql security definer set search_path = public as $$
declare c text; fh text; pl jsonb;
begin
  if not is_member(p_tenant) then raise exception 'FYF_DENIED'; end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 40000 or length(coalesce(p_bike, '')) not between 1 and 60 then raise exception 'FYF_BAD_DATA'; end if;
  if p_visibility not in ('public','shops') then raise exception 'FYF_BAD_DATA'; end if;
  if exists (select 1 from bike_pass_moved where tenant_id = p_tenant and bike_ref = p_bike) then raise exception 'FYF_PASS_MOVED'; end if;
  fh := nullif(p_payload->>'fh', ''); if fh is not null and fh !~ '^[0-9a-f]{64}$' then raise exception 'FYF_BAD_DATA'; end if; pl := p_payload - 'fh';
  if fh is not null then perform pg_advisory_xact_lock(hashtext('fyf_fh:' || fh)); end if;
  select code into c from bike_passes where tenant_id = p_tenant and bike_ref = p_bike;
  if fh is not null and exists (select 1 from bike_passes where frame_hash = fh and withdrawn_at is null and code is distinct from c) then raise exception 'FYF_FRAME_EXISTS'; end if;
  if c is null then
    if (select count(*) from bike_passes where tenant_id = p_tenant and created_at > now() - interval '1 day') >= 200 then raise exception 'FYF_RATE'; end if;
    c := fyf_pass_code();
    insert into bike_passes(code, tenant_id, bike_ref, visibility, stolen, payload, frame_hash) values (c, p_tenant, p_bike, p_visibility, coalesce(p_stolen, false), pl, fh);
    perform fyf_audit(p_tenant, 'pass_create', jsonb_build_object('bike', p_bike, 'code', c));
  else
    update bike_passes set payload = pl, frame_hash = coalesce(fh, frame_hash),
      owner_vis = case when p_visibility is distinct from visibility then null else owner_vis end,
      owner_stolen = case when coalesce(p_stolen, false) is distinct from stolen then null else owner_stolen end,
      visibility = p_visibility, stolen = coalesce(p_stolen, false), withdrawn_at = null, updated_at = now() where code = c;
  end if;
  return c;
end $$;

create or replace function pass_register(p_payload jsonb, p_fh text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c text; t text;
begin
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or length(p_payload::text) > 6000 or length(coalesce(p_payload->'bike'->>'name', '')) not between 2 and 120 then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  if coalesce(p_fh, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('error', 'FYF_BAD_DATA'); end if;
  perform pg_advisory_xact_lock(hashtext('fyf_fh:' || p_fh));
  if exists (select 1 from bike_passes where frame_hash = p_fh) then return jsonb_build_object('error', 'FYF_FRAME_EXISTS'); end if;
  if (select count(*) from bike_passes where tenant_id is null and created_at > now() - interval '1 day') >= 300 then return jsonb_build_object('error', 'FYF_RATE'); end if;
  c := fyf_pass_code(); t := fyf_transfer_code();
  insert into bike_passes(code, tenant_id, bike_ref, visibility, stolen, payload, frame_hash, transfer_hash)
    values (c, null, null, 'shops', false, (p_payload - 'fh') || jsonb_build_object('self', true, 'shop', jsonb_build_object('name', '')), p_fh, encode(sha256(convert_to(t, 'UTF8')), 'hex'));
  insert into bike_pass_entries(code, tenant_id, shop, kind, body, done_on, trust) values (c, null, 'Besitzer', 'Registrierung', 'Rad vom Besitzer registriert', current_date, 'self');
  return jsonb_build_object('code', c, 'transfer', t);
end $$;
revoke all on function pass_register(jsonb, text) from public;
grant execute on function pass_register(jsonb, text) to anon, authenticated;

do $$
begin
  if not exists (select 1 from pg_indexes where indexname = 'bike_passes_fh_unique')
     and not exists (select frame_hash from bike_passes where frame_hash is not null and withdrawn_at is null group by frame_hash having count(*) > 1) then
    create unique index bike_passes_fh_unique on bike_passes (frame_hash) where frame_hash is not null and withdrawn_at is null;
  end if;
end $$;

-- ===================== stand31.sql =====================
-- FYF – Stand 31 (23.11.2026): Punkt 17 Stufe 2 + Punkt 18 (Freigabe Dominik 23.11.2026).
-- 1. Händlerfinder „Ist das Ihr Laden?“: Läden aus OpenStreetMap können „Eintrag übernehmen“ oder „Eintrag entfernen lassen“.
--    Anfragen landen in shop_claims. Schreiben für alle nur über shop_claim_submit() mit Grenzen, lesen nur Plattform-Admin.
--    Bestätigung macht Dominik von Hand (Rückruf unter der öffentlichen Nummer des Ladens). FYF versendet nichts.
--    Bestätigte „entfernen“-Anfragen blendet der Händlerfinder aus (shop_hidden_osm()).
-- 2. Pass „Wünsch dir was“: eigene Wünsche (max. 200 Zeichen, ohne Konto, keine Links/E-Mail/Telefon, max. 3 je Gerät und Tag).
--    Öffentlich sichtbar und abstimmbar erst nach Freigabe durch den Plattform-Admin.
-- Mehrfach ausführen schadet nicht.

-- ---------- 1. Läden: Eintrag übernehmen / entfernen lassen ----------
create table if not exists shop_claims (
  id bigserial primary key,
  osm_id text not null check (osm_id ~ '^[nwr][0-9]{1,12}$'),
  shop_name text not null check (char_length(shop_name) between 1 and 120),
  kind text not null check (kind in ('uebernehmen','entfernen')),
  contact_name text not null check (char_length(contact_name) between 2 and 100),
  contact text not null check (char_length(contact) between 5 and 120),
  note text check (note is null or char_length(note) <= 500),
  status text not null default 'offen' check (status in ('offen','bestaetigt','abgelehnt')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  decided_by uuid
);
create index if not exists shop_claims_osm on shop_claims(osm_id, created_at);
alter table shop_claims enable row level security;   -- keine Policy: nur über die Funktionen unten
revoke all on shop_claims from anon, authenticated;

create or replace function shop_claim_submit(p_osm text, p_name text, p_kind text, p_contact_name text, p_contact text, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_id bigint;
begin
  p_osm := lower(btrim(coalesce(p_osm,''))); p_name := btrim(coalesce(p_name,'')); p_contact_name := btrim(coalesce(p_contact_name,''));
  p_contact := btrim(coalesce(p_contact,'')); p_note := nullif(btrim(coalesce(p_note,'')),'');
  if p_osm !~ '^[nwr][0-9]{1,12}$' then return jsonb_build_object('error','FYF_BAD_ID'); end if;
  if p_kind not in ('uebernehmen','entfernen') then return jsonb_build_object('error','FYF_BAD_KIND'); end if;
  if char_length(p_name) not between 1 and 120 or char_length(p_contact_name) not between 2 and 100
     or char_length(p_contact) not between 5 and 120 or char_length(coalesce(p_note,'')) > 500 then return jsonb_build_object('error','FYF_BAD_INPUT'); end if;
  if (select count(*) from shop_claims where osm_id = p_osm and created_at > now() - interval '1 hour') >= 3
     or (select count(*) from shop_claims where created_at > now() - interval '1 hour') >= 200 then return jsonb_build_object('error','FYF_RATE'); end if;
  insert into shop_claims(osm_id, shop_name, kind, contact_name, contact, note) values (p_osm, p_name, p_kind, p_contact_name, p_contact, p_note) returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id);
end $$;

create or replace function shop_claims_list() returns setof shop_claims
language sql stable security definer set search_path = public as $$
  select * from shop_claims where is_platform_admin() order by (status = 'offen') desc, created_at desc limit 500 $$;

create or replace function shop_claim_decide(p_id bigint, p_status text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  if p_status not in ('offen','bestaetigt','abgelehnt') then return jsonb_build_object('error','FYF_BAD_INPUT'); end if;
  update shop_claims set status = p_status, decided_at = case when p_status = 'offen' then null else now() end, decided_by = auth.uid() where id = p_id;
  if not found then return jsonb_build_object('error','FYF_NOT_FOUND'); end if;
  return jsonb_build_object('ok', true);
end $$;

-- Öffentlich: nur die OSM-Kennungen bestätigter „entfernen“-Anfragen (keine Namen, keine Kontakte)
create or replace function shop_hidden_osm() returns setof text
language sql stable security definer set search_path = public as $$
  select distinct osm_id from shop_claims where kind = 'entfernen' and status = 'bestaetigt' $$;

revoke all on function shop_claim_submit(text,text,text,text,text,text) from public;
revoke all on function shop_claims_list() from public;
revoke all on function shop_claim_decide(bigint,text) from public;
revoke all on function shop_hidden_osm() from public;
grant execute on function shop_claim_submit(text,text,text,text,text,text) to anon, authenticated;
grant execute on function shop_hidden_osm() to anon, authenticated;
grant execute on function shop_claims_list() to authenticated;
grant execute on function shop_claim_decide(bigint,text) to authenticated;

-- ---------- 2. „Wünsch dir was“: eigene Wünsche ----------
create table if not exists wish_ideas (
  id bigserial primary key,
  body text not null check (char_length(body) between 3 and 200),
  device text not null check (device ~ '^[A-Za-z0-9_-]{8,64}$'),
  status text not null default 'neu' check (status in ('neu','uebernommen','abgelehnt')),
  public boolean not null default false,
  votes int not null default 0,
  created_at timestamptz not null default now(),
  decided_at timestamptz
);
create index if not exists wish_ideas_device on wish_ideas(device, created_at);
create table if not exists wish_votes (
  wish_id bigint not null references wish_ideas(id) on delete cascade,
  device text not null check (device ~ '^[A-Za-z0-9_-]{8,64}$'),
  created_at timestamptz not null default now(),
  primary key (wish_id, device)
);
alter table wish_ideas enable row level security;
alter table wish_votes enable row level security;
revoke all on wish_ideas, wish_votes from anon, authenticated;

create or replace function wish_submit(p_body text, p_device text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_id bigint;
begin
  p_body := regexp_replace(btrim(coalesce(p_body,'')), '\s+', ' ', 'g'); p_device := btrim(coalesce(p_device,''));
  if p_device !~ '^[A-Za-z0-9_-]{8,64}$' then return jsonb_build_object('error','FYF_BAD_DEVICE'); end if;
  if char_length(p_body) not between 3 and 200 then return jsonb_build_object('error','FYF_BAD_INPUT'); end if;
  -- keine persönlichen Daten: Links, E-Mail-Adressen, Telefonnummern (7+ Ziffern)
  if p_body ~* '(https?://|www\.|[a-z0-9-]+\.(de|com|net|org|at|ch|eu|io|info|shop)\M)' or p_body ~ '[^\s@]+@[^\s@]+\.[^\s@]+'
     or exists (select 1 from regexp_matches(p_body, '(\+?[0-9][0-9 /().-]{5,}[0-9])', 'g') m where char_length(regexp_replace(m[1], '[^0-9]', '', 'g')) >= 7) then return jsonb_build_object('error','FYF_PERSONAL'); end if;
  if (select count(*) from wish_ideas where device = p_device and created_at > now() - interval '1 day') >= 3 then return jsonb_build_object('error','FYF_RATE'); end if;
  if (select count(*) from wish_ideas where created_at > now() - interval '1 hour') >= 300 then return jsonb_build_object('error','FYF_RATE'); end if;
  insert into wish_ideas(body, device) values (p_body, p_device) returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id);
end $$;

-- Öffentlich: nur freigegebene Wünsche, ohne Gerätekennung
create or replace function wish_list_public() returns table(id bigint, body text, votes int, status text)
language sql stable security definer set search_path = public as $$
  select w.id, w.body, w.votes, w.status from wish_ideas w where w.public and w.status <> 'abgelehnt' order by w.votes desc, w.id desc limit 50 $$;

create or replace function wish_vote(p_id bigint, p_device text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(p_device,'') !~ '^[A-Za-z0-9_-]{8,64}$' then return jsonb_build_object('error','FYF_BAD_DEVICE'); end if;
  if not exists (select 1 from wish_ideas where id = p_id and public and status <> 'abgelehnt') then return jsonb_build_object('error','FYF_NOT_FOUND'); end if;
  if (select count(*) from wish_votes where device = p_device and created_at > now() - interval '1 day') >= 30 then return jsonb_build_object('error','FYF_RATE'); end if;
  insert into wish_votes(wish_id, device) values (p_id, p_device) on conflict do nothing;
  if found then update wish_ideas set votes = votes + 1 where id = p_id; end if;
  return jsonb_build_object('ok', true, 'votes', (select votes from wish_ideas where id = p_id));
end $$;

create or replace function wish_admin_list() returns table(id bigint, body text, status text, public boolean, votes int, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select w.id, w.body, w.status, w.public, w.votes, w.created_at from wish_ideas w where is_platform_admin() order by (w.status = 'neu') desc, w.created_at desc limit 500 $$;

create or replace function wish_admin_set(p_id bigint, p_status text, p_public boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  if p_status not in ('neu','uebernommen','abgelehnt') then return jsonb_build_object('error','FYF_BAD_INPUT'); end if;
  update wish_ideas set status = p_status, public = coalesce(p_public, false) and p_status <> 'abgelehnt', decided_at = now() where id = p_id;
  if not found then return jsonb_build_object('error','FYF_NOT_FOUND'); end if;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function wish_submit(text,text) from public;
revoke all on function wish_list_public() from public;
revoke all on function wish_vote(bigint,text) from public;
revoke all on function wish_admin_list() from public;
revoke all on function wish_admin_set(bigint,text,boolean) from public;
grant execute on function wish_submit(text,text) to anon, authenticated;
grant execute on function wish_list_public() to anon, authenticated;
grant execute on function wish_vote(bigint,text) to anon, authenticated;
grant execute on function wish_admin_list() to authenticated;
grant execute on function wish_admin_set(bigint,text,boolean) to authenticated;

-- ===================== stand32.sql =====================
-- FYF – Stand 32 (26.11.2026): Marktplatz zeigt Auftritt (Filiale/Marke) und Bild je Artikel
-- Pläne: docs/FILIALEN-MARKEN-PLAN.md (Punkt 27), docs/MARKTPLATZ-PLAN.md (Punkt 28)
alter table fyf_products add column if not exists img text;
alter table fyf_products add column if not exists seller text check (length(seller) <= 80);
alter table fyf_products add column if not exists seller_ref text check (length(seller_ref) <= 60);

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
  delete from fyf_products where tenant_id = t;
  insert into fyf_products select t, e->>'id', e->>'cat', left(e->>'name', 200), fyf_n(e->>'price'),
      coalesce((e->>'pub')::boolean, false), left(e->>'note', 300),
      left(nullif(e->>'img', ''), 300000),
      left(nullif(e->>'actName', ''), 80),
      left(nullif(e->>'act', ''), 60)
    from jsonb_array_elements(coalesce(d->'products', '[]')) e where e->>'id' is not null on conflict do nothing;
  return new;
end $$;

drop trigger if exists fyf_project_t on tenant_state;
create trigger fyf_project_t after insert or update of data on tenant_state for each row execute function fyf_project();

create or replace view public_products with (security_invoker = false) as
  select d.slug, p.id, p.cat, p.name, p.price, p.note, p.img, p.seller, p.seller_ref
  from fyf_products p join dealer_profiles d on d.tenant_id = p.tenant_id
  where p.pub and d.published and p.price is not null;
grant select on public_products to anon, authenticated;

update tenant_state set data = data;

-- Hinweis: Die Pass-App liest die neuen Spalten erst, wenn sie sie abfragt – das tut sie mit
-- Ausweich-Abfrage (alte Spalten), solange dieser Stand fehlt. Nichts geht kaputt.

-- ===================== stand33.sql =====================
-- FYF – Stand 33 (03.12.2026): Rechte je Rolle auf dem Server (Paket 4)
-- Ziele: Mitarbeiter sieht keine Rechnungen und keine Umsätze, Buchhaltung sieht keine
--        Körper- und Kundendaten. Es wird nur hinzugefügt: keine Tabelle, keine Spalte und
--        kein Datensatz wird gelöscht oder umbenannt. Mehrfach ausführen schadet nicht.
-- Rollen bisher: admin, fitter, mitarbeiter. Neu: verkauf, buchhaltung, filialleitung.
-- Grenze (ehrlich): Körpermaße stecken im Datenblock der Kunden. Verstecken lässt sich nur
--        der ganze Teil „customers“ – feinere Felder brauchen einzelne Tabellen (noch nicht gebaut).

-- 1 Rollen ergänzen – nur wenn die Prüfregel die neuen Werte noch nicht kennt.
do $$
declare cn text; cd text;
begin
  if to_regclass('public.memberships') is null then return; end if;
  select c.conname, pg_get_constraintdef(c.oid) into cn, cd
    from pg_constraint c
    where c.conrelid = 'public.memberships'::regclass and c.contype = 'c'
      and pg_get_constraintdef(c.oid) ilike '%mitarbeiter%'
    limit 1;
  if cn is null then return; end if;
  if cd ilike '%buchhaltung%' then return; end if;
  execute format('alter table memberships drop constraint %I', cn);
  execute 'alter table memberships add constraint memberships_role_check check (role in (''admin'',''fitter'',''mitarbeiter'',''verkauf'',''buchhaltung'',''filialleitung''))';
end $$;

-- 2 Was eine Rolle nicht sehen darf (state_get lässt diese Teile weg).
--    mitarbeiter: kein Geld. verkauf: braucht Rechnungen für die Theke, keine Buchhaltung.
--    buchhaltung: keine Kunden, Räder, Fittings, Werkstatt (dort stecken Körperdaten).
--    admin, fitter, filialleitung: alles.
create or replace function fyf_hidden_keys(p_role text) returns text[]
language sql immutable as $$
  select case
    when p_role = 'mitarbeiter' then array['invoices','invSeq','payments','sales','purchaseOrders','suppliers','datev','dunCfg']
    when p_role = 'verkauf' then array['datev','dunCfg']
    when p_role = 'buchhaltung' then array['customers','bikes','sessions','workshop','services','handovers','suspension','media','messages','shared','portal','kva','audit','team','loaners','appts','geoCustom','motionMarks']
    else array[]::text[] end;
$$;

-- 3 Beim Speichern prüfen: Buchhaltung darf Kunden-, Rad- und Fittingdaten nicht ändern.
--    Alles andere bleibt wie bisher (Rechnungen unveränderlich, Kunden/Messmittel löschen nur Admin).
create or replace function fyf_guard(p_role text, o jsonb, n jsonb) returns text
language plpgsql immutable as $$
declare x jsonb; y jsonb;
begin
  if o is null then return null; end if;
  for x in select * from jsonb_array_elements(coalesce(o->'invoices', '[]'::jsonb)) loop
    select e into y from jsonb_array_elements(coalesce(n->'invoices', '[]'::jsonb)) e where e->>'id' = x->>'id' limit 1;
    if y is null then return 'Rechnung ' || coalesce(x->>'no', '?') || ' darf nicht gelöscht werden'; end if;
    if (x - 'status' - 'paidAt') <> (y - 'status' - 'paidAt') then return 'Rechnung ' || coalesce(x->>'no', '?') || ' darf nicht geändert werden'; end if;
  end loop;
  if p_role = 'admin' then return null; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(o->'customers', '[]'::jsonb)) a
             where not exists (select 1 from jsonb_array_elements(coalesce(n->'customers', '[]'::jsonb)) b where b->>'id' = a->>'id'))
    then return 'Kunden löschen darf nur ein Admin'; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(o->'tools', '[]'::jsonb)) a
             where not exists (select 1 from jsonb_array_elements(coalesce(n->'tools', '[]'::jsonb)) b where b->>'id' = a->>'id'))
    then return 'Messmittel löschen darf nur ein Admin'; end if;
  if p_role = 'mitarbeiter' and coalesce(o->'invoices', '[]'::jsonb) <> coalesce(n->'invoices', '[]'::jsonb)
    then return 'Rechnungen anlegen oder ändern darf ein Mitarbeiter nicht'; end if;
  if p_role = 'buchhaltung' then
    if coalesce(o->'customers', '[]'::jsonb) <> coalesce(n->'customers', '[]'::jsonb)
      or coalesce(o->'bikes', '[]'::jsonb) <> coalesce(n->'bikes', '[]'::jsonb)
      or coalesce(o->'sessions', '[]'::jsonb) <> coalesce(n->'sessions', '[]'::jsonb)
      or coalesce(o->'workshop', '[]'::jsonb) <> coalesce(n->'workshop', '[]'::jsonb)
      then return 'Buchhaltung darf Kunden-, Rad- und Fittingdaten nicht ändern'; end if;
  end if;
  return null;
end $$;
revoke all on function fyf_guard(text, jsonb, jsonb) from public, anon;

-- 4 Direktes Lesen des Datenblocks: nur Admin, Fitter und Filialleitung.
--    Verkauf und Buchhaltung lesen ausschließlich über state_get() (dort ist das Geld- bzw.
--    Kundenteil herausgefiltert).
drop policy if exists state_read on tenant_state;
create policy state_read on tenant_state for select using (has_role(tenant_id, array['admin','fitter','filialleitung']));

-- 5 Einladungen: die neuen Rollen dürfen vergeben werden (nur Admin, wie bisher).
create or replace function invite_member(p_tenant uuid, p_email text, p_role text) returns uuid
language plpgsql security definer set search_path = public, auth as $$
declare e text := lower(trim(coalesce(p_email, ''))); i uuid;
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  if p_role not in ('admin','fitter','mitarbeiter','verkauf','buchhaltung','filialleitung') then raise exception 'FYF_BAD_ROLE'; end if;
  if e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'FYF_BAD_EMAIL'; end if;
  if exists (select 1 from memberships m join auth.users u on u.id = m.user_id where m.tenant_id = p_tenant and lower(u.email) = e)
    then raise exception 'FYF_ALREADY_MEMBER'; end if;
  insert into invitations(tenant_id, email, role, invited_by) values (p_tenant, e, p_role, auth.uid())
    on conflict (tenant_id, email) do update set role = excluded.role, invited_by = excluded.invited_by, created_at = now(), accepted_at = null, accepted_by = null
    returning id into i;
  perform fyf_audit(p_tenant, 'invite', jsonb_build_object('email', e, 'role', p_role));
  return i;
end $$;
revoke all on function invite_member(uuid, text, text) from public, anon;

-- Hinweis: set_member_role() bleibt unverändert (nur admin/fitter/mitarbeiter). Eine Rolle
-- auf „verkauf“, „buchhaltung“ oder „filialleitung“ stellt Dominik vorerst direkt in der
-- Tabelle memberships um (Supabase → Table editor → memberships → role). Danach in der App neu laden.

-- Prüfung (nach dem Einspielen):
--   select role, count(*) from memberships group by role;
--   select fyf_hidden_keys('buchhaltung');
--   select fyf_hidden_keys('mitarbeiter');

-- ===================== stand34.sql =====================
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

-- ===================== stand35.sql =====================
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

-- ===================== stand36.sql =====================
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

-- ===================== stand37.sql =====================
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

-- ===================== stand38.sql =====================
-- FYF – Stand 38 (07.12.2026): Beiträge automatisch freigeben (Startphase)
-- Voraussetzung: start.sql bis stand37.sql. Mehrfach ausführen schadet nicht.
--
-- Neu: Einstellung „Beiträge automatisch freigeben“ (an). Solange sie an ist, erscheinen neue Beiträge
-- in News und Marktplatz sofort (Status „freigegeben“) – aus der Pass-App (Influencer, Firmen) und aus der Software (Läden).
-- Die Plattform kann jeden Beitrag weiter jederzeit ablehnen oder beenden und die Einstellung in der Software
-- (Händlernetzwerk → Newsfeed & Anzeigen) wieder ausschalten. Dann gilt wieder: erst prüfen, dann sichtbar.
-- Beim Einspielen werden alle Beiträge, die noch „offen“ sind, freigegeben.

create table if not exists platform_settings (
  key text primary key,
  val jsonb not null,
  updated_at timestamptz not null default now()
);
alter table platform_settings enable row level security;   -- Zugriff nur über die Funktionen unten
insert into platform_settings (key, val) values ('auto_approve_posts', 'true'::jsonb) on conflict (key) do nothing;

create or replace function posts_auto_approve() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select val = 'true'::jsonb from platform_settings where key = 'auto_approve_posts'), false)
$$;

create or replace function posts_auto_approve_set(p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'FYF_DENIED'; end if;
  insert into platform_settings (key, val, updated_at) values ('auto_approve_posts', to_jsonb(coalesce(p_on,false)), now())
  on conflict (key) do update set val = excluded.val, updated_at = now();
end $$;

-- Neue Beiträge: bei eingeschalteter Einstellung sofort freigeben
create or replace function market_posts_auto_ok() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'offen' and new.tenant_id is not null and posts_auto_approve() then
    new.status := 'freigegeben';
  end if;
  return new;
end $$;
drop trigger if exists market_posts_auto_ok_t on market_posts;
create trigger market_posts_auto_ok_t before insert on market_posts for each row execute function market_posts_auto_ok();

-- Stand 40: Kein Bulk-Update mehr bei jedem Datenbank-Lauf. Wartende Beiträge
-- bleiben offen, bis die Plattform sie prüft; anonyme Creator-Beiträge werden
-- nie automatisch freigegeben.

revoke all on function posts_auto_approve() from public;
revoke all on function posts_auto_approve_set(boolean) from public, anon;
revoke all on function market_posts_auto_ok() from public, anon, authenticated;
grant execute on function posts_auto_approve() to anon, authenticated;
grant execute on function posts_auto_approve_set(boolean) to authenticated;

-- ===================== stand39.sql =====================
-- Bikey – Stand 39 (11.12.2026): Alle sieben Teamrollen kanonisch absichern.
-- Hintergrund: Stand 33 ersetzte die Rollenfilter und ließ dabei „werkstattleitung“
-- aus Constraint, Einladung und Finanzfilter heraus. Die App bietet diese Rolle aber an
-- und verspricht: Werkstatt, Lager, Einkauf – keine Rechnungen und Umsätze.
-- Mehrfach ausführen schadet nicht. Es werden keine Daten gelöscht.

-- 1) Prüfregel auf alle sieben Rollen setzen (nur wenn nötig).
do $$
declare cn text; cd text;
begin
  if to_regclass('public.memberships') is null then return; end if;
  select c.conname, pg_get_constraintdef(c.oid) into cn, cd
    from pg_constraint c
    where c.conrelid = 'public.memberships'::regclass and c.contype = 'c'
      and pg_get_constraintdef(c.oid) ilike '%mitarbeiter%'
    limit 1;
  if cn is not null and cd ilike '%werkstattleitung%' and cd ilike '%buchhaltung%' then return; end if;
  if cn is not null then execute format('alter table memberships drop constraint %I', cn); end if;
  execute 'alter table memberships add constraint memberships_role_check check (role in (''admin'',''fitter'',''mitarbeiter'',''werkstattleitung'',''verkauf'',''filialleitung'',''buchhaltung''))';
end $$;

-- 2) Was eine Rolle nicht sehen darf (state_get lässt diese Teile weg).
--    mitarbeiter/werkstattleitung: kein Geld. Werkstattleitung behält Lager/Einkauf.
--    verkauf: Rechnungen ja, DATEV/Mahnwesen nein.
--    buchhaltung: keine Kunden-, Rad-, Fitting- und Werkstattdaten.
--    admin, fitter, filialleitung: alles.
create or replace function fyf_hidden_keys(p_role text) returns text[]
language sql immutable as $$
  select case
    when p_role = 'mitarbeiter' then array['invoices','invSeq','payments','sales','purchaseOrders','suppliers','datev','dunCfg']
    when p_role = 'werkstattleitung' then array['invoices','invSeq','payments','sales','datev','dunCfg']
    when p_role = 'verkauf' then array['datev','dunCfg']
    when p_role = 'buchhaltung' then array['customers','bikes','sessions','workshop','services','handovers','suspension','media','messages','shared','portal','kva','audit','team','loaners','appts','geoCustom','motionMarks']
    else array[]::text[] end;
$$;

-- 3) Schreibschutz: Werkstattleitung/Mitarbeiter ändern keine Finanzdaten,
--    Buchhaltung ändert keine Kunden-/Rad-/Fitting-/Werkstattdaten.
create or replace function fyf_guard(p_role text, o jsonb, n jsonb) returns text
language plpgsql immutable as $$
declare x jsonb; y jsonb;
begin
  if o is null then return null; end if;
  for x in select * from jsonb_array_elements(coalesce(o->'invoices', '[]'::jsonb)) loop
    select e into y from jsonb_array_elements(coalesce(n->'invoices', '[]'::jsonb)) e where e->>'id' = x->>'id' limit 1;
    if y is null then return 'Rechnung ' || coalesce(x->>'no', '?') || ' darf nicht gelöscht werden'; end if;
    if (x - 'status' - 'paidAt') <> (y - 'status' - 'paidAt') then return 'Rechnung ' || coalesce(x->>'no', '?') || ' darf nicht geändert werden'; end if;
  end loop;
  if p_role = 'admin' then return null; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(o->'customers', '[]'::jsonb)) a
             where not exists (select 1 from jsonb_array_elements(coalesce(n->'customers', '[]'::jsonb)) b where b->>'id' = a->>'id'))
    then return 'Kunden löschen darf nur ein Admin'; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(o->'tools', '[]'::jsonb)) a
             where not exists (select 1 from jsonb_array_elements(coalesce(n->'tools', '[]'::jsonb)) b where b->>'id' = a->>'id'))
    then return 'Messmittel löschen darf nur ein Admin'; end if;
  if p_role in ('mitarbeiter','werkstattleitung') then
    if coalesce(o->'invoices', '[]'::jsonb) <> coalesce(n->'invoices', '[]'::jsonb)
      or coalesce(o->'payments', '[]'::jsonb) <> coalesce(n->'payments', '[]'::jsonb)
      or coalesce(o->'sales', '[]'::jsonb) <> coalesce(n->'sales', '[]'::jsonb)
      then return 'Rechnungen, Zahlungen und Umsätze darf diese Rolle nicht ändern'; end if;
  end if;
  if p_role = 'buchhaltung' then
    if coalesce(o->'customers', '[]'::jsonb) <> coalesce(n->'customers', '[]'::jsonb)
      or coalesce(o->'bikes', '[]'::jsonb) <> coalesce(n->'bikes', '[]'::jsonb)
      or coalesce(o->'sessions', '[]'::jsonb) <> coalesce(n->'sessions', '[]'::jsonb)
      or coalesce(o->'workshop', '[]'::jsonb) <> coalesce(n->'workshop', '[]'::jsonb)
      then return 'Buchhaltung darf Kunden-, Rad- und Fittingdaten nicht ändern'; end if;
  end if;
  return null;
end $$;
revoke all on function fyf_guard(text, jsonb, jsonb) from public, anon;

-- 4) Einladungen: alle sieben Rollen vergebbar (nur Admin, wie bisher).
create or replace function invite_member(p_tenant uuid, p_email text, p_role text) returns uuid
language plpgsql security definer set search_path = public, auth as $$
declare e text := lower(trim(coalesce(p_email, ''))); i uuid;
begin
  if not has_role(p_tenant, array['admin']) then raise exception 'FYF_DENIED'; end if;
  if p_role not in ('admin','fitter','mitarbeiter','werkstattleitung','verkauf','filialleitung','buchhaltung') then raise exception 'FYF_BAD_ROLE'; end if;
  if e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'FYF_BAD_EMAIL'; end if;
  if exists (select 1 from memberships m join auth.users u on u.id = m.user_id where m.tenant_id = p_tenant and lower(u.email) = e)
    then raise exception 'FYF_ALREADY_MEMBER'; end if;
  insert into invitations(tenant_id, email, role, invited_by) values (p_tenant, e, p_role, auth.uid())
    on conflict (tenant_id, email) do update set role = excluded.role, invited_by = excluded.invited_by, created_at = now(), accepted_at = null, accepted_by = null
    returning id into i;
  perform fyf_audit(p_tenant, 'invite', jsonb_build_object('email', e, 'role', p_role));
  return i;
end $$;
revoke all on function invite_member(uuid, text, text) from public, anon;

-- Prüfung (nach dem Einspielen):
--   select fyf_hidden_keys('werkstattleitung');
--   select role, count(*) from memberships group by role;

-- ===================== stand40.sql =====================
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

-- ===================== stand41.sql =====================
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

-- ===================== Stand der Datenbank (für die Prüfung in der App) =====================
create or replace function fyf_schema() returns int language sql immutable as $$ select 41 $$;
grant execute on function fyf_schema() to anon, authenticated;
