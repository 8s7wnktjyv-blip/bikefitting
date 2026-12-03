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
