-- Test für Stand 41 (Token-Hashing, Eigentums-Streit, Rahmen-HMAC,
-- Kundenlöschung, Besitzer-Sperre). Lokal mit nachgebauten Supabase-
-- Grundlagen (auth.users, auth.uid() über request.jwt.claim.sub,
-- Rollen anon/authenticated, storage-Stubs), aus dem Repo-Root:
--   psql -d fyf_test -f docs/supabase/alles.sql -f docs/supabase/tests/stand41_test.sql
-- Der Test sät alte Klartext-Token und spielt stand41.sql per \i erneut
-- ein, um die Migration zu prüfen (idempotent).

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111141', 'stand41@test.local')
  on conflict (id) do nothing;
insert into tenants (id, name, verified) values
  ('aaaaaaaa-0000-0000-0000-000000000041', 'Testladen Stand 41', true)
  on conflict (id) do update set verified = true, closed_at = null;
insert into memberships (user_id, tenant_id, role) values
  ('11111111-1111-1111-1111-111111111141',
   'aaaaaaaa-0000-0000-0000-000000000041', 'admin')
  on conflict (user_id, tenant_id) do update set role = 'admin';
select set_config('request.jwt.claim.sub',
                  '11111111-1111-1111-1111-111111111141', false);

-- Alte Links im Klartext säen (wie vor Stand 41). Ist token_hash schon
-- da (alles.sql Stand 41), wird der Hash mitgesät, weil er dann PK ist;
-- die Migration muss den Klartext in beiden Fällen nullen.
do $$
declare t uuid := 'aaaaaaaa-0000-0000-0000-000000000041';
begin
  delete from portal_links where tenant_id = t and customer_id = 'c41';
  delete from kva_links where tenant_id = t and wo_id in ('wo41','wo41x');
  delete from wo_status_links where tenant_id = t and wo_id = 'wo41';
  if exists (select 1 from information_schema.columns
              where table_name = 'portal_links' and column_name = 'token_hash') then
    insert into portal_links(token, token_hash, tenant_id, customer_id, payload) values
      ('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
       encode(sha256(convert_to('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','UTF8')),'hex'),
       t, 'c41', '{"hello":1}');
    insert into kva_links(token, token_hash, tenant_id, wo_id, payload) values
      ('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
       encode(sha256(convert_to('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb','UTF8')),'hex'),
       t, 'wo41', '{"sum":10}');
    insert into kva_links(token, token_hash, tenant_id, wo_id, payload, expires_at) values
      ('cccccccccccccccccccccccccccccccc',
       encode(sha256(convert_to('cccccccccccccccccccccccccccccccc','UTF8')),'hex'),
       t, 'wo41x', '{"sum":20}', now() - interval '1 day');
    insert into wo_status_links(token, token_hash, tenant_id, wo_id, payload) values
      ('dddddddddddddddddddddddddddddddd',
       encode(sha256(convert_to('dddddddddddddddddddddddddddddddd','UTF8')),'hex'),
       t, 'wo41', '{"status":"In Arbeit"}');
  else
    insert into portal_links(token, tenant_id, customer_id, payload)
      values ('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', t, 'c41', '{"hello":1}');
    insert into kva_links(token, tenant_id, wo_id, payload)
      values ('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb', t, 'wo41', '{"sum":10}');
    insert into kva_links(token, tenant_id, wo_id, payload, expires_at)
      values ('cccccccccccccccccccccccccccccccc', t, 'wo41x', '{"sum":20}',
              now() - interval '1 day');
    insert into wo_status_links(token, tenant_id, wo_id, payload)
      values ('dddddddddddddddddddddddddddddddd', t, 'wo41', '{"status":"In Arbeit"}');
  end if;
end $$;

\i docs/supabase/stand41.sql

do $$
declare t uuid := 'aaaaaaaa-0000-0000-0000-000000000041'; j jsonb; tk text; r record;
begin
  if fyf_schema() <> 41 then raise exception 'fyf_schema ist nicht 41'; end if;

  -- Migration: alte Links gültig, Klartext genullt.
  if portal_get('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa') ->> 'hello' <> '1' then
    raise exception 'Alter Portal-Link geht nicht mehr'; end if;
  if exists (select 1 from portal_links where tenant_id = t and token is not null)
     or exists (select 1 from kva_links where tenant_id = t and token is not null)
     or exists (select 1 from wo_status_links where tenant_id = t and token is not null) then
    raise exception 'Klartext-Token nicht genullt'; end if;
  select * into r from kva_get('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb');
  if r.payload ->> 'sum' <> '10' or r.expired then
    raise exception 'Alter KVA-Link geht nicht mehr'; end if;
  select * into r from kva_get('cccccccccccccccccccccccccccccccc');
  if r.payload is not null or not r.expired then
    raise exception 'Abgelaufener KVA-Link liefert noch Payload'; end if;
  if wo_status_get('dddddddddddddddddddddddddddddddd') ->> 'status' <> 'In Arbeit' then
    raise exception 'Alter Status-Link geht nicht mehr'; end if;

  -- Status-Republish gibt keinen Token mehr, Rotate schon.
  if wo_status_publish(t, 'wo41', '{"status":"Fertig"}') <> '' then
    raise exception 'wo_status_publish gibt bei Update einen Token zurück'; end if;
  if wo_status_get('dddddddddddddddddddddddddddddddd') ->> 'status' <> 'Fertig' then
    raise exception 'Status-Update nicht angekommen'; end if;
  tk := wo_status_rotate(t, 'wo41');
  if length(tk) <> 32 then raise exception 'wo_status_rotate ohne Token'; end if;
  if wo_status_get('dddddddddddddddddddddddddddddddd') is not null then
    raise exception 'Alter Status-Token nach Rotate noch gültig'; end if;
  if wo_status_get(tk) ->> 'status' <> 'Fertig' then
    raise exception 'Neuer Status-Token geht nicht'; end if;

  -- Kalender: Erstanlage gibt Token einmal, get danach nicht mehr.
  perform cal_feed_token(t, 'off');
  tk := cal_feed_token(t, 'get');
  if length(tk) <> 64 then raise exception 'Kalender-Erstanlage ohne Token'; end if;
  if cal_feed_token(t, 'get') <> '' then
    raise exception 'cal_feed_token get gibt noch einen Token zurück'; end if;
  j := cal_feed_status(t);
  if not (j ->> 'exists')::boolean or not (j ->> 'names')::boolean then
    raise exception 'cal_feed_status falsch: %', j; end if;
  if position('VCALENDAR' in convert_from(cal_feed(tk), 'UTF8')) = 0 then
    raise exception 'Kalender-Feed leer'; end if;
  raise notice 'ok stand41: Token-Migration, Status-Rotate, Kalender';
end $$;

do $$
declare t uuid := 'aaaaaaaa-0000-0000-0000-000000000041';
        fh text := encode(sha256(convert_to(gen_random_uuid()::text, 'UTF8')), 'hex');
        reg jsonb; c text; tr text; j jsonb; n int;
begin
  -- Rahmen v1 (lokal ohne Vault-Pepper): Registrieren, Finden, Vergleichen.
  reg := pass_register('{"bike":{"name":"Testrad Stand 41","frame":"ABC123"}}', fh);
  c := reg ->> 'code'; tr := reg ->> 'transfer';
  if c is null then raise exception 'pass_register fehlgeschlagen: %', reg; end if;
  if (select reg_source from bike_passes where code = c) <> 'self' then
    raise exception 'reg_source nicht self'; end if;
  if (select payload -> 'bike' ->> 'frame' from bike_passes where code = c) <> '' then
    raise exception 'Kurze Rahmennummer nicht gescrubbt'; end if;
  if pass_find_frame(fh) ->> 'code' <> c then
    raise exception 'pass_find_frame findet Pass nicht'; end if;
  if not (pass_frame_match(c, fh) ->> 'match')::boolean then
    raise exception 'pass_frame_match ohne Treffer'; end if;
  if pass_register('{"bike":{"name":"Doppelt"}}', fh) ->> 'error' <> 'FYF_FRAME_EXISTS' then
    raise exception 'Doppelte Rahmennummer nicht blockiert'; end if;

  -- Besitzer-Sperre: Erfolg setzt zurück, 5 Fehler sperren, Unlock hilft.
  for n in 1..4 loop
    j := pass_owner(c, 'FALSCHCODE', 'check', '{}');
    if j ->> 'error' <> 'FYF_BAD_TRANSFER' then raise exception 'Fehler % falsch: %', n, j; end if;
  end loop;
  if not (pass_owner(c, tr, 'check', '{}') ->> 'ok')::boolean then
    raise exception 'Richtiger Code nach 4 Fehlern abgelehnt'; end if;
  if (select owner_fails from bike_passes where code = c) <> 0 then
    raise exception 'Fehlerzähler nach Erfolg nicht zurückgesetzt'; end if;
  for n in 1..4 loop perform pass_owner(c, 'FALSCHCODE', 'check', '{}'); end loop;
  j := pass_owner(c, 'FALSCHCODE', 'check', '{}');
  if j ->> 'error' <> 'FYF_RATE' or (j ->> 'retry_after')::int <> 60 then
    raise exception 'Keine Sperre nach 5 Fehlern: %', j; end if;
  j := pass_owner(c, tr, 'check', '{}');
  if j ->> 'error' <> 'FYF_RATE' then
    raise exception 'Richtiger Code während Sperre nicht abgelehnt: %', j; end if;
  j := pass_owner_unlock(t, c, fh, 'Test');
  if not (j ->> 'ok')::boolean then raise exception 'Unlock fehlgeschlagen: %', j; end if;
  if not (pass_owner(c, tr, 'check', '{}') ->> 'ok')::boolean then
    raise exception 'Besitzer nach Unlock immer noch gesperrt'; end if;
  raise notice 'ok stand41: Rahmen v1, Besitzer-Sperre, Unlock';
end $$;

do $$
declare t uuid := 'aaaaaaaa-0000-0000-0000-000000000041';
        fh text := encode(sha256(convert_to(gen_random_uuid()::text, 'UTF8')), 'hex');
        fh2 text := encode(sha256(convert_to(gen_random_uuid()::text, 'UTF8')), 'hex');
        reg jsonb; c text; tr text; d jsonb; j jsonb; shop_code text;
begin
  -- Streit gegen selbst registrierten Pass: offen -> stattgegeben.
  reg := pass_register('{"bike":{"name":"Streitrad Stand 41"}}', fh);
  c := reg ->> 'code'; tr := reg ->> 'transfer';
  d := pass_dispute_start(t, c, fh, 'kaufbeleg', 'Rechnung gesehen');
  if not (d ->> 'ok')::boolean or not (d ->> 'auto_possible')::boolean then
    raise exception 'Streit-Start falsch: %', d; end if;
  if pass_get(c) ->> 'dispute_until' is null then
    raise exception 'pass_get ohne dispute_until'; end if;
  if pass_claim_start(c, tr) ->> 'error' <> 'FYF_DISPUTE' then
    raise exception 'pass_claim_start während Streit nicht blockiert'; end if;
  if pass_owner(c, tr, 'stolen', '{"v":true}') ->> 'error' <> 'FYF_DISPUTE' then
    raise exception 'Diebstahl-Aktion während Streit nicht blockiert'; end if;
  j := pass_dispute_decide(t, (d ->> 'id')::uuid);
  if j ->> 'error' <> 'FYF_TOO_EARLY' then
    raise exception 'Entscheidung vor Frist nicht blockiert: %', j; end if;
  update pass_disputes set decide_after = now() - interval '1 hour'
   where id = (d ->> 'id')::uuid;
  j := pass_dispute_decide(t, (d ->> 'id')::uuid);
  if j ->> 'state' <> 'stattgegeben' or length(j ->> 'transfer') <> 12 then
    raise exception 'Streit nicht stattgegeben: %', j; end if;
  if pass_owner(c, tr, 'check', '{}') ->> 'error' <> 'FYF_BAD_TRANSFER' then
    raise exception 'Alter Besitzer-Code nach Streit noch gültig'; end if;
  if not (pass_owner(c, j ->> 'transfer', 'check', '{}') ->> 'ok')::boolean then
    raise exception 'Neuer Besitzer-Code nach Streit geht nicht'; end if;
  if (select owner_no from bike_passes where code = c) <> 2
     or (select owner_verified_at from bike_passes where code = c) is null then
    raise exception 'owner_no/owner_verified_at nach Streit falsch'; end if;

  -- Laden-Pass: Laden darf nicht selbst stattgeben (nur Plattform).
  shop_code := pass_publish(t, 'bike41-shop',
    jsonb_build_object('bike', jsonb_build_object('name', 'Ladenrad'), 'fh', fh2),
    'shops', false);
  if (select reg_source from bike_passes where code = shop_code) <> 'shop' then
    raise exception 'reg_source nicht shop'; end if;
  d := pass_dispute_start(t, shop_code, fh2, 'kaufbeleg', null);
  if (d ->> 'auto_possible')::boolean then
    raise exception 'Laden-Pass auto_possible'; end if;
  update pass_disputes set decide_after = now() - interval '1 hour'
   where id = (d ->> 'id')::uuid;
  j := pass_dispute_decide(t, (d ->> 'id')::uuid);
  if j ->> 'error' <> 'FYF_ADMIN_ONLY' then
    raise exception 'Laden-Pass nicht admin-only: %', j; end if;
  j := pass_dispute_decide(t, (d ->> 'id')::uuid, false);
  if j ->> 'state' <> 'zurueckgezogen' then
    raise exception 'Streit-Rückzug falsch: %', j; end if;
  raise notice 'ok stand41: Eigentums-Streit self stattgegeben, shop admin-only';
end $$;

do $$
declare t uuid := 'aaaaaaaa-0000-0000-0000-000000000041';
        st jsonb; res jsonb; d jsonb; hist jsonb;
begin
  -- Kundenlöschung: Links weg, History scrubbt, Rechnung anonymisiert da.
  st := jsonb_build_object(
    'shop', jsonb_build_object('name', 'Testladen Stand 41'),
    'customers', jsonb_build_array(
      jsonb_build_object('id','c41','name','Max Mustermann','email','max@test.local'),
      jsonb_build_object('id','c42','name','Erika Beispiel')),
    'bikes', jsonb_build_array(
      jsonb_build_object('id','bike41','customerId','c41','brand','Cube'),
      jsonb_build_object('id','bike42','customerId','c42','brand','Ghost')),
    'sessions', jsonb_build_array(jsonb_build_object('id','s41','customerId','c41')),
    'workshop', jsonb_build_array(jsonb_build_object(
      'id','wo41','customerId','c41','bikeId','bike41','title','Service','status','In Arbeit')),
    'sales', '[]'::jsonb, 'services', '[]'::jsonb, 'handovers', '[]'::jsonb,
    'suspension', '[]'::jsonb,
    'appts', jsonb_build_array(jsonb_build_object(
      'id','a41','customerId','c41','date','2027-01-10','start','10:00','kind','Fitting')),
    'loaners', jsonb_build_array(jsonb_build_object('id','lr41','name','Leihrad')),
    'media', jsonb_build_array(
      jsonb_build_object('id','m41','owner','c:c41','kind','image','cloud',1),
      jsonb_build_object('id','m42','owner','c:c42','kind','image','cloud',1)),
    'messages', jsonb_build_object('c41', jsonb_build_array(jsonb_build_object('text','Hallo'))),
    'shared', jsonb_build_object('s41', jsonb_build_object('report', true)),
    'invoices', jsonb_build_array(jsonb_build_object(
      'id','inv41','no','RE-41','date','2026-12-02','type','rechnung','status','offen',
      'customerId','c41','sessionId','s41',
      'buyer', jsonb_build_object('name','Max Mustermann','email','max@test.local'),
      'items', jsonb_build_array(jsonb_build_object('name','Fitting','qty',1,'price',199)))),
    'audit', jsonb_build_array(
      jsonb_build_object('what','Fitting Max Mustermann','ref','c41')));
  insert into tenant_state(tenant_id, data, version) values (t, st, 5)
    on conflict (tenant_id) do update set data = excluded.data, version = 5;
  insert into tenant_state_history(tenant_id, version, data) values (t, 4, st);

  begin
    perform customer_delete(t, 'c41', 99);
    raise exception 'customer_delete ohne Versions-Check';
  exception when others then
    if sqlerrm not like 'FYF_CONFLICT%' then raise; end if;
  end;

  res := customer_delete(t, 'c41', 5);
  if (res ->> 'version')::int <> 6 then raise exception 'Version falsch: %', res; end if;
  if (res ->> 'retained_invoices')::int <> 1 then
    raise exception 'retained_invoices falsch: %', res; end if;
  if not (res -> 'media_ids' @> '["m41"]'::jsonb) then
    raise exception 'media_ids falsch: %', res; end if;

  select data into d from tenant_state where tenant_id = t;
  if d::text like '%Mustermann%' then raise exception 'Kunde noch im State'; end if;
  if jsonb_array_length(d -> 'customers') <> 1
     or d -> 'customers' -> 0 ->> 'id' <> 'c42' then
    raise exception 'Falscher Kunde gelöscht'; end if;
  if d -> 'invoices' -> 0 ->> 'no' <> 'RE-41'
     or d -> 'invoices' -> 0 -> 'buyer' <> '{}'::jsonb
     or d -> 'invoices' -> 0 -> 'customerId' <> 'null'::jsonb then
    raise exception 'Rechnung nicht anonymisiert erhalten: %', d -> 'invoices'; end if;
  select data into hist from tenant_state_history
   where tenant_id = t order by version desc limit 1;
  if hist::text like '%Mustermann%' then
    raise exception 'Kunde noch in der History'; end if;
  if exists (select 1 from portal_links where tenant_id = t and customer_id = 'c41')
     or exists (select 1 from kva_links where tenant_id = t and wo_id = 'wo41')
     or exists (select 1 from wo_status_links where tenant_id = t and wo_id = 'wo41') then
    raise exception 'Links des Kunden noch da'; end if;
  if not exists (select 1 from invoices
                  where tenant_id = t and number = 'RE-41'
                    and customer_id is null and data -> 'buyer' = '{}'::jsonb) then
    raise exception 'Rechnungs-Spiegel nicht anonymisiert'; end if;
  if not exists (select 1 from pending_media_deletions
                  where tenant_id = t and media_id = 'm41' and done_at is null) then
    raise exception 'Medien-Löschung nicht vorgemerkt'; end if;
  raise notice 'ok stand41: Kundenlöschung, History, Rechnung anonymisiert';
end $$;
