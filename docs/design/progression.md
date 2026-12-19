# Progression: talents, gear, relics and meta

Settled in the design session on 2026-12-07 (D16, D17, D21, D23 and D24 in [DESIGN.md §13](../../DESIGN.md#13-decisions)). Research behind it is in [research-notes.md](research-notes.md).

**The build engine is ability-driven: a run is like leveling.** You start with a small spec kit and grow it through talents. Gear, trinkets, relics, consumables and route modifiers are the *random* layer that changes which talent path is best this run.

## Talents (Heroes of the Storm style)

- **Every spec starts a run with 4 abilities: 3 core and 1 movement** (Decision 29). For example, Frost starts with Frostbolt, Ice Lance, Frost Nova and Blink. The two learn tiers bring the bar to 6.
- **Each spec has one fixed tree.** Every run offers the same tiers and the same choices. Players can plan and discuss builds ("Chain Frostbolt into Blizzard").
- **About 6 tiers per run** (about 2 per act). Each has **3 choices** when fully unlocked, and you pick one.
- **Most talents modify an ability,** for example "Frostbolt chains to a second target" or "Frost Nova leaves ice terrain."
- **Some tiers teach a new ability.** One of those comes **mid-run**, so act 2 gets its own power spike (like HotS's level-10 heroic).
- **One capstone tier,** a nod to Classic's 31-point talents. For Frost, a choice between Icy Veins, Cold Snap and Blizzard, say.
- **Meta unlocks:** each tier opens with **2 choices**, and the 3rd unlocks through playing that spec, about **one unlock every 1–3 runs**, so a spec is fully open after **about 10–15 runs**. A 4th option per tier could come later.
  - **Each spec has a mastery track (D61).** Runs, floors cleared and act bosses killed with that spec fill it, and it opens the extra choices in a fixed order. Talent options are **earned by playing, never bought,** so "I main Frost" means something and nobody buys a spec's best options before playing it.
- **Rules for writing talents** (from HotS's balance history):
  - **At least one option per tier depends on what you found this run,** such as your weapon type, a relic, or your trinket's cooldown. Fixed menus get solved when the best pick doesn't depend on the run.
  - **Every talent has a number to tune.** No talents that are simply on or off.
  - **No talent requires one specific talent in another tier.** Hard pairings lock in build paths.
  - **At most one quest talent per spec,** early in the tree, so it pays off within the run (for example "kill 20 enemies with Frostbolt, then the upgrade activates").
- **The tier template** (Decision 30), shared by every spec:<a id="tier-template"></a>

  | Tier | When | Type |
  |---|---|---|
  | T1 | After act 1, floor 1 | Modify a core ability |
  | T2 | After act 1, floor 2 | **Learn** a utility ability |
  | T3 | After act 2, floor 1 | Modify |
  | T4 | After act 2, floor 2 | **Capstone:** learn a big ability. You can build toward it, and have it for the act 2 boss |
  | T5 | After act 3, floor 1 | Modify |
  | T6 | After act 3, floor 2 | **Mastery:** 2 upgrades for the capstone you took, plus 1 shared option (like HotS's level-20 picks) |

  Picks come at the portals from floor 1 to 2 and from floor 2 to 3 in every act, and the portal after floor 3 leads to the rest site, so each one gives something (D244). Only ★ options are offered until the mastery track exists (M6); the locked third card shows greyed out.

  **Built so far (session 25):** all six tiers, ★ options only, for Frost and Arms: 15 talents each. The 14 locked ones wait for the mastery track ([open questions §16](open-questions.md)). T6 doesn't show the upgrades of a locked capstone.

  The mastery tier is the one designed exception to the no-pairings rule above. That makes **22 talents per spec** (5 tiers × 3, plus 7 in the mastery tier), or **110 for the v1 roster**.
- **Balance tracking:** locally, record how often each talent is picked in its tier alongside the clear rate. A talent picked far more often than its siblings is a problem even if its win rate looks normal.
- **Forever flavor:** the talent screen can use Forever's "gold medal" milestones (11/16/21/31 points) as visual markers.
- **Content cost:** see the tier template above (22 per spec). A 4th option in the modify and learn tiers would add 5 more per spec.
- **Worked examples:** [specs/frost-mage.md](specs/frost-mage.md) and [specs/arms-warrior.md](specs/arms-warrior.md).

## Gear: three slots

- **Weapon:** one item covers the whole setup, whether sword and board, dual-wield, a two-hander or a staff.
- **Armor:** one main stat and **at most one effect.** No comparing affixes.
- **Trinket:** a fun **on-use** effect that takes your **Instant**. Each trinket has one limit:
  - a cooldown of a set number of turns,
  - once per battle,
  - or once per floor.
- **Quality and Temper** (Decision 41, detail in [rooms.md](rooms.md#gear-quality-and-legendaries-d41)):
  - From white to blue, each quality step adds stats.
  - At **Epic, the item's dormant effect wakes up.** It's shown greyed out in the tooltip from the start, and it's deterministic.
  - Tempering at rest sites stops at Epic.
  - **Legendaries are found** (act bosses, rare events, event chains, and Trials once they exist), **or tempered from an Epic with a rare Heart Ember.** You can wear at most one.
- **Starting gear options** are a small, capped meta unlock, mostly sidegrades. For example, Arms could start with a two-handed axe or sword and board.

**M4 (session 13):** weapon and armor only, white to blue: a weapon adds damage to every damaging hit (+0/+1/+2), armor adds max HP (+0/+6/+12) (D136, D137). The trinket slot waits for M5.

**B1 (D162):** Epic quality, +3 damage / +18 HP, with a spec-neutral dormant effect on each of the 6 items; Temper caps at Epic. 4 spec-neutral trinkets (on-use, the Instant, one limit each). The effects are drafted for the user's review before they're built. → **Settled in session 21**, below.

### The beta's item pool (session 21)

D203–D209, with D212–D219 from session 22. **Built:** everything here that Frost can use (25 items), the filter and merging. The 10 Arms-only items are built with Arms (D212). All numbers are placeholders. "Frost" and "Arms" below follow D209: resource items go to any spec with that resource, ability items to that spec only.

**Weapons**, one set per spec, with the effect that wakes at Epic:

| Weapon | For | Effect at Epic |
|---|---|---|
| Staff | Frost | Every 3rd spell that costs Mana is free |
| Wand | Frost | A kill gives back 3 Mana |
| Dagger | Frost | Hits on enemies within 2 tiles deal +3 |
| Axe | Arms | Hits on enemies below half HP deal +3 |
| Mace | Arms | Your first hit on each enemy takes 2 Move from it on its next turn |
| Sword | Arms | After you evade an enemy's attack, your next hit deals +4 |

**Armor**, the same effects in two looks:

| Frost / Arms | Effect at Epic |
|---|---|
| Robe / Breastplate | Start each fight with a 6-point shield |
| Vestments / Hauberk | +2 Move on the first turn of each fight |
| Garb / Brigandine | The first time you drop below 30% HP in a fight, gain a 12-point shield |

**Where Epics come from** (D213): Temper and merging, and from act 3 on about 1 in 10 pieces found in chests or sold by vendors.

**Trinkets**, plain or + (D204):

| Trinket | For | Effect (+ version) | Limit |
|---|---|---|---|
| Warding Charm | Both | An 8-point shield until your next turn (12) | Cooldown 6 |
| Hourglass Shard | Both | Your abilities' cooldowns drop by 2 turns (3) | Cooldown 6 |
| Trickster's Mirror | Both | Swap places with an enemy up to 4 tiles away, not bosses (6) | Cooldown 5 |
| Tidal Charm | Both | Stun an enemy up to 3 tiles away for its next turn (5); elites and bosses Stagger (D53) | Once per fight |
| Mana Ruby | Frost | Restore 5 Mana (7) | Cooldown 5 |
| Diamond Flask | Arms | Gain 4 Rage (6) | Cooldown 5 |

**How trinkets work in the game** (D216):
- It has its own button after your Instants, key **T**. Cooldowns and the once-per-fight limit start fresh each fight.
- One that would do nothing is refused: the Shard with nothing on cooldown, the Ruby at full Mana.
- After a Mirror swap, the enemy still casts the bolt or summon it had marked, from its new tile. A shot being aimed is lost (D178).
- An Echo never copies one.
- **Found** plain: a quarter of a chest's gear, and one on each vendor's shelf for 45 gold. A + is worth 80.

**Boss relics**, pick 1 of 3 or leave them for 40 gold (D205):

| Relic | For | Gain | Drawback |
|---|---|---|---|
| Ruby Slippers | Both | +2 Move every turn | −12 max HP |
| The Violet Signet | Both | Your hits deal +3 | Enemy hits deal +2 |
| Moroes' Lucky Pocket Watch | Both | Two Actions on the first turn of each fight | No Instants on the first 2 turns |
| The Blackened Urn | Both | Rest sites give you both Temper and Forage | You can no longer Rest to regain HP |
| Bottomless Vial | Frost | 2 more Mana back each turn | Start each fight at half Mana |
| Unmelting Crystal | Frost | Elites and bosses freeze with 1 less Chill | Blink's cooldown is 2 turns longer |
| Boiling Blood | Arms | Start each fight with 5 Rage | Being hit costs you 1 Rage instead of giving 1 |
| Executioner's Creed | Arms | Mortal Strike deals +8 | It costs 7 Rage instead of 5 |

**How the relics work** (D218):
- The pick comes up as the Heart falls, before the next act begins. You keep every relic you take, and none is offered twice.
- **The Violet Signet** raises an enemy's marked damage too, so what you see is what hits you.
- **The Pocket Watch** also holds back your trinket, which is an Instant.
- **The Blackened Urn:** Temper and Forage are separate clicks, in either order, and the site closes once you've had both (D219). When there's nothing left to do, Forage moves you on, so you're never stuck.
- **Bottomless Vial** starts you at half, rounded down, of your max Mana with Clearwater counted.
- **Unmelting Crystal** works in every phase of a boss. Each freeze still makes the next take 1 more Chill (D53), so an elite takes 2, 3, 4 instead of 3, 4, 5.

**New Reveries** (D206), beside the seven from M4:

| Reverie | For | Rarity | Effect |
|---|---|---|---|
| Near Miss | Both | Uncommon | After an attack misses you, +1 Move on your next turn |
| Falling Dominoes | Both | Uncommon | Damage beyond what a kill needed hits the nearest enemy within 2 tiles |
| Lucid Instant | Both | Rare | Your first kill each fight gives you another Action that turn |
| Clearwater | Frost | Common | +3 max Mana |
| Mana Motes | Frost | Uncommon | A fallen enemy leaves a mote; step on it for 4 Mana |
| Frozen Moment | Frost | Rare | A Shatter makes Blink ready again |
| Lingering Rage | Arms | Common | Carry up to 3 unspent Rage into the next fight |
| Red Harvest | Arms | Uncommon | A kill gives 2 Rage |
| Momentum | Arms | Rare | When Overpower lights up, Charge is ready again |

**The fine print** (D217):
- **An attack misses you** when an enemy's intent would have hit you as your turn began, and its turn then hits nobody. Walking away counts, and so does freezing or stunning it out of the attack. Killing it doesn't, and neither does a hit your shield soaks. Near Miss gives +1 in all, however many missed. Overpower will use the same rule.
- **Falling Dominoes** gets no gear bonus and passes nothing on from a second kill. Between two equally near enemies it takes the one with less HP.
- **Lucid Instant**'s extra Action is gone at the end of the turn.
- **A mote** stays on its tile while your Mana is full.
- **Frozen Moment** takes Blink off cooldown. It doesn't give back a spent Instant.

**Legendaries** (D207), with Epic stats; you can wear one:

| Legendary | For | Effect |
|---|---|---|
| Atiesh, Greatstaff of the Guardian (staff) | Frost | After you Blink, your next spell that turn costs no Mana or Move and is cast twice |
| Gorehowl (axe) | Arms | Mortal Strike hits every enemy beside you and gives back 1 Rage for each one hit |
| Shroud of the Last Guardian (armor) | Both | Once per act, a blow that would kill you leaves you at 1 HP, and you get an extra turn right away |

**How they work** (D207, D218):
- **The Heart Ember** takes a relic's place in 1 of 5 picks, until you've taken one, so a run has one Legendary at most. Carry it until a rest site, where Temper turns a **worn Epic** weapon or armor into the slot's Legendary. The Epic's own effect is gone. The Ember shows with your relics until then.
- **Atiesh** repeats the spell on the same target. If the first cast kills it, the second goes to the nearest enemy you can reach; with none, it's lost. Trinkets don't use it up, and it doesn't use up another free spell you have waiting.
- **The Shroud** ends the enemy phase at the blow: nothing else in that phase hurts you, and enemies yet to act lose their turn. It's ready again in the next act.

**Merging** (D208): two of the same item at the same quality become one of the next quality, anywhere between fights, for free, up to Epic. Two plain trinkets make a +. A worn item counts and stays worn. In the bag, a green + marks a piece with a match and Shift-click merges it; a find with a match has a Merge button, which works with a full bag.

## Relics

- **Run-defining passives,** found rarely: from elites, bosses, chests and vendors. They can be strange ("Your Frost Nova also plants flowers. Flowers heal you.").
- **Rarity:** 50% common, 33% uncommon, 17% rare (Slay the Spire's proven split).
- **Boss relics** are a separate pool, offered as a **pick 1 of 3**, often strong with a drawback.
- **Name:** **Reveries**: dream-memories made solid ([hub-and-story.md](hub-and-story.md#names-d46)).

**M4 (session 13):** seven spec-neutral Reveries (D141, D142); an elite offers 1 of 3, chests and the vendor carry one. Boss relic picks came in session 22.

**B1 (D162):** a boss relic pool of 6, pick 1 of 3 when the act 1 and act 2 Hearts fall; Reveries grow to about 12.

## Consumables

- **Utility only, never direct healing.** Healing stays with rations and Camping.
- **Examples:**
  - **Iron Grenade:** stun a small area.
  - **Free Action Potion:** break a root or slow.
  - **Swiftness Potion:** extra movement this turn.
  - **Scroll of Protection:** a large shield for one turn.
  - **Elixir of Fortitude:** temporary extra max HP for this fight.
- **Using one takes your Instant,** so each turn you choose between your trinket and a consumable.
- **Only the 2 belt slots can be used in combat.** Spares sit in the bag (see [core-loop.md](core-loop.md#bag-and-belt)).
- **Sources:** vendors, chests, and some spec talents (engineering flavor for Warrior, poisons for Rogue).

## Meta-progression

The rule is **variety first, with only a little capped power.** A hero on run 50 is not meaningfully stronger than on run 1; there's simply much more possible.

- **Variety unlocks:**
  - **Specs,** the biggest reward. **Frost Mage and Arms Warrior are open from the start** (D61): one ranged control spec and one simple melee spec. Subtlety, Beast Mastery and Affliction are bought with Lucidity at the Spec Altar, in any order, and the first one is cheap.
  - **Extra talent choices per tier** (see above).
  - **New items** added to the drop pools: relics, trinkets, weapons, armor and consumables.
  - **Route modifiers and biomes.**
  - **Camp features (blueprints)** and **campfire tiers.**
  - **Experiment Logs and Guardian's Notes** (story).
- **Small, capped power:**
  - starting gear options;
  - 1–2 extra belt slots;
  - bigger bags.
- **Currency:** **Lucidity** (Decision 46): each run makes you more lucid, more in control of the dream. It was "Dream Residue" in the original draft. Lucidity buys breadth (specs, items, blueprints and the capped power), not talent options.
  - **Prices** live in `Data/Balance.lua` and are tuned with the run sim and playtests (D66). Targets: the first spec unlock within 2–3 runs, and all launch content in about 40–60 runs.
- **Standard Rules** (D60): the daily seed, and any shared seed that carries the Standard Rules flag (for example `DF1-S-8F3A`), use every content pool in that data version, the baseline talent tree, no bought power and ascension 0. That makes runs identical between players. Ordinary shared seeds use your own unlocks.
- **Ascension:** about **10 stacking tiers,** unlocked after your first win. Each adds **one rule change,** such as more elites, weaker rations, pricier vendors, a smaller belt, tougher enemy movesets, or a harder final boss. Both Slay the Spire 2 and Monster Train 2 cut back to about 10 tiers.
  - **Story never needs more than ascension 5** (D64). Tiers 6–10 are pure challenge, rewarded with cosmetics or a harder version of the fourth act.

## Still open

- Drop rates.
- How long unlocks take, measured in actual playtests.
