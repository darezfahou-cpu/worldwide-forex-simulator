alter publication supabase_realtime add table public.activity_feed;
alter table public.market_quotes add column quoted_at timestamptz not null default now();
alter table public.market_quotes add column percent_change numeric not null default 0;
create or replace function public.live_feed_active()
returns boolean language sql stable security definer set search_path = public as $$
select (select count(*) = 6 from public.market_quotes where updated_at > now() - interval '5 minutes' and quoted_at > now() - interval '5 minutes')
$$;
create or replace function public.check_live_close_freshness()
returns trigger language plpgsql set search_path = public as $$
begin
 if new.status = 'closed' and old.status = 'open' and old.price_source = 'live' then
  if not exists (select 1 from public.market_quotes where pair = old.pair and updated_at > now() - interval '5 minutes' and quoted_at > now() - interval '5 minutes') then
   raise exception 'Live quote is stale. Please wait for fresh prices before closing this position.';
  end if;
 end if;
 return new;
end $$;
create trigger check_live_close before update on public.positions for each row execute function public.check_live_close_freshness();