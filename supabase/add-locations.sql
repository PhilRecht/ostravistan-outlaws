-- Ostravistan Outlaws: add real-world places to missions.
-- Only needed if you set up the database before the real map existed.
-- Supabase → SQL Editor → New query → paste → Run.
alter table public.missions add column if not exists lat double precision;
alter table public.missions add column if not exists lng double precision;
alter table public.missions add column if not exists place text check (char_length(place) <= 120);
