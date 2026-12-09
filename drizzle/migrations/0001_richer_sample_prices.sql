
create or replace function public.sample_price(_pair text)
returns numeric language sql stable set search_path = public as $$
  select round((b.base * (1
      + 0.0060*sin(t.t/5400.0 + b.ph)
      + 0.0040*sin(t.t/1300.0 + b.ph*2)
      + 0.0020*sin(t.t/300.0 + b.ph*3)
      + 0.0012*sin(t.t/83.0 + b.ph*4)
      + 0.0006*sin(t.t/29.0 + b.ph*5)
      + 0.0003*sin(t.t/7.0 + b.ph*6)))::numeric, b.dp)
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
