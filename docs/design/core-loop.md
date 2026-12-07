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
  Floor = compact rooms: 2–4 fights + 1–2 optional rooms           (3–5 min)
          → exit: choose 1 of 2 route doors with visible modifiers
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
  - The route always offers a **rest option before the act boss** (a Rest door or a shrine room).
  - Boss rewards come from a separate pool (see [progression.md](progression.md#relics)).

## Floors

- **Compact:** 3–5 rooms in a short generated layout (rooms joined by short corridors), explored freely with no turns spent. See [combat.md](combat.md#exploration) for exploring and starting fights.
- **2–4 fights per floor**, plus **1–2 optional rooms**:
  - **Shrine:** a rest or blessing.
  - **Chest.**
  - **Vendor** (see Economy below).
  - **Elite:** a harder fight that always rewards a relic.
  - **Event:** a small choice-driven encounter.
- **The exit offers two doors**, each showing the next floor's **modifiers**, such as "Verdant Hush · elite · relic reward" or "Vault · Rest."
  - The two doors must really differ in risk and reward. Two doors are a narrower choice than a branching map, so the modifiers have to carry the weight.
  - A **pity timer** stops any important door type (vendor, rest, elite) from going missing for too many floors.

## Between fights

- **HP carries over** between fights. **Resources** (mana, rage, energy) **reset** after every fight. There's no free recovery.
- **Rations** are the only real healing:
  - You eat them **out of combat only**, and each restores about 30–35% of HP.
  - You **start with 2 and can hold at most 3**. The cap stops hoarding.
  - They come from chests, fights, vendors and route rewards.
  - Rations have their own stack and don't take bag space.
  - Mages can **conjure** one per floor (a WoW nod).
- **Camping** is a light ritual, a nod to WoW: Forever's camping system:
  - **Once per floor**, out of combat, you can **Camp**: light a fire, sit (a short "Welcoming Campfire" wind-up), and eat if you want.
  - Camping grants **Camp Benefits** for the next fight, from the **camp features** you own, for example:
    - **Sharpening Wheel:** bonus damage.
    - **Mana Well:** start the fight with extra resource.
    - **First Aid Kit:** rations eaten at camp heal more.
  - Features are **meta unlocks** found as **blueprints**. **Campfire tiers** (Basic 1 feature slot → Journeyman 2 → Expert 3) are a meta upgrade path.
  - Within a run, the only decision is **when** to camp.
  - Forever's camps give buffs, not healing; healing from food is our own addition.

## Economy

- **Gold** drops from fights and chests. It is separate from the meta currency, so a run never trades survival against unlocks.
- **Vendors** appear as optional rooms and on route doors. They sell:
  - rations, consumables, trinkets, relics, weapons and armor;
  - services, such as a reroll or removing a negative effect (to be designed).
- **You can only sell at vendors.** Vendors sit along the route, so selling never means a trip back to town.

## Bag and belt

- **Bag:** 6 shared slots for spare weapons, armor, trinkets and consumables. The friction of keeping something just in case, or keeping it to sell, is deliberate and very WoW. When the bag is full, you swap something out or leave the item behind.
- **Belt:** 2 slots. These are the only consumables you can use in combat. Moving items between bag and belt, and swapping gear, happens **out of combat only**.
- **Bigger bags and extra belt slots** are meta unlocks, with a cap (Linen Bag → Mageweave Bag).

## End of a run

- **Death is permanent for that run.** Death or victory pays out meta currency, **Lucidity**, plus logs and unlocks.
- **Saving:** the run state is saved every turn (D2), and each fight's random rolls come from its own seed, so a `/reload` can't reroll an outcome.

## Pressure

- **Within a run,** pressure comes from carried-over HP, scarce rations and Camping, and the risk on the route doors.
- **Within a fight,** it comes from **the Unraveling** ([combat.md](combat.md#the-unraveling)): after about 6 calm rounds, the fold starts to come apart.
- The original draft's run-wide instability meter, Dreamshifts and the Arcane–Dream balance are dropped (Decision 47).

## Still open

- Exact floor counts per act. Rooms, events, route doors, shrines, rest sites and vendors are now in [rooms.md](rooms.md).
- The Hub: what's in it and how it's presented.
