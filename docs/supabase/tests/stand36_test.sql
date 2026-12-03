-- Test für Stand 36 (News: Influencer/Firmen posten, Instagram-/Website-Link, Angebote der Läden)
-- Lokal mit Postgres 16 prüfen, z. B.:
--   createdb fyf_test && psql -d fyf_test -f docs/supabase/alles.sql -f docs/supabase/tests/stand36_test.sql
-- Erwartet: alle Prüfungen melden ok, kein Fehler.

-- 1) Spalten da, tenant_id darf leer sein, Art „Angebot“ erlaubt
do $$ begin
  if not exists (select 1 from information_schema.columns where table_name = 'market_posts' and column_name = 'creator') then
    raise exception 'Spalte market_posts.creator fehlt';
  end if;
  if not exists (select 1 from information_schema.columns where table_name = 'market_posts' and column_name = 'source') then
    raise exception 'Spalte market_posts.source fehlt';
  end if;
  if not exists (select 1 from information_schema.columns where table_name = 'market_posts' and column_name = 'price') then
    raise exception 'Spalte market_posts.price fehlt';
  end if;
  if (select is_nullable from information_schema.columns where table_name = 'market_posts' and column_name = 'tenant_id') <> 'YES' then
    raise exception 'tenant_id lässt sich nicht leer lassen';
  end if;
  if not exists (select 1 from pg_constraint where conrelid = 'public.market_posts'::regclass and pg_get_constraintdef(oid) ilike '%angebot%') then
    raise exception 'Art „Angebot“ ist nicht erlaubt';
  end if;
  raise notice 'ok 1: creator, source, price; tenant_id leer; Angebot erlaubt';
end $$;

-- 2) Posten ohne Konto: Gerät, Name, Link Pflicht; Quelle aus dem Link; Status offen
do $$
declare i uuid; j jsonb;
begin
  i := creator_post_save(jsonb_build_object('device','geraet-abc-12','creator','Rennrad Max',
    'handle','rennrad.max','title','Neue Laufräder im Test','body','Kurz zum Test.',
    'link','https://www.instagram.com/p/xyz/'));
  if i is null then raise exception 'creator_post_save legt nichts an'; end if;
  if (select status from market_posts where id = i) <> 'offen' then raise exception 'Post ist nicht „offen“'; end if;
  if (select source from market_posts where id = i) <> 'instagram' then raise exception 'Quelle Instagram nicht erkannt'; end if;
  if (select tenant_id from market_posts where id = i) is not null then raise exception 'Creator-Post hat einen Laden'; end if;

  j := creator_posts_mine('geraet-abc-12');
  if j::text not like '%Neue Laufräder im Test%' then raise exception 'Eigener Post fehlt bei creator_posts_mine'; end if;
  if creator_posts_mine('geraet-anders-99')::text like '%Neue Laufräder im Test%' then
    raise exception 'Fremdes Gerät sieht den Post';
  end if;

  begin
    perform creator_post_save(jsonb_build_object('device','geraet-abc-12','creator','Max',
      'title','Ohne Link'));
    raise exception 'LINK_FEHLT';
  exception when others then
    if sqlerrm like 'LINK_FEHLT%' then raise exception 'Post ohne Link wurde angenommen'; end if;
  end;
  begin
    perform creator_post_save(jsonb_build_object('device','kurz','creator','Max',
      'title','Kurzes Gerät','link','https://www.instagram.com/p/x/'));
    raise exception 'DEVICE_FEHLT';
  exception when others then
    if sqlerrm like 'DEVICE_FEHLT%' then raise exception 'Zu kurze Gerätekennung angenommen'; end if;
  end;
  begin
    perform creator_post_save(jsonb_build_object('device','geraet-abc-12','creator','Max',
      'title','Link-Test','link','javascript:alert(1)'));
    raise exception 'LINK_ANGENOMMEN';
  exception when others then
    if sqlerrm like 'LINK_ANGENOMMEN%' then raise exception 'Unsicherer Link wurde angenommen'; end if;
  end;
  raise notice 'ok 2: Posten ohne Konto, Quelle, eigener Post, Link- und Geräteprüfung';
  perform creator_post_del(i,'geraet-abc-12');
  if exists (select 1 from market_posts where id = i) then raise exception 'Löschen hat nicht geklappt'; end if;
  raise notice 'ok 3: eigener Post lässt sich löschen';
end $$;

-- 3) Freigabe: Creator-Post und Angebot eines Ladens erscheinen erst nach Freigabe
do $$
declare t uuid; i uuid; a uuid; j jsonb;
begin
  insert into auth.users (id, email) values (gen_random_uuid(), 'stand36feed@test.local') returning id into t;
  insert into tenants (id, name) values (t, 'Testladen Stand 36') on conflict (id) do nothing;
  update tenants set verified = true where id = t;
  insert into dealer_profiles (tenant_id, slug, published, name)
    values (t, 'stand36-test', true, 'Testladen Stand 36')
    on conflict (tenant_id) do update set published = true;

  i := creator_post_save(jsonb_build_object('device','geraet-news-36','creator','Rennrad Max',
    'handle','rennrad.max','title','Wintersaison-Test','link','https://rennrad-max.example/'));
  if market_feed()::text like '%Wintersaison-Test%' then raise exception 'Ungeprüfter Creator-Post im Feed'; end if;
  update market_posts set status = 'freigegeben' where id = i;
  j := market_feed();
  if j::text not like '%Wintersaison-Test%' then raise exception 'Creator-Post fehlt im Feed'; end if;
  if (j->0->>'source') <> 'website' then raise exception 'Quelle Website fehlt im Feed'; end if;
  if (j->0->>'handle') <> 'rennrad.max' then raise exception 'Handle fehlt im Feed'; end if;
  if (j->0->>'ad')::boolean is not false then raise exception 'Anzeige falsch gekennzeichnet'; end if;

  insert into market_posts (tenant_id, kind, title, body, price, until_date, status)
    values (t, 'angebot', 'Angebot: Sattel 611', 'Ab Lager, 149 €', 149, current_date + 10, 'freigegeben')
    returning id into a;
  j := market_feed();
  if j::text not like '%Angebot: Sattel 611%' then raise exception 'Angebot des Ladens fehlt im Feed'; end if;
  if (j->0->>'price')::numeric <> 149 then raise exception 'Preis fehlt im Feed'; end if;
  if (j->0->>'byShop')::boolean is not true then raise exception 'Angebot hat keinen Laden'; end if;
  raise notice 'ok 4: Creator-Post und Angebot erscheinen nach Freigabe, mit Quelle, Handle und Preis';

  update market_posts set until_date = current_date - 1 where id = a;
  if market_feed()::text like '%Angebot: Sattel 611%' then raise exception 'Abgelaufenes Angebot im Feed'; end if;
  raise notice 'ok 5: abgelaufene Angebote verschwinden';
  delete from tenants where id = t;
  delete from market_posts where id = i;
end $$;

-- 4) Angebot nur mit Preis – und nur ein Laden schreibt Angebote
do $$
declare t uuid; u uuid;
begin
  insert into auth.users (id, email) values (gen_random_uuid(), 'stand36shop@test.local') returning id into u;
  insert into tenants (id, name) values (u, 'Testladen Stand 36 Angebot') on conflict (id) do nothing;
  update tenants set verified = true where id = u;
  insert into memberships (tenant_id, user_id, role) values (u, u, 'fitter');
  perform set_config('request.jwt.claim.sub', u::text, true);
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u, 'role', 'authenticated')::text, true);

  begin
    perform market_post_save(jsonb_build_object('title','Angebot ohne Preis','kind','angebot'));
    raise exception 'OHNE_PREIS';
  exception when others then
    if sqlerrm like 'OHNE_PREIS%' then raise exception 'Angebot ohne Preis wurde angenommen'; end if;
  end;
  perform market_post_save(jsonb_build_object('title','Angebot mit Preis','kind','angebot','price','89'));
  if (select price from market_posts where tenant_id = u and title = 'Angebot mit Preis') <> 89 then
    raise exception 'Preis des Angebots fehlt';
  end if;
  raise notice 'ok 6: Angebot nur mit Preis';
  delete from tenants where id = u;
end $$;
