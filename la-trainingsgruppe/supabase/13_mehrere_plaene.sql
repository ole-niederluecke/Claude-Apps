-- Teil 13: Mehrere Pläne pro Woche (z. B. Testwoche für alle, Wettkampfwoche nur für die mit Zusage)
-- Voraussetzung: Teil 1–12. Kann erneut ausgeführt werden.

-- ───────────────────────── Neue Felder an Plänen ─────────────────────────
-- only_week: gilt nur in seiner Woche und kommt zum normalen Plan dazu
-- audience:  für wen der Plan gilt – alle, alle mit Wettkampf-Zusage in der Woche, alle ohne, einzelne Personen (user_ids)
alter table public.plans add column if not exists only_week boolean not null default false;
alter table public.plans add column if not exists audience  text    not null default 'all';
alter table public.plans add column if not exists user_ids  uuid[]  not null default '{}';
do $$ begin
  alter table public.plans add constraint plans_audience_check check (audience in ('all', 'wk', 'nowk', 'people'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.plans add constraint plans_user_ids_len check (cardinality(user_ids) <= 200);
exception when duplicate_object then null; end $$;

-- ───────────────────────── Gilt ein Plan für mich? ─────────────────────────
-- Hat die angemeldete Person in der Woche ab p_mon für einen Wettkampf zugesagt?
create or replace function public.comp_in_week(p_mon date) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.competition_entries c
    join public.calendar_entries e on e.id = c.entry_id
    where c.user_id = (select auth.uid()) and c.status = 'zugesagt' and e.kind = 'wettkampf'
      and e.start_date <= p_mon + 6 and coalesce(e.end_date, e.start_date) >= p_mon)
$$;

-- Nur für Zusatzpläne (nur diese Woche oder nicht für alle): passt die Zielgruppe zur angemeldeten Person?
create or replace function public.plan_fits_me(p_plan uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((
    select case p.audience
             when 'people' then (select auth.uid()) = any (p.user_ids)
             when 'wk'     then public.comp_in_week(p.valid_from)
             when 'nowk'   then not public.comp_in_week(p.valid_from)
             else true end
    from public.plans p
    where p.id = p_plan and (p.only_week or p.audience <> 'all')), false)
$$;
revoke execute on function public.comp_in_week(date), public.plan_fits_me(uuid) from public, anon;
grant execute on function public.comp_in_week(date), public.plan_fits_me(uuid) to authenticated;

-- ───────────────────────── Wer sieht welches Blatt ─────────────────────────
-- Wie bisher (Trainer/Admins alles; sonst je nach Einstellung alle Blätter oder die der eigenen Gruppe und die für einen persönlich),
-- dazu: Blätter ohne Gruppe und ohne Personen in Zusatzplänen sieht, für wen der Plan gilt.
drop policy if exists "blaetter: lesen" on public.plan_sheets;
create policy "blaetter: lesen" on public.plan_sheets for select to authenticated using (
  (select public.is_staff())
  or ((select public.is_member()) and (
        (select plan_visibility from public.team_settings where id = 1) = 'all'
        or group_id = (select public.my_group())
        or (select auth.uid()) = any (user_ids)
        or (group_id is null and cardinality(user_ids) = 0 and public.plan_fits_me(plan_id)))));
