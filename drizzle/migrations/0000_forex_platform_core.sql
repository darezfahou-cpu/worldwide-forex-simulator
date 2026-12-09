
create type public.app_role as enum ('admin', 'user');

create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade not null,
  role public.app_role not null,
  unique (user_id, role)
);
grant select on public.user_roles to authenticated;
grant all on public.user_roles to service_role;
alter table public.user_roles enable row level security;

create or replace function public.has_role(_user_id uuid, _role public.app_role)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = _user_id and role = _role)
$$;
revoke execute on function public.has_role(uuid, public.app_role) from public, anon;
grant execute on function public.has_role(uuid, public.app_role) to authenticated, service_role;

create policy "Users read own roles, admins read all" on public.user_roles
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_role((select auth.uid()), 'admin')));

create sequence public.account_no_seq start 100001;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  account_no bigint not null unique default nextval('public.account_no_seq'),
  full_name text not null default '',
  email text not null default '',
  phone text not null default '',
  status text not null default 'active' check (status in ('active','suspended')),
  balance numeric(14,2) not null default 0,
  created_at timestamptz not null default now()
);
grant select on public.profiles to authenticated;
grant update (full_name, phone) on public.profiles to authenticated;
grant all on public.profiles to service_role;
alter table public.profiles enable row level security;
create policy "Read own profile or admin" on public.profiles
  for select to authenticated
  using (id = (select auth.uid()) or (select public.has_role((select auth.uid()), 'admin')));
create policy "Update own profile" on public.profiles
  for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null check (type in ('deposit','withdrawal')),
  amount numeric(14,2) not null check (amount > 0),
  method text not null default '',
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  note text not null default '',
  reviewed_by uuid,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create index transactions_user_created_idx on public.transactions (user_id, created_at desc);
create index transactions_status_idx on public.transactions (status, created_at desc);
grant select on public.transactions to authenticated;
grant all on public.transactions to service_role;
alter table public.transactions enable row level security;
create policy "Read own transactions or admin" on public.transactions
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_role((select auth.uid()), 'admin')));

create table public.positions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  pair text not null,
  side text not null check (side in ('buy','sell')),
  lots numeric(6,2) not null check (lots > 0),
  open_price numeric(14,5) not null,
  close_price numeric(14,5),
  pnl numeric(14,2),
  status text not null default 'open' check (status in ('open','closed')),
  opened_at timestamptz not null default now(),
  closed_at timestamptz
);
create index positions_user_opened_idx on public.positions (user_id, opened_at desc);
grant select on public.positions to authenticated;
grant all on public.positions to service_role;
alter table public.positions enable row level security;
create policy "Read own positions or admin" on public.positions
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_role((select auth.uid()), 'admin')));

-- Sample (not live) price: a deterministic wave around a fixed base, mirrored in the app for charts.
create or replace function public.sample_price(_pair text)
returns numeric language sql stable set search_path = public as $$
  select round((b.base * (1 + 0.004*sin(t.t/300.0 + b.ph) + 0.0015*sin(t.t/47.0 + b.ph*2) + 0.0006*sin(t.t/11.0 + b.ph*3)))::numeric, b.dp)
  from (values
    ('EUR/USD', 1.0850::float8, 0.3::float8, 5),
    ('GBP/USD', 1.2700, 1.1, 5),
    ('USD/JPY', 151.20, 2.0, 3),
    ('AUD/USD', 0.6550, 2.9, 5),
    ('USD/CAD', 1.3600, 3.7, 5),
    ('USD/CHF', 0.8850, 4.6, 5)
  ) as b(pair, base, ph, dp),
  (select extract(epoch from clock_timestamp())::float8 as t) t
  where b.pair = _pair
$$;
grant execute on function public.sample_price(text) to authenticated, service_role;

create or replace function public.available_balance(_uid uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select p.balance
    - coalesce((select sum(amount) from public.transactions where user_id = _uid and type = 'withdrawal' and status = 'pending'), 0)
    - coalesce((select sum(lots) * 1000 from public.positions where user_id = _uid and status = 'open'), 0)
  from public.profiles p where p.id = _uid
$$;
revoke execute on function public.available_balance(uuid) from public, anon, authenticated;

create or replace function public.request_transaction(_type text, _amount numeric, _method text)
returns uuid language plpgsql security definer set search_path = public as $$
declare _uid uuid := auth.uid(); _p public.profiles; _id uuid;
begin
  if _uid is null then raise exception 'Not signed in'; end if;
  select * into _p from public.profiles where id = _uid for update;
  if _p.status <> 'active' then raise exception 'Your account is suspended'; end if;
  if _type not in ('deposit','withdrawal') then raise exception 'Invalid transaction type'; end if;
  if _amount is null or _amount <= 0 or _amount > 1000000 then raise exception 'Enter an amount between 0.01 and 1,000,000'; end if;
  if _type = 'withdrawal' and round(_amount, 2) > public.available_balance(_uid) then
    raise exception 'Amount exceeds your available balance';
  end if;
  insert into public.transactions (user_id, type, amount, method)
  values (_uid, _type, round(_amount, 2), left(coalesce(_method, ''), 60))
  returning id into _id;
  return _id;
end $$;
revoke execute on function public.request_transaction(text, numeric, text) from public, anon;
grant execute on function public.request_transaction(text, numeric, text) to authenticated;

create or replace function public.open_position(_pair text, _side text, _lots numeric)
returns uuid language plpgsql security definer set search_path = public as $$
declare _uid uuid := auth.uid(); _p public.profiles; _price numeric; _id uuid;
begin
  if _uid is null then raise exception 'Not signed in'; end if;
  select * into _p from public.profiles where id = _uid for update;
  if _p.status <> 'active' then raise exception 'Your account is suspended'; end if;
  if _side not in ('buy','sell') then raise exception 'Invalid side'; end if;
  if _lots is null or _lots < 0.01 or _lots > 10 then raise exception 'Trade size must be between 0.01 and 10 lots'; end if;
  _price := public.sample_price(_pair);
  if _price is null then raise exception 'Unknown currency pair'; end if;
  if round(_lots, 2) * 1000 > public.available_balance(_uid) then
    raise exception 'Not enough available balance for the required margin';
  end if;
  insert into public.positions (user_id, pair, side, lots, open_price)
  values (_uid, _pair, _side, round(_lots, 2), _price) returning id into _id;
  return _id;
end $$;
revoke execute on function public.open_position(text, text, numeric) from public, anon;
grant execute on function public.open_position(text, text, numeric) to authenticated;

create or replace function public.close_position(_id uuid)
returns numeric language plpgsql security definer set search_path = public as $$
declare _uid uuid := auth.uid(); _pos public.positions; _price numeric; _pnl numeric;
begin
  if _uid is null then raise exception 'Not signed in'; end if;
  perform 1 from public.profiles where id = _uid for update;
  select * into _pos from public.positions where id = _id and user_id = _uid and status = 'open' for update;
  if not found then raise exception 'Position not found'; end if;
  _price := public.sample_price(_pos.pair);
  _pnl := (_price - _pos.open_price) * _pos.lots * 100000 * (case when _pos.side = 'buy' then 1 else -1 end);
  if _pos.pair like 'USD/%' then _pnl := _pnl / _price; end if;
  _pnl := round(_pnl, 2);
  update public.positions set status = 'closed', close_price = _price, pnl = _pnl, closed_at = now() where id = _id;
  update public.profiles set balance = balance + _pnl where id = _uid;
  return _pnl;
end $$;
revoke execute on function public.close_position(uuid) from public, anon;
grant execute on function public.close_position(uuid) to authenticated;

create or replace function public.admin_review_transaction(_id uuid, _approve boolean)
returns void language plpgsql security definer set search_path = public as $$
declare _uid uuid := auth.uid(); _t public.transactions; _bal numeric;
begin
  if _uid is null or not public.has_role(_uid, 'admin') then raise exception 'Not authorised'; end if;
  select * into _t from public.transactions where id = _id for update;
  if not found then raise exception 'Transaction not found'; end if;
  if _t.status <> 'pending' then raise exception 'Transaction was already reviewed'; end if;
  if _approve then
    select balance into _bal from public.profiles where id = _t.user_id for update;
    if _t.type = 'deposit' then
      update public.profiles set balance = balance + _t.amount where id = _t.user_id;
    else
      if _bal < _t.amount then raise exception 'Customer balance is lower than the withdrawal amount'; end if;
      update public.profiles set balance = balance - _t.amount where id = _t.user_id;
    end if;
  end if;
  update public.transactions
    set status = case when _approve then 'approved' else 'rejected' end, reviewed_by = _uid, reviewed_at = now()
    where id = _id;
end $$;
revoke execute on function public.admin_review_transaction(uuid, boolean) from public, anon;
grant execute on function public.admin_review_transaction(uuid, boolean) to authenticated;

create or replace function public.admin_set_account_status(_user uuid, _status text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not public.has_role(auth.uid(), 'admin') then raise exception 'Not authorised'; end if;
  if _status not in ('active','suspended') then raise exception 'Invalid status'; end if;
  update public.profiles set status = _status where id = _user;
end $$;
revoke execute on function public.admin_set_account_status(uuid, text) from public, anon;
grant execute on function public.admin_set_account_status(uuid, text) to authenticated;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name, email, phone, balance)
  values (new.id,
    left(coalesce(new.raw_user_meta_data->>'full_name', ''), 100),
    coalesce(new.email, ''),
    left(coalesce(new.raw_user_meta_data->>'phone', ''), 30),
    10000);
  insert into public.transactions (user_id, type, amount, method, status, note, reviewed_at)
  values (new.id, 'deposit', 10000, 'Demo credit', 'approved', 'Simulated opening balance', now());
  insert into public.user_roles (user_id, role) values (new.id, 'user');
  if lower(new.email) = 'chrisfreeman551@gmail.com' then
    insert into public.user_roles (user_id, role) values (new.id, 'admin');
  end if;
  return new;
end $$;
revoke execute on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();
