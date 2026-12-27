-- Test für Stand 40 (Sicherheit). Lokal mit nachgebauten Supabase-Grundlagen:
--   psql -d fyf_test -f docs/supabase/alles.sql -f docs/supabase/tests/stand40_test.sql
do $$
declare i uuid; j jsonb; ok boolean; n int;
begin
  if fyf_schema() <> 40 then raise exception 'fyf_schema ist nicht 40'; end if;
  if posts_auto_approve_creator() then raise exception 'Creator-Auto-Freigabe an'; end if;

  -- Bild-/Link-Validierung: Attribut-Ausbruch und SVG-Data-URL werden abgelehnt.
  if fyf_post_img_ok('data:image/jpeg;base64," onerror="x') then raise exception 'Bild-Ausbruch erlaubt'; end if;
  if fyf_post_img_ok('data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=') then raise exception 'SVG-Bild erlaubt'; end if;
  if not fyf_post_img_ok('data:image/jpeg;base64,/9j/4AAQSkZJRg==') then raise exception 'JPEG abgelehnt'; end if;
  if fyf_post_link_ok('javascript:alert(1)') then raise exception 'javascript-Link erlaubt'; end if;
  if fyf_post_link_ok('https://user:pass@example.org/x') then raise exception 'Link mit Zugangsdaten erlaubt'; end if;
  if not fyf_post_link_ok('https://example.org/x') then raise exception 'https-Link abgelehnt'; end if;

  -- Creator-Beitrag bleibt offen und schlechtes Bild wird abgelehnt.
  i := creator_post_save(jsonb_build_object('device','geraet-stand40-01','creator','Test','title','Stand 40 Test','link','https://example.org/post','kind','beitrag'));
  if (select status from market_posts where id = i) <> 'offen' then raise exception 'Creator-Beitrag nicht offen'; end if;
  ok := false;
  begin
    perform creator_post_save(jsonb_build_object('device','geraet-stand40-02','creator','Test','title','Boeses Bild','link','https://example.org/post','img','data:image/jpeg;base64," onerror="x'));
  exception when others then ok := true; end;
  if not ok then raise exception 'Creator-Beitrag mit Bild-Ausbruch angenommen'; end if;

  -- Rahmennummern-Raten: 20 Fehlversuche, danach FYF_RATE; Treffer setzt zurück.
  insert into bike_passes(code, tenant_id, bike_ref, visibility, stolen, payload, frame_hash)
  values ('ABCD2345', null, null, 'shops', false, '{}'::jsonb, repeat('a', 64))
  on conflict (code) do update set frame_hash = excluded.frame_hash, frame_fails = 0, frame_fail_at = null, withdrawn_at = null;
  for n in 1..20 loop
    j := pass_frame_match('ABCD2345', repeat('b', 64));
    if (j->>'match')::boolean then raise exception 'Falsche Rahmennummer als Treffer'; end if;
  end loop;
  j := pass_frame_match('ABCD2345', repeat('b', 64));
  if j->>'error' <> 'FYF_RATE' then raise exception 'Kein Rate-Limit nach 20 Fehlversuchen'; end if;
  update bike_passes set frame_fails = 0, frame_fail_at = null where code = 'ABCD2345';
  j := pass_frame_match('ABCD2345', repeat('a', 64));
  if not (j->>'match')::boolean then raise exception 'Richtige Rahmennummer kein Treffer'; end if;

  raise notice 'ok stand40: Schema, Creator offen, Bild/Link, Rahmennummern-Limit';
end $$;
