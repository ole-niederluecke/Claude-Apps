-- Bierathleten Darts Trainer: Push-Benachrichtigungen (Erinnerung ans Adventstürchen, Nachrichten vom Admin).
-- Aufbau wie in der LA-App: Geräte in push_subscriptions, Nachrichten in push_outbox, verschickt von der
-- Edge Function „send-push“. Schlüssel liegen im Vault: push_function_url, push_cron_secret,
-- vapid_public_key, vapid_private_key, vapid_subject. Darf beliebig oft ausgeführt werden.
do $$ begin
  create extension if not exists pg_net with schema extensions;
  create extension if not exists pg_cron;
exception when others then raise notice 'pg_net/pg_cron nicht verfügbar (%)', sqlerrm;
end $$;

create table if not exists public.push_subscriptions (
  endpoint   text primary key check (length(endpoint) <= 1000),
  user_id    uuid not null references public.profiles (id) on delete cascade,
  p256dh     text not null check (length(p256dh) between 20 and 200),
  auth       text not null check (length(auth) between 8 and 100),
  device     text not null default '' check (length(device) <= 120),
  created_at timestamptz not null default now(),
  last_used  timestamptz
);
create index if not exists push_subscriptions_user_idx on public.push_subscriptions (user_id);
create or replace function public.push_endpoint_ok(p text) returns boolean
language sql immutable set search_path = '' as $$
  select p ~ '^https://(fcm\.googleapis\.com|android\.googleapis\.com|updates\.push\.services\.mozilla\.com|push\.services\.mozilla\.com|web\.push\.apple\.com|[a-z0-9-]+\.push\.apple\.com|[a-z0-9.-]+\.notify\.windows\.com)/'
$$;
alter table public.push_subscriptions enable row level security;
revoke all on public.push_subscriptions from anon, authenticated;
grant select, delete on public.push_subscriptions to authenticated;
drop policy if exists "geraete: eigene lesen" on public.push_subscriptions;
create policy "geraete: eigene lesen" on public.push_subscriptions for select to authenticated using (user_id = auth.uid());
drop policy if exists "geraete: eigene entfernen" on public.push_subscriptions;
create policy "geraete: eigene entfernen" on public.push_subscriptions for delete to authenticated using (user_id = auth.uid());

create or replace function public.push_register(p_endpoint text, p_p256dh text, p_auth text, p_device text default '') returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_member() then raise exception 'Keine Berechtigung'; end if;
  if not public.push_endpoint_ok(p_endpoint) then raise exception 'Unbekannter Push-Dienst'; end if;
  if (select count(*) from public.push_subscriptions where user_id = auth.uid() and endpoint <> p_endpoint) >= 10 then
    delete from public.push_subscriptions where endpoint = (select endpoint from public.push_subscriptions where user_id = auth.uid() order by coalesce(last_used, created_at) limit 1);
  end if;
  insert into public.push_subscriptions (endpoint, user_id, p256dh, auth, device)
  values (p_endpoint, auth.uid(), p_p256dh, p_auth, left(coalesce(p_device, ''), 120))
  on conflict (endpoint) do update set user_id = excluded.user_id, p256dh = excluded.p256dh, auth = excluded.auth, device = excluded.device, created_at = now();
end $$;

create table if not exists public.push_outbox (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  kind       text not null check (kind in ('remind', 'admin', 'test')),
  title      text not null check (length(title) <= 120),
  body       text not null default '' check (length(body) <= 400),
  url        text not null default '' check (length(url) <= 200),
  dedupe     text unique,
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  tries      int not null default 0,
  sent_at    timestamptz,
  result     text not null default ''
);
create index if not exists push_outbox_open_idx on public.push_outbox (id) where sent_at is null;
alter table public.push_outbox enable row level security;
revoke all on public.push_outbox from anon, authenticated;

create or replace function public.push_enqueue(p_user uuid, p_kind text, p_title text, p_body text, p_url text, p_dedupe text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_user is null then return; end if;
  if not exists (select 1 from public.profiles where id = p_user and not blocked) then return; end if;
  if not exists (select 1 from public.push_subscriptions where user_id = p_user) then return; end if;
  insert into public.push_outbox (user_id, kind, title, body, url, dedupe)
  values (p_user, p_kind, left(p_title, 120), left(coalesce(p_body, ''), 400), left(coalesce(p_url, ''), 200), p_dedupe)
  on conflict (dedupe) do nothing;
end $$;

create or replace function public.push_kick() returns void
language plpgsql security definer set search_path = public as $$
declare u text; k text;
begin
  select decrypted_secret into u from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into k from vault.decrypted_secrets where name = 'push_cron_secret';
  if u is null or k is null then return; end if;
  perform net.http_post(url := u, body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', k), timeout_milliseconds := 20000);
exception when others then null;
end $$;
create or replace function public.push_outbox_kick() returns trigger
language plpgsql security definer set search_path = public as $$
begin perform public.push_kick(); return null; end $$;
drop trigger if exists push_outbox_kick on public.push_outbox;
create trigger push_outbox_kick after insert on public.push_outbox for each statement execute function public.push_outbox_kick();

create or replace function public.push_claim(p_limit int default 100) returns setof public.push_outbox
language sql security definer set search_path = public as $$
  update public.push_outbox o set claimed_at = now(), tries = o.tries + 1
  where o.id in (select id from public.push_outbox
                 where sent_at is null and tries < 5 and created_at > now() - interval '1 day'
                   and (claimed_at is null or claimed_at < now() - interval '2 minutes')
                 order by id limit least(greatest(p_limit, 1), 500) for update skip locked)
  returning o.*
$$;
create or replace function public.push_done(p_id bigint, p_result text, p_sent boolean) returns void
language sql security definer set search_path = public as $$
  update public.push_outbox set result = left(coalesce(p_result, ''), 200), sent_at = case when p_sent then now() end, claimed_at = null where id = p_id
$$;
create or replace function public.push_secrets() returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(name, decrypted_secret), '{}'::jsonb) from vault.decrypted_secrets
  where name in ('push_cron_secret', 'vapid_public_key', 'vapid_private_key', 'vapid_subject')
$$;

-- Welche Tür ist heute dran? (1–24 im Dezember, deutsche Zeit, sonst null)
create or replace function public.advent_today() returns int
language sql stable set search_path = '' as $$
  select case when extract(month from (now() at time zone 'Europe/Berlin')) = 12
              and extract(day from (now() at time zone 'Europe/Berlin')) <= 24
         then extract(day from (now() at time zone 'Europe/Berlin'))::int end
$$;

-- Jede Minute: Erinnerung zur eingestellten Stunde, wenn das heutige Türchen noch nicht gespielt wurde
create or replace function public.push_tick() returns void
language plpgsql security definer set search_path = public as $$
declare local timestamp := now() at time zone 'Europe/Berlin'; d int := public.advent_today(); p record;
begin
  if d is not null then
    for p in select pr.id, pr.player_id from public.profiles pr
             where not pr.blocked and pr.remind_on and pr.remind_hour = extract(hour from local)::int
               and not exists (select 1 from public.items g where g.kind = 'game'
                               and g.data -> 'advent' ->> 'day' = d::text
                               and g.data -> 'advent' ->> 'pid' = pr.player_id
                               and coalesce(g.data ->> 'deleted', 'false') <> 'true') loop
      perform public.push_enqueue(p.id, 'remind', 'Türchen ' || d || ' wartet 🎯',
        'Die heutige Darts-Challenge ist offen. Du hast drei Versuche.', '?view=advent', 'remind:' || d || ':' || extract(year from local) || ':' || p.id);
    end loop;
  end if;
  delete from public.push_outbox where created_at < now() - interval '30 days';
  if extract(minute from local) = 17 then
    begin execute 'delete from cron.job_run_details where end_time < now() - interval ''2 days''';
    exception when others then null; end;
  end if;
  if exists (select 1 from public.push_outbox where sent_at is null and tries < 5 and created_at > now() - interval '1 day'
             and (claimed_at is null or claimed_at < now() - interval '2 minutes')) then
    perform public.push_kick();
  end if;
end $$;

create or replace function public.push_test() returns text
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_member() then raise exception 'Keine Berechtigung'; end if;
  if not exists (select 1 from public.push_subscriptions where user_id = auth.uid()) then raise exception 'Auf keinem Gerät sind Benachrichtigungen eingeschaltet'; end if;
  if exists (select 1 from public.push_outbox where user_id = auth.uid() and kind = 'test' and created_at > now() - interval '30 seconds') then raise exception 'Bitte einen Moment warten'; end if;
  perform public.push_enqueue(auth.uid(), 'test', 'Test-Nachricht 🎯', 'So sehen Benachrichtigungen vom Bierathleten Darts Trainer aus.', '?view=settings', null);
  return 'ok';
end $$;

-- Admin: Nachricht an alle (höchstens eine pro Minute)
create or replace function public.admin_notify(p_title text, p_body text) returns int
language plpgsql security definer set search_path = public as $$
declare n int := 0; p record; t text := to_char(now(), 'YYYYMMDDHH24MI');
begin
  if not public.is_admin() then raise exception 'Nur für Admins'; end if;
  if length(trim(coalesce(p_title, ''))) = 0 then raise exception 'Titel fehlt'; end if;
  for p in select pr.id from public.profiles pr where not pr.blocked and exists (select 1 from public.push_subscriptions s where s.user_id = pr.id) loop
    perform public.push_enqueue(p.id, 'admin', trim(p_title), p_body, '?view=advent', 'admin:' || t || ':' || p.id); n := n + 1;
  end loop;
  return n;
end $$;

revoke execute on function public.push_register(text, text, text, text) from public, anon;
grant execute on function public.push_register(text, text, text, text) to authenticated;
revoke execute on function public.push_test() from public, anon;
grant execute on function public.push_test() to authenticated;
revoke execute on function public.admin_notify(text, text) from public, anon;
grant execute on function public.admin_notify(text, text) to authenticated;
revoke execute on function public.push_enqueue(uuid, text, text, text, text, text) from public, anon, authenticated;
revoke execute on function public.push_kick() from public, anon, authenticated;
revoke execute on function public.push_tick() from public, anon, authenticated;
revoke execute on function public.push_claim(int) from public, anon, authenticated;
revoke execute on function public.push_done(bigint, text, boolean) from public, anon, authenticated;
revoke execute on function public.push_outbox_kick() from public, anon, authenticated;
revoke execute on function public.push_secrets() from public, anon, authenticated;
grant execute on function public.push_secrets() to service_role;
grant execute on function public.push_claim(int) to service_role;
grant execute on function public.push_done(bigint, text, boolean) to service_role;
grant select, delete, update on public.push_subscriptions to service_role;

do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('push-tick', '* * * * *', 'select public.push_tick()');
  end if;
end $$;
