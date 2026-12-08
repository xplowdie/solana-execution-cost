# SOL/USDC on Solana: prop AMMs fill aggregator orders cheaper than classic AMMs

On every one of 7 days measured (14 Nov – 6 Dec 2026), the median prop AMM filled small aggregator orders for SOL/USDC at a lower cost to the trader than the median classic AMM. The measured gap is 0.5–1.4 bps. Treat it as a lower bound on calm days: the reference price below understates the cost of classic AMMs.

What this does **not** show: a ranking of individual venues. A test fixed before the run checked the per-venue order against an exchange price, and it failed on 4 Dec 2026, a day SOL fell 16%. Levels below about 1 bps are not measurable this way either.

## Result

Cell: fills routed by Jupiter, DFlow and JupiterZ, under $1,000. Cost in basis points (bps), positive = the trader pays. Each venue's cost is the mean of its buy side and its sell side.

| day (UTC) | prop AMMs (median) | classic AMMs (median) | gap | venues prop / classic |
|---|---|---|---|---|
| 2026-11-14 | −0.47 | +0.46 | 0.93 | 6 / 7 |
| 2026-11-18 | −0.23 | +0.48 | 0.71 | 5 / 7 |
| 2026-11-22 | −0.21 | +0.30 | 0.51 | 4 / 7 |
| 2026-11-24 | −0.24 | +0.34 | 0.58 | 5 / 7 |
| 2026-12-02 | +0.01 | +0.61 | 0.60 | 6 / 7 |
| 2026-12-04 | −0.40 | +0.97 | 1.37 | 7 / 6 |
| 2026-12-06 | −0.31 | +0.98 | 1.29 | 7 / 6 |

- **Prop AMMs** (quote from an off-chain price): BisonFi, Scorch, ZeroFi, GoonFi, HumidiFi, SolFi V2, Whalestreet, when the day has enough fills.
- **Classic AMMs** (fixed pool formula): Orca Whirlpool v1/v2, Meteora v2/v3, Raydium v3/v4, PancakeSwap v3.
- **Days:** 14 Nov, 22 Nov, 2 Dec and 6 Dec were the pilot. 18 Nov, 24 Nov and 4 Dec were chosen before any cost query touched them.

## Method

- **Data:** Dune `dex_solana.trades`, SOL against USDC (`EPjFWdd5…Dt1v`), one full UTC day per run.
- **Cost of a fill:** s × (p − m) / m, where p = USDC per SOL paid or received, s = +1 when the trader buys SOL and −1 when they sell, m = reference price. Volume-weighted per side; the venue cost is (buy + sell) / 2, so a constant offset in the reference cancels out.
- **Reference (m):** the mid of the *other* venues in the same moment: for slots −2…+2 around the fill, each other venue votes once per slot with its median ask and bid (fills ≥ $50), and m = (median ask + median bid) / 2. A venue is never priced against itself.
- **A venue counts on a day** with ≥ 100 fills, ≥ 20 on each side, ≥ $100k volume and ≥ 100 fills with a reference.
- **Fills with |cost| > 200 bps** are left out of the average.
- **Two other references were tried and dropped:** minute prices (`prices.minute`) and a no-reference spread estimator. On 22 Nov, on Raydium v4, they were 19 and 25 bps away from an exchange price, while the same-moment mid was 1.3 bps away.

## Why the gap is a lower bound

An internal check compared the reference with an exchange trade price at one-second resolution on four days. The same-moment mid sat within 1 bps for most venues. For the six classic pools other than Raydium v4, however, it read 0.6–1.1 bps lower than the exchange price on each of the three calm days. The true gap between the classes is therefore larger than the table shows. The exchange-derived figures are not published.

## Limits

- **Coverage:** only venues decoded in Dune's `dex_solana.trades`. HumidiFi has no SOL/USDC fills there on 22 Nov, and Tessera is absent.
- **What a fill is:** Jupiter splits orders, so a fill is a venue's piece of a route, not the user's whole order.
- **Size:** only fills under $1,000 are compared.
- **Days:** seven days, one of them a crash day.

## Reproduce

`sql/q3.sql` is the query, with `{START}`, `{END}` (UTC day bounds) and `{MONTH}` (first day of the month) to fill in. Its output sums are additive, so the cell above is merged after the run: flows `jupiter`, `dflow`, `jupiterz` and sizes `1_lt100` and `2_100_1k`. `results/class_medians.csv` holds the table above.
