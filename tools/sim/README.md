# Balance simulation (`reelsim`)

`swift run -c release reelsim <N> [mode]`. CI (`.github/workflows/core.yml`) runs the modes below after the unit tests
and pushes the output to the `ci-out` branch. There is no Swift toolchain in the cloud sessions, so CI is the only
place these numbers come from.

| file on `ci-out` | command | what it answers |
|---|---|---|
| `sim.txt` | `reelsim 200` | win rate, where runs die and how long they take, per hero at omen 0, 5, 10 (strong bot, no stars) |
| `sweep.txt` | `reelsim 40 tune` | win rate per hero and omen, without stars and with the whole constellation |
| `stuck.txt` | `reelsim 400 stuck` | runs the bot could not finish (must be 0) |
| `tiers.txt` | `reelsim 200 tiers 6` | four kinds of player living through their first runs (below) |

Mass check before a release: change `tools/sim/run.txt` (see `core.yml`, mode `mass`).

## Player tiers (`tiers.txt`)

Source: `Sources/ReelbornCore/BotTiers.swift`. Each tier models habits of real players, not random noise.

- **novice**: first hours. Never plans a hold, uses Reweave and Nudge rarely and at random, takes the rarest reward, never reads enemy intents, never removes a symbol, spends gold at the first shop.
- **regular**: knows the rules. Holds what already lines up, Reweaves a reel with no line, takes rewards that match the bag, looks for block when a big hit is coming.
- **strong**: the bot the game was tuned with (`Bot.swift`). `Bot(tier: .strong)` plays exactly like `Bot(skill: 0.8)`; a unit test holds that.
- **expert**: strong, plus one turn of lookahead on lethal and defence, squad merges and a thin bag as a plan, and the ultimate kept for the elite or boss ahead.

A simulated player (`BotLife.play`) plays N runs in a row with one hero at omen 0. After each run the stardust that run
really earned buys the next stars, in order. The first run is a first-ever run (shorter opening fight).

**TRIAL** block: the free game as sold (act 1 only, knight and witch, three stars per hero; `TrialRules` mirrors
`Purchase.swift`). Columns: `clear` = cleared act 1 in this run, `byNow` = reached the paywall in this run or earlier,
`stars` = average stars owned after the run, `turns/fight`, `enraged` = share of fights that reached the enrage turn,
then the nodes and enemies that end runs most often.

Targets agreed at the R11 reviewers' meeting:

- regular player: **70% or more reach the paywall within 3 runs** (line `PAYWALL REACHED WITHIN 3 RUNS`);
- novice: not walled, a clear by run 5 or 6 for most;
- expert: act 1 is not a formality, some runs still die;
- `enraged` in act 1 stays low: a fight should end because someone won, not because the timer ran out.

**FULL GAME** block: every star can be bought, all five heroes, runs 1 to 10. `win` should climb with the run number
(the stars must be felt), and no tier should sit at 0% or above about 60% by run 10.
