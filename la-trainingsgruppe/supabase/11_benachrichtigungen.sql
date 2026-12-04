-- Trainingsgruppe App, Teil 11: Push-Benachrichtigungen
-- Voraussetzung: Teil 1–10 wurden ausgeführt. Kann erneut ausgeführt werden.
--
-- So funktioniert es:
--   1. Jedes Gerät, auf dem jemand Benachrichtigungen einschaltet, landet in push_subscriptions.
--   2. Ereignisse (Wettkampf-Anfrage, neue Registrierung, Anmeldung offen, Erinnerung) schreiben
--      eine Nachricht in push_outbox. Niemand außer der Datenbank selbst kann dort schreiben oder lesen.
--   3. Die Edge Function „send-push“ (supabase/functions/send-push) holt die Nachrichten ab und
--      verschickt sie. Sie wird sofort nach jeder neuen Nachricht angestoßen und zusätzlich jede Minute
--      von pg_cron (für Erinnerungen, automatisches Öffnen der Anmeldung und neue Versuche).
--   Nötige Einträge im Supabase Vault (siehe EINRICHTUNG.md): push_function_url, push_cron_secret,
--   vapid_public_key, vapid_private_key, vapid_subject. Fehlen sie, sammelt die Datenbank die Nachrichten nur.

do $$ begin
  create extension if not exists pg_net with schema extensions;
  create extension if not exists pg_cron;
exception when others then
  raise notice 'pg_net/pg_cron nicht verfügbar – Benachrichtigungen werden gesammelt, aber nicht verschickt (%).', sqlerrm;
end $$;

-- ───────────────────────── Einstellungen je Person ─────────────────────────
-- open: Anmeldung ist offen · remind: Erinnerung am Vorabend · comp: Wettkampf-Anfragen/-Antworten · signup: neue Konten (Trainer)
-- (Spalte profiles.notify: siehe Teil 1)

-- ───────────────────────── Geräte ─────────────────────────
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

-- Nur echte Push-Dienste der Browser (verhindert, dass die Function beliebige Adressen aufruft)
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

-- Gerät anmelden. Meldet sich auf demselben Gerät jemand anderes an, gehört es danach dieser Person.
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
  on conflict (endpoint) do update set user_id = excluded.user_id, p256dh = excluded.p256dh, auth = excluded.auth,
    device = excluded.device, created_at = now();
end $$;

-- ───────────────────────── Ausgang ─────────────────────────
create table if not exists public.push_outbox (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  kind       text not null check (kind in ('open', 'remind', 'comp', 'comp_answer', 'signup', 'test')),
  title      text not null check (length(title) <= 120),
  body       text not null default '' check (length(body) <= 400),
  url        text not null default '' check (length(url) <= 200),
  dedupe     text unique,                       -- verhindert doppelte Nachrichten (z. B. eine Erinnerung je Training und Person)
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  tries      int not null default 0,
  sent_at    timestamptz,
  result     text not null default ''
);
create index if not exists push_outbox_open_idx on public.push_outbox (id) where sent_at is null;
alter table public.push_outbox enable row level security;   -- keine Regeln: für App-Nutzer weder lesbar noch schreibbar
revoke all on public.push_outbox from anon, authenticated;

-- Nachricht vormerken: nur wenn die Person freigeschaltet ist, diese Art nicht abgeschaltet hat und ein Gerät angemeldet ist
create or replace function public.push_enqueue(p_user uuid, p_kind text, p_title text, p_body text, p_url text, p_dedupe text) returns void
language plpgsql security definer set search_path = public as $$
declare pref text := case when p_kind = 'comp_answer' then 'comp' else p_kind end;
begin
  if p_user is null then return; end if;
  if not exists (select 1 from public.profiles where id = p_user and approved
                 and (p_kind = 'test' or coalesce((notify ->> pref)::boolean, true))) then return; end if;
  if not exists (select 1 from public.push_subscriptions where user_id = p_user) then return; end if;
  insert into public.push_outbox (user_id, kind, title, body, url, dedupe)
  values (p_user, p_kind, left(p_title, 120), left(coalesce(p_body, ''), 400), left(coalesce(p_url, ''), 200), p_dedupe)
  on conflict (dedupe) do nothing;
end $$;

-- Die Edge Function anstoßen (asynchron über pg_net). Ohne Einträge im Vault passiert nichts.
create or replace function public.push_kick() returns void
language plpgsql security definer set search_path = public as $$
declare u text; k text;
begin
  select decrypted_secret into u from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into k from vault.decrypted_secrets where name = 'push_cron_secret';
  if u is null or k is null then return; end if;
  perform net.http_post(url := u, body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', k), timeout_milliseconds := 20000);
exception when others then
  null;   -- Benachrichtigungen dürfen nie eine Zu-/Absage oder Meldung verhindern
end $$;

create or replace function public.push_outbox_kick() returns trigger
language plpgsql security definer set search_path = public as $$
begin perform public.push_kick(); return null; end $$;
drop trigger if exists push_outbox_kick on public.push_outbox;
create trigger push_outbox_kick after insert on public.push_outbox for each statement execute function public.push_outbox_kick();

-- Für die Edge Function (nur mit dem Service-Schlüssel): Nachrichten abholen und als erledigt markieren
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

-- Schlüssel für die Edge Function aus dem Vault (nur mit dem Service-Schlüssel abrufbar)
create or replace function public.push_secrets() returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(name, decrypted_secret), '{}'::jsonb) from vault.decrypted_secrets
  where name in ('push_cron_secret', 'vapid_public_key', 'vapid_private_key', 'vapid_subject')
$$;

-- ───────────────────────── Ereignisse ─────────────────────────
create or replace function public.de_date(d date) returns text language sql immutable set search_path = '' as $$
  select (array['Mo','Di','Mi','Do','Fr','Sa','So'])[extract(isodow from d)::int] || ', ' || extract(day from d)::int || '.' || extract(month from d)::int || '.'
$$;

-- Wettkampf-Anfrage an die Person; Antwort an den Trainer, der den Wettkampf angelegt hat (sonst an alle Trainer)
create or replace function public.push_comp_entry() returns trigger
language plpgsql security definer set search_path = public as $$
declare e public.calendar_entries; who text; st record;
begin
  select * into e from public.calendar_entries where id = new.entry_id;
  if e.id is null or coalesce(e.end_date, e.start_date) < current_date then return null; end if;
  if tg_op = 'INSERT' then
    select display_name into who from public.profiles where id = auth.uid();
    perform public.push_enqueue(new.user_id, 'comp', 'Wettkampfanfrage' || coalesce(' von ' || nullif(split_part(who, ' ', 1), ''), ''),
      coalesce(nullif(who, ''), 'Der Trainer') || ' möchte dich für „' || e.title || '“ am ' || public.de_date(e.start_date) || ' melden. Sag bitte zu oder ab.',
      '?tab=start', 'comp:' || new.entry_id || ':' || new.user_id);
  elsif new.status is distinct from old.status and new.status in ('zugesagt', 'abgesagt') and auth.uid() = new.user_id then
    select display_name into who from public.profiles where id = new.user_id;
    for st in select p.id from public.profiles p
              where p.approved and p.role in ('admin', 'trainer')
                and (p.id = e.created_by or not exists (select 1 from public.profiles c where c.id = e.created_by and c.approved and c.role in ('admin', 'trainer')))
    loop
      perform public.push_enqueue(st.id, 'comp_answer', 'Wettkampf: ' || case when new.status = 'zugesagt' then 'Zusage' else 'Absage' end,
        coalesce(who, '?') || ' hat für „' || e.title || '“ ' || case when new.status = 'zugesagt' then 'zugesagt.' else 'abgelehnt.' end,
        '?tab=termine&view=season', null);
    end loop;
  end if;
  return null;
end $$;
drop trigger if exists push_comp_entry on public.competition_entries;
create trigger push_comp_entry after insert or update of status on public.competition_entries
  for each row execute function public.push_comp_entry();

-- Neue Registrierung an alle Trainer und Admins
create or replace function public.push_signup() returns trigger
language plpgsql security definer set search_path = public as $$
declare st record;
begin
  if new.approved then return null; end if;
  for st in select id from public.profiles where approved and role in ('admin', 'trainer') loop
    -- Bremse gegen massenhaft angelegte Konten: höchstens eine solche Meldung pro Trainer alle 10 Minuten
    continue when exists (select 1 from public.push_outbox o where o.user_id = st.id and o.kind = 'signup'
                          and o.created_at > now() - interval '10 minutes');
    perform public.push_enqueue(st.id, 'signup', 'Neue Registrierung',
      coalesce(nullif(new.display_name, ''), 'Jemand') || ' wartet auf Freischaltung.', '?tab=settings&view=team', 'signup:' || new.id || ':' || st.id);
  end loop;
  return null;
end $$;
drop trigger if exists push_signup on public.profiles;
create trigger push_signup after insert on public.profiles for each row execute function public.push_signup();

-- „Anmeldung offen“ an alle, die mittrainieren (einmal je Woche, egal ob von Hand oder automatisch geöffnet)
create or replace function public.push_week_open(p_week date) returns void
language plpgsql security definer set search_path = public as $$
declare p record; n int;
begin
  if p_week < date_trunc('week', current_date)::date then return; end if;
  select count(*) into n from public.sessions s where s.session_date between p_week and p_week + 6 and not s.cancelled and not public.in_pause(s.session_date);
  if n = 0 then return; end if;
  for p in select id from public.profiles where approved and coalesce(trains, role = 'athlete') loop
    perform public.push_enqueue(p.id, 'open', 'Trainingsanmeldung offen',
      'Für die Woche ' || public.de_date(p_week) || '–' || public.de_date(p_week + 6) || ' kannst du jetzt zu- oder absagen (' || n || ' ' || case when n = 1 then 'Training' else 'Trainings' end || ').',
      '?tab=termine', 'open:' || p_week || ':' || p.id);
  end loop;
end $$;
create or replace function public.push_week_open_trg() returns trigger
language plpgsql security definer set search_path = public as $$
begin perform public.push_week_open(new.week_start); return null; end $$;
drop trigger if exists push_week_open on public.week_openings;
create trigger push_week_open after insert on public.week_openings for each row execute function public.push_week_open_trg();

-- Läuft jede Minute (pg_cron): automatische Öffnung, Erinnerung am Vorabend um 19 Uhr, neue Versuche
create or replace function public.push_tick() returns void
language plpgsql security definer set search_path = public as $$
declare
  local timestamp := now() at time zone 'Europe/Berlin';
  w date; s record; p record; tomorrow date := (local)::date + 1;
begin
  -- automatisch geöffnete Wochen (diese und nächste)
  foreach w in array array[date_trunc('week', local)::date, date_trunc('week', local)::date + 7] loop
    if not exists (select 1 from public.week_openings where week_start = w)
       and public.week_open_at(w) <= now() and public.week_open_at(w) > now() - interval '1 day' then
      perform public.push_week_open(w);
    end if;
  end loop;
  -- Erinnerung für morgen, ab 19 Uhr (bis 22 Uhr, falls der Server kurz nicht lief)
  if extract(hour from local) between 19 and 21 then
    for s in select * from public.sessions where session_date = tomorrow and not cancelled
               and not public.in_pause(session_date) and public.week_is_open(session_date) loop
      for p in select pr.id from public.profiles pr
               where pr.approved and coalesce(pr.trains, pr.role = 'athlete') and pr.created_at::date <= s.session_date
                 and not exists (select 1 from public.attendance a where a.session_id = s.id and a.user_id = pr.id and a.status is not null)
                 and not exists (select 1 from public.injuries i where i.user_id = pr.id and i.exclude_attendance
                                 and i.start_date <= s.session_date and (i.end_date is null or i.end_date >= s.session_date)) loop
        perform public.push_enqueue(p.id, 'remind', 'Morgen Training – kommst du?',
          public.de_date(s.session_date) || coalesce(' · ' || to_char(s.start_time, 'HH24:MI') || ' Uhr', '') || coalesce(' · ' || nullif(s.location, ''), '')
            || '. Du hast noch nicht zu- oder abgesagt.', '?tab=termine', 'remind:' || s.id || ':' || p.id);
      end loop;
    end loop;
  end if;
  -- Aufräumen und offene Nachrichten (z. B. nach einem Fehler) erneut anstoßen
  delete from public.push_outbox where created_at < now() - interval '30 days';
  -- Das Protokoll des Zeitplaners wächst sonst jede Minute um eine Zeile: einmal pro Stunde alles älter als 2 Tage löschen
  if extract(minute from local) = 17 then
    begin execute 'delete from cron.job_run_details where end_time < now() - interval ''2 days''';
    exception when others then null;
    end;
  end if;
  if exists (select 1 from public.push_outbox where sent_at is null and tries < 5 and created_at > now() - interval '1 day'
             and (claimed_at is null or claimed_at < now() - interval '2 minutes')) then
    perform public.push_kick();
  end if;
end $$;

-- Test-Nachricht an sich selbst (höchstens alle 30 Sekunden)
create or replace function public.push_test() returns text
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_member() then raise exception 'Keine Berechtigung'; end if;
  if not exists (select 1 from public.push_subscriptions where user_id = auth.uid()) then
    raise exception 'Auf keinem Gerät sind Benachrichtigungen eingeschaltet';
  end if;
  if exists (select 1 from public.push_outbox where user_id = auth.uid() and kind = 'test' and created_at > now() - interval '30 seconds') then
    raise exception 'Bitte einen Moment warten';
  end if;
  perform public.push_enqueue(auth.uid(), 'test', 'Test-Nachricht', 'So sehen Benachrichtigungen der Trainingsgruppen-App aus.', '?tab=settings&view=settings', null);
  return 'ok';
end $$;

-- ───────────────────────── Rechte ─────────────────────────
revoke execute on function public.push_register(text, text, text, text) from public, anon;
grant execute on function public.push_register(text, text, text, text) to authenticated;
revoke execute on function public.push_test() from public, anon;
grant execute on function public.push_test() to authenticated;
revoke execute on function public.push_enqueue(uuid, text, text, text, text, text) from public, anon, authenticated;
revoke execute on function public.push_kick() from public, anon, authenticated;
revoke execute on function public.push_week_open(date) from public, anon, authenticated;
revoke execute on function public.push_tick() from public, anon, authenticated;
revoke execute on function public.push_claim(int) from public, anon, authenticated;
revoke execute on function public.push_done(bigint, text, boolean) from public, anon, authenticated;
revoke execute on function public.push_outbox_kick() from public, anon, authenticated;
revoke execute on function public.push_comp_entry() from public, anon, authenticated;
revoke execute on function public.push_signup() from public, anon, authenticated;
revoke execute on function public.push_week_open_trg() from public, anon, authenticated;
revoke execute on function public.push_secrets() from public, anon, authenticated;
grant execute on function public.push_secrets() to service_role;
grant execute on function public.push_claim(int) to service_role;
grant execute on function public.push_done(bigint, text, boolean) to service_role;
grant select, delete, update on public.push_subscriptions to service_role;

-- jede Minute (legt den Auftrag einmalig an bzw. aktualisiert ihn)
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('push-tick', '* * * * *', 'select public.push_tick()');
  end if;
end $$;
