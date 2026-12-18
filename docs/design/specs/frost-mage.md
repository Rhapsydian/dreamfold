# Frost Mage

The first spec, built in M3, and the template for the other v1 specs. Settled live on 2026-12-07 (Decisions D27–D30 in [DESIGN.md §13](../../../DESIGN.md#13-decisions)). Every number here is a **placeholder** for playtesting.

## Fantasy

You're squishy and you control the board: slow them, lock them in place, step out of reach, shatter what you froze. Full enemy intent makes Frost a counter-play spec. You see the Brute is about to hit you, so you root it and Blink away, and its attack whiffs.

Forever's Frost (see [research-notes.md](../research-notes.md#1-wow-forever)) gives us the spine: **Fingers of Frost**, and **Ice Lance doing +300% to Frozen targets**.

## Core mechanic: Chill stacks (D27)

- **Every frost hit adds a Chill stack** to the enemy, shown on its token.
- **Each Chill stack is −1 Move** for that enemy.
- **At 2 stacks (D113) the enemy becomes Frozen** and its stacks clear.
- **Frozen means rooted, not stunned,** as in WoW. A Frozen enemy can't move, but it still attacks or casts if you're in range. It lasts through your next turn and thaws as the following enemy phase begins (D100), so a freeze is always followed by a Shatter window.
- **Frost Nova freezes instantly,** whatever the stack count.
- **Ice Lance against a Frozen target Shatters:** it deals ×4 damage and consumes Frozen.
- **Fingers of Frost** is a talent (T3) that speeds this up.
- **Elites and bosses resist through Resolve** ([combat.md](../combat.md#resolve-crowd-control-on-elites-and-bosses-d53), D53): an elite needs 3 Chill to freeze and a boss 4 (D113), and each freeze raises that by 1 for the rest of the fight. Frost Nova adds 2 Chill to them instead of freezing outright (a call made while writing this up). A Frozen boss is rooted but still acts within reach, which is Frost's Shatter window.

## Mana (D198)

- **A pool of 10, full at the start of every fight, with 3 back each turn.** Frostbolt and Cone of Cold cost 4, Frost Nova and Ice Barrier 3, Ice Lance 1, Blink nothing.
- **Frostbolt, Frostbolt, Shatter costs 9 and earns 9 back,** so that rhythm lasts. Frostbolt every turn runs dry.
- **Dry is a weaker turn, never an empty one:** Ice Lance is always affordable the turn after. Backing off for a turn is a fair way to recover.
- It sits on top of the slots, cooldowns and the 2 Move a Frostbolt costs (D86).
- **History:** Frost had no Mana from session 10 to 20 (D114). In that time Cone of Cold and Ice Barrier gained cooldowns (D129), Evocation moved to Arcane, and Icy Veins was reworked (D161). Items ease it ([progression.md](../progression.md#the-betas-item-pool-session-21), session 21). The user confirmed 3 a turn in the client.

## Stats (placeholders)

| HP | Move |
|---|---|
| 60 | 4 (the same for every spec) |

## Starting kit (D29)

Every spec starts with **4 abilities: 3 core and 1 movement.**

| Ability | Slot | Effect |
|---|---|---|
| **Frostbolt** | Action | Costs 2 Move. Range 6, 8 damage, +1 Chill |
| **Ice Lance** | Action | Range 6, 4 damage. Against Frozen: **Shatter** for ×4 (16 damage), consumes Frozen |
| **Frost Nova** | Action | Freezes all adjacent enemies, 3 damage, cooldown 4 turns |
| **Blink** | Instant | Teleport up to 4 tiles, cooldown 3 turns |

## Talent tree (D30)

This uses the shared tier template from [progression.md](../progression.md#tier-template). ★ marks an option unlocked from the start; the unmarked option in each tier is unlocked through meta progression.

### T1: Modify (after act 1, floor 1)

- ★ **Ice Shards:** when Frostbolt hits, a shard strikes one enemy touching its target (diagonals count) for 50% damage (4) and +1 Chill. If several touch it, the one with the least HP (ties: the lower id). No neighbour, no shard. Hovering a Frostbolt target marks the enemy it would hit (D131).
- ★ **Arctic Reach:** +1 range to Frostbolt and Ice Lance, or +2 while wielding a staff (D215). *(Run context: weapon.)*
- **Winter's Chill** *(quest; unlocked by the mastery track, M6)*: Shatter 5 enemies. Reward: Frostbolt applies +2 Chill.

### T2: Learn (after the act 1 boss; the M4 slice picked it at the rest site, D128, until B1, D158)

- ★ **Cone of Cold** (Action, cooldown 4; was 3 until D156): 5 damage and +2 Chill (freezing a normal enemy; was +1 until D156) to every enemy in a cone you aim at one of the 4 tiles beside you: that tile, then 2 rows of 3 beyond it (7 tiles). A tile is hit only if you can see it (D130).

  ```
      . # #
    @ # # #
      . # #
  ```
- ★ **Ice Barrier** (Instant, cooldown 7): a 10-point shield until your next turn (D156; was 15 for the fight, cooldown 5), an emergency answer to a dangerous enemy turn. It shares the Instant slot with Blink.
- **Frostfire Bolt** *(unlocked through meta progression; built once damage over time exists)*: Forever's hybrid bolt, damage over time plus Chill.
- *Moved to Arcane (D129):* **Evocation**, which only refilled Mana.

### T3: Modify (after act 2, floor 1)

- ★ **Fingers of Frost:** every 3rd Chill you apply makes your next Ice Lance treat its target as Frozen. A visible counter, not a dice roll. *Built: it counts Chill you really add, holds one charge, and isn't spent on a target that's already Frozen.*
- ★ **Cold Calculation:** your trinket's cooldown is 1 turn shorter, and using it adds +1 Chill to enemies within 2 tiles. *(Run context: trinket. Offered with a warning when you have none equipped, D240.)*
- **Shatter Splash:** a Shatter deals 50% of its damage to enemies adjacent to the target, plus +1 Chill.

### T4: Capstone, a learned ability (after the act 2 boss)

- ★ **Icy Veins** (Instant): for 3 turns, Frostbolt costs no Move and applies +2 Chill. Once per fight. (D161. The draft's "Frost spells cost half" is possible again now that Frost has Mana, D198.) *Built: +2 Chill in all, not on top of the usual 1. It doesn't use up another free Frostbolt you have waiting.*
- ★ **Blizzard** (Action, 6 Mana, 2 Move, range 6, cooldown 5): a storm over a 3×3 area. It strikes when cast and again as your next turn begins, 5 damage and +1 Chill each time, and you act freely meanwhile. **A knowing deviation (D237):** in WoW Blizzard is channeled, and the draft said so too. A channel would cost you a whole turn here, in fights of 3–5 rounds.
- **Cold Snap** (Instant): resets all your Frost cooldowns. Once per fight.

### T5: Modify (after act 3, floor 1)

- ★ **Brain Freeze:** after a Shatter, your next Frostbolt is an Instant and costs no Move. Mana as usual. With your Instant already used, a Frostbolt is a plain Action and the charge waits.
- ★ **Dream-Rime:** each Reverie you hold adds +2 Shatter damage, up to +8 (D238). *(Run context: Reveries.)*
- **Frostbite:** Frost Nova leaves icy ground for 2 turns, and enemies that start a turn on it gain +1 Chill.

### T6: Mastery (after act 3, floor 2)

T6 shows **2 upgrades for the capstone you took, plus 1 shared option.**

| Capstone | Upgrade A | Upgrade B |
|---|---|---|
| Icy Veins | **Veins of Ice:** while it's active, Ice Lance Shatters any Chilled target, using up its Chill | **Lasting Veins:** lasts 5 turns |
| Blizzard | **Deep Freeze:** its later strikes freeze outright; elites and bosses take 2 Chill | **Moving Storm:** 3 strikes, and before each later one it drifts up to 2 tiles by itself, to cover the most enemies (D241) |
| Cold Snap | **Second Snap:** usable twice per fight | **Snap Freeze:** also freezes enemies within 2 tiles |
| *Shared* | **Arctic Mastery:** Shatter damage +25%, before gear and Dream-Rime | |

The mastery tier is the one designed exception to the "no talent requires a talent from another tier" rule. Frost has **22 talents**: 5 tiers × 3, plus 7 in the mastery tier.

## Sanity pass, T3–T6 (session 25, D242)

The Decent bot on 100 saved act 3 runs (`Tools/heartsim.lua`), each run with the listed talents swapped in. **Heart:** wins, and the median share of HP lost in a win. **Rooms:** act 3's last two path fights from full HP, all won: rounds and HP lost. Differences of a few points are noise.

| Tier | Talents | Heart | Rooms |
|---|---|---|---|
| T3 | none | 91%, 30% | 3.1, 12% |
| | Fingers of Frost | 99%, 10% | 2.9, 12% |
| | Cold Calculation | 91%, 29% | 3.1, 12% |
| T4 | none (nor T6) | 90%, 29% | 3.5, 13% |
| | Icy Veins | 93%, 18% | 3.2, 10% |
| | Blizzard | 93%, 12% | 2.8, 12% |
| T5 | none | 92%, 23% | 3.1, 13% |
| | Brain Freeze | 95%, 10% | 2.9, 12% |
| | Dream-Rime | 96%, 13% | 3.0, 11% |
| T6 | Icy Veins + Veins of Ice | 96%, 17% | 3.0, 9% |
| | Icy Veins + Lasting Veins | 96%, 18% | 3.3, 10% |
| | Icy Veins + Arctic Mastery | 93%, 15% | 3.2, 9% |
| | Blizzard + Deep Freeze | 94%, 10% | 2.6, 11% |
| | Blizzard + Moving Storm | 98%, 10% | 2.9, 14% |
| | Blizzard + Arctic Mastery | 94%, 11% | 2.7, 12% |

**For the full tuning:**
- **Fingers of Frost** stands well above Cold Calculation. The bot uses a trinket only about 0.6 times a Heart fight, so a player may get more from Cold Calculation than it shows.
- **Dream-Rime is nearly always at its cap:** runs hold about 8 Reveries at act 3's Heart, and 4 fill it.

## Example fight (act 1, floor 2)

*Written with a 100-point Mana pool (see D198 for today's) and before Chill's threshold dropped to 2 (D113). Kept as the record of how the tuning target was found.*

The hero enters at 48/60 HP. There are four enemies:
- a **Brute** with 30 HP, melee 9, 5 tiles away;
- a **Caster** with 20 HP that telegraphs an 8-damage bolt;
- two **Swarmer** rats, 8 HP each, melee 3.

**Round 1**
- **Intent:** the Brute will close in and hit you for 9. The Caster marks *your tile* for a bolt. The rats advance.
- **You:**
  - **Action:** Frostbolt the Brute (22 HP left, Chill 1, so its Move drops from 3 to 2). Its intent updates live: it can't reach you this turn, so the attack becomes a move.
  - **Move:** sidestep out of the Caster's marked tile, keeping your distance from the Brute.
  - Mana is 90.
- **Enemies:** the bolt hits an empty tile. The Brute closes to 2 tiles. The fast rats reach you.

**Round 2**
- **Intent:** both rats are adjacent and about to hit you for 3 + 3. The Brute will step in and hit you for 9. The Caster marks your tile again.
- **You:**
  - **Action:** Frost Nova. Both rats are Frozen and take 3 damage each (5 HP left).
  - **Instant:** Blink 4 tiles, away from everything and off the Caster's mark.
  - Mana is 60.
- **Enemies:** the rats are rooted, so their attacks whiff. The Brute's 2 Move can't close the gap, so its attack whiffs too. The bolt misses.
  *This turn is the "recognizable within 3 turns" moment: freeze, then step away.*

**Rounds 3–5**
- **You:** two more Frostbolts on the Brute as it lumbers in. At 2 Chill it has Move 1; the third stack Freezes it (6 HP left). In round 5, Ice Lance **Shatters it for 16.** It's dead.
- **Enemies:** the rats thawed at the end of round 2. They catch up and bite for 3 each in two of these rounds (−12 HP), and the Caster lands one bolt (−8 HP). You're at 28 HP.
- Mana is 47.

**Rounds 6–7**
- One Frostbolt finishes each 5-HP rat.

**Rounds 8–10**
- Two Frostbolts on the Caster (16 damage), then Ice Lance finishes it. It isn't Frozen yet, so there's no Shatter, but 4 damage is enough.

> **Retuned in M3 (D82, D83):** the Brute now has 16 HP and hits for 12, the Caster bolts for 9 and Swarmers bite for 4. The walkthrough below keeps its original numbers as the record of how the tuning target was found; the headless sim (`Tools/sim.lua`) is now the reference for how fights actually play.

**An honest tally (corrected after the design review):**
- The fight takes **about 10 rounds** and costs **about 20 HP and three-quarters of your mana.**
- That's **far over the target** (3–5 rounds for a normal fight, D56), and it runs past the Unraveling's 6 calm rounds.
- The first draft of this example undercounted the actions.
- **Resolved by D56 and D62: this walkthrough is now a tuning target, not a description.** A normal fight should end in 3–5 rounds, before the 6-round calm runs out. With the relative base stats in [enemies.md](../enemies.md#base-stats-in-relative-units-d62), this fight should end in about 5 rounds. The levers:
  - normal enemies have about 30–40% less HP than this walkthrough assumed;
  - ordinary rooms hold 2–3 enemies, not 4;
  - possibly one more efficient early damage option for Frost.

  The headless balance sim (D63) checks the target in M3, and the flight-path playtest in M4 confirms it.
- Ice Shards (T1) and Fingers of Frost (T3) speed Frost up later in the run, but act 1 fights happen before those picks.

## Rules this walkthrough settled (calls)

- **Chill slows:** each stack is −1 Move. *(Frost-specific, above.)*
- **A telegraphed cast locks onto a tile when it's announced.** Moving off that tile dodges it. *(General rule; recorded in [combat.md](../combat.md).)*
- **Intent updates live** when your action changes what an enemy can do, such as a slowed Brute that can no longer reach you. *(General rule; recorded in combat.md.)*
