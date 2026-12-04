-- Teil 12: Härtung und Tempo
-- Darf beliebig oft laufen. Muss nach allen anderen Teilen kommen, weil es deren Regeln nachschärft.

-- 1. Funktionen nur für die, die sie brauchen
-- Triggerfunktionen ruft nur die Datenbank selbst auf (beim Auslösen wird das Aufrufrecht nicht geprüft).
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p
           where p.pronamespace = 'public'::regnamespace and p.prorettype = 'trigger'::regtype loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
  end loop;
end $$;
-- Rollen-Helfer brauchen nur angemeldete Nutzer (die Zugriffsregeln rufen sie auf), Besucher ohne Anmeldung nicht
revoke execute on function public.is_admin(), public.is_member(), public.is_staff(), public.my_group(), public.my_role(),
  public.in_pause(date), public.is_invited(uuid) from public, anon;
grant  execute on function public.is_admin(), public.is_member(), public.is_staff(), public.my_group(), public.my_role(),
  public.in_pause(date), public.is_invited(uuid) to authenticated;
revoke execute on function public.de_date(date), public.push_endpoint_ok(text), public.jsonb_sum(jsonb, jsonb) from public, anon;

-- 2. Zugriffsregeln schneller: auth.uid() und die Rollen-Helfer nur einmal pro Abfrage auswerten statt für jede Zeile.
-- Schreibt die bestehenden Regeln um: is_member() → (select is_member()). Schon umgeschriebene bleiben, wie sie sind.
do $$
declare p record; q text; c text; stmt text;
  re constant text := '(?<!SELECT )\m(auth\.uid|is_staff|is_member|is_admin|my_group)\(\)';
begin
  perform set_config('search_path', 'public', true);
  for p in select * from pg_policies
           where schemaname = 'public' or (schemaname = 'storage' and tablename = 'objects' and policyname like 'uebungsvideos:%') loop
    q := regexp_replace(p.qual, re, '(select \1())', 'g');
    c := regexp_replace(p.with_check, re, '(select \1())', 'g');
    if q is distinct from p.qual or c is distinct from p.with_check then
      stmt := format('alter policy %I on %I.%I', p.policyname, p.schemaname, p.tablename)
        || coalesce(' using (' || q || ')', '') || coalesce(' with check (' || c || ')', '');
      begin execute stmt;
      exception when insufficient_privilege then raise notice 'Regel % auf %.% nicht geändert (keine Berechtigung)', p.policyname, p.schemaname, p.tablename;
      end;
    end if;
  end loop;
end $$;

-- 3. Indizes für Fremdschlüssel, die beim Löschen von Personen, Tests und Wettkämpfen durchsucht werden
create index if not exists attendance_user_idx          on public.attendance (user_id);
create index if not exists attendance_private_user_idx  on public.attendance_private (user_id);
create index if not exists test_results_test_idx        on public.test_results (test_id);
create index if not exists competition_results_entry_idx on public.competition_results (entry_id);
create index if not exists competition_entries_user_idx on public.competition_entries (user_id);
create index if not exists push_outbox_user_idx         on public.push_outbox (user_id, kind, created_at);
