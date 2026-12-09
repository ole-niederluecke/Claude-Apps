-- Bierathleten Darts Trainer: Härtung und schnellere Abfragen. Darf beliebig oft ausgeführt werden.
-- • Regeln (RLS) rufen is_member() nur noch einmal pro Abfrage auf statt einmal pro Zeile.
-- • put_items: IDs nur aus Buchstaben, Zahlen, - und _; Zeitstempel höchstens einen Tag in der Zukunft
--   (sonst könnte jemand eine Zeile für immer sperren); ein Spielerprofil, das zu einem Konto gehört,
--   ändert nur dieses Konto oder ein Admin.
-- • Erinnerung: erkennt auch Türchen, die mehrere zusammen gespielt haben, und schaut aufs Jahr.
-- • Anmeldeschutz: zu viele falsche Einladungscodes von einer Adresse werden für 15 Minuten gebremst.

drop policy if exists "profile: mitglieder lesen" on public.profiles;
create policy "profile: mitglieder lesen" on public.profiles for select to authenticated using ((select public.is_member()));
drop policy if exists "items: mitglieder lesen" on public.items;
create policy "items: mitglieder lesen" on public.items for select to authenticated using ((select public.is_member()));
drop policy if exists "geraete: eigene lesen" on public.push_subscriptions;
create policy "geraete: eigene lesen" on public.push_subscriptions for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "geraete: eigene entfernen" on public.push_subscriptions;
create policy "geraete: eigene entfernen" on public.push_subscriptions for delete to authenticated using (user_id = (select auth.uid()));

create index if not exists items_advent_idx on public.items ((data -> 'advent' ->> 'day')) where kind = 'game' and data ? 'advent';
create index if not exists items_created_by_idx on public.items (created_by);

create or replace function public.put_items(p_items jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare it jsonb; k text; i text; u bigint; cur public.items; rej jsonb := '[]'::jsonb;
        adm boolean := public.is_admin(); me uuid := auth.uid();
        lim bigint := (extract(epoch from now()) * 1000)::bigint + 86400000;
begin
  if not public.is_member() then raise exception 'Keine Berechtigung'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 500 then raise exception 'Ungültige Daten'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    k := it ->> 'kind'; i := it ->> 'id';
    if k is null or i is null or jsonb_typeof(it -> 'data') is distinct from 'object' then continue; end if;
    begin u := coalesce((it ->> 'updated_at')::bigint, 0); exception when others then u := -1; end;
    if i !~ '^[A-Za-z0-9_-]{1,64}$' or u < 0 or u > lim
       or k not in ('player', 'game', 'tournament', 'wg', 'advent')
       or (k = 'advent' and not adm) then
      rej := rej || jsonb_build_object('kind', k, 'id', i); continue;
    end if;
    select * into cur from public.items where kind = k and id = i;
    if found then
      if u <= cur.updated_at then
        if u < cur.updated_at then rej := rej || jsonb_build_object('kind', k, 'id', i); end if;
        continue;
      end if;
      if not adm and (
           (k = 'game' and cur.created_by is distinct from me)
        or (k = 'player' and exists (select 1 from public.profiles where player_id = i and id <> me))) then
        rej := rej || jsonb_build_object('kind', k, 'id', i); continue;
      end if;
      update public.items set data = it -> 'data', updated_at = u, srv_at = clock_timestamp() where kind = k and id = i;
    else
      insert into public.items (kind, id, data, updated_at, created_by) values (k, i, it -> 'data', u, me);
    end if;
  end loop;
  return rej;
end $$;
revoke execute on function public.put_items(jsonb) from public, anon;
grant execute on function public.put_items(jsonb) to authenticated;

-- Anmeldeschutz für die Edge Function „account“ (nur der Dienst-Schlüssel kommt an die Tabelle)
create table if not exists public.register_attempts (
  ip text not null,
  at timestamptz not null default now()
);
create index if not exists register_attempts_at_idx on public.register_attempts (at);
alter table public.register_attempts enable row level security;
revoke all on public.register_attempts from anon, authenticated;
grant select, insert, delete on public.register_attempts to service_role;

create or replace function public.push_tick() returns void
language plpgsql security definer set search_path = public as $$
declare local timestamp := now() at time zone 'Europe/Berlin'; d int := public.advent_today(); p record;
begin
  if d is not null then
    for p in select pr.id, pr.player_id from public.profiles pr
             where not pr.blocked and pr.remind_on and pr.remind_hour = extract(hour from local)::int
               and not exists (select 1 from public.items g where g.kind = 'game' and g.data ? 'advent'
                               and g.data -> 'advent' ->> 'day' = d::text
                               and g.data -> 'advent' ->> 'year' = extract(year from local)::int::text
                               and (g.data -> 'advent' ->> 'pid' = pr.player_id or coalesce(g.data -> 'advent' -> 'pids', '[]'::jsonb) ? pr.player_id)
                               and coalesce(g.data ->> 'deleted', 'false') <> 'true') loop
      perform public.push_enqueue(p.id, 'remind', 'Türchen ' || d || ' wartet 🎯',
        'Die heutige Darts-Challenge ist offen. Du hast drei Versuche.', '?view=advent', 'remind:' || d || ':' || extract(year from local) || ':' || p.id);
    end loop;
  end if;
  delete from public.push_outbox where created_at < now() - interval '30 days';
  delete from public.register_attempts where at < now() - interval '1 day';
  if extract(minute from local) = 17 then
    begin execute 'delete from cron.job_run_details where end_time < now() - interval ''2 days''';
    exception when others then null; end;
  end if;
  if exists (select 1 from public.push_outbox where sent_at is null and tries < 5 and created_at > now() - interval '1 day'
             and (claimed_at is null or claimed_at < now() - interval '2 minutes')) then
    perform public.push_kick();
  end if;
end $$;
revoke execute on function public.push_tick() from public, anon, authenticated;

create index if not exists push_outbox_user_idx on public.push_outbox (user_id);
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'register_attempts' and column_name = 'id') then
    alter table public.register_attempts add column id bigint generated always as identity primary key;
  end if;
end $$;
