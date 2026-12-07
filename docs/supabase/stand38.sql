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
  if new.status = 'offen' and posts_auto_approve() then
    new.status := 'freigegeben'; new.checked_at := now();
  end if;
  return new;
end $$;
drop trigger if exists market_posts_auto_ok_t on market_posts;
create trigger market_posts_auto_ok_t before insert on market_posts for each row execute function market_posts_auto_ok();

-- Was jetzt noch wartet, einmalig freigeben (nur wenn die Einstellung an ist)
update market_posts set status = 'freigegeben', checked_at = now(), updated_at = now()
 where status = 'offen' and posts_auto_approve();

revoke all on function posts_auto_approve() from public;
revoke all on function posts_auto_approve_set(boolean) from public, anon;
revoke all on function market_posts_auto_ok() from public, anon, authenticated;
grant execute on function posts_auto_approve() to anon, authenticated;
grant execute on function posts_auto_approve_set(boolean) to authenticated;
