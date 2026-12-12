-- Ostravistan Outlaws: partners, City Bank codes and redemptions.
-- Supabase → SQL Editor → New query → paste → Run.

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
