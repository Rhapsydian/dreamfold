# Core loop

Settled in the design session on 2026-12-07 (decisions D13–D26 in [DESIGN.md §13](../../DESIGN.md#13-decisions)). Combat details are in [combat.md](combat.md); talents, gear and meta-progression are in [progression.md](progression.md).

## Who it's for

- **Fun on a long flight path, and deep enough that someone logs in just to play it.**
- A full run takes **30–45 minutes**, in pieces of a few minutes each. You can stop at any turn and pick up exactly where you left off.
- **BG3-style turn-based combat:** fewer, more meaningful decisions per turn.
- **Usually one hero.** Pet specs add a second unit, and party members may come later.
- **Not a full, deep roguelike.** Each system is simple, the depth comes from how builds combine, and there's enough of it for "just one more run."

## Shape of a run

```
Hub → pick an unlocked spec (+ starting gear option) → Run
  Run   = 3 acts × ~3 floors, an act boss at the end of each act   (30–45 min)
  Floor = a required path (2 fights) + 1–3 optional side rooms     (3–5 min)
          → exit: the portal to the next floor (route doors dropped, D151)
  Fight = full enemy intent; each turn Move + Action + Instant
          ends when every enemy is dead → loot + gold
  Between fights: eat rations; Camp once per floor; resources reset each fight
  Build: fixed talent tiers (~2 per act) + weapon / armor / trinket + relics + belt
Death or victory → meta currency → Hub unlocks
```

## Acts

- **3 acts of about 3 floors each**, each ending in an **act boss**. This replaces "8 floors + Fold Heart." Each act lets you stop at a natural point ("I'll clear act 1 before I land") and can lean toward a biome.
- **Fixed points in each act** (from Slay the Spire's act structure):
  - The first 2–3 fights of each act come from an **easier pool**, so players returning from a break don't start with a wall.
  - A **rest site** always comes right before the act boss ([rooms.md](rooms.md#rest-sites-d40)).
  - Boss rewards come from a separate pool (see [progression.md](progression.md#relics)).
- **Between acts** (D160): the next act starts at **full HP**. Rations carry over; Conjure resets per act. An ascension tier may cut the heal.

## Floors

- **Compact:** a required path of 2 fight rooms plus 1–3 side rooms, joined by short corridors and explored freely with no turns spent. Full anatomy in [rooms.md](rooms.md#floor-anatomy-d37). See [combat.md](combat.md#exploration) for exploring and starting fights.
- **2 required fights per floor**, plus **1–3 optional side rooms**, which can add more fights:
  - **Shrine:** a rest or blessing.
  - **Chest.**
  - **Vendor** (see Economy below).
  - **Elite:** a harder fight that always rewards a relic.
  - **Event:** a small choice-driven encounter.
- **The exit offers two doors**, each showing the next floor's **modifiers**, such as "Verdant Hush · elite · relic reward" or "Vault · Rest."
  - The two doors must really differ in risk and reward. Two doors are a narrower choice than a branching map, so the modifiers have to carry the weight.
  - A **pity timer** guarantees a Vendor door at least once per act.

## Between fights

- **HP carries over** between fights. **Resources** (mana, rage, energy) **reset** after every fight. There's no free recovery.
- **Rations** are the only real healing between fights. Healing from abilities only restores HP lost in the current fight ([combat.md](combat.md#hp-and-resources), D54).
- **Rations:**
  - You eat them **out of combat only**, and each restores about 30–35% of HP.
  - You **start with 2 and can hold at most 3**. The cap stops hoarding.
  - They come from chests, fights, vendors and route rewards.
  - Rations have their own stack and don't take bag space.
  - Mages can **Conjure** once **per act** (a WoW nod, D57): a free Eat at half a ration's heal that uses no ration (D168).
- **Class perks (D57):** every class gets one small out-of-combat perk of about that size, each a WoW nod. Mage's is Conjure. Others are designed with their specs, for example Hunters forage better, Rogues open locked chests, and a Priest's Rest heals a little more. Arms' is **Battle Shout** (D210): once per act, +2 damage on every hit for one whole fight.
- **Camping** is a light ritual, a nod to WoW: Forever's camping system:
  - **Once per floor**, out of combat, you can **Camp**: light a fire, sit (a short "Welcoming Campfire" wind-up), and eat if you want.
  - Camping grants **Camp Benefits** for the next fight, from the **camp features** you own, for example:
    - **Sharpening Wheel:** bonus damage.
    - **Mana Well:** start the fight with extra resource.
    - **First Aid Kit:** rations eaten at camp heal more.
  - Features are **meta unlocks** found as **blueprints**. **Campfire tiers** (Basic 1 feature slot → Journeyman 2 → Expert 3) are a meta upgrade path.
  - **Warm Glow** is the default feature that everyone owns (D59): the next fight starts with a shield worth about 10% of max HP. It fills the Basic slot until you own a blueprint, and stays selectable after that. That way Camping teaches itself on the first run.
  - Within a run, the only decision is **when** to camp, until firewood.
  - **Firewood (D211; built with the first camp features):** Camping stays once per floor, the boss antechamber included, and costs wood: **1 for each camp feature you light**, up to your campfire tier's slots. You start with 1 and hold at most 3, in a stack of their own. About 3 turn up an act, from chests, vendors (about 10 gold), side rooms and Forage.
  - Forever's camps give buffs, not healing; healing from food is our own addition.

## Economy

- **Gold** drops from fights and chests. It is separate from the meta currency, so a run never trades survival against unlocks.
- **Vendors** appear as optional rooms and on route doors. They sell:
  - rations, consumables, trinkets, relics, weapons and armor;
  - services, such as a reroll or removing a negative effect (to be designed).
- **You can only sell at vendors.** Vendors sit along the route, so selling never means a trip back to town.

**M4 (session 13):** gold from fights (8–12, side fights double, elites 25) and chests (20–30), spent at the vendor (D138, D139). Numbers in `Data/Balance.lua` (`economy`).

## Bag and belt

- **Bag:** 6 shared slots for spare weapons, armor, trinkets and consumables. The friction of keeping something just in case, or keeping it to sell, is deliberate and very WoW. When the bag is full, picking something up opens a **swap panel** (D66): the new item beside your 6 slots, each showing its sell value. You swap, drop or leave it. A dropped item stays on its tile until you leave the floor, so dropping something, selling at that floor's vendor and coming back for it is allowed: it's ordinary WoW bag juggling.
- **Belt:** 2 slots. These are the only consumables you can use in combat. Moving items between bag and belt, and swapping gear, happens **out of combat only**.
- **Bigger bags and extra belt slots** are meta unlocks, with a cap (Linen Bag → Mageweave Bag).

**M4 (session 13):** the 6-slot bag is in, with Sell at vendors (D137); the belt waits for consumables (M5).

## End of a run

- **Death is permanent for that run.** Death or victory pays out meta currency, **Lucidity**, plus logs and unlocks.
- **Abandoning a run** (pause menu, with a confirm step) counts as dying on the current floor, with normal Lucidity (D66). Landing mid-run shouldn't feel punished.
- **The death and victory screens open on your character coming back through the Slumbering Gate's portal** (D66, D152): they fall out of it and land, then cry after a death or cheer after a win. Then the summary slides in: what killed you and with which intent, the floor reached, Lucidity, mastery progress, Logs and Notes found, the seed and the share line. A victory adds the text for the ending tier.
- **Saving:** the run state is saved every turn (D2), and each fight's random rolls come from its own seed, so a `/reload` can't reroll an outcome.

## Pressure

- **Within a run,** pressure comes from carried-over HP, scarce rations and Camping, and the risk on the route doors.
- **Within a fight,** it comes from **the Unraveling** ([combat.md](combat.md#the-unraveling)): after a calm stretch (6 rounds in a normal fight, 8 against an elite), the fold starts to come apart.
- The original draft's run-wide instability meter, Dreamshifts and the Arcane–Dream balance are dropped (Decision 47).

## Still open

- ~~Exact floor counts per act~~ → **D93:** 3 floors per act (6 path fights), then the rest site and the boss. Rooms, events, route doors, shrines, rest sites and vendors are now in [rooms.md](rooms.md).
