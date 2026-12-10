
create table public.market_quotes (
  pair text primary key,
  price numeric(14,5) not null,
  updated_at timestamptz not null default now()
);
grant select on public.market_quotes to authenticated;
grant all on public.market_quotes to service_role;
alter table public.market_quotes enable row level security;
create policy "Signed-in users read quotes" on public.market_quotes for select to authenticated using (true);

create table public.market_candles (
  pair text not null,
  span integer not null,
  points jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (pair, span)
);
grant select on public.market_candles to authenticated;
grant all on public.market_candles to service_role;
alter table public.market_candles enable row level security;
create policy "Signed-in users read candles" on public.market_candles for select to authenticated using (true);

-- One row describing the state of the live feed. Server-only.
create table public.market_feed (
  id integer primary key check (id = 1),
  last_attempt_at timestamptz not null default 'epoch',
  last_success_at timestamptz,
  last_error text,
  refresh_seconds integer not null default 600,
  plan_checked_at timestamptz
);
grant all on public.market_feed to service_role;
alter table public.market_feed enable row level security;
insert into public.market_feed (id) values (1);

-- Lets exactly one caller refresh the feed per interval, so provider credits are not wasted.
create or replace function public.claim_market_refresh()
returns boolean language plpgsql security definer set search_path = public as $$
begin
  update public.market_feed set last_attempt_at = now()
   where id = 1 and last_attempt_at < now() - make_interval(secs => refresh_seconds);
  return found;
end $$;
revoke execute on function public.claim_market_refresh() from public, anon, authenticated;
grant execute on function public.claim_market_refresh() to service_role;

create or replace function public.live_feed_active()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select last_success_at > now() - interval '30 minutes' from public.market_feed where id = 1), false)
$$;
revoke execute on function public.live_feed_active() from public, anon;
grant execute on function public.live_feed_active() to authenticated, service_role;

alter table public.positions add column price_source text not null default 'sample' check (price_source in ('sample','live'));

create or replace function public.open_position(_pair text, _side text, _lots numeric)
returns uuid language plpgsql security definer set search_path = public as $$
declare _uid uuid := auth.uid(); _p public.profiles; _price numeric; _source text := 'sample'; _id uuid;
begin
  if _uid is null then raise exception 'Not signed in'; end if;
  select * into _p from public.profiles where id = _uid for update;
  if _p.status <> 'active' then raise exception 'Your account is suspended'; end if;
  if _side not in ('buy','sell') then raise exception 'Invalid side'; end if;
  if _lots is null or _lots < 0.01 or _lots > 10 then raise exception 'Trade size must be between 0.01 and 10 lots'; end if;
  if public.sample_price(_pair) is null then raise exception 'Unknown currency pair'; end if;
  if public.live_feed_active() then
    select price into _price from public.market_quotes where pair = _pair;
    if _price is not null then _source := 'live'; end if;
  end if;
  if _price is null then _price := public.sample_price(_pair); end if;
  if round(_lots, 2) * 1000 > public.available_balance(_uid) then
    raise exception 'Not enough available balance for the required margin';
  end if;
  insert into public.positions (user_id, pair, side, lots, open_price, price_source)
  values (_uid, _pair, _side, round(_lots, 2), _price, _source) returning id into _id;
  return _id;
end $$;

create or replace function public.close_position(_id uuid)
returns numeric language plpgsql security definer set search_path = public as $$
declare _uid uuid := auth.uid(); _pos public.positions; _price numeric; _pnl numeric;
begin
  if _uid is null then raise exception 'Not signed in'; end if;
  perform 1 from public.profiles where id = _uid for update;
  select * into _pos from public.positions where id = _id and user_id = _uid and status = 'open' for update;
  if not found then raise exception 'Position not found'; end if;
  -- A position always closes on the same kind of price it was opened on.
  if _pos.price_source = 'live' then
    select price into _price from public.market_quotes where pair = _pos.pair;
    if _price is null then raise exception 'No live price is available for this pair right now'; end if;
  else
    _price := public.sample_price(_pos.pair);
  end if;
  _pnl := (_price - _pos.open_price) * _pos.lots * 100000 * (case when _pos.side = 'buy' then 1 else -1 end);
  if _pos.pair like 'USD/%' then _pnl := _pnl / _price; end if;
  _pnl := round(_pnl, 2);
  update public.positions set status = 'closed', close_price = _price, pnl = _pnl, closed_at = now() where id = _id;
  update public.profiles set balance = balance + _pnl where id = _uid;
  return _pnl;
end $$;

-- Public activity feed: masked names only.
create table public.activity_feed (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('customer','trade','withdrawal','deposit')),
  who text not null,
  message text not null,
  created_at timestamptz not null default now()
);
create index activity_feed_created_idx on public.activity_feed (created_at desc);
grant select on public.activity_feed to anon, authenticated;
grant all on public.activity_feed to service_role;
alter table public.activity_feed enable row level security;
create policy "Anyone can read the public activity feed" on public.activity_feed for select to anon, authenticated using (true);

create or replace function public.masked_name(_uid uuid)
returns text language sql stable security definer set search_path = public as $$
  select coalesce((select upper(left(btrim(full_name), 1)) || '***' from public.profiles where id = _uid and btrim(full_name) <> ''), 'Customer')
$$;
revoke execute on function public.masked_name(uuid) from public, anon, authenticated;

create or replace function public.log_profile_activity()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.activity_feed (kind, who, message)
  values ('customer', case when btrim(new.full_name) <> '' then upper(left(btrim(new.full_name), 1)) || '***' else 'Customer' end,
          'joined and opened a demo account');
  return new;
end $$;
revoke execute on function public.log_profile_activity() from public, anon, authenticated;
create trigger profiles_activity after insert on public.profiles
  for each row execute function public.log_profile_activity();

create or replace function public.log_position_activity()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into public.activity_feed (kind, who, message)
    values ('trade', public.masked_name(new.user_id),
            'opened a demo ' || upper(new.side) || ' trade, ' || to_char(new.lots, 'FM990.00') || ' lots ' || new.pair);
  elsif new.status = 'closed' and old.status = 'open' then
    insert into public.activity_feed (kind, who, message)
    values ('trade', public.masked_name(new.user_id),
            'closed a demo ' || new.pair || ' trade (' || case when new.pnl >= 0 then '+' else '-' end || '$' || to_char(abs(new.pnl), 'FM999,999,990.00') || ' simulated)');
  end if;
  return new;
end $$;
revoke execute on function public.log_position_activity() from public, anon, authenticated;
create trigger positions_activity after insert or update on public.positions
  for each row execute function public.log_position_activity();

create or replace function public.log_transaction_activity()
returns trigger language plpgsql security definer set search_path = public as $$
declare _amt text := '$' || to_char(new.amount, 'FM999,999,990.00');
begin
  if tg_op = 'INSERT' then
    if new.status = 'pending' then
      insert into public.activity_feed (kind, who, message)
      values (new.type, public.masked_name(new.user_id), 'requested a demo ' || new.type || ' of ' || _amt);
    end if;
  elsif new.status = 'approved' and old.status = 'pending' then
    insert into public.activity_feed (kind, who, message)
    values (new.type, public.masked_name(new.user_id), 'had a demo ' || new.type || ' of ' || _amt || ' approved');
  end if;
  return new;
end $$;
revoke execute on function public.log_transaction_activity() from public, anon, authenticated;
create trigger transactions_activity after insert or update on public.transactions
  for each row execute function public.log_transaction_activity();
