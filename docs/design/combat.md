# Combat

Settled in the design session on 2026-12-07 (D13, D18, D19 and D20 in [DESIGN.md §13](../../DESIGN.md#13-decisions)). This replaces the lockstep turn model from the original draft. The design review on 2026-12-07 settled the grid, intent locking, turn order, detection, Resolve, healing and fight length (D49–D56).

## Turn model: a BG3-style hybrid

### Exploration

- **Outside combat you move freely:** click to walk, with pathfinding. No turns pass while exploring.
- Each room has its own **field of view**: unseen areas stay dark, and explored tiles stay dimmed.
- **Fights are room-based (D52).** Each fight room holds one group.
  - **You can see the group from the doorway,** with their intents shown as idle.
  - **Crossing the threshold starts the fight,** and you act first. Attacking across the threshold also starts it normally.
  - **Stealth specs can enter unseen,** move a few tiles, then open the fight. The enemies are then **Surprised** and skip their first phase.
  - **Groups in other rooms don't join,** except through explicit rules: the Fallen Delver (from the Echoing twist), Unraveling reinforcements and boss summons.
  - **Sleepers stay asleep** until something makes noise.
  - **Darkness** hides the group beyond 3 tiles, even from the doorway.

### The grid (D49)

- **8 directions, and a diagonal step costs 1** (Chebyshev distance). Ranges are squares, and "adjacent" means all 8 neighbors. Telegraphed lines run in 8 directions.
- **No corner clipping (D109):** a diagonal step needs both tiles beside it to be open ground. To step northwest, north and west must both be open. Walls, props and void clip corners; units don't. It applies to everyone, exploring and in fights. Reach and line of sight ignore it.
- **Line of sight** runs center to center. Walls, props and 2×2 bosses block it; units don't.
- **Telegraphed areas ignore line of sight.** If a tile is marked, it gets hit.

### In a fight

- **Phased rounds (D51):** each round is **your phase** (the hero, then the pet), then **the enemy phase.** Enemies act in a fixed order, shown as small numbers on their intents.
- **You always act first.** An ambush from stealth or from unseen leaves the enemies **Surprised**, so they skip their first phase.
- **Each turn has three slots:**
  - **Move:** up to 4 tiles, spent in any pieces before, between or after the other slots (D80). That's the base for **every spec**; specs differ through abilities and talents.
  - **Action:** the main ability or attack. **Spells with a cast time also cost Move** (D86), to stand for the cast: about the WoW cast in seconds (Frostbolt 2 Move; Ice Lance, Frost Nova and Blink free). It's paid in full or the spell can't be cast.
  - **Instant:** a second, smaller ability. Instants are what WoW players know as **off-GCD** abilities. Trinkets, belt consumables and spec abilities like Blink or Presence of Mind use this slot.
- The turn tracker shows three pips: `Move ▸ Action ▸ Instant`. Every tooltip says which slot an ability uses.
- **Every spec has at least one positioning Instant,** such as Blink, Charge or Shadowstep. With one hero, positioning carries the depth (the Hoplite lesson).
- **The Instant budget (D73):** a spec's starting kit has exactly 1 Instant (its movement ability), talents add at most 2 more, capstone Instants are once per fight, and "make X an Instant" effects are procs. Most turns leave the Instant free for the trinket or a belt item.
- **Move undo (D72):** you can undo your Move until you take an Action or Instant after it. Nothing can be undone once an Action resolves; the outcome preview already shows what will happen.
- **End Turn safety (D72):** if your Action is unused, End Turn needs a second click. It's on by default.
- **Animation speed** is Normal, Fast (about 2×) or Instant (D72).
- **A fight ends when every enemy is dead.** Fleeing may come later as a spec tool.

## Enemy intent: everything is shown

- **Every enemy shows an intent icon** above it: attack (with damage), cast (with the target tiles marked), defend, buff or move.
- **Intent shows who and where,** not just a number.
- **What an intent locks onto depends on its kind (D50):**
  - **Melee locks onto you.** On its turn the enemy moves toward you and hits if you're within its Move plus reach. Its reach zone is shown.
  - **Casts lock onto tiles** when announced. Moving off a marked tile dodges them.
  - **Bolts lock onto their target and its tile** (D85). The bolt hits the target anywhere within its **tracking radius** of the tile (1 for the rank I Caster, a 3×3 zone), so dodging takes 2 Move or Blink.
  - **Casters never waste a turn** (D166). A cast costs an enemy 2 Move, as Frostbolt costs you (D86). Out of range or sight at the start of your phase, a Caster plans a walk of its Move less 2 (the Caster has Move 4). From where it will stop, it marks the in-range tile in sight that's closest to you. Its path and the 3×3 zone are both telegraphed and locked.
  - **Charges and pounces follow you,** like melee (D164, D177). The line or landing tile shown is where it would go now.
  - **Buffs and shields lock onto the named ally.**
  - **A Move intent shows its destination.**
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
  - Each fight has a stretch of **calm rounds** that depends on the fight type (D56): **6 for normal fights, 8 for elites.** After that, the fold **starts to unravel.**
  - **Each round, one telegraphed dream effect fires,** and they escalate:
    - a tile collapses into the void;
    - a reinforcement echo appears;
    - the biome's mechanic speeds up (furniture slides, corruption spreads, surges come faster).
  - Every effect is announced a round ahead, so it follows the full-intent rule.
- **Display and reset:** a bar in the top strip (D55) shows the calm rounds running out, and **it resets every fight.**
- **Why it exists:** to stop stalling. Slows and Blink would otherwise let a careful player kite one slow enemy forever.
- **Bosses have no calm timer.** Their three phases are their escalation.
- **It should rarely fire in a fight played well.** It's there for stalling and slow play, so fight tuning aims to finish before the calm runs out (see Encounters).
- Twists and ascension tiers can shorten the calm stretch.
- **As built in M3 (D81):** each effect is announced at the start of your phase and fires at the end of that round. They alternate and grow: collapse 1 tile, echo, collapse 2, echo, collapse 3, and so on.
  - **Collapse:** marked tiles near the hero become void (impassable, but see-through). A unit still on one takes 25% of its max HP and is shunted to the nearest free tile.
  - **Echo:** a Swarmer-strength enemy appears on a marked tile away from you.
  - **Summoned enemies fall with the real ones (D115):** once every real enemy is dead, the echoes fade and the fight is won.
  - The biome mechanic speeding up arrives with the biomes (M4).
- **A Caster's bolt hits only its target** (D85), never another unit in the zone. (M3 briefly let bolts hit whoever stood on the tile; D85 reversed that.)

## Encounters

- **Normal fights:** usually 3 enemies, sometimes a strong pair, against the hero (plus the pet).
- **Groups are built on a budget of Actions to kill (D111).** You have one Action a turn, so a group's cost is about how many rounds it lasts: 3–4 on floor 1, 4–5 on floor 2, 5 on floor 3, and 6–7 for elites. Damage and enemy mix then set the difficulty (D110).
- **Elites:** 1 strong enemy with 1–2 adds. Elites always drop a relic.
- **Act bosses:** a single big enemy with phases and its own pattern of telegraphed attacks.
- **Length targets (D56):**

  | Fight | Rounds | Unraveling calm |
  |---|---|---|
  | Normal | 3–5 | 6 rounds |
  | Elite | 6–8 (D116) | 8 rounds |
  | Boss | 8–12 | none (phases) |

  At about 20–30 seconds a round, a normal fight takes about 2 minutes, which keeps a run at 30–45 minutes. The targets are checked by the headless balance sim (D63) and then on real flight paths.

## HP and resources

- **HP carries over** from fight to fight. Healing comes from rations, Camping and Rest sites ([core-loop.md](core-loop.md#between-fights)).
- **Healing from abilities is fight-scoped (D54).** Your HP when a fight starts becomes a **ceiling,** shown as a marker on the health bar.
  - Ability heals, lifesteal and drains (Victory Rush, Drain Life) can restore only HP lost in this fight.
  - Only rations, Camping and Rest raise HP above the ceiling.
  - Absorbs and shields need no rule: they vanish when the fight ends.
  - Pets follow the same rule on their own health bar (Mend Pet).
- **Not every spec needs a resource.** Frost has a small Mana pool (D198); Rage and Energy suit others.
- **Resources** (Mana, Rage, Energy) **reset at the start of each fight.** Each fight is about playing well, not about saving mana for later.
- **WoW: Forever Hunters use Mana,** not Focus. Our Beast Mastery spec follows Forever.

## Damage and effects (kept from the original draft)

- **Small integers** keep numbers readable: about 5–60 in the early game.
- **Armor** is a flat reduction.
- **Crits come from mechanics,** not from chance: shatter, attacks from stealth.
- **Status effects:** slow, root, freeze, stun, bleed, damage over time, corruption, dream-sleep.

### Control types (D125)

| Type | What it does | What it stops |
|---|---|---|
| **Slow** (Chill) | Less Move | Nothing by itself |
| **Root** (Frozen) | Can't move, still acts | Vanish, leaps and charges |
| **Interrupt** | Stops a cast | Bolts, the Necromancer's raise, the Unformed Heart's summon and area attack |
| **Stun** | Loses its turn (a Stagger on elites and bosses) | All of these, and melee hits |
| **Displacement** (D178) | Pushed, pulled or knocked off its tile | An Archer's Aimed Shot. What else waits for the first class that has it |

Each enemy ability lists what stops it in `Data/Monsters.lua`, and each spec lists the types it has. A boss's phase change and the midnight chimes can't be stopped.

### Resolve: crowd control on elites and bosses (D53)

- **Elites need 3 Chill to freeze, bosses 4 (D113).** Each freeze or stun that lands raises the threshold by 1 for the rest of the fight. The threshold shows as pips on the token.
- **A Frozen boss is rooted but still acts** within its reach. That's the Shatter window.
- **Stuns on elites and bosses become a Stagger:** on its next turn it can't move, and its cast, summon, burst or Vanish fails (D214). It still hits you if you stay beside it, so it never skips a whole phase. A boss's phase change still happens, and the Stagger waits for the turn after it.
- **A boss phase change clears crowd control and resets Resolve.**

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
- Ranks, base stats, biome rosters and bosses are in [enemies.md](enemies.md).

## Settled in M3, and still open

- ~~Whether Move can be split around the Action~~ → yes (D80).
- ~~Bolt tracking and a Move cost for cast times~~ → D85, D86.
- ~~Reactions (opportunity attacks, counters)~~ → none in v1: moving past an enemy is always safe, which keeps intent the only thing to read.
- **Still open:** fleeing, as a possible later spec tool.
