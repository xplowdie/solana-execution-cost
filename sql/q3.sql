-- Q3 (E1 + E2): trader cost per SOL/USDC fill, all venues in one scan, summed per venue x flow x size x side.
-- cost (bps) = s * (p - m) / m; s = +1 user buys SOL, -1 user sells; p = USDC per SOL; USDC = 1 USD. Positive = trader pays.
-- E2 m = (median ask + median bid) / 2 over the per-venue, per-slot medians of OTHER projects (fills >= 50 USD), slots -2..+2.
-- E1 m = prices.minute SOL at the fill's minute. Fills with |cost| > 200 bps are left out of that estimator (counted).
-- Sums are additive, so cells (flows, sizes) can be merged afterwards; SE from sum v^2 terms.
with f as (
  select project, version, block_slot, date_trunc('minute', block_time) as minute,
    block_time >= timestamp '{START}' and block_time < timestamp '{END}' as in_day,
    tx_id, outer_instruction_index as oi, coalesce(inner_instruction_index, -1) as ii,
    case when project = 'jupiterz' then 'jupiterz'
         when trade_source = 'JUP6LkbZbjS1jKKwapdHNy74zcZ3tLUZoi5QNyVTaV4' then 'jupiter'
         when trade_source = 'DF1ow4tspfHX9JwWJsAb9epbkA8hmpSEAtxXy1V27QBH' then 'dflow'
         when trade_source = 'direct' then 'direct' else 'other' end as flow,
    case when token_bought_mint_address = 'So11111111111111111111111111111111111111112' then 1 else -1 end as s,
    case when token_bought_mint_address = 'So11111111111111111111111111111111111111112' then token_bought_amount else token_sold_amount end as sol_amt,
    case when token_bought_mint_address = 'So11111111111111111111111111111111111111112' then token_sold_amount else token_bought_amount end as usdc_amt
  from dex_solana.trades
  where block_month = date '{MONTH}'
    and block_time >= timestamp '{START}' - interval '1' minute and block_time < timestamp '{END}' + interval '1' minute
    and token_bought_mint_address in ('So11111111111111111111111111111111111111112', 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v')
    and token_sold_mint_address   in ('So11111111111111111111111111111111111111112', 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v')
    and token_bought_mint_address <> token_sold_mint_address
    and token_bought_amount > 0 and token_sold_amount > 0
),
vp as (  -- one vote per venue per slot
  select block_slot, project,
    approx_percentile(case when s = 1  then usdc_amt / sol_amt end, 0.5) as ask,
    approx_percentile(case when s = -1 then usdc_amt / sol_amt end, 0.5) as bid
  from f where usdc_amt >= 50
  group by 1, 2
),
e2 as (
  select f.project, f.version, f.flow, f.s, f.sol_amt, f.usdc_amt, f.minute, f.tx_id, f.oi, f.ii,
    (approx_percentile(v.ask, 0.5) + approx_percentile(v.bid, 0.5)) / 2 as m2
  from f
  cross join unnest(sequence(-2, 2)) as u(o)
  left join vp v on v.block_slot = f.block_slot + u.o and v.project <> f.project
  where f.in_day
  group by 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
),
p as (
  select cast(date_trunc('minute', "timestamp") as timestamp) as minute, avg(price) as m1
  from prices.minute
  where blockchain = 'solana' and contract_address = from_base58('So11111111111111111111111111111111111111112')
    and "timestamp" >= timestamp '{START} UTC' - interval '1' minute and "timestamp" < timestamp '{END} UTC' + interval '1' minute
  group by 1
),
c as (
  select e2.project, e2.version, e2.flow, e2.s, e2.usdc_amt as v,
    case when e2.usdc_amt < 100 then '1_lt100' when e2.usdc_amt < 1000 then '2_100_1k'
         when e2.usdc_amt < 10000 then '3_1k_10k' else '4_ge10k' end as size,
    1e4 * e2.s * (e2.usdc_amt / e2.sol_amt - e2.m2) / e2.m2 as c2,
    1e4 * e2.s * (e2.usdc_amt / e2.sol_amt - p.m1)  / p.m1  as c1
  from e2 left join p on p.minute = e2.minute
)
select project, version, flow, size, s,
  count(*) as n, sum(v) as vol,
  count(c2) as n2_ref, count_if(abs(c2) <= 200) as n2, sum(v) filter (where abs(c2) <= 200) as w2,
  sum(v * c2) filter (where abs(c2) <= 200) as wc2, sum(v * v) filter (where abs(c2) <= 200) as ww2,
  sum(v * v * c2) filter (where abs(c2) <= 200) as wwc2, sum(v * v * c2 * c2) filter (where abs(c2) <= 200) as wwcc2,
  count(c1) as n1_ref, count_if(abs(c1) <= 200) as n1, sum(v) filter (where abs(c1) <= 200) as w1,
  sum(v * c1) filter (where abs(c1) <= 200) as wc1, sum(v * v) filter (where abs(c1) <= 200) as ww1,
  sum(v * v * c1) filter (where abs(c1) <= 200) as wwc1, sum(v * v * c1 * c1) filter (where abs(c1) <= 200) as wwcc1
from c
group by 1, 2, 3, 4, 5
order by 1, 2, 3, 4, 5
