# Arms Warrior

The second spec, designed live in session 21 (2026-12-16, D200–D202 and D210 in [DESIGN.md §13](../../../DESIGN.md#13-decisions)). It follows [Frost Mage](frost-mage.md), the template. **Built in session 23** (2026-12-17, D220–D232): the kit, T1–T2 and the 10 items, tuned to Frost's pace. Where this page and the build differ, the build and DESIGN.md win; the changes are noted below. Its 10 own items ([progression.md](../progression.md#the-betas-item-pool-session-21)) are built with it (D212), along with the Dev Loadout tab's "Show all" switch. Every number is a **placeholder** for the sim and playtesting.

## Fantasy: the Duelist (D200)

Get in, hit hard, and make the big hit miss. You're in reach by choice, so you read the intents, step out of the worst one and punish the enemy that missed.

A typical fight: **Charge in and Strike → step out of the big hit → Overpower → Mortal Strike → Execute.**

Arms still takes more hits than Frost. It makes up for that with more HP and with healing on kills.

## Rage

- **Rage starts every fight at 0 and holds at most 10.**
- **It comes mostly from landing hits:** Strike and Charge give 3 each. The first Mortal Strike is ready on turn 2, since fights last only 3–5 rounds.
- **Being hit gives 1.** It's a consolation, never a plan: HP carries over between fights, so Rage from damage taken must not reward playing badly (D105).
- **Backing off costs nothing.** You just don't gain any that turn. (A loss was considered and dropped: it would hurt most when you're rooted or pulled away.)

## Missed attacks and Overpower

> **Changed in session 23 (D224):** a kill of yours readies Overpower, on any enemy beside you, through your next turn. The missed-attack rule below is no longer used for it. The mechanic it describes is now called **evade** (D227).

- **Making an attack miss lights up Overpower against the enemy that missed.** WoW triggers it on a random dodge; here you earn it by reading the intent.
- **The rule:** an enemy whose intent would have hit you at the start of your phase, and didn't, has missed. That covers a bolt you stepped out of and a Brute you walked away from.
- It stays lit for your next turn only, and you must be beside that enemy to use it.

## Stats

| HP | Move | Rage |
|---|---|---|
| 65 (was 70; CP5, D232) | 4 (the same for every spec) | 0 to start, 10 at most |

## Starting kit (D201)

| Ability | Slot | Rage | Effect |
|---|---|---|---|
| **Strike** | Action | +3 | 8 damage to an adjacent enemy |
| **Mortal Strike** | Action | −5 | 16 damage to an adjacent enemy |
| **Overpower** | Instant, only when lit | free | 8 damage to the adjacent enemy whose attack just missed you |
| **Charge** | Instant (movement) | +3 | Rush to a tile beside an enemy 2–5 tiles away, if the path is clear, and deal a flat 2 damage (D245). Cooldown 3 |

- **Passive, Victory Rush:** each kill heals 5, only HP lost in this fight (D54). *Built (D226, D232): a kill readies the heal on your next melee hit, 3 HP; summoned enemies' kills don't.*
- **Perk between fights, Battle Shout (D210):** once per act, before a fight, your hits deal +2 for that whole fight. *Built (D221, D232): an opening Instant on turn 1, +1.*
- **Built numbers (D232):** Strike 7, Mortal Strike 14, Overpower 6. Elites and bosses take 2 and 4 less from each melee hit (melee armor, D230).
- **Overpower is an exception to the Instant budget (D73).** It exists only when lit, and it competes with Charge and the trinket for the slot. As an Action it would only be a better Strike.
- **The pace matches Frost's:** Strike, Strike, Mortal Strike is 32 damage, the same as Frostbolt, Frostbolt, Shatter. Both kill a rank I Brute (27 HP) in three Actions. Strike plus Overpower is 16, a rank I Caster.
- **The kit has no slow and no way to hit several enemies.** Talents bring those.
- **No stances.** Swapping would add clicks without a real choice.
- **Starting gear:** a white Axe and a white Breastplate.

## Talent tree (D202)

It uses the shared tier template ([progression.md](../progression.md#tier-template)). ★ marks an option available from the start.

### T1: Modify (after act 1, floor 1)

- ★ **Rend:** Strike also leaves a bleed, 2 damage a turn for 3 turns. Striking again refreshes it.
- ★ **Weaponmaster** *(run context: weapon)*: **axe**, Mortal Strike deals +4; **mace**, your hits ignore shields; **sword**, every 4th Strike hits twice.
- **Improved Overpower** *(quest)*: land 6 Overpowers. Reward: Overpower also gives 3 Rage.

### T2: Learn (after act 1, floor 2)

- ★ **Hamstring** (Action, 1 Rage): 5 damage, and the enemy has 2 less Move on its next turn.
- ★ **Sweeping Strikes** (Instant, 3 Rage, cooldown 5): this turn and next, your hits also strike a second adjacent enemy.
- **Spearing Strike** (Action, gives 3 Rage, cooldown 4): 10 damage, doubled against a shielded enemy.

### T3: Modify (after act 2, floor 1)

- ★ **Bloodthrill:** every 3rd time you damage any enemy, Overpower is ready, as after a kill. Bleeds count. One counter, on you (D239).
- ★ **Tactical Mastery** *(run context: trinket)*: your trinket's cooldown is 1 turn shorter, and using it gives 3 Rage. Offered with a warning when you have none equipped (D240).
- **Improved Charge:** Charge deals 6 damage instead of 2, and its cooldown drops from 3 to 2.

### T4: Capstone, a learned ability (after act 2, floor 2)

- ★ **Execute** (Action): only on an enemy below 35% HP. Spends all your Rage: 10 damage, +3 for each Rage spent. It works at 0 Rage.
- ★ **Recklessness** (Instant, once per fight): for 3 turns your hits deal 50% more, and you take 25% more. *Built: after flat bonuses and before melee armor, not on bleeds. Enemies' marked damage shows the 25%.*
- **Retaliation** (Instant, once per fight): until your next turn, every melee enemy that hits you takes 10 damage.

### T5: Modify (after act 3, floor 1)

- ★ **Deep Wounds:** Mortal Strike leaves a bleed for half its damage, spread over 2 turns. *Built: half of Mortal Strike's own number, with no gear bonus (D203). It's separate from Rend's bleed, and both tick.*
- ★ **Anger Management** *(run context: Reveries)*: start each fight with 1 Rage for each Reverie you hold, up to 5.
- **Deflection:** after an Overpower, the next hit you take before your next turn deals half damage.

### T6: Mastery (after act 3, floor 2)

| Capstone | Upgrade A | Upgrade B |
|---|---|---|
| Execute | **Sudden Death:** usable below 50% HP | **Headsman:** if Execute kills, you get back half the Rage it spent, rounded down |
| Recklessness | **Lasting Recklessness:** lasts 5 turns | **Reckless Abandon:** while it's active, Mortal Strike costs 2 Rage |
| Retaliation | **Second Wave:** usable twice per fight | **Riposte:** hits you take while it's active deal half damage |
| *Shared* | **Arms Mastery:** Mortal Strike deals 25% more, before gear | |

That's 22 talents, the same as Frost.

## Sanity pass, T3–T6 (session 25, D242)

The Decent bot on 100 saved act 3 runs (`Tools/heartsim.lua`), each run with the listed talents swapped in. **Heart:** wins, and the median share of HP lost in a win. **Rooms:** act 3's last two path fights from full HP, all won: rounds and HP lost. Differences of a few points are noise.

| Tier | Talents | Heart | Rooms |
|---|---|---|---|
| T3 | none | 97%, 32% | 2.8, 15% |
| | Bloodthrill | 99%, 27% | 2.8, 14% |
| | Tactical Mastery | 97%, 32% | 2.8, 14% |
| T4 | none (nor T6) | 93%, 41% | 3.4, 20% |
| | Execute | 97%, 31% | 3.3, 19% |
| | Recklessness | 98%, 36% | 2.6, 15% |
| T5 | none | 94%, 41% | 3.1, 18% |
| | Deep Wounds | 100%, 32% | 3.0, 18% |
| | Anger Management | 99%, 35% | 2.8, 13% |
| T6 | Execute + Sudden Death | 99%, 38% | 3.3, 18% |
| | Execute + Headsman | 97%, 31% | 3.3, 19% |
| | Execute + Arms Mastery | 99%, 30% | 3.1, 17% |
| | Recklessness + Lasting Recklessness | 100%, 32% | 2.6, 14% |
| | Recklessness + Reckless Abandon | 100%, 27% | 2.6, 14% |
| | Recklessness + Arms Mastery | 99%, 34% | 2.6, 14% |

**For the full tuning:**
- **Execute** helps on a boss and barely in rooms, where Recklessness is clearly better. More damage (tried up to 16, +4 a Rage) changes nothing, so the limit is probably the window: below 35% HP, most enemies die to any hit.
- **Headsman and Sudden Death** add next to nothing over plain Execute for the bot.
- **Anger Management is nearly always at its cap** of 5, as runs hold about 8 Reveries at act 3's Heart.

## For whoever builds it

- **New engine work:** damage over time (Rend, Deep Wounds; Frost's Frostfire Bolt waits for it too), the missed-attack rule, lit abilities, hits that strike a second enemy, and Retaliation's damage back. The player's first stun comes with the Tidal Charm trinket (D204).
- **The weapon's bonus damage doesn't apply to bleeds** (D203).
- **Watch in the sim:**
  - Reckless Abandon: at 2 Rage a Mortal Strike, the window may burst too hard.
  - The weapon's bonus is worth more to Arms, which can land more hits a turn.
  - Battle Shout: if it's only ever worth using on a boss, limit it to normal fights and elites.
- **The UI still fixed to Frost's kit** is listed in [open questions §8](../open-questions.md).

## Research: Arms in Forever, as of 2026-12-16

Read for this session. The rotation and build advice are one third-party guide's opinion; Wowhead's rotation guide wouldn't load.

- **The rotation:** keep Rend up, cycle Mortal Strike, Overpower and Slam around one slow two-hander, Execute below 20% health, Sweeping Strikes for packs ([Timesaver](https://timesaver.gg/guides/wow-forever/warrior/arms/rotation)).
- **Overpower** lights up on a dodge, or through the new **Bloodthrill** talent: a 20% chance on main-hand hits against your Rend target ([Timesaver talents](https://timesaver.gg/guides/wow-forever/warrior/arms/talents)). Ours is a visible counter, not a chance.
- **The December 15 hotfixes:** Mortal Strike went from 100% to 150% weapon damage. Spearing Strike gives 15 Rage instead of costing 15, has a 15-second cooldown, and hits harder through physical absorbs ([MMO-Champion](https://www.mmo-champion.com/content/14787-WoW-Forever-Hotfixes-December-15-2026)).
- **Also new or changed:** Victory Rush is baseline at level 20 ([class changes](https://classicwowforever.com/class-changes/warrior/)); Weaponmaster's bonus depends on the weapon type, and Anger Management gives Rage in combat ([talent list](https://wowforevertalents.com/warrior/)).
