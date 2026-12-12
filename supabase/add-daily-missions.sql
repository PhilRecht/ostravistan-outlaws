-- Ostravistan Outlaws: daily City Hall and sport missions.
-- Only needed for databases created before daily missions existed.
alter table public.missions add column if not exists system text check (system in ('city','sport'));
