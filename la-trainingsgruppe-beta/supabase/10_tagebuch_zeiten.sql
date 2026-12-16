-- Trainingsgruppe App, Teil 10: Laufzeiten (Tempoläufe) und Trainingstagebuch
-- Voraussetzung: Teil 1–9 wurden ausgeführt. Kann erneut ausgeführt werden.

-- ───────────────────────── Laufzeiten ─────────────────────────
-- Athleten tragen nach Tempoläufen ihre Zeiten ein: je Training ein Eintrag mit allen Läufen.
-- Sichtbar für die Person selbst und für Trainer/Admins – nicht für andere Athleten.
create table if not exists public.run_logs (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  log_date   date not null,
  title      text not null default '' check (length(title) <= 120),      -- z. B. „Tempoläufe“ (aus dem Plan)
  runs       jsonb not null default '[]'                                  -- [{"d": 120, "t": 14.2}, …] Strecke in m, Zeit in s
             check (jsonb_typeof(runs) = 'array' and jsonb_array_length(runs) between 1 and 40 and length(runs::text) <= 4000),
  note       text not null default '' check (length(note) <= 300),       -- z. B. „Spikes, Gegenwind“; sieht auch der Trainer
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists run_logs_user_idx on public.run_logs (user_id, log_date);
create index if not exists run_logs_date_idx on public.run_logs (log_date);

drop trigger if exists run_logs_touch on public.run_logs;
create trigger run_logs_touch before update on public.run_logs for each row execute function public.touch_updated_at();

alter table public.run_logs enable row level security;
revoke all on public.run_logs from anon;
grant select, insert, update, delete on public.run_logs to authenticated;

drop policy if exists "laufzeiten: lesen" on public.run_logs;
create policy "laufzeiten: lesen" on public.run_logs for select to authenticated
  using (public.is_staff() or (public.is_member() and user_id = auth.uid()));
drop policy if exists "laufzeiten: eintragen" on public.run_logs;
create policy "laufzeiten: eintragen" on public.run_logs for insert to authenticated
  with check (public.is_staff() or (public.is_member() and user_id = auth.uid()));
drop policy if exists "laufzeiten: ändern" on public.run_logs;
create policy "laufzeiten: ändern" on public.run_logs for update to authenticated
  using (public.is_staff() or (public.is_member() and user_id = auth.uid()))
  with check (public.is_staff() or (public.is_member() and user_id = auth.uid()));
drop policy if exists "laufzeiten: löschen" on public.run_logs;
create policy "laufzeiten: löschen" on public.run_logs for delete to authenticated
  using (public.is_staff() or (public.is_member() and user_id = auth.uid()));

-- ───────────────────────── Trainingstagebuch ─────────────────────────
-- Privat: Gefühl, Notiz und Gewichte sieht in der App ausschließlich die Person selbst –
-- auch Trainer und Admins nicht. Deshalb ist das Tagebuch auch nicht im Backup enthalten.
-- An-/ausschalten: profiles.diary (Teil 1), stellt jede Person selbst in den Einstellungen ein.
create table if not exists public.diary_entries (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  entry_date date not null,
  feeling    smallint check (feeling between 1 and 5),                    -- 1 = sehr schlecht … 5 = sehr gut
  note       text not null default '' check (length(note) <= 2000),
  weights    jsonb not null default '[]'                                  -- [{"name": "Kniebeuge", "kg": 80, "reps": "3x5"}, …]
             check (jsonb_typeof(weights) = 'array' and jsonb_array_length(weights) <= 40 and length(weights::text) <= 6000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, entry_date)
);

drop trigger if exists diary_entries_touch on public.diary_entries;
create trigger diary_entries_touch before update on public.diary_entries for each row execute function public.touch_updated_at();

alter table public.diary_entries enable row level security;
revoke all on public.diary_entries from anon;
grant select, insert, update, delete on public.diary_entries to authenticated;

drop policy if exists "tagebuch: nur selbst" on public.diary_entries;
create policy "tagebuch: nur selbst" on public.diary_entries for all to authenticated
  using (public.is_member() and user_id = auth.uid())
  with check (public.is_member() and user_id = auth.uid());
