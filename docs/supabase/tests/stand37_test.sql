-- Test für Stand 37 (Community-Touren). Lokal:
--   createdb fyf_test && psql -d fyf_test -f docs/supabase/alles.sql -f docs/supabase/tests/stand37_test.sql
do $$
declare i uuid; j jsonb; ok boolean;
begin
  i := route_publish(jsonb_build_object('device','geraet-tour-01','name','Walberla-Runde','prof','gravel','km',35.4,'up',420,'asph',60,
        'pts', '[[49.65,11.10,320],[49.66,11.12,340],[49.70,11.15,null]]'::jsonb));
  if i is null then raise exception 'route_publish legt nichts an'; end if;
  j := route_feed(49.6, 11.0, 30, null);
  if j::text not like '%Walberla-Runde%' then raise exception 'Tour fehlt im Umkreis'; end if;
  if j::text like '%geraet-tour-01%' then raise exception 'Geräte-Kennung wird ausgegeben'; end if;
  if j::text like '%pts%' then raise exception 'Feed gibt Punkte aus'; end if;
  if route_feed(52.5, 13.4, 30, null)::text like '%Walberla%' then raise exception 'Umkreis greift nicht'; end if;
  if route_feed(49.6, 11.0, 30, 'mtb')::text like '%Walberla%' then raise exception 'Profilfilter greift nicht'; end if;
  j := route_get(i); if jsonb_array_length(j->'pts') <> 3 or (j->>'dl')::int <> 1 then raise exception 'route_get falsch'; end if;
  if route_mine('geraet-tour-01')::text not like '%Walberla%' then raise exception 'route_mine fehlt'; end if;
  -- fremdes Gerät darf nicht löschen
  ok := false; begin perform route_del(i, 'geraet-fremd-99'); exception when others then ok := true; end;
  if not ok then raise exception 'Fremdes Gerät konnte löschen'; end if;
  -- falsche Punkte
  ok := false; begin perform route_publish(jsonb_build_object('device','geraet-tour-01','name','x','km',1,'pts','[[95,11]]'::jsonb)); exception when others then ok := true; end;
  if not ok then raise exception 'Ungültige Punkte angenommen'; end if;
  -- Melden: gleiches Gerät zählt einmal, 3 Geräte blenden aus
  perform route_report(i, 'melder-aaaa-1'); perform route_report(i, 'melder-aaaa-1');
  if (select reports from public_routes where id = i) <> 1 then raise exception 'Doppelt gemeldet'; end if;
  perform route_report(i, 'melder-bbbb-2'); perform route_report(i, 'melder-cccc-3');
  if not (select hidden from public_routes where id = i) then raise exception 'Nach 3 Meldungen nicht ausgeblendet'; end if;
  if route_feed(49.6, 11.0, 30, null)::text like '%Walberla%' then raise exception 'Ausgeblendete Tour im Feed'; end if;
  perform route_del(i, 'geraet-tour-01');
  if exists (select 1 from public_routes where id = i) then raise exception 'Löschen ging nicht'; end if;
  raise notice 'ok stand37: veröffentlichen, Umkreis, Profil, laden, eigene, löschen, melden';
end $$;
