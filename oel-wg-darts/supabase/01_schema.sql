-- Bierathleten Darts Trainer: Datenbank (Supabase). Darf beliebig oft ausgeführt werden.
--
-- Zugang: Konten entstehen nur über die Edge Function „account“ (Einladungscode). Wer sich direkt bei
-- Supabase registriert, hat kein Profil und sieht nichts. Gesperrte Konten sehen ebenfalls nichts.
-- Daten: alle Spieler, Spiele, Turniere und Einstellungen liegen als JSON in public.items, jede Zeile mit fester ID.
-- So landet ein Spiel nie doppelt in der Datenbank, egal auf wie vielen Geräten es gespeichert wird.

create extension if not exists pgcrypto with schema extensions;

-- ───────── Konten ─────────
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  username    text not null unique check (username ~ '^[A-Za-z0-9ÄÖÜäöüß._-]{2,24}$'),
  player_id   text unique,
  is_admin    boolean not null default false,
  blocked     boolean not null default false,
  remind_on   boolean not null default true,
  remind_hour int not null default 18 check (remind_hour between 6 and 23),
  created_at  timestamptz not null default now()
);
alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;

create or replace function public.is_member() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and not blocked)
$$;
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and not blocked and is_admin)
$$;

drop policy if exists "profile: mitglieder lesen" on public.profiles;
create policy "profile: mitglieder lesen" on public.profiles for select to authenticated using (public.is_member());

-- eigene Einstellungen (Erinnerung) ändern
create or replace function public.set_my_prefs(p_remind_on boolean, p_remind_hour int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_member() then raise exception 'Keine Berechtigung'; end if;
  update public.profiles set remind_on = coalesce(p_remind_on, remind_on), remind_hour = coalesce(p_remind_hour, remind_hour) where id = auth.uid();
end $$;

-- eigenes Konto mit einem Spielerprofil verknüpfen (null löst die Verknüpfung)
create or replace function public.claim_player(p_player text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_member() then raise exception 'Keine Berechtigung'; end if;
  if p_player is not null and exists (select 1 from public.profiles where player_id = p_player and id <> auth.uid()) then
    raise exception 'Dieses Spielerprofil gehört schon zu einem anderen Konto';
  end if;
  update public.profiles set player_id = p_player where id = auth.uid();
end $$;

-- ───────── Einstellungen (nur Admin) ─────────
create table if not exists public.app_settings (
  id int primary key default 1 check (id = 1),
  invite_code text not null
);
alter table public.app_settings enable row level security;
revoke all on public.app_settings from anon, authenticated;

create or replace function public.admin_invite_code() returns text
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Nur für Admins'; end if;
  return (select invite_code from public.app_settings where id = 1);
end $$;
create or replace function public.admin_set_invite_code(p_code text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Nur für Admins'; end if;
  if length(trim(coalesce(p_code, ''))) < 6 then raise exception 'Der Code braucht mindestens 6 Zeichen'; end if;
  insert into public.app_settings (id, invite_code) values (1, trim(p_code)) on conflict (id) do update set invite_code = excluded.invite_code;
end $$;
create or replace function public.admin_set_user(p_user uuid, p_blocked boolean, p_admin boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Nur für Admins'; end if;
  if p_user = auth.uid() then raise exception 'Das eigene Konto lässt sich hier nicht ändern'; end if;
  update public.profiles set blocked = coalesce(p_blocked, blocked), is_admin = coalesce(p_admin, is_admin) where id = p_user;
end $$;

-- ───────── Daten ─────────
create table if not exists public.items (
  kind       text not null check (kind in ('player', 'game', 'tournament', 'wg', 'advent')),
  id         text not null check (length(id) between 1 and 64),
  data       jsonb not null check (pg_column_size(data) < 200000),
  updated_at bigint not null default 0,
  created_by uuid references public.profiles (id) on delete set null,
  srv_at     timestamptz not null default clock_timestamp(),
  primary key (kind, id)
);
create index if not exists items_srv_idx on public.items (srv_at);
alter table public.items enable row level security;
revoke all on public.items from anon, authenticated;
grant select on public.items to authenticated;
drop policy if exists "items: mitglieder lesen" on public.items;
create policy "items: mitglieder lesen" on public.items for select to authenticated using (public.is_member());

-- Schreiben nur über diese Funktion. Eine Zeile wird nur ersetzt, wenn die neue Fassung neuer ist.
-- Spiele darf nur ändern oder löschen, wer sie eingetragen hat, oder ein Admin. Den Adventskalender steuert nur ein Admin.
-- Rückgabe: Zeilen, die abgelehnt wurden (die App holt sich dafür den Stand vom Server).
create or replace function public.put_items(p_items jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare it jsonb; k text; i text; u bigint; cur public.items; rej jsonb := '[]'::jsonb; adm boolean := public.is_admin();
begin
  if not public.is_member() then raise exception 'Keine Berechtigung'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 500 then raise exception 'Ungültige Daten'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    k := it ->> 'kind'; i := it ->> 'id'; u := coalesce((it ->> 'updated_at')::bigint, 0);
    if k is null or i is null or it -> 'data' is null then continue; end if;
    if k = 'advent' and not adm then rej := rej || jsonb_build_object('kind', k, 'id', i); continue; end if;
    select * into cur from public.items where kind = k and id = i;
    if found then
      if u <= cur.updated_at then
        if u < cur.updated_at then rej := rej || jsonb_build_object('kind', k, 'id', i); end if;
        continue;
      end if;
      if k = 'game' and not adm and cur.created_by is distinct from auth.uid() then
        rej := rej || jsonb_build_object('kind', k, 'id', i); continue;
      end if;
      update public.items set data = it -> 'data', updated_at = u, srv_at = clock_timestamp() where kind = k and id = i;
    else
      insert into public.items (kind, id, data, updated_at, created_by) values (k, i, it -> 'data', u, auth.uid());
    end if;
  end loop;
  return rej;
end $$;

-- ───────── Rechte ─────────
revoke execute on function public.is_member() from public, anon;
revoke execute on function public.is_admin() from public, anon;
grant execute on function public.is_member() to authenticated;
grant execute on function public.is_admin() to authenticated;
revoke execute on function public.put_items(jsonb) from public, anon;
grant execute on function public.put_items(jsonb) to authenticated;
revoke execute on function public.claim_player(text) from public, anon;
grant execute on function public.claim_player(text) to authenticated;
revoke execute on function public.set_my_prefs(boolean, int) from public, anon;
grant execute on function public.set_my_prefs(boolean, int) to authenticated;
revoke execute on function public.admin_invite_code() from public, anon;
grant execute on function public.admin_invite_code() to authenticated;
revoke execute on function public.admin_set_invite_code(text) from public, anon;
grant execute on function public.admin_set_invite_code(text) to authenticated;
revoke execute on function public.admin_set_user(uuid, boolean, boolean) from public, anon;
grant execute on function public.admin_set_user(uuid, boolean, boolean) to authenticated;
grant select, insert, update, delete on public.profiles to service_role;
grant select on public.app_settings to service_role;

-- Live-Aktualisierung: andere Geräte erfahren sofort von neuen Spielen
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'items') then
    alter publication supabase_realtime add table public.items;
  end if;
exception when others then raise notice 'Realtime nicht verfügbar (%)', sqlerrm;
end $$;
