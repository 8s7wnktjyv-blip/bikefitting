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
