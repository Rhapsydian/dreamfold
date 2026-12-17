# Rooms, events and route modifiers

The structure was settled live on 2026-12-07 (Decisions D37–D41 in [DESIGN.md §13](../../DESIGN.md#13-decisions)). The catalogs below are a **first draft** for review, and every number is a placeholder. This builds on [core-loop.md](core-loop.md).

## Floor anatomy (D37)

```
entry ─▶ [path fight] ─▶ [path fight] ─▶ exit (2 doors)
              │                │
         [side room]      [side room] [side room]
```

- **The required path:** entry, then **2 path fights**, then the exit. The exit unlocks once both path fights are cleared.
- **Side rooms (1–3)** branch off the path. **Each side door shows an icon** for what's behind it, so you choose with full information.
- **Each floor has 2 required fights,** plus any optional fights or elites you choose to take.
- **No stealth-skipping.** Stealth decides *how* a fight starts (the Rogue's ambush opener), not whether it happens.
- **Camping** works anywhere on the floor once the room you're in is clear (once per floor; see [core-loop.md](core-loop.md#between-fights)).

## Side rooms

| Icon | Room | What it gives |
|---|---|---|
| ⚔ | **Optional fight** | A normal fight with better loot or gold than a path fight |
| ☠ | **Elite** | A biome elite plus 1–2 helpers ([enemies.md](enemies.md)); always drops a relic |
| ▣ | **Chest** | Gold or an item. Variants: **locked** (the key drops from this floor's path fight) or **cursed** (a better item with a drawback written on the chest) |
| ✦ | **Shrine** | Choose 1 of 2 blessings for the rest of the act (see below) |
| ⚖ | **Vendor** | A shop (see below) |
| ? | **Event** | A dream-echo encounter (see below) |
| ⚑ | **Trial** *(later)* | A small challenge on the grid with a reward; uses the combat engine |

### Shrines

Each shrine offers **2 blessings, and you take 1.** A blessing lasts the rest of the act. Some examples:

- **Shrine of Elune:** +1 Move.
- **Shrine of the Arcane:** start every fight with +20 of your resource.
- **Shrine of the Earthmother:** rations heal an extra 10% of max HP.
- **Shrine of the Watcher:** your Camp Benefits also apply to the fight after next.
- **Nightmare shrine** (Corruption biomes only): a strong blessing with a written drawback, e.g. "+25% damage; corruption tiles also harm you."

### Vendors

- **Stock:** 2 gear pieces, 1 trinket, 1 relic, 2 consumables, and rations.
- **Services:**
  - **Sell:** the only place to sell (D24).
  - **Restock:** reroll the stock for gold. The price rises with each reroll.
  - **Cleanse:** remove a drawback from a cursed item or a boss relic.
- **Each vendor is a dream-echo merchant:**
  - a **goblin trader** sells cheap goods and buys back at the best prices;
  - a **Darkmoon peddler** stocks odd trinkets;
  - the **circle's quartermaster** carries an arcane-leaning stock and the occasional Experiment Log.

**Fight rooms are at most 15×11 tiles** (D67), so a whole fight fits on screen at 40 px.

**Possible later: interior walls** (the user's idea, session 10; not scheduled). Some of the larger fight rooms get walls inside them, such as +-shaped pillars. Only an occasional room has them, for variety.

- They'd block line of sight (D49) and diagonal steps past their corners (D109), so they change how fights play, not just how rooms look. Run the sims before and after.
- Placement must keep every tile reachable and leave room for enemy spots, bone piles and doorways.

## Rest sites (D40)

There's a rest site **before every act boss**, and one can also appear as a door reward. **Choose one:**

- **Rest:** restore about 40% of max HP.
- **Temper:** raise one equipped item by one quality step (see Gear quality below), or a plain trinket to its + version (D208). **This stops at Epic.** Two matching copies also merge, anywhere between fights (D208).
- **Forage:** gain **1 ration** and 1 consumable (D58), plus 1 firewood once Camping costs it (D211). If your rations are already at the cap, you get a second consumable instead.

Each choice has its own identity: Rest is the biggest heal right now, Forage is supplies you carry, and Temper is the greedy option.

## Gear quality and legendaries (D41)

**Trinkets no longer have qualities (D204):** they're plain or +. The trinket column below is kept as the original design.

| Quality | Weapon and armor | Trinket |
|---|---|---|
| Common (white) | Main stat | Base effect |
| Uncommon (green) | Main stat ↑ | Shorter cooldown |
| Rare (blue) | Main stat ↑↑ | Stronger effect |
| **Epic** (purple) | Main stat ↑↑, and **the item's dormant effect wakes up** | **A second line** added to its effect |
| **Legendary** (orange) | **A unique effect that changes how you play** | The same |

- **Every weapon and armor piece has a dormant effect,** shown greyed out in its tooltip from the start ("Epic: every 3rd hit applies a Chill"). You always know what you're tempering toward.
- **Effects are deterministic:** "every 3rd hit" or "the first spell each fight," never a percent chance.
- **Normal Tempering stops at Epic.**
- **Legendaries are found** (act bosses, rare events, event chains, and Trials once they exist), **or tempered under a special condition:**
  - **Heart Ember:** an act boss's relic pick *sometimes* (rarely) offers a **Heart Ember**, a shard of the destroyed fold Heart, in place of one of the boss relics. Taking it means giving up that relic.
  - **A Heart Ember plus Temper at a rest site turns one Epic into its Legendary form.**
  - **Event chains** (see Events) can also end in a Legendary or a Heart Ember.
  - You can wear at most one Legendary.
  - **In the beta (D207)** the Heart Ember is the only source, with a 1 in 5 chance at each Heart's relic pick until you've taken one. It's spent on a worn Epic (D218).
- **Legendaries are tied to a slot** (a legendary weapon changes your attacks), while relics are broad passives, so the two don't overlap.

## Route doors (D38)

> **Superseded, pending (D151, session 15).** Route doors are out of M4; the exit stays a single portal. The proposed replacement is a choice of biome, with an act-long modifier, at the start of acts 2 and 3 (open-questions §10). This section is kept for the reward and twist ideas.

The exit offers **2 doors.** Each door shows **one guaranteed reward**, and may carry **one twist**: a rule for that floor that adds risk. **A door with a twist pays more:** it gives a second reward, or a better version of the same one.

**Rewards:**
- a relic;
- a gold cache;
- rations (refill to cap);
- a vendor on the path;
- a rest site;
- a consumable cache;
- an item (a gear piece of the next quality up).

**Shared twists:**

| Twist | Rule for that floor |
|---|---|
| **Elite on the Path** | One path fight becomes an elite |
| **Darkness** | While exploring, sight range is halved and enemies show only within 3 tiles. Once a fight starts, every enemy in it and its intent is shown as usual |
| **Bounty** | Double gold, but enemies fight one rank higher. In act 3, where there's no rank IV, each fight gets +1 enemy instead (D62) |
| **Echoing** | A Fallen Delver hunts you and joins one fight. With no run history yet, it's a fallen circle arcanist instead (D66) |
| **Lean Times** | Rations heal half as much |

**Biome twists:**

| Biome | Twist | Rule for that floor |
|---|---|---|
| Vault of Echoes | **Haunted** | Furniture slides every round, not just when telegraphed |
| Verdant Hush | **Deep Slumber** | Every enemy starts asleep, but they all wake together at the first noise |
| Mana Rift | **Surging** | New surge tiles every round |
| Nightmare Bloom | **Rot** | Each fight starts with 30% of its tiles corrupted |

**Pity timer:** a Vendor door appears at least once per act. A rest site always comes before the act boss. Twists can stack into ascension tiers later.

## Events: dream-echo encounters (D39)

- **Every event is a character:** an echo out of a memory, with a portrait (or a fitting icon). The event offers **2–3 choices, and every outcome is stated.** Any gamble shows its odds plainly.
- **This is the main way the story reaches you during a run,** since the circle's echoes hand out Experiment Logs.
- **First drafts:**
  - **Darkmoon Fortune Teller:** pay gold for a reading. Each reading names its reward and its price ("a rare relic; your next floor has a twist").
  - **Lost Adventurer:** trade one of your bag items for one of theirs, both shown. Or give a ration, and they join your next fight as an ally for 2 turns.
  - **Circle Arcanist:** an echo of one of the circle, stuck in their own fold. Help them (lose 10 HP and stabilize the anchor) for an **Experiment Log** plus an arcane relic, or question them for lore only.
  - **Goblin Merchant's Echo:** sells one strange item at a steep price, or buys anything at double value.
  - **Wounded Sentinel:** a night elf echo. Give a ration and she leaves a **gift for the next act** (this starts a chain; see below). Or take her glaive (a weapon) and leave her be.
  - **Fountain of the Dream:** drink for +5 max HP and −1 ration, or fill a flask (a consumable), or leave.
  - **The Mirror** (rare): an echo of yourself offers to wake one item's dormant effect now, if you give up your trinket.
  - **Nightmare Whisper** (Corruption only): accept a corrupted gift (an Epic item whose dormant effect is replaced by a stronger effect with a drawback), or refuse.
- **Event chains:**
  - **How a chain works:**
    - Some events **start a chain** that continues on later floors or in later acts, like a Thunderfury quest line.
    - Once you accept, a follow-up event is **guaranteed to appear as a side room** further on, marked on its door.
  - **What a chain pays:** the end can be a **Legendary** or a **Heart Ember**, which makes chains the main way to work toward a Legendary on purpose.
  - **Limit:** only one chain can be active in a run.
  - **Biome pins (D65):** a chain whose finale needs a particular biome pins that biome for the run when you accept it. The act track shows it (for Somnaris's chain: "The Bloom calls").
  - **Example:**
    - **Act 1:** the Wounded Sentinel's gift starts *The Sentinel's Vigil*.
    - **Act 2:** her echo appears again, asking you to clear a corrupted grove (an optional elite).
    - **Act 3:** she offers *Shadowbinder's Glaive*, a Legendary weapon.
- **Trials** (later): small challenges on the grid with stated rules, such as "push 3 crates onto the runes in 4 turns" or "survive 3 rounds of falling stone," for a reward.

## Still open

- Exact rewards and numbers, how often each room appears, and gold pricing.

**M4 (session 13):** the slice's side rooms are fight, elite, chest and vendor (D140), with fight and elite rooms larger than the rest; plain chests whose find lies on the room's floor, no door icons for now, a goblin behind a wooden counter (the trade opens at the counter) with a seeded stock with Sell and no Restock (D139), Temper at the rest site (D143), and gold amounts and prices in D138. Shrines (M5) and events (M6) are out of the pool until then.
- How many events each biome needs, and the Experiment Log text (part of the story pass).
- Trial designs (after M3, when the combat engine exists).
