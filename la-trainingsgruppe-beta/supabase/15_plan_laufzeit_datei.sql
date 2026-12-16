-- Teil 15: Laufzeit von Plänen und hochgeladene Excel-Datei
-- Voraussetzung: Teil 1–14. Kann erneut ausgeführt werden.

-- ───────────────────────── Laufzeit ─────────────────────────
-- Ein Plan gilt von valid_from bis valid_to (jeweils Montag der Woche). Neue Pläne gelten standardmäßig nur in ihrer Woche.
-- Bisher galt ein „dauerhafter“ Plan, bis ein neuerer kam. Beim ersten Ausführen bekommt jeder vorhandene Plan das Ende,
-- das er bisher hatte, höchstens aber bis zur aktuellen Woche (für künftige Wochen wird nichts mehr angenommen).
alter table public.plans add column if not exists valid_to  date;
alter table public.plans add column if not exists file_path text;

update public.plans p set valid_to = case
    when p.only_week then p.valid_from
    else greatest(p.valid_from, least(
      coalesce((select min(n.valid_from) - 7 from public.plans n where not n.only_week and n.valid_from > p.valid_from), 'infinity'::date),
      date_trunc('week', now() at time zone 'Europe/Berlin')::date)) end
where p.valid_to is null;

alter table public.plans alter column valid_to set default null;
do $$ begin
  alter table public.plans add constraint plans_valid_to_check check (valid_to is null or (valid_to >= valid_from and valid_to <= valid_from + 52 * 7));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.plans add constraint plans_file_path_len check (file_path is null or length(file_path) <= 200);
exception when duplicate_object then null; end $$;

-- ───────────────────────── Wer sieht welches Blatt ─────────────────────────
-- Ein Blatt ohne Gruppe und ohne Personen gilt für alle, für die der Plan gilt, wenn im Plan kein Blatt zugeordnet ist
-- (z. B. Testwoche mit einem Blatt). Sind andere Blätter zugeordnet, bleibt ein nicht zugeordnetes Blatt Trainern vorbehalten.
create or replace function public.plan_fits_me(p_plan uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((
    select case p.audience
             when 'people' then (select auth.uid()) = any (p.user_ids)
             when 'wk'     then public.comp_in_week(p.valid_from)
             when 'nowk'   then not public.comp_in_week(p.valid_from)
             else true end
    from public.plans p where p.id = p_plan
      and not exists (select 1 from public.plan_sheets s where s.plan_id = p.id and (s.group_id is not null or cardinality(s.user_ids) > 0))), false)
$$;
revoke execute on function public.plan_fits_me(uuid) from public, anon;
grant execute on function public.plan_fits_me(uuid) to authenticated;

-- ───────────────────────── Hochgeladene Excel-Dateien (Supabase Storage) ─────────────────────────
-- Privater Speicher, max. 10 MB pro Datei. Trainer/Admins sehen alle Dateien; Athleten nur, wenn alle alle Pläne sehen dürfen.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('plaene', 'plaene', false, 10485760, array['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
on conflict (id) do nothing;

drop policy if exists "plandateien: lesen" on storage.objects;
create policy "plandateien: lesen" on storage.objects for select to authenticated
  using (bucket_id = 'plaene' and (public.is_staff()
         or (public.is_member() and (select plan_visibility from public.team_settings where id = 1) = 'all')));
drop policy if exists "plandateien: hochladen" on storage.objects;
create policy "plandateien: hochladen" on storage.objects for insert to authenticated
  with check (bucket_id = 'plaene' and public.is_staff());
drop policy if exists "plandateien: löschen" on storage.objects;
create policy "plandateien: löschen" on storage.objects for delete to authenticated
  using (bucket_id = 'plaene' and public.is_staff());
