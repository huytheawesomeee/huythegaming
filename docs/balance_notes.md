# Balance notes

Hand-written notes on the tuning decisions. The numbers themselves are in
[`balance.md`](balance.md), which `scripts/balance_sim.py` generates.

## Current tuning

| Setting | Value | Why |
|---|---|---|
| Starting stardust | 10 | Enough for the first Asteroid Miner. Without it the game could not start (see below). |
| Generator cost growth | 1.15 per owned | Standard incremental curve. |
| Upgrade multiplier | x2 per generator, x1.5 for all | Each upgrade is roughly a doubling of one line. |
| Milestone | x2 at 25 owned, permanent | Gives a clear reward mid-run that survives collapses. |
| First collapse | 100M stardust in a run | Gives a first run of about 21 minutes in the model. |
| Threshold growth | x2 per collapse | Keeps later runs around 17–21 minutes. Growth of x1 made runs shrink toward 6 minutes; x4 pushed runs past an hour by the 7th. |
| Dark matter bonus | +25% production per Dark Matter | One Dark Matter per run with this strategy. |
| Perk costs | 1, 2, 3, 4, 6 Dark Matter | About one perk every two or three runs. Spending does not lower the production bonus, so perks are pure upside. |

## Findings

- **Soft lock fixed.** A new game started with 0 stardust and 0 generators, so nothing could ever be bought. Found by the balance simulator. Fixed with `starting_stardust` in the config, and covered by a regression test.
- **Runs stay a steady length.** With threshold growth of x2, every run from the first to the eighth takes about 17–21 minutes in the model.
- **Late content comes late.** In the model, a typical run buys 6 of the 10 generators and 6 of the 11 upgrades. The last generator (Quasar Well) and the last two upgrades only come up around run 12. If playtesting shows players are bored before then, the costs of the late generators should come down, or the later upgrades should move earlier.
- **Perks barely shorten runs.** With perks bought cheapest first, runs 2–8 are 3–7% shorter than without (`--no-perks`). Nothing needed retuning. Past run 8, runs grow (about 32 min by run 12, 35 min without perks), because the threshold doubles faster than production grows.

## Limits of the model

- The simulated player is a simple rule: buy whichever purchase has the lowest cost per extra stardust per second. Real players will be slower, faster, or spend time differently.
- The model runs in 0.5 s steps, and the game runs in 0.1 s ticks. The results agree closely but are not identical.
- Offline progress is not modelled, so the Long Sleep perk has no effect in it.
