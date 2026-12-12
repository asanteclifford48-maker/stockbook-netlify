-- =====================================================================
-- StockBook database for Supabase.  Run this ONCE in:
--   Supabase dashboard -> SQL Editor -> New query -> paste -> Run
-- =====================================================================

create table if not exists public.shops (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  created_at  timestamptz not null default now()
);

-- Who belongs to which shop, and what they may do.
--   owner    : everything (products, sales, costs, partners, settings)
--   seller   : record sales / goods in, add products, see all figures
--   investor : view only
create table if not exists public.members (
  shop_id      uuid not null references public.shops(id) on delete cascade,
  user_id      uuid not null references auth.users(id) on delete cascade,
  role         text not null check (role in ('owner','seller','investor')),
  display_name text,
  primary key (shop_id, user_id)
);

-- Every product, sale, expense, partner and setting is one row here.
create sequence if not exists public.records_seq;
create table if not exists public.records (
  shop_id    uuid   not null references public.shops(id) on delete cascade,
  kind       text   not null check (kind in ('settings','partner','product','move','expense')),
  id         text   not null,
  data       jsonb  not null,
  updated_at bigint not null,                                   -- client clock, used to pick the newest edit
  server_seq bigint not null default nextval('public.records_seq'), -- lets devices ask "what is new since I last synced"
  primary key (shop_id, kind, id)
);
create index if not exists records_shop_seq on public.records (shop_id, server_seq);

alter table public.shops   enable row level security;
alter table public.members enable row level security;
alter table public.records enable row level security;

-- What role does the signed-in person have in a shop?
create or replace function public.my_role(p_shop uuid)
returns text language sql stable security definer set search_path = public as $$
  select role from public.members where shop_id = p_shop and user_id = auth.uid()
$$;

-- Everybody in a shop can READ its data. Nobody can write directly:
-- writes only go through push_records() below, which checks the role.
drop policy if exists shops_read   on public.shops;
drop policy if exists members_read on public.members;
drop policy if exists records_read on public.records;
create policy shops_read   on public.shops   for select to authenticated using (public.my_role(id) is not null);
create policy members_read on public.members for select to authenticated using (public.my_role(shop_id) is not null);
create policy records_read on public.records for select to authenticated using (public.my_role(shop_id) is not null);

-- The only way to write. Keeps the NEWEST version of each record.
create or replace function public.push_records(p_shop uuid, p_rows jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare
  r text := public.my_role(p_shop);
  x jsonb;
  n int := 0;
  k text;
begin
  if auth.uid() is null or r is null then raise exception 'You are not a member of this shop'; end if;
  if r = 'investor' then raise exception 'Investors have view-only access'; end if;
  for x in select * from jsonb_array_elements(p_rows) loop
    k := x->>'kind';
    if k not in ('settings','partner','product','move','expense') then raise exception 'Unknown record type %', k; end if;
    -- sellers may only write products and sales / stock movements
    if r = 'seller' and k not in ('product','move') then raise exception 'Only the owner can change %', k; end if;
    insert into public.records as t (shop_id, kind, id, data, updated_at)
    values (p_shop, k, x->>'id', x->'data', coalesce((x->>'updated_at')::bigint, 0))
    on conflict (shop_id, kind, id) do update
      set data = excluded.data, updated_at = excluded.updated_at, server_seq = nextval('public.records_seq')
      where t.updated_at < excluded.updated_at;
    n := n + 1;
  end loop;
  return n;
end $$;

grant usage on schema public to authenticated;
grant select on public.shops, public.members, public.records to authenticated;
grant execute on function public.my_role(uuid), public.push_records(uuid, jsonb) to authenticated;
revoke all on function public.push_records(uuid, jsonb) from public, anon;

-- ---------------------------------------------------------------------
-- Helpers for YOU (run from the SQL Editor only; not callable by the app)
-- ---------------------------------------------------------------------
-- 1) Create your shop and make one existing user its owner:
--      select public.setup_shop('My Shop', 'owner@email.com', 'Your Name');
-- 2) Add a seller or investor (they must already exist under Authentication -> Users):
--      select public.add_member('owner@email.com', 'seller@email.com', 'seller', 'Sam Seller');
--      select public.add_member('owner@email.com', 'investor@email.com', 'investor', 'Ines Investor');
-- 3) Remove someone:
--      select public.remove_member('owner@email.com', 'seller@email.com');

create or replace function public.setup_shop(p_shop_name text, p_owner_email text, p_owner_name text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid; sid uuid;
begin
  select id into uid from auth.users where lower(email) = lower(p_owner_email);
  if uid is null then raise exception 'No user with email %. Create the user first under Authentication -> Users.', p_owner_email; end if;
  insert into public.shops(name) values (p_shop_name) returning id into sid;
  insert into public.members(shop_id, user_id, role, display_name) values (sid, uid, 'owner', coalesce(p_owner_name, p_owner_email));
  return sid;
end $$;

create or replace function public.add_member(p_owner_email text, p_email text, p_role text, p_name text default null)
returns void language plpgsql security definer set search_path = public as $$
declare sid uuid; uid uuid;
begin
  if p_role not in ('owner','seller','investor') then raise exception 'Role must be owner, seller or investor'; end if;
  select m.shop_id into sid from public.members m join auth.users u on u.id = m.user_id
    where lower(u.email) = lower(p_owner_email) and m.role = 'owner' limit 1;
  if sid is null then raise exception 'No shop found for owner %', p_owner_email; end if;
  select id into uid from auth.users where lower(email) = lower(p_email);
  if uid is null then raise exception 'No user with email %. Create the user first under Authentication -> Users.', p_email; end if;
  insert into public.members(shop_id, user_id, role, display_name) values (sid, uid, p_role, coalesce(p_name, p_email))
  on conflict (shop_id, user_id) do update set role = excluded.role, display_name = excluded.display_name;
end $$;

create or replace function public.remove_member(p_owner_email text, p_email text)
returns void language plpgsql security definer set search_path = public as $$
declare sid uuid;
begin
  select m.shop_id into sid from public.members m join auth.users u on u.id = m.user_id
    where lower(u.email) = lower(p_owner_email) and m.role = 'owner' limit 1;
  delete from public.members where shop_id = sid and user_id = (select id from auth.users where lower(email) = lower(p_email)) and role <> 'owner';
end $$;

revoke all on function public.setup_shop(text, text, text), public.add_member(text, text, text, text), public.remove_member(text, text) from public, anon, authenticated;
