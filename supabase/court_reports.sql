-- Court reports (screen D in the concept art).
-- Run once in the Supabase SQL editor for the Hoop Finder project.
-- Until this runs, the app still works; reports just aren't saved.

create table if not exists public.court_reports (
  id bigint generated always as identity primary key,
  court_key text not null,          -- 'user:<id>' or 'osm:<type>/<id>'
  court_name text,
  lat double precision,
  lng double precision,
  issue text not null check (issue in (
    'rim_broken', 'no_nets', 'bad_surface', 'construction', 'court_gone', 'all_good'
  )),
  crowd text check (crowd is null or crowd in ('Empty', 'A few', 'Full games', 'Waiting list')),
  note text check (note is null or char_length(note) <= 200),
  created_at timestamptz not null default now()
);

create index if not exists court_reports_court_key_idx
  on public.court_reports (court_key, created_at desc);

alter table public.court_reports enable row level security;

-- Anyone using the app can read reports and add new ones,
-- but nobody can edit or delete someone else's report.
create policy "read reports" on public.court_reports
  for select using (true);
create policy "add reports" on public.court_reports
  for insert with check (true);

-- Check-ins: the court page counts check-ins from the last 2 hours,
-- which needs a created_at column on court_checkins.
alter table public.court_checkins
  add column if not exists created_at timestamptz not null default now();
