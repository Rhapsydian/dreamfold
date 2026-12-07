# Combat

Settled in the design session on 2026-12-07 (D13, D18, D19 and D20 in [DESIGN.md §13](../../DESIGN.md#13-decisions)). This replaces the lockstep turn model from the original draft.

## Turn model: a BG3-style hybrid

### Exploration

- **Outside combat you move freely:** click to walk, with pathfinding. No turns pass while exploring.
- Each room has its own **field of view**: unseen areas stay dark, and explored tiles stay dimmed.
- **A fight starts when an enemy spots you.** Sneaking up on a group (Subtlety Rogue's stealth, for example) lets you open the fight on your own terms.

### Combat

- **Initiative** puts the hero, the pet and every enemy in order.
- **Each turn has three slots:**
  - **Move:** up to 4 tiles. That's the base for **every spec**; specs differ through abilities and talents.
  - **Action:** the main ability or attack.
  - **Instant:** a second, smaller ability. Instants are what WoW players know as **off-GCD** abilities. Trinkets, belt consumables and spec abilities like Blink or Presence of Mind use this slot.
- The turn tracker shows three pips: `Move ▸ Action ▸ Instant`. Every tooltip says which slot an ability uses.
- **Every spec has at least one positioning Instant,** such as Blink, Charge or Shadowstep. With one hero, positioning carries the depth (the Hoplite lesson).
- **A fight ends when every enemy is dead.** Fleeing may come later as a spec tool.

## Enemy intent: everything is shown

- **Every enemy shows an intent icon** above it: attack (with damage), cast (with the target tiles marked), defend, buff or move.
- **Intent shows who and where,** not just a number.
- **A telegraphed cast locks onto its tiles when it's announced.** Moving off a marked tile dodges it.
- **Intent updates live:** when your action changes what an enemy can do, such as a slowed Brute that can no longer reach you, its intent icon changes right away.
- **Hovering previews the outcome:** hovering an ability before you commit shows hits, kills, the knockback landing tile, and an animated preview where it helps (the Into the Breach and Tactical Breach Wizards lessons).
- **Unclear means cut.** An enemy ability that can't be telegraphed clearly is cut ("clarity over cool ideas").
- **Some enemies show a "?" intent** as their twist, especially Nightmare ones. These are rare and readable in their own way.
- **Variety without hidden dice:**
  - **telegraphed reinforcements** (shown a turn ahead);
  - **optional bonus objectives** in some fights;
  - any random roll is **visible and only ever favors the player.**
- **The fight generator rejects unanswerable fights,** for example an enemy you can't reach, displace or survive. A turn with no real options is the worst failure of full information.

## The Unraveling

The Unraveling is instability inside a fight (Decision 47). It replaces the original draft's run-wide meter.

- **The story reason:** combat and strife weaken the fabric of a fold (the user's framing). The circle's logs can mention it: "every skirmish left the anchor weaker…"
- **How it plays:**
  - Each fight has **about 6 calm rounds.** After that, the fold **starts to unravel.**
  - **Each round, one telegraphed dream effect fires,** and they escalate:
    - a tile collapses into the void;
    - a reinforcement echo appears;
    - the biome's mechanic speeds up (furniture slides, corruption spreads, surges come faster).
  - Every effect is announced a round ahead, so it follows the full-intent rule.
- **Display and reset:** a small bar on the turn tracker shows the calm rounds running out, and **it resets every fight.**
- **Why it exists:** to stop stalling. Mana regen, slows and Blink would otherwise let a careful player kite one slow enemy forever.
- **Bosses pace their own Unraveling.** Their fights run 8–12 rounds, so their calm stretch is longer or tied to phases.
- Twists and ascension tiers can shorten the calm stretch.

## Encounters

- **Normal fights:** 2–5 enemies against the hero (plus the pet).
- **Elites:** 1 strong enemy with 1–2 adds. Elites always drop a relic.
- **Act bosses:** a single big enemy with phases and its own pattern of telegraphed attacks.
- **Length:** about 4–8 rounds, roughly 1–2 minutes. That's 5–10 player turns, in line with Into the Breach missions.

## HP and resources

- **HP carries over** from fight to fight. Healing comes from rations and Camping ([core-loop.md](core-loop.md#between-fights)).
- **Resources** (Mana, Rage, Energy) **reset at the start of each fight.** Each fight is about playing well, not about saving mana for later.
- **WoW: Forever Hunters use Mana,** not Focus. Our Beast Mastery spec follows Forever.

## Damage and effects (kept from the original draft)

- **Small integers** keep numbers readable: about 5–60 in the early game.
- **Armor** is a flat reduction.
- **Crits come from mechanics,** not from chance: shatter, attacks from stealth.
- **Status effects:** slow, root, freeze, stun, bleed, damage over time, corruption, dream-sleep.

## Monsters (kept from the original draft)

- **Behavior archetypes:**
  - **Brute:** closes distance and hits hard.
  - **Skirmisher:** hit and retreat.
  - **Caster:** ranged, telegraphed spells.
  - **Swarmer:** weak, in packs.
  - **Warden:** guards a room.
  - **Echo:** copies one of the player's abilities.
- **Few types per fight, with clear silhouettes,** so the board reads at a glance.
- **On the grid, creatures are static portraits** (D1). Live models appear only in panels.
- Biome assignments and boss designs are still to come (an enemies deep dive).

## Still open

- Whether Move can be split around the Action.
- Reactions (opportunity attacks, counters), if any.
- A one-turn undo. Tactical Breach Wizards ships free rewind, and it would help interrupted players.
- Fleeing.
- The enemy roster per biome and the act bosses.
