-- Test für Stand 35 (Newsfeed: „Neu im Marktplatz“ und Beiträge/Anzeigen)
-- Lokal mit Postgres 16 prüfen, z. B.:
--   createdb fyf_test && psql -d fyf_test -f docs/supabase/alles.sql -f docs/supabase/tests/stand35_test.sql
-- Erwartet: alle Prüfungen melden ok, kein Fehler.

-- 1) Spalte und Sicht mit Zeitstempel
do $$ begin
  if not exists (select 1 from information_schema.columns where table_name = 'fyf_products' and column_name = 'created_at') then
    raise exception 'Spalte fyf_products.created_at fehlt';
  end if;
  if not exists (select 1 from information_schema.columns where table_name = 'public_products' and column_name = 'created_at') then
    raise exception 'public_products.created_at fehlt';
  end if;
  raise notice 'ok 1: Zeitstempel in fyf_products und public_products';
end $$;

-- 2) Der Zeitstempel bleibt beim erneuten Speichern stehen (Produkte werden nicht mehr gelöscht)
do $$
declare t uuid; a timestamptz; b timestamptz;
begin
  insert into auth.users (id, email) values (gen_random_uuid(), 'stand35@test.local') returning id into t;
  insert into tenants (id, name) values (t, 'Testladen Stand 35') on conflict (id) do nothing;
  insert into dealer_profiles (tenant_id, slug, published, name)
    values (t, 'stand35-test', true, 'Testladen Stand 35') on conflict (tenant_id) do update set published = true;
  insert into tenant_state (tenant_id, data) values (t, jsonb_build_object('products', jsonb_build_array(
      jsonb_build_object('id','m1','cat','Laufräder','name','AR40 Laufradsatz','price',790,'pub',true))))
    on conflict (tenant_id) do update set data = excluded.data;
  select created_at into a from fyf_products where tenant_id = t and id = 'm1';
  perform pg_sleep(0.05);
  update tenant_state set data = data where tenant_id = t;
  select created_at into b from fyf_products where tenant_id = t and id = 'm1';
  if a is null then raise exception 'Produkt fehlt nach dem Speichern'; end if;
  if a is distinct from b then raise exception 'created_at wurde beim Speichern zurückgesetzt'; end if;
  if not exists (select 1 from public_products where slug = 'stand35-test' and id = 'm1' and created_at = a) then
    raise exception 'public_products gibt created_at nicht mit';
  end if;
  raise notice 'ok 2: Zeitstempel bleibt beim Speichern stehen';
  delete from tenants where id = t;
end $$;

-- 3) Newsfeed: offen ist nicht öffentlich, freigegeben schon, „Anzeige“ bleibt gekennzeichnet
do $$
declare t uuid; i uuid; j jsonb;
begin
  insert into auth.users (id, email) values (gen_random_uuid(), 'stand35feed@test.local') returning id into t;
  insert into tenants (id, name) values (t, 'Marke Cunuma Stand 35') on conflict (id) do nothing;
  update tenants set verified = true where id = t;
  insert into dealer_profiles (tenant_id, slug, published, name, city)
    values (t, 'stand35-marke', true, 'Cunuma Laufräder', 'Erlangen')
    on conflict (tenant_id) do update set published = true, name = 'Cunuma Laufräder';
  insert into market_posts (tenant_id, kind, title, body, ad, status)
    values (t, 'anzeige', 'Neue AR40 ab Lager', 'Ab sofort in 42 und 50 mm.', true, 'offen')
    returning id into i;

  j := market_feed();
  if j::text like '%Neue AR40 ab Lager%' then
    raise exception 'Nicht freigegebener Beitrag steht im Newsfeed';
  end if;

  update market_posts set status = 'freigegeben' where id = i;
  j := market_feed();
  if j::text not like '%Neue AR40 ab Lager%' then
    raise exception 'Freigegebener Beitrag fehlt im Newsfeed';
  end if;
  if (j->0->>'ad')::boolean is not true then raise exception 'Anzeige ist nicht gekennzeichnet'; end if;
  if (j->0->>'publisher') <> 'Cunuma Laufräder' then raise exception 'Absender fehlt im Newsfeed'; end if;
  if (j->0->>'slug') <> 'stand35-marke' then raise exception 'Laden fehlt im Newsfeed'; end if;
  raise notice 'ok 3: Newsfeed zeigt nur freigegebene Beiträge, Anzeige gekennzeichnet';

  update market_posts set until_date = current_date - 1 where id = i;
  if market_feed()::text like '%Neue AR40 ab Lager%' then
    raise exception 'Abgelaufener Beitrag steht noch im Newsfeed';
  end if;
  raise notice 'ok 4: abgelaufene Beiträge verschwinden';
  delete from tenants where id = t;
end $$;

-- 5) Schreiben nur als geprüfter Laden mit Rolle Admin oder Fitter, mit Ratenbegrenzung
do $$
declare t uuid; u uuid; i uuid; k int;
begin
  insert into auth.users (id, email) values (gen_random_uuid(), 'stand35shop@test.local') returning id into u;
  insert into tenants (id, name) values (u, 'Testladen Stand 35 Post') on conflict (id) do nothing;
  update tenants set verified = true where id = u;
  insert into memberships (tenant_id, user_id, role) values (u, u, 'fitter');
  perform set_config('request.jwt.claim.sub', u::text, true);
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u, 'role', 'authenticated')::text, true);

  i := market_post_save(jsonb_build_object('title', 'Gravel-Testtag', 'body', 'Am Samstag, 10 Uhr.', 'ad', false));
  if i is null then raise exception 'market_post_save legt nichts an'; end if;
  if (select status from market_posts where id = i) <> 'offen' then
    raise exception 'Neuer Beitrag ist nicht „offen“';
  end if;

  -- Ändern setzt wieder auf „offen“ und ändert nur den eigenen Beitrag
  update market_posts set status = 'freigegeben' where id = i;
  perform market_post_save(jsonb_build_object('id', i::text, 'title', 'Gravel-Testtag (neu)'));
  if (select status from market_posts where id = i) <> 'offen' then
    raise exception 'Änderung setzt den Beitrag nicht auf „offen“';
  end if;

  -- Link nur mit https
  begin
    perform market_post_save(jsonb_build_object('title', 'Link-Test', 'link', 'javascript:alert(1)'));
    raise exception 'LINK_ANGENOMMEN';
  exception when others then
    if sqlerrm like 'LINK_ANGENOMMEN%' then raise exception 'Unsicherer Link wurde angenommen'; end if;
  end;

  -- Ratenbegrenzung: höchstens 5 je Tag
  for k in 1..5 loop
    begin
      perform market_post_save(jsonb_build_object('title', 'Beitrag ' || k));
    exception when others then
      null;
    end;
  end loop;
  begin
    perform market_post_save(jsonb_build_object('title', 'Beitrag zu viel'));
    raise exception 'RATE_FEHLT';
  exception when others then
    if sqlerrm like 'RATE_FEHLT%' then raise exception 'Ratenbegrenzung fehlt (mehr als 5 Beiträge je Tag)'; end if;
  end;

  perform market_post_del(i);
  raise notice 'ok 5: Anlegen, Ändern, Link-Prüfung, Ratenbegrenzung und Löschen';
  delete from tenants where id = u;
end $$;

-- 6) Freigeben darf nur die Plattform
do $$ begin
  begin
    perform market_post_set(gen_random_uuid(), 'freigegeben');
    raise exception 'FREIGABE_OHNE_ADMIN';
  exception when others then
    if sqlerrm like 'FREIGABE_OHNE_ADMIN%' then raise exception 'Freigabe ohne Plattform-Admin möglich'; end if;
  end;
  raise notice 'ok 6: Freigabe nur durch die Plattform';
end $$;
