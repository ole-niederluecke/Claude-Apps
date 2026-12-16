-- Trainingsgruppe App, Teil 14: Wer für einen Wettkampf zugesagt hat, sehen auch die anderen Gemeldeten
-- Voraussetzung: Teil 1–13 wurden ausgeführt. Einmal komplett im SQL-Editor ausführen; kann erneut ausgeführt werden.
-- Für Fahrgemeinschaften: Wer zu einem Wettkampf gemeldet ist, sieht die Zusagen der anderen für diesen Wettkampf.
-- Absagen und offene Anfragen anderer bleiben weiterhin nur für Trainer/Admins und die Person selbst sichtbar.

drop policy if exists "meldungen: lesen" on public.competition_entries;
create policy "meldungen: lesen" on public.competition_entries for select to authenticated
  using (public.is_staff()
         or (public.is_member() and (user_id = auth.uid() or (status = 'zugesagt' and public.is_invited(entry_id)))));
