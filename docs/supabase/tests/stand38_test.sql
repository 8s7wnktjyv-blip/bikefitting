-- Test für Stand 38/40 (Beiträge automatisch freigeben)
-- Stand 40: Nur Laden-Beiträge können automatisch erscheinen.
-- Anonyme Creator-Beiträge bleiben immer zur Prüfung offen.
do $$
declare i uuid;
begin
  if posts_auto_approve_creator() then raise exception 'Creator-Auto-Freigabe darf nicht an sein'; end if;
  i := creator_post_save(jsonb_build_object('device','geraet-post-0001','creator','Test','title','Testbeitrag Auto','link','https://www.instagram.com/p/abc/','kind','beitrag'));
  if (select status from market_posts where id = i) <> 'offen' then raise exception 'Creator-Beitrag wurde automatisch freigegeben'; end if;
  update platform_settings set val = 'false'::jsonb where key = 'auto_approve_posts';
  i := creator_post_save(jsonb_build_object('device','geraet-post-0002','creator','Test','title','Testbeitrag Manuell','link','https://www.instagram.com/p/def/','kind','beitrag'));
  if (select status from market_posts where id = i) <> 'offen' then raise exception 'Bei „aus“ nicht offen'; end if;
  update platform_settings set val = 'true'::jsonb where key = 'auto_approve_posts';
  raise notice 'ok stand38/40: Creator bleibt offen, Laden-Auto-Freigabe getrennt';
end $$;
