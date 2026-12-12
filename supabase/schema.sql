-- Ostravistan Outlaws: database setup
-- Paste this whole file into Supabase → SQL Editor → New query, then press Run.
-- Safe to run once on a fresh project.

-- ---------- Tables ----------
create table if not exists public.groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 40),
  code text not null unique,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.players (
  id uuid primary key references auth.users(id) on delete cascade,
  group_id uuid not null references public.groups(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 24),
  color text,
  avatar text,
  joined bigint
);

create table if not exists public.missions (
  id uuid primary key,
  group_id uuid not null references public.groups(id) on delete cascade,
  from_id uuid not null references public.players(id) on delete cascade,
  to_id uuid not null references public.players(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 80),
  descr text check (char_length(descr) <= 600),
  cat text,
  diff text,
  xp int not null default 0 check (xp between 0 and 10000),
  cash int not null default 0 check (cash between 0 and 1000000),
  deadline bigint,
  proof_req boolean not null default true,
  dist text,
  status text not null default 'available'
    check (status in ('available','accepted','submitted','completed','failed','declined')),
  created bigint,
  accepted_at bigint,
  submitted_at bigint,
  done_at bigint,
  proof jsonb,
  random boolean not null default false,
  lat double precision,
  lng double precision,
  place text check (char_length(place) <= 120),
  system text check (system in ('city','sport'))
);

create table if not exists public.comments (
  id uuid primary key,
  group_id uuid not null references public.groups(id) on delete cascade,
  mission_id uuid not null references public.missions(id) on delete cascade,
  by_id uuid not null references public.players(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 300),
  at bigint
);

create table if not exists public.reactions (
  id text primary key,                 -- "<mission id>_<player id>": one reaction per player per mission
  group_id uuid not null references public.groups(id) on delete cascade,
  mission_id uuid not null references public.missions(id) on delete cascade,
  by_id uuid not null references public.players(id) on delete cascade,
  emoji text not null check (char_length(emoji) <= 16),
  at bigint
);

create index if not exists missions_group_idx on public.missions(group_id);
create index if not exists comments_group_idx on public.comments(group_id);
create index if not exists reactions_group_idx on public.reactions(group_id);
create index if not exists players_group_idx on public.players(group_id);

-- ---------- Helper functions ----------
-- The crew the signed-in player belongs to.
create or replace function public.my_group() returns uuid
language sql stable security definer set search_path = public as $$
  select group_id from public.players where id = auth.uid()
$$;

-- Start a new crew and get its invite code.
create or replace function public.create_crew(crew_name text) returns json
language plpgsql security definer set search_path = public as $$
declare g public.groups; c text;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  loop
    c := upper(substr(translate(replace(gen_random_uuid()::text, '-', ''), '01', ''), 1, 6));
    exit when char_length(c) = 6 and not exists (select 1 from public.groups where code = c);
  end loop;
  insert into public.groups(name, code, created_by) values (left(trim(crew_name), 40), c, auth.uid()) returning * into g;
  return json_build_object('id', g.id, 'code', g.code, 'name', g.name);
end $$;

-- Look up a crew by invite code (only returns its id).
create or replace function public.crew_by_code(c text) returns uuid
language sql stable security definer set search_path = public as $$
  select id from public.groups where code = upper(trim(c))
$$;

revoke all on function public.create_crew(text) from public, anon;
revoke all on function public.crew_by_code(text) from public, anon;
grant execute on function public.my_group() to authenticated;
grant execute on function public.create_crew(text) to authenticated;
grant execute on function public.crew_by_code(text) to authenticated;

-- ---------- API access for signed-in players ----------
grant usage on schema public to authenticated;
grant select on public.groups to authenticated;
grant select, insert, update, delete on public.players, public.missions, public.comments, public.reactions to authenticated;

-- ---------- Row level security: you only ever see your own crew ----------
alter table public.groups    enable row level security;
alter table public.players   enable row level security;
alter table public.missions  enable row level security;
alter table public.comments  enable row level security;
alter table public.reactions enable row level security;

create policy "crew can see its crew" on public.groups for select to authenticated using (id = public.my_group());

create policy "crew sees players" on public.players for select to authenticated using (group_id = public.my_group() or id = auth.uid());
create policy "create own player" on public.players for insert to authenticated with check (id = auth.uid());
create policy "edit own player" on public.players for update to authenticated using (id = auth.uid()) with check (id = auth.uid() and group_id = public.my_group());

create policy "crew sees missions" on public.missions for select to authenticated using (group_id = public.my_group());
create policy "send missions" on public.missions for insert to authenticated
  with check (group_id = public.my_group() and from_id = auth.uid()
              and to_id in (select id from public.players where group_id = public.my_group()));
create policy "sender or target updates" on public.missions for update to authenticated
  using (group_id = public.my_group() and auth.uid() in (from_id, to_id))
  with check (group_id = public.my_group());
create policy "sender deletes" on public.missions for delete to authenticated using (from_id = auth.uid());

create policy "crew sees comments" on public.comments for select to authenticated using (group_id = public.my_group());
create policy "write own comments" on public.comments for insert to authenticated with check (group_id = public.my_group() and by_id = auth.uid());
create policy "delete own comments" on public.comments for delete to authenticated using (by_id = auth.uid());

create policy "crew sees reactions" on public.reactions for select to authenticated using (group_id = public.my_group());
create policy "add own reactions" on public.reactions for insert to authenticated with check (group_id = public.my_group() and by_id = auth.uid());
create policy "change own reactions" on public.reactions for update to authenticated using (by_id = auth.uid()) with check (by_id = auth.uid());
create policy "remove own reactions" on public.reactions for delete to authenticated using (by_id = auth.uid());

-- ---------- Realtime ----------
alter publication supabase_realtime add table public.players, public.missions, public.comments, public.reactions;

-- ---------- Photo and video storage ----------
insert into storage.buckets (id, name, public, file_size_limit)
values ('media', 'media', true, 52428800)
on conflict (id) do nothing;

create policy "players upload into their own folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "players delete their own files" on storage.objects for delete to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- Partners and City Bank ----------
-- Partners: each player can pick one partner from their crew.
alter table public.players add column if not exists partner uuid references public.players(id) on delete set null;

-- Codes the City Bank creates, and who cashed them in.
create table if not exists public.codes (
  code text primary key,
  group_id uuid not null references public.groups(id) on delete cascade,
  amount int not null check (amount between 1 and 1000000),
  for_player uuid references public.players(id) on delete cascade,
  max_uses int not null default 1 check (max_uses between 1 and 1000),
  uses int not null default 0,
  note text check (char_length(note) <= 80),
  created_at bigint
);
create table if not exists public.redemptions (
  id text primary key,
  group_id uuid not null references public.groups(id) on delete cascade,
  code text not null references public.codes(code) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  amount int not null,
  at bigint
);

-- Who runs the City Bank. Change the email here to hand the bank to someone else.
create or replace function public.is_bank() returns boolean
language sql stable as $$
  select lower(coalesce(auth.jwt() ->> 'email', '')) = 'loui.recht@gmail.com'
$$;

create or replace function public.create_code(p_amount int, p_for uuid default null, p_uses int default 1, p_note text default null)
returns text language plpgsql security definer set search_path = public as $$
declare c text; g uuid := public.my_group();
begin
  if not public.is_bank() then raise exception 'Only the City Bank can create codes'; end if;
  if g is null then raise exception 'Join a crew first'; end if;
  if p_for is not null and not exists (select 1 from public.players where id = p_for and group_id = g) then
    raise exception 'That player is not in your crew';
  end if;
  loop
    c := 'OO-' || upper(substr(translate(replace(gen_random_uuid()::text, '-', ''), '01', ''), 1, 6));
    exit when not exists (select 1 from public.codes where code = c);
  end loop;
  insert into public.codes (code, group_id, amount, for_player, max_uses, note, created_at)
  values (c, g, p_amount, p_for, greatest(1, coalesce(p_uses, 1)), left(p_note, 80), (extract(epoch from now()) * 1000)::bigint);
  return c;
end $$;

create or replace function public.redeem_code(p_code text) returns int
language plpgsql security definer set search_path = public as $$
declare r public.codes; uid uuid := auth.uid(); g uuid := public.my_group();
begin
  select * into r from public.codes where code = upper(trim(p_code)) for update;
  if not found or r.group_id is distinct from g then raise exception 'Unknown code'; end if;
  if r.for_player is not null and r.for_player <> uid then raise exception 'This code is for someone else'; end if;
  if exists (select 1 from public.redemptions where code = r.code and player_id = uid) then raise exception 'You already cashed this code'; end if;
  if r.uses >= r.max_uses then raise exception 'This code is used up'; end if;
  insert into public.redemptions (id, group_id, code, player_id, amount, at)
  values (r.code || '_' || uid, g, r.code, uid, r.amount, (extract(epoch from now()) * 1000)::bigint);
  update public.codes set uses = uses + 1 where code = r.code;
  return r.amount;
end $$;

revoke all on function public.create_code(int, uuid, int, text) from public, anon;
revoke all on function public.redeem_code(text) from public, anon;
grant execute on function public.is_bank() to authenticated;
grant execute on function public.create_code(int, uuid, int, text) to authenticated;
grant execute on function public.redeem_code(text) to authenticated;

grant select on public.codes, public.redemptions to authenticated;
alter table public.codes enable row level security;
alter table public.redemptions enable row level security;
drop policy if exists "bank sees its codes" on public.codes;
create policy "bank sees its codes" on public.codes for select to authenticated using (public.is_bank() and group_id = public.my_group());
drop policy if exists "crew sees redemptions" on public.redemptions;
create policy "crew sees redemptions" on public.redemptions for select to authenticated using (group_id = public.my_group());

-- Partners must be in the same crew.
drop policy if exists "edit own player" on public.players;
create policy "edit own player" on public.players for update to authenticated using (id = auth.uid())
  with check (id = auth.uid() and group_id = public.my_group()
              and (partner is null or partner in (select id from public.players where group_id = public.my_group())));

alter publication supabase_realtime add table public.codes, public.redemptions;
