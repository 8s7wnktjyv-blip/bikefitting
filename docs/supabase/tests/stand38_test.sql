-- Test für Stand 38 (Beiträge automatisch freigeben)
do $$
declare i uuid;
begin
  if not posts_auto_approve() then raise exception 'Automatisch freigeben ist nicht an'; end if;
  i := creator_post_save(jsonb_build_object('device','geraet-post-0001','creator','Test','title','Testbeitrag Auto','link','https://www.instagram.com/p/abc/','kind','beitrag'));
  if (select status from market_posts where id = i) <> 'freigegeben' then raise exception 'Neuer Beitrag nicht sofort freigegeben'; end if;
  update platform_settings set val = 'false'::jsonb where key = 'auto_approve_posts';
  i := creator_post_save(jsonb_build_object('device','geraet-post-0002','creator','Test','title','Testbeitrag Manuell','link','https://www.instagram.com/p/def/','kind','beitrag'));
  if (select status from market_posts where id = i) <> 'offen' then raise exception 'Bei „aus“ nicht offen'; end if;
  update platform_settings set val = 'true'::jsonb where key = 'auto_approve_posts';
  raise notice 'ok stand38: an = sofort freigegeben, aus = offen';
end $$;
