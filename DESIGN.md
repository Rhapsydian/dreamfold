# Dreamfold of Karazhan — Design Document

> A free, fan-made, non-canon turn-based roguelike that runs as an add-on inside **World of Warcraft: Forever**.
> Not affiliated with or endorsed by Blizzard Entertainment.

**Status:** Pre-production draft · **Target client:** WoW: Forever (modern UI/API, Classic-era art) · **Secondary:** none planned for v1

---

## 1. Pitch

Deep beneath Karazhan, Medivh once began an experiment: a way to reach the minds of the leaders of his day through dreams. He abandoned it and sealed it away. After his death, a circle of arcanists found it and tried to finish it by braiding **arcane magic** into the **Emerald Dream**. Every attempt tore loose a small, unstable *dreamfold*: a pocket dimension stitched together from memories, nightmares and raw mana. The work was abandoned and sealed away a second time. It didn't stay sealed.

The player dives into these dreamfolds as a hero built on a WoW: Forever class and spec. Each fold is a procedurally generated, turn-based dungeon. Folds are unstable: the longer you stay, the more they warp. Clear enough of them and you piece together what the circle was trying to do, why they stopped, and what Medivh was really after.

**Design pillars**

1. **Downtime-friendly.** A floor takes 3–5 minutes. You can stop at any turn, and the game pauses itself when real combat starts.
2. **Your class, reimagined.** Every spec should feel like its WoW: Forever counterpart within a few turns, while working as its own grid-based system.
3. **Dreams are allowed to be strange.** The non-canon, dream-logic framing justifies odd monster mixes, random rule changes and surreal layouts.
4. **Classic look.** Classic-era art, sounds and UI style throughout, plus custom art where Classic assets don't cover something.

---

## 2. Platform & constraints

### 2.1 Target client: WoW: Forever

- Forever uses the **modern mainline UI architecture** (about the 12.1.5-era API), not the legacy Classic Era API. Use modern add-on references and code patterns.
- **Interface number: `16001`** (confirmed by the M0 probe on client 1.60.1, build 71309). Recheck it with `/dump select(4, GetBuildInfo())` after each Forever patch. Don't copy retail's number.
- **Midnight-era combat restrictions** almost certainly apply. They don't matter here: Dreamfold never reads live combat data. All game logic is self-contained.

### 2.2 Asset availability (the main risk)

The Forever client doesn't necessarily ship the same art files as retail, and some content is deliberately kept out of the client. **No asset may be assumed to exist.**

Rules:

- **Classic-era art first.** Original-era spell and item icons, original zone textures (Deadwind Pass, Duskwood, Moonglade, Ashenvale, Felwood), original creature models and Classic UI art.
- **All asset references go in one registry** (`Data/Assets.lua`). No raw file IDs or paths anywhere else in the code.
- **The registry is hand-curated (Decision 10).** Keys carry meaning (`spec.mage.frost`, `frame.dialog.border`) and are added when the feature that uses them is built. `Tools/check_assets.lua` checks every candidate against the inventory offline, so typos are caught without restarting the client.
- **Every entry has a fallback**, ending with a bundled custom texture that is guaranteed to exist.
- **Check at load time, with signals that actually work in Forever** (measured in M0):
  - `Texture:SetTexture()` returns true, and `IsObjectLoaded()` reports loaded, **even for files that don't exist**. Neither can be trusted.
  - Setting a texture **by path** and reading `GetTextureFileID()` works: a real path resolves to its file ID, a missing one to nothing. Icons and Classic UI art can be checked this way.
  - Ground tilesets don't resolve by path, so tiles are referenced by file ID and were verified by eye in M0.
  - For creatures, `GetModelFileID()` after `SetDisplayInfo()` returns nothing for a missing display.
  - Sounds can't be checked: `PlaySoundFile` reports success for nonsense file IDs, and paths don't play at all.
  On failure, the registry moves down the fallback chain and logs the miss.
- **The verified inventory** from M0 is `Tools/AssetInventory.lua` (generated, reference only, never loaded by the add-on; moved there from `Data/` in M1), with the summary in `Tools/probe_report.md`.
- **Signature visuals are custom art.** Dream and arcane biome tilesets and the instability effects ship with the add-on, so the game's identity can't be broken by a client update.

### 2.3 Add-on platform limits

| Area | Limit | How we handle it |
|---|---|---|
| Persistence | `SavedVariables` is written only on logout or `/reload`; a crash loses unsaved progress | The live run state sits in the saved table and is updated every turn, so `/reload` or logout saves the exact current turn. A crash reverts to the last reload or logout. Tell the player in the UI ("Progress saves when you log out or /reload") |
| File & network access | None | Everything ships in the add-on folder |
| Combat | Changing bindings is blocked in combat; frames may be fine, but auto-pausing is better behavior | Auto-pause and hide on `PLAYER_REGEN_DISABLED`; release override bindings first |
| Input | Must not steal movement keys from the player | Capture keys only while the game window has focus; release override bindings on hide |
| Language | Lua 5.1 sandbox | Turn-based means no per-frame logic; `OnUpdate` only for animation |
| Updates | The client refuses add-ons with an outdated interface number | Bump the TOC each major patch; keep game data separate from API calls |

### 2.4 Policy

- Free, with no paid tiers, paywalled content or premium unlocks.
- Content stays within the game's **ESRB "T"** rating.
- Clearly labeled as fan-made and non-canon, in the add-on description and on the title screen.

---

## 3. Setting & story

### 3.1 Timeline fit

Forever takes place in an early "Year 1," in its own continuity. In that period:

- **Karazhan** is abandoned and haunted, and players haven't been inside. That makes a sealed under-vault of forgotten experiments plausible.
- **The Emerald Dream** is in trouble. The Nightmare is spreading, corrupted dragons are crossing into Azeroth, and druids are worried.

### 3.2 Medivh's abandoned experiment

Before the First War, Medivh worked on a way to reach other minds through dreams: to counsel, or influence, the leaders of his day from his tower. (Canon already shows he could link minds at a distance; Gul'dan fell into a coma when Medivh died.) Medivh abandoned the experiment and sealed it beneath Karazhan.

- Medivh is **backstory only**. He never acts as a living character in the story. He appears as **dream-echoes** (distorted memories, clearly presented as unreal) and in rare, fragmentary **Guardian's Notes**.
- Canon Karazhan already replays echoes of Medivh's past, which makes a tower whose memories leak into a dream a natural fit.

### 3.3 The circle

A small circle of (fictional) arcanists found the sealed experiment after Medivh's death and tried to finish it. They believed the Dream's power to reshape reality could be bound into stable arcane constructs. Every attempt produced a fold that slowly collapsed. They are the main story voice.

- Story is told through their **Experiment Logs**, found mostly through dream-echo events, the circle's quartermaster and boss rewards ([hub-and-story.md](docs/design/hub-and-story.md#the-story-during-a-run)).
- No other canon characters appear as story drivers. Canon figures may appear only as dream-echoes.
- **Two-layer reveal:**
  1. Why the circle failed: the folds aren't only collapsing; the Nightmare is leaking into them.
  2. The deeper secret: what Medivh was really reaching for, and what reached back through him.
- **The host, Arcanist Merrow Vale,** is the circle's last survivor. She is secretly **Somnaris, a green dragon** who joined the circle in mortal form. Her secret is hinted at in the logs and revealed through her own event chain. That is layer 1. **Layer 2 is the true ending:** collect every Guardian's Note to open a fourth act, where Medivh's echo is the final Heart. Full detail, including the Hub (the Slumbering Gate) and the names, is in [hub-and-story.md](docs/design/hub-and-story.md) (Decisions 42–46).

### 3.4 Race, faction and class

- Any character can play **any spec it has unlocked**. The real character's class doesn't limit the roster.
- **Race** shows through the player portrait (`SetPortraitTexture(tex, "player")`); the hero in the fold looks like you.
- **Faction** adds small text touches only: a Hub greeting and a few variant dream-echo lines. No faction-specific content.
- **No racials.** No race or faction gives a mechanical effect.

---

## 4. Core loop

> **Detailed design lives in `docs/design/`** (Decision 26): [core-loop.md](docs/design/core-loop.md), [combat.md](docs/design/combat.md), [progression.md](docs/design/progression.md), and [research-notes.md](docs/design/research-notes.md) for the prior art and Forever facts behind them. This document keeps the overview and the decision log (§13).

The core loop was reworked in the design session on 2026-12-07 (D13–D26):

```
Hub (the Slumbering Gate) → pick an unlocked spec (+ starting gear option) → Run
  Run   = 3 acts × ~3 floors, act boss each                (30–45 min)
  Floor = a required path (2 fights) + 1–3 optional side rooms (3–5 min)
          → exit: the portal to the next floor (route doors dropped, D151)
  Fight = BG3-style turns (Move + Action + Instant), full enemy intent
  Between fights: rations (the only healing), Camp once per floor
  Build: fixed HotS-style talent tiers + weapon / armor / trinket + relics + belt
Death or victory → Lucidity + logs + unlocks → Hub
```

- **Who it's for:** fun on a long flight path, and deep enough that someone logs in just to play it. It's not a full, deep roguelike.
- **Saving:** the run state is updated every turn. After `/reload` or a relog, the run resumes at the exact turn you left it. A client crash or force-quit reverts to your last reload or logout; that's accepted and documented (D68), and the cog menu's **Save & Reload UI** reloads for you (D153). Reloading doesn't reset a floor, so it can't be used to escape a losing fight. Each fight's rolls come from its own seed.

---

## 5. Dungeon generation

### 5.1 Grid & floor shape

- Tile grid with **40 px tiles** (D67): about 16×12 tiles visible, with the camera following you while exploring. **A fight room is at most 15×11,** so a whole fight is always on screen. Floors are **compact**: a required path of 2 fight rooms plus 1–3 side rooms, joined by short corridors (Decisions 15 and 37, [core-loop.md](docs/design/core-loop.md#floors)).
- **Floor layout (built in M2):** entry room → fight → fight → exit room in a row, joined by 1-wide L-shaped corridors, with 1–3 side rooms hanging above or below the path rooms. Every room meets its corridor at an explicit **doorway tile**, since fights start on the threshold (D52). Side rooms show their D37 icon (fight, elite, chest, shrine, vendor, event) on their doorway. The exit opens once both path fights are cleared. `Tools/dump_floor.lua <seed>` prints a floor as ASCII.
- **Field of view (D77):** line of sight runs center to center (D49). Corridors light within 4 tiles. A room lights whole while you stand on its doorway or inside it; a room glimpsed diagonally through a door shows only the tiles in line of sight. Explored tiles stay dimmed. The Darkness twist (M4) is a 3-tile radius with no whole-room lighting.
- **Camera (D79):** follows you with a dead zone (it moves once you leave the middle third), clamped to the floor's edges, and glides there over 0.4 s with an ease-out. A new floor, a resize or opening the window snaps instead. A bigger window shows more floor (D75).
- Generation: room placement as the base, then a **biome pass** that adds features. The original **dream pass** (instability modifiers) is dropped (§6). The fight generator rejects fights the player has no answer to ([combat.md](docs/design/combat.md)).
- **Seeded RNG.** Every run has a seed, shown to the player, so runs can be shared and bugs reproduced. Use a custom PRNG, not `math.random`, so results are identical across clients. **Built as L'Ecuyer's combined generator** (`Core/RNG.lua`), not xorshift: xorshift needs bit operations, which the offline Lua 5.1 lacks, and the combined generator works in plain doubles everywhere. A floor's seed is `<run seed>/<floor index>`, so a floor regenerates exactly from the saved run.
- **Ground rendering (Decision 1, prototyped in M0 with `/probe ground`):**
  - **Continuous ground.** Each tile shows its own piece of a ground texture laid over the whole floor: wrap mode `REPEAT`, with texture coordinates from the tile's grid position. The texture **repeats every 4 tiles**. Squeezing a whole texture into each tile repeated the pattern every tile and looked wrong.
  - **Grid overlay:** one repeating texture over the whole floor, **soft dark at 60%**: a rounded rim that darkens toward each tile's edge, clear in the middle. It's our own art (`GridSoftDark.tga`, 64 px), so it ships with the add-on.
  - Walls use the biome's rock texture, darkened with a vertex color.
  - **Which tiles each biome uses is decided per biome when it's built** (the Vault in M2–M4, the others in M7), with the same in-client picker. The Vault uses Karazhan's indoor floor and wall textures, verified in M0b (D87).

### 5.2 Biomes

**Each act draws from its own biome pool** (Decision 31): act 1 from **Memories**, act 2 from **Dream or Arcane**, act 3 from **Corruption**. The three biomes are rolled at the start of a run, shown, and fixed. Every biome has the shared six types, 2 signature enemies, a mechanic, elites and a boss (Decision 32). Rosters, the pools and the biomes still waiting on the second probe round (Frozen Reverie, Ashen Memory, Drowned Memory, Primordial Dream, Blighted Echo) are in [enemies.md](docs/design/enemies.md). The table below is the original four, and its mechanics have since been reworked there.

| Biome | Feel | Main art sources (Classic-era first) | Signature mechanic |
|---|---|---|---|
| **Vault of Echoes** | Karazhan's ruined halls and libraries | Deadwind/Karazhan-exterior and Duskwood stone, candles, books | Haunted furniture; ghostly echoes of past runs |
| **Verdant Hush** | Peaceful Emerald Dream glades | Moonglade and Ashenvale foliage, nature icons | Regrowing tiles; sleeping enemies that wake on noise |
| **Mana Rift** | Fractured arcane space | Arcane spell icons, custom rift tiles | Teleport pads; mana surges that empower everyone, enemies included |
| **Nightmare Bloom** | Dream corruption | Felwood and Duskwood blight, shadow icons | Spreading corruption tiles; enemies get stronger on corruption |
| **Stitched Fold** (rare) | Pieces of the other biomes glued together | Mix of all of the above | Rooms switch biome rules |

### 5.3 Monsters

- Monsters are defined by **behavior archetypes**, with art assigned per biome. The archetypes, intent and encounter sizes are in [combat.md](docs/design/combat.md).
- Display:
  - **Panels** (player, targeted monster, NPC and dream-echo dialogue) use real portraits: the player's own portrait, plus live model frames for creatures.
  - **On the grid**, creatures are **static portraits** from `SetPortraitTextureFromCreatureDisplayID` (Decision 1). The client renders them at runtime, so nothing of Blizzard's is shipped. They come out as round, head-and-shoulders tokens and cost almost nothing to draw. Live models aren't used on the grid; 8 of them cost 16% of the frame rate in M0.
  - **Fallback:** a custom archetype token tinted by biome, only for a display that fails to render. Spell and item icons aren't used for creatures.
- Dream logic justifies mixing creatures from anywhere in the original world.
- **Act bosses** end each of the 3 acts, with phases and a telegraphed attack pattern. Bosses are designed in [enemies.md](docs/design/enemies.md) (D34, D35).

---

## 6. Signature systems

> **Resolved (Decisions 14 and 47).** The run-wide instability meter, Dreamshifts and the Arcane–Dream balance from the original draft are **dropped**. Instability returns as **the Unraveling**, which applies inside each fight: after its calm rounds run out (6 in a normal fight, 8 against an elite; bosses use their phases, D56), a fight starts to unravel with escalating, telegraphed dream effects, and it resets every fight. In the story, combat and strife weaken the fabric of a fold. Run-level pressure comes from HP carry-over, rations and the route doors. Door twists took over the Dreamshifts' job, and the act pools took over the Arcane–Dream balance's job of weighting biomes. Detail is in [combat.md](docs/design/combat.md#the-unraveling). The original text below is kept for reference only.

### 6.1 Instability

The main pressure mechanic, standing in for a classic roguelike's hunger clock.

- An **Instability meter (0–100)** rises each turn, and faster from some actions (heavy arcane abilities, opening rifts).
- Thresholds trigger **Dreamshifts**, rolled from a weighted table:
  - 25: a cosmetic shift (palette tint, ambient sound)
  - 50: a minor rule change (for example, healing reversed for 10 turns, or walls become walkable for one turn)
  - 75: a major shift (part of the map regenerates; new spawns)
  - 100: **Collapse.** The floor starts falling apart; get to the exit or take escalating damage.
- Taking the floor exit lowers instability by a set amount, so going fast is rewarded and lingering is a risk you choose.
- Some items and talents use instability as a resource ("spend 20 instability: …").

### 6.2 Arcane–Dream balance

- A run-wide slider from **Arcane ←→ Dream**, moved by the player's choices: path picks, relics, which shrines you use.
- It weights biome rolls, the loot table and Dreamshift types.
- Specs have soft affinities (Mage and Warlock lean Arcane; Druid and Shaman lean Dream). Matching your affinity gives a small bonus. It's a nudge, not a requirement.

### 6.3 Experiment Logs and Guardian's Notes

- Collectible lore pages. Experiment Logs are the circle's records, found mostly through dream-echo events, the circle's quartermaster and boss rewards.
- **Guardian's Notes** are Medivh's own fragments: much rarer, and they carry the deeper reveal (§3.3).
- Read in the Hub's Archive. Some open new Reverie pools or event chains.

---

## 7. Classes & specs

### 7.1 Scope

WoW: Forever has **9 classes and 27 specs**, using the Classic talent-tree names, with Forever's reworks. Dreamfold reproduces the *feel* of each spec using its **own** ability and balance data. It never reads the player's real spellbook.

**v1 launch roster (5 specs), chosen to cover very different playstyles:**

| Spec | Core fantasy on the grid | Main mechanic |
|---|---|---|
| **Arms Warrior** | Hard-hitting melee duelist | Rage from landing hits; making attacks miss lights up Overpower; big finishers (D200) |
| **Frost Mage** | Ranged control | Slows, freezes, shatter bonus against frozen targets |
| **Subtlety Rogue** | Stealth and positioning | Stealth on the grid; bonus from behind and from stealth; combo points |
| **Beast Mastery Hunter** | Two-unit tactics | A pet acting as a second, semi-autonomous unit; focus fire |
| **Affliction Warlock** | Attrition | Stacking damage over time; drain to sustain; life-for-mana trade |

**Spec designs** live in `docs/design/specs/`. [Arms Warrior](docs/design/specs/arms-warrior.md) is designed (session 21). [Frost Mage](docs/design/specs/frost-mage.md) is built in part and is the template: 4 starting abilities (3 core and 1 movement), the shared six-tier talent template, and a worked example fight.

**Beast Mastery pet (Decision 3):**

- The pet acts on its own, right after the player and before enemies. Its default behavior reuses the *Brute* archetype from `AI.lua`.
- **Stances** on the ability bar: **Attack** (focus the hunter's target), **Guard** (stay next to the hunter and intercept anything that gets adjacent), **Hold** (stay on this tile, for body-blocking a corridor). Changing stance is a free action, once per turn.
- **Pet abilities** use the hunter's Action or Instant, cost **Mana** (Forever Hunters use Mana, not Focus), and depend on where the pet is: **Kill Command** (an immediate extra pet attack, with a bonus if the target is adjacent to both the hunter and the pet) and **Intimidate** (a stun, only if the pet is already in reach).
- **Revive Pet** takes 2 turns and costs Mana.
- Forever hooks to build on: each pet family has a unique ability, the new Fox family, and Summon Hawk ([research-notes.md](docs/design/research-notes.md#1-wow-forever)).

**Later waves:** the other 22 specs, in rough priority order: Fire Mage, Feral Combat Druid, Retribution Paladin, Shadow Priest, Elemental Shaman, Combat Rogue, then the rest.

**Tank and healer specs in a solo game** need a reinterpretation (deferred until after v1, D74; see Decision 8 in section 13):

- *Tanks:* durability, damage reflection, controlling where enemies stand (taunt pulls them in; shields block corridors).
- *Healers:* sustain plus a **summoned ally or dream-echo companion** they keep alive and empower.

### 7.2 Spec data model

Each spec is a data file, not code:

```lua
Dreamfold.Specs["MAGE_FROST"] = {
  class = "MAGE", name = "Frost",
  resource = { kind = "MANA", max = 100, regen = 5 },
  baseStats = { hp = 60, move = 4 },
  abilities = { "FROSTBOLT", "ICE_LANCE", "FROST_NOVA", "BLINK" },  -- 3 core + 1 movement (D29)
  talentPool = "MAGE_FROST_TALENTS",
  icon = "spec.mage.frost",          -- asset registry key, never a raw ID
}
```

- **Abilities** are data, with targeting shape, range, cost, cooldown in turns, effects and an icon registry key.
- **Icons** use Classic-era spell icons where available (Frostbolt, Fireball, Sinister Strike and so on), through the asset registry.
- **In-run talents:** a fixed, HotS-style tree per spec: about 6 tiers per run and 3 choices per tier once unlocked, including a capstone tier and a mid-run tier that teaches a new ability (Decision 16, [progression.md](docs/design/progression.md#talents-heroes-of-the-storm-style)).
- Every spec has at least one positioning Instant (Blink, Charge, Shadowstep).

### 7.3 Spec identity checklist

Every spec has to pass this before it ships:

- [ ] Recognizable within 3 turns by someone who plays that spec in Forever
- [ ] A unique resource or mechanic on the grid
- [ ] At least one meaningful positioning decision per fight
- [ ] Clears act 1 with basic play; act 3 requires knowing the spec's mechanics
- [ ] Fits the **Instant budget** (D73): 1 Instant in the starting kit (the movement ability; one that exists only when lit, like Overpower, doesn't count, D201), at most 2 more from talents, capstone Instants once per fight

---

## 8. Combat

Full detail is in [combat.md](docs/design/combat.md).

- **Turn model (Decision 13):** a BG3-style hybrid. You explore freely, and initiative starts when enemies spot you. Each turn is **Move + Action + Instant** (Decision 18).
- **Full intent (Decision 19):** every enemy shows what it will do, who it targets and where, and hovering previews outcomes before you commit.
- **Attrition (Decision 20):** HP carries over, resources reset every fight, and rations are the only healing.
- **Damage model:** small integers, kept readable (5–60 range in the early game). Armor is flat reduction. Crits are mechanic-driven (shatter, stealth) rather than mostly random.
- **Death:** permadeath for the run; meta-progression carries over.

---

## 9. Items & progression

Full detail is in [progression.md](docs/design/progression.md) and [core-loop.md](docs/design/core-loop.md).

### 9.1 In run

- **Gear (Decision 17):** 3 slots. The **weapon** is one item for the whole setup; **armor** has one stat and at most one effect; the **trinket** is an on-use **Instant** with a cooldown or a once-per-battle or once-per-floor limit. Classic-style quality colors. **At Epic an item's dormant effect wakes up.** Tempering at rest sites stops at Epic. Legendaries are found, or tempered with a rare Heart Ember (Decision 41).
- **Relics:** run-defining passives that can be strange ("Your Frost Nova also plants flowers. Flowers heal you."). Rarity split 50/33/17, plus a boss-relic pool. Called **Reveries** (Decision 46).
- **Consumables (Decision 23):** utility only, never healing. Only the 2 belt slots can be used in combat, and using one takes your Instant.
- **Bag (Decision 24):** 6 shared slots for spare gear and consumables. You sell at vendors only.
- **Economy (Decision 22):** gold and vendor rooms. Gold is separate from the meta currency.
- **Rations and Camping (Decisions 20, 25):** rations (start 2, cap 3) are the only healing. You can Camp once per floor to get Camp Benefits from your camp features.

### 9.2 Meta (Decision 21)

- **Variety first:** unlock specs, a 3rd talent choice per tier, new items in the drop pools, route modifiers, biomes, camp-feature blueprints and campfire tiers.
- **Small, capped power:** starting gear options, 1–2 extra belt slots, bigger bags.
- **Ascension:** about 10 stacking rule-change tiers after your first win.
- **Currency:** **Lucidity** (Decision 46; was "Dream Residue" in the original draft).
- **Experiment Logs** and a **Bestiary** fill in as you play.
- **Run history** stores the last 20 runs (seed, spec, depth, cause of death).

### 9.3 Daily seed (M9)

- The daily seed is a hash of the **UTC date** (from `GetServerTime`, D70) and the **content data version**. The seed string carries the version (for example `DF1-8F3A`), so players on different add-on versions can see that they aren't playing the same run.
- Any unlocked spec can play it.
- It uses **Standard Rules** (D60): every content pool in that data version, the baseline talent tree, no bought power and ascension 0, so everyone plays the same run.
- Your first attempt each day is your result; later attempts are marked as practice. This is only enforced locally.
- A **share line** is plain text you copy and paste into chat yourself, for example `Dreamfold Daily 12-06: Frost Mage · Floor 7 · slain by Nightmare Bloom Warden · seed DF1-8F3A`. There's no add-on messaging code.
- A guild or party leaderboard over add-on messages is deferred until after v1.

---

## 10. UI & UX

### 10.1 Layout (default about 900×600, resizable, movable) (D55)

The block layout was settled in the design review. Pixel sizes, frame art and the bag pane's look belong to M1's own plan.

```
┌───────────────────────────────────────────┬────────────────────┐
│ Act 1 · Floor 3 · Hush                    │ YOU                │
│                                           │ HP ▓▓▓▓▓│░ ceiling │
│          Dungeon grid (room view)         │ Mana ▓▓▓░          │
│          intents drawn on tiles,          │ Move ▸ Action ▸ Inst│
│          numbered by enemy order          │ (pet mini-panel)   │
│                                           ├────────────────────┤
│                                           │ TARGET             │
│                                           │ portrait · name    │
│                                           │ HP ▓▓▓▓░  Resolve ●●│
│                                           │ Intent: Charge ③   │
├───────────────────────────────────────────┼────────────────────┤
│ [1][2][3][4][5][6] │ Trinket │ Belt [a][b] │ LOG (scrolling)    │
│ How to use the picked ability  [End Turn] │                    │
└───────────────────────────────────────────┴────────────────────┘
  Bag (6 slots) + gear: a toggle pane (B) that slides over the right column
```

- **The grid is on the left,** because it's what you read first. The right column is reference you glance at.
- **The right column runs YOU, then TARGET, then the log** (session 16, D154: the floor map panel was dropped; gold and rations sit at the foot of YOU). You check your own state (turn pips, mana) every turn.
- **The bottom bar is the player's controls** (D154): ability, trinket and belt icons, Eat, Camp, Conjure and Gear as icons right-aligned outside a fight, Undo Move and End Turn in a fight, and one line telling you how to use the picked ability.
- **The top strip** shows where you are. (Its Unraveling bar is set aside with the Unraveling, D156.)
- **The window** uses WoW's modern portrait frame by default, and every panel shares one flat skin (D155); `/dreamfold chrome classic|refined|modern` switches.
- **The health bar shows the fight's healing ceiling** (D54). The target shows its Resolve pips (D53).
- **The bag and gear** are a toggle pane, because they're mostly used between fights.
- **A pet gets a mini-panel** under YOU.
- **A "mirror layout" setting** puts the column on the left. It only flips anchors, so it's built in from M1.
- Render cost is light: static textures and FontStrings, with no live models beyond the target portrait.
- **Tiles are 40 px by default** (UI scale 32 / 40 / 48), and a fight room (at most 15×11) always fits (D67).
- **Grid layers, bottom to top** (D67):

  | Layer | What it shows |
  |---|---|
  | Ground | Dimmed, with a soft grid |
  | Tile state | Corruption, ice, surge tiles: a colored wash plus a texture pattern |
  | Telegraph | A bold outline and hatching on target tiles; each threat has its own outline style |
  | Unit | Portrait in a ring: red for hostile, green for friendly, gold for elites and bosses |
  | Badges | At most 2 per unit, at the tile corners: the intent icon (top) and a stack counter (bottom) |

- **Shape and pattern carry meaning, never color alone** (solid, dashed and hatched telegraphs; snowflake Chill pips), so the board is colorblind-safe by default.
- **Holding Alt is inspect mode:** everything dims except the hovered unit and its threat area, with a full tooltip. Anything that doesn't fit on a tile lives there.
- **The glance test** (M4 playtest): can you say who hits you next within 3 seconds?
- Classic-style frame art (dialog borders, parchment and stone backgrounds) through the asset registry.
- Tooltips use `GameTooltip` so the add-on feels native.

**The fight UI as built (M3, 2026-12-08).** `UI/Fight.lua` is the controller (commands, log, targeting, playback), `UI/FightPanels.lua` the ability bar, YOU, TARGET and the Unraveling bar, `UI/FightHover.lua` the previews; `GridRenderer` draws the fight layers. The UI only reads the fight and sends commands; the game decides everything.

- **The board:**
  - Reachable tiles get a faint blue wash while Move remains; click one to walk there (undo with Backspace).
  - Every enemy shows its intent badge (icon, damage, acting order) and a thin HP bar; Chill or Resolve pips sit at the bottom.
  - Telegraphs: bolt tiles in red, with a lighter wash over each bolt's tracking zone (D85), the tile a melee enemy will stop on in orange, **with a line along its route** from the enemy to that tile, and next round's collapse or echo in violet (D84).
  - Each mark has its own icon as well as its color.
- **Abilities:**
  - Press 1–4 or click a bar button, then click a highlighted target. Frost Nova casts on a second press or a click on yourself; right-click cancels.
  - With nothing picked, clicking an enemy Frostbolts it (Ice Lance if it's Frozen).
  - Bar buttons grey out without Mana or on cooldown, and their tooltip names the slot (Action or Instant).
- **Panels:**
  - **YOU:** HP with the healing-ceiling marker (D54), Mana, and the Move / Action / Instant pips, greyed once spent.
  - **TARGET:** portrait, name, type, HP, Chill or Resolve, intent in words and acting order. It shows the hovered enemy, else the last one hovered or picked with Tab or a click (D185), else the one acting first.
  - **The top strip:** ~~"Calm N" with pips, then "Unraveling"~~: hidden while the Unraveling is set aside (D156).
  - **The log:** a scrolling column (mouse wheel), the last 100 lines.
- **Previews and threat (D84):**
  - Hovering a target with an ability picked shows the outcome on the board (pale lost HP, a skull on a kill, Frozen, changed intents) and in TARGET.
  - Hovering an enemy shows its threat zone and the default click's outcome; holding Alt dims everything else and adds its stats.
  - Hovering a Move or Blink tile plays the enemy phase after that move: the tooltip says who would hit you there and for how much, and harmless enemies' badges fade.
  - Every preview is `Combat.Preview`, cached until the fight changes.
- **Playback:** every command plays back from its events after the game has resolved it.
  - Moves take 0.14 s a tile and hits about 0.35 s, with the tile flashing and the damage floating.
  - Frostbolt, Ice Lance and casters' bolts fly to their tile first; Nova rings you in frost; Blink fades you out and in.
  - Your own playback finishes at once on your next input, which then goes through.
  - The enemy phase locks input; End Turn reads "Skip" and skips it.
  - The speed setting (Normal / Fast / Instant) stays in M4 (D72).
- **End Turn safety** (D72): with your Action unused, End Turn asks for a second press.
- **The act 1 boss (D123):** a 2×2 token with a gold ring. There is no calm bar in his fight. When he's the TARGET, his kind line reads "Boss · Phase N of 3" and his HP bar has a mark at each phase change (session 16, D154; this was a bar in the top strip before), and his name takes the location line. Vanish: a red 2×2 with its icon, a lighter red for the rest of the strike, and red dashes from him to it. Guest tiles are violet with a mug; chime lanes are gold with bells. Winning opens a panel with the rounds and HP, then the run ends (until act 2).
  - Dev (Dreamfold Dev, §11.4): `/dreamfold boss` jumps to the boss door; `/dreamfold boss <display ID>` also tries a portrait.
- **Death** ends the run: you come back through the Gate's portal, then the run's summary (D152).
- **Render cost:** about two textures per grid cell (created once), badges and HP bars on the pooled unit frames, one flying texture, and pooled line objects for routes. Previews run on hover only and are cached. No live models: TARGET's portrait is static.

### 10.2 Input

- **Mouse:** click to move or attack (with pathfinding), click abilities and then a target tile, right-click to cancel a picked ability. Inspecting is Alt + hover (as built in M3).
- **Keyboard (only while the window has focus, D66):**
  - arrows or numpad to move (diagonals on the numpad, or use the mouse);
  - 1–6 for abilities, T for the trinket, Z and X for the belt;
  - B for the bag, Tab to cycle targets;
  - Space or `.` to end the turn (or skip the enemy phase's playback), Backspace to undo your Move, `g` to pick up;
  - hold Alt and hover to inspect;
  - `Esc` to pause or close.
- Override bindings are set when the window opens and **always released** when it hides, when combat starts, or when the add-on encounters an error.

### 10.3 Downtime behavior

- `/dreamfold` opens the game (from M1). **The minimap button** (session 17, D156; pulled forward from M9) is Dreamless Waking's icon on the minimap's rim: left-click opens or closes the window, right-click opens the cog's menu, drag moves it around the rim. The cog menu's "Minimap button" checkbox and `/dreamfold minimap` hide it. It's a plain minimap child, not LibDBIcon, and MinimapButtonButton and OneForAll - Forever both collect it (checked by the user). It's also listed in the Addon Compartment where the client has one.
- **Auto-pause and hide** when combat starts. Optional auto-hide when a dungeon or battleground queue pops, when entering an instance, on a ready check, or on a summon (the same triggers Stone & Spire uses).
- A small "paused" button stays up so the player can return with one click. It's dim during combat, glows "Resume" afterwards, and never reopens the window by itself (D76). Right-click dismisses it.

---

## 11. Technical architecture

### 11.1 Folder layout

The repository holds the add-on in a `Dreamfold/` subfolder, which is linked into the Forever AddOns folder with a directory junction (Decision 9). Only that folder ships; docs, tools and tests stay outside it.

```
dreamfold/            -- repository root (not shipped)
  DESIGN.md, README.md, docs/
  tests/              -- offline tests, run with Tools\lua\lua5.1.exe tests\run.lua (§11.5)
  Tools/              -- dev only (see below)
Dreamfold/            -- the add-on: exactly what ships
  Dreamfold.toc
  Core/
    Init.lua          -- namespace, event dispatch, onLoad hooks, /dreamfold subcommands
    RNG.lua           -- seeded PRNG, L'Ecuyer combined generator with a saveable state (M2, §5.1)
    EventBus.lua      -- internal pub/sub between systems
    Save.lua          -- defaults, schemaVersion and migration chains for both DBs (M1)
    Assets.lua        -- registry resolver: lazy, cached, fallback chains, miss log (M1)
  Data/
    Strings.lua       -- all player-facing text (D70)
    Assets.lua        -- asset registry: key → { candidates..., "@Bundled" }; ns.CreatureData display IDs
    Specs/            -- one file per spec: kit structure and the ability definitions (M3: FrostMage.lua)
    Monsters.lua      -- monster types and encounter groups (M3)
    Biomes.lua
    Items.lua
    Logs.lua          -- Experiment Log text
    Balance.lua       -- every tuning number in one table, swept by the sim (D63)
  Game/
    State.lua         -- authoritative game state (pure Lua, no UI calls); M2: exploring, Step, PathTo
    MapGen.lua        -- floor layout, doorways, side-room kinds, enemy spots (M2)
    FOV.lua           -- line of sight and D77 lighting (M2)
    Pathfinding.lua   -- A* on grid, 8 directions, no corner cutting (M2)
    Combat.lua        -- plain-data fight state, commands (Do), Preview, damage and status (M3)
    AI.lua            -- intents from the real enemy phase played on a clone: one judgement (D63) (M3)
    Turn.lua          -- phased rounds, slots, regen, cooldowns, Surprised (D51) (M3)
    Unraveling.lua    -- per-fight instability (D47, D81) (M3); set aside behind Balance.unraveling (D156)
    Boss.lua          -- what bosses share, and act 1's: phases, Vanish, guests, chimes (D118-D122) (M4)
    Heart.lua         -- the Unformed Heart, the placeholder boss: order, summons, bursts (D186-D194) (B1)
  UI/
    MainFrame.lua
    Minimap.lua       -- the minimap button and Addon Compartment entry (D156)
    GridRenderer.lua  -- pooled cell viewport on one canvas, camera glide (M2)
    Panels.lua
    Input.lua         -- override bindings on hidden buttons, key repeat, Input.Safe (M2)
    Explore.lua       -- Enter the fold, click-to-walk, keyboard steps, run resume (M2)
    Pause.lua         -- auto-pause, the paused button, the combat refusal (D70, D76)
    Talents.lua       -- the talent pick: the due tier's cards over the grid (D128) (M4)
    Hub.lua
  Media/
    Textures/         -- custom tiles (TGA/BLP), grid overlay, fallback art
    Sounds/           -- optional custom OGG
    Libs/             -- embedded LibStub, CallbackHandler, LibDataBroker, LibDBIcon (M9)

Tools/                -- in the repository root, dev only, not shipped
  DreamfoldDev/       -- separate dev-only add-on: test tools and the asset probe (section 11.4)
  AssetInventory.lua  -- verified M0 inventory (reference only)
  build_candidates.lua, candidate_rules.lua, display_candidates.lua
  convert_probe.lua   -- AssetProbe results → AssetInventory.lua + probe_report.md
  check_assets.lua    -- checks every Assets.lua candidate against the inventory
  make_fallbacks.lua  -- writes the bundled Fallback, Solid, Grip and Ring TGAs
  dump_floor.lua      -- prints generated floors as ASCII for a list of seeds (M2)
  sim.lua             -- headless balance sim: seeded fights and runs, no client (D63)
  runsim.lua          -- the full-run sim: act 1 with between-fight policies and talent builds
  par.lua             -- splits a sim batch across worker processes; identical reports
  lua/, listfile/     -- Lua 5.1 interpreter and downloaded data (not committed)
  luajit/             -- LuaJIT, built from source with MSVC: the sims 3-4x faster (not committed)
```

### 11.2 Key principles

- **Game logic is pure Lua with no WoW API calls** (`Game/`). That keeps it testable outside the client with a plain Lua 5.1 interpreter and safe from API changes.
- **The UI reads state and sends commands.** It never changes game state directly.
- **Data-driven content.** Specs, abilities, monsters, biomes and Dreamshifts are tables, so adding content is mostly editing data.
- **Object pooling** for tile textures and log lines; no creating frames per turn.
- **Multiple player-side units from the start.** From M3 on, `Game/State.lua` and the turn loop support more than one friendly unit, even though Frost Mage only uses one. The Beast Mastery pet (M8) and the later healer companions depend on it.

### 11.3 Saved data

```
## SavedVariables: DreamfoldDB        -- meta progression, settings, run history
## SavedVariables: DreamfoldRunDB    -- the one in-progress run, account-wide (D70)
```

- Include a `schemaVersion` with migration functions from day one.
- **The active run is account-wide** (D70, changing D2's storage): it resumes on any character, and the Gate and waking screens show whichever character is logged in. If two characters are logged in at once, the last one to save wins (documented).
- The live run state is kept in `DreamfoldRunDB` and updated every turn (Decision 2): seed, floor index, the list of tile changes since generation, entities, player and pet state, the Unraveling state of a fight in progress, and the **RNG state**. Saving the RNG state keeps a resumed run deterministic, which the seed-replay test depends on.
- Store the floor as the seed plus its changes where practical. If that turns out to be awkward, storing the full floor is acceptable (a few KB, since floors are compact).

### 11.4 Dreamfold Dev, the separate test add-on (D176)

A dev-only add-on (`Tools/DreamfoldDev/`, linked into the Forever AddOns folder with a directory junction). **All debug code lives there, never in `Dreamfold/`,** so a packaged build can't contain it.

- **The way in:** Dreamfold sets one global, `DreamfoldNS`. Dreamfold Dev lists it as a dependency, adds its commands to the game's own (`/dreamfold act 2`), and has a panel (`/dreamfold dev`).
- **Test runs:** the first jump or loadout change sets your own run, last summary and hints aside and goes on with a copy. `/dreamfold back` restores them. At logout the originals are what Dreamfold's save file gets; the test run waits in `DreamfoldDevDB`.
- **Loadout:** the test run's talents, gear, Reveries, gold, rations and HP, listed from the game's own data. Between fights only, since a fight copies the hero when it starts. The first change starts a test run.
- **Fight lab:** up to 4 enemies of any type, or a ready-made group, at an act's rank. You start outside the door and walk in. The room follows from the enemies: a boss gets the boss hall, an elite the gatekeeper's room, anyone else a path room. During the fight: HP, cooldowns, a fresh turn, the boss's next phase, "can't die" for either side, and Restart (same room, HP and loadout). It replaces only the game's pick of the group (`run.lab`), so new enemies need no work here.
- **Reports:** the checklist of things to look at in the client (`Reports.lua`), each marked Confirmed or Discuss with a note. The marks are saved in `DreamfoldDevDB.reports`, where the next session reads them. An item can carry the fight that shows it (`lab`), which its Suggested test button starts.

#### The asset probe (M0, done 2026-12-07)

The add-on began as AssetProbe, which checks what the Forever client has:

1. **Candidates** (`Candidates.lua`) are generated by `Tools/build_candidates.lua`:
   - files (icons, frame art, ground tiles, sounds) come from the verified community listfile (`wowdev/wow-listfile`);
   - creature display IDs come from Forever's own `CreatureDisplayInfo` and `CreatureModelData` tables (wago.tools, branch `wowf`), resolved from a curated list of creature types per biome and archetype.
2. **`/probe auto`** self-checks each signal against a known-good and a nonsense asset, then tries every candidate by file ID and by path. Displays are checked as live models and as static portraits.
3. **Review screens:** `/probe models` (gallery), `portraits` (are 8 portraits distinct?), `tiles` (do ground textures draw?), `clip` (do models stay inside a scrolling, clipped parent?), `ground` (continuous ground and grid overlay prototype).
4. **`/probe cost <label>`** measures FPS for N = 1, 4, 8, 16, 24 creatures at 25 and 40 px, as live models (animation on and frozen) and as static portraits, against a baseline. It was run in a city and in an open zone. **Pass bar:** at N = 8, 25 px, the FPS drop is under 10%.
5. Results go to `AssetProbeDB`. `Tools/convert_probe.lua` turns them into `Tools/AssetInventory.lua` and `Tools/probe_report.md`. The semantic registry `Data/Assets.lua` (keys and fallback chains) is written by hand starting in M1 and checked against the inventory by `Tools/check_assets.lua`.

**Results:** 4,154 icons, 399 frame art and 87 ground tiles verified; 134 of 136 creature displays usable. Live models failed the cost bar (−16% at 8 in the open zone); static portraits cost about 0% even at 24. Both clipping setups held. Full numbers are in `Tools/probe_report.md`. They come from one PC and only apply to it.

### 11.5 Testing

- **Tests start in M1 (Decision 12)** with a small hand-written runner (`tests/run.lua`, no installs), run with `Tools\lua\lua5.1.exe tests\run.lua [filter]`. `tests/wow_stub.lua` fakes enough of the client to load every TOC file in order and fire events, so the load order, slash commands, the layout shell and auto-pause are tested offline too. M1 ends with 39 tests.
- Unit tests for `Game/` join from M2 under the same runner: map generation (200 seeds), pathfinding, FOV, exploring state, the renderer and camera, and run save/resume. M2 ends with 90 tests. Combat math joins in M3.
- A seed-replay test: the same seed plus the same inputs must give the same end state.
- **Headless balance sim (D63):** `Tools/sim.lua` plays N seeded fights (from M3) or whole runs (from M4) with a Basic and a Good bot. The bots use the same `Game/` outcome-preview function as the UI and the enemy AI. Fight-length and HP-loss targets (D56, D62) are assertions against the Good bot; the Basic bot should clear act 1.
- In-client smoke checklist each patch: load, open, start a run, enter combat (auto-pause), `/reload` mid-run, resume.

---

## 12. Milestones

| # | Milestone | Done when |
|---|---|---|
| M0 | **Asset probe** ✅ 2026-12-07 | Verified Classic-era asset list from the live Forever client; model-frame cost test run and Decision 1 settled |
| M0b | **Asset probe, round 2** ✅ 2026-12-08 (D87–D92) | Ground tiles and creatures for the new biomes, nightmare-themed creatures, boss portraits (Moroes, Attumen, the Dragons of Nightmare) with fallbacks, and the render cost of desaturate-and-tint for the Mana Rift ([enemies.md](docs/design/enemies.md#for-the-second-probe-round)); plus a dressed player model (try on), sleep and stand animations for the waking screens, and Hub portraits ([hub-and-story.md](docs/design/hub-and-story.md#for-the-m0b-probe)) |
| M1 | **Skeleton** ✅ 2026-12-07 | `Dreamfold/` add-on folder and junction; TOC; `/dreamfold`; an empty §10.1 layout shell (movable, resizable, Classic frame art through the registry); `DreamfoldDB` and the account-wide `DreamfoldRunDB` (D70) with `schemaVersion` and a migration chain; the mirror-layout setting (D55); auto-pause on combat with the "paused" button; first registry keys and `check_assets.lua`; test runner with migration and resolver tests |
| M2 | **Grid & exploring** ✅ 2026-12-07 | A compact generated floor (a required path plus side rooms with door icons; fight rooms at most 15×11), 40 px tiles with the layer rules and UI scale (D67), FOV, free click-to-move and keyboard movement, camera; Vault of Echoes textures |
| M3 | **Combat core** ✅ 2026-12-08 (engine in session 4, fight UI in session 5, §10.1) | Frost Mage's 4 starting abilities; Move + Action + Instant turns; Chill and Frozen; full intent with outcome preview, telegraph locks and live intent updates; 3 types at rank I; **the Unraveling**; per-fight seeds; death; HP carry-over; fight-scoped healing and Resolve. First `Game/` tests, the seed-replay test, `Data/Balance.lua` and the **headless fight sim** (D63) |
| M4 | **The one-act slice** (D48, D74) ✅ 2026-12-13 (D157; built in sessions 8–17, see [docs/session-logs/](docs/session-logs/)) | 3 Vault floors ~~with route doors (a few rewards and twists), the Vault's furniture mechanic~~ (both moved out: D151, D102), chest and vendor side rooms, and the Vault boss (2×2 support); **all 6 shared types at rank I** and 1 Vault elite; talent tiers T1–T2 with the talent-pick UI; HP and ration UI (~~the Unraveling's~~: set aside, D156); **minimal versions** of the rest site (Rest, Temper on basic tiers, Forage), one vendor with a fixed stock, Camping with Warm Glow only, gold, and a handful of Reveries and items; the waking death and victory screens (built as falling out of the portal to cheer or cry, plus the run summary: D152); the teaching floor and Merrow's hints (D71); animation speeds, Move undo and the End Turn safety (D72); save and resume, with Save & Reload UI (D153, replacing D68's button); the beta's Slumbering Gate frame (D152). The **full-run sim** tunes the numbers first (D63). **Then a playtest, on real flight paths, before widening:** that playtest is **F&F 1** (`0.2.0-ff1`, `0.2.1-ff1`; see the release gates below, D149), and its feedback is taken as fix rounds alongside the beta work (D157) |
| M5 | **Items & economy** | Full gear quality with dormant Epic effects, Temper, Legendaries and the Heart Ember; trinkets; utility consumables, belt and 6-slot bag; vendors and their services; Reveries pools and boss relic picks; shrines and chests ([rooms.md](docs/design/rooms.md), [progression.md](docs/design/progression.md)) |
| M6 | **Hub, meta & events** | The full Slumbering Gate (stations, the player model, Merrow's lines; the frame with your dressed character and spec select is done, D152); Lucidity unlocks, talent-option unlocks, camp-feature blueprints and campfire tiers; run history and a basic Bestiary, designed as a dungeon journal of the mechanics you've met; the dream-echo event framework and first events; a full 3-act run with T1–T6, and a **timed full-run playtest** against the 30–45 minute target (D74) ([hub-and-story.md](docs/design/hub-and-story.md)) |
| M7 | **Biomes & bosses** | Verdant Hush, Mana Rift and Nightmare Bloom alongside the Vault: signature enemies, mechanics, elites, ranks II–III, the 4 Hearts, biome twists, act pools ([enemies.md](docs/design/enemies.md)). Needs M0b |
| M8 | **Launch roster** | Arms Warrior, Subtlety Rogue, Beast Mastery Hunter (pet, D3) and Affliction Warlock pass the identity checklist (§7.3); event chains, including legendary chains |
| M9 | **Story, polish & release** | Experiment Logs and Guardian's Notes text; Somnaris's chain; the three ending tiers and the fourth act; Bestiary lore text; about 10 ascension tiers; daily seed and share line; ~~LibDBIcon minimap icon checked with MinimapButtonButton and OneForAll~~ (done early as a hand-made minimap button that both collect, D156); settings and the optional auto-hides; a sound listening pass; final name-conflict check; the CurseForge listing with the fan-made notice (D145) |

### Release gates (D146–D149, session 14)

Three outside releases come before v1. Each is a cut across the milestones above, not a milestone of its own. Builds go out only on CurseForge and the Discord (D145).

1. **F&F 1, friends and family, round 1 (D149).** M4 ends with it, on the act-1 Frost slice. It's shared as a zip in a private Discord channel, to learn whether the core loop works for other people before the roster and biomes grow. On top of M4's own list, the build needs:
   - onboarding: the teaching floor and Merrow's hints (D71);
   - the waking death and victory screens;
   - animation speeds, Move undo and the End Turn safety (D72);
   - save and resume solid across `/reload` and logout (D68);
   - the known polish: the rest site's Temper buttons, and the floor gate's tooltip and 2×2;
   - a copy-paste **run summary** for bug reports: seed, spec, talents, Reveries, and where the run ended.
2. **F&F 2 (D149):** the feature-complete beta build, in the same Discord channel, shortly before CurseForge.
3. **The CurseForge beta:** quite polished, far from content complete. It takes:
   - **Specs (D146):** Frost Mage, Arms Warrior and Affliction Warlock, each with T1–T6 plus mastery (22 talents) and passing the identity checklist (§7.3). That's M8's Arms and Affliction.
   - **Biomes (D147):** full 3-act runs through the Vault, Verdant Hush and Nightmare Bloom, one Heart each, with ranks II–III, signature enemies, elites and twists. Act 2's roll is fixed to the Hush. That's M7 without the Mana Rift.
   - **Meta (D148):** a working Gate, the Dungeon Journal (M6's Bestiary), the Lucidity shop and loop, per-spec mastery tracks, and run history. That's M6 without Merrow's Gate lines, campfire tiers and the event framework.
   - **Items:** as much of M5 as 3 acts need, with pools sized for the beta rather than D69's 3× rule.
   - **From M9:** settings, the minimap icon, a sound pass, and the listing with the fan-made notice. From the beta on, saved-variable migrations are a release rule: never wipe a player's progress.
   - **Waits for v1:** everything else in M5–M9, including the story text, the endings and the fourth act, ascension, the daily seed, events and chains, Subtlety, and the full content counts (D69).

   **The beta build order (D157).** The M5–M9 rows above stay as v1's scope; the beta is built as a cut across them, in chunks, and each chunk gets its own decision session before it's built. M5's items are spread through the chunks rather than built as one.
   1. **B1, the 3-act skeleton (D158–D163):** Frost T3–T6 plus mastery, with D30's timing back (T2 after act 1's boss, T4 after act 2's; D128's rest-site T2 was the slice's stand-in), Icy Veins reworked for no Mana (D161); runs of 3 acts with a full heal at each act's start (D160), acts 2 and 3 played in the Vault with **ranks II–III of the six shared types** (the Warden's rank II is a short ranged attack, D158); **the Unformed Heart**, a reusable data-driven placeholder boss for any new biome or act, ending acts 2 and 3 (D159), with shared act-end hooks; the M5 pieces a longer power curve needs: the Epic step with dormant effects, 4 trinkets, a 6-relic boss pool and about 12 Reveries (D162); and the full-run sim tuned to D163's targets.
   *Reordered in session 20 (D196): Arms and the items come before the rest of B1 and before the Hush. The Arms and item design is done (session 21, D200–D211); building the items is next.*
   2. **B2, Verdant Hush** (act 2): signature enemies, elites, its twist and Heart, and its share of the item pools.
   3. **B3, Arms Warrior:** the T1–T6 tree; the Frost-only UI goes ([open-questions §8](docs/design/open-questions.md#8-for-the-second-spec-open-raised-2026-12-10-session-11)); a Frost-bias check across two biomes.
   4. **B4, Nightmare Bloom** (act 3): tuned for two specs, with its Heart.
   5. **B5, the meta loop:** the Dungeon Journal, the Lucidity shop and loop, per-spec mastery tracks and run history, after the Gate's own decision session (D148).
   6. **B6, Affliction Warlock:** the first Lucidity purchase (D61, D146).
   7. **B7, beta polish:** settings, the sound pass, the saved-variable migration rule, the CurseForge listing with the fan-made notice; then **F&F 2**, then CurseForge.
4. **The first post-beta update:** Beast Mastery Hunter (the pet, D3) and the Mana Rift, which opens act 2's roll.

**After v1:** the tank and healer prototypes (D8), the guild leaderboard (D4), and new story arcs.

**The v1 content bar** (D69; ceilings, with each item pool at least 3× what one run shows):

| Content | v1 count |
|---|---|
| Specs | 5 |
| Biomes | 4, plus the Stitched Fold |
| Hearts | 4, plus Medivh's echo |
| Enemies | 6 shared types × 3 ranks; 2 signature per biome (8); about 6 elites |
| Reveries | about 30 |
| Trinkets | about 15 |
| Weapons and armor | about 12 weapons and 10 armor, each with a dormant Epic effect |
| Legendaries | about 6 |
| Utility consumables | about 8 |
| Events | about 15, plus 3 chains (the Sentinel, Somnaris, one more) |
| Route twists | 5 shared + 4 biome |
| Camp blueprints | about 6, plus Warm Glow |
| Ascension tiers | 10 |
| Story text | about 20 Experiment Logs, 10 Guardian's Notes |

---

## 13. Decisions

D1–D8 were settled live in a decision session on 2026-12-06, one at a time (D1 finished with the M0 results on 2026-12-07); D9–D12 were settled while scoping M1. Each entry gives the outcome and the main reason for it.

| # | Question | Outcome | Why |
|---|---|---|---|
| D1 | **Grid art** (was Q3) | **Creatures:** static portraits on the grid (`SetPortraitTextureFromCreatureDisplayID`); live models only in panels (the one or two on screen at a time); custom archetype tokens only as a fallback (§5.3). **Terrain:** continuous Classic ground textures repeating every 4 tiles, with a soft dark rounded-rim grid overlay at 60% (§5.1). Tile picks per biome are made when each biome is built. | Spell and item icons don't read as creatures. In M0, live models failed the cost bar (−16% at 8 in the open zone) while static portraits cost about 0% at 24, drew as distinct images and clipped correctly. One texture per tile repeated the pattern every tile; continuous ground with a soft grid looked right. Cost numbers come from one PC. |
| D2 | **Save and resume** (not in the original list) | The live run state is updated every turn; `/reload` resumes at the exact turn; a crash reverts to the last reload or logout. The floor-entry snapshot is dropped. | Restarting the floor on resume let players `/reload` out of a losing fight, which undoes permadeath. |
| D3 | **Pet AI depth** (was Q2) | The pet acts on its own, with Attack, Guard and Hold stances (free, once per turn) and pet abilities that cost the hunter's turn or focus (§7.1). *Updated 2026-12-07: pet abilities use the hunter's Action or Instant and cost Mana, because Forever Hunters use Mana.* | Gives a positioning decision every fight without doubling the inputs per turn. |
| D4 | **Daily and shared seeds** (was Q5) | A daily seed from the server date and data version, any spec, first attempt counts, and a share line to paste into chat. Ships in M7 (M9 since the 2026-12-07 re-plan). The guild leaderboard is deferred until after v1. | Needs no network code. The data version keeps "the same daily" actually the same. |
| D5 | **Race, faction and class** (was Q4) | Any character can play any unlocked spec, with its own spec preselected. Race shows through the portrait, faction gets text touches, and there are no racials (§3.4). | Feels personal at no balance cost. Limiting specs by class would hurt alts and single-character players. |
| D6 | **Name** (was Q6) | **Dreamfold of Karazhan** on the listing and title screen. Code identifiers stay `Dreamfold`. A quick web search on 2026-12-06 found no conflict; a final check is part of M7 (now M9). | Saved-data and namespace names are fixed from day one, so the name had to be settled now. Karazhan is the most recognizable part of the pitch. |
| D7 | **Medivh tie-in** (not in the original list) | Medium: Medivh's abandoned dream-communication experiment is the origin. He appears only as echoes and in Guardian's Notes. The fictional circle caused the folds and write the logs. Two-layer reveal (§3). | Ties the game to Karazhan's best-known figure without making a canon character the story driver. |
| D8 | **Tanks and healers** (was Q1) | **Still deferred:** prototype Protection Warrior and Holy Priest after M6 (now M8, the launch roster, since the re-plan). The healer companion builds on the D3 pet system. `State.lua` supports multiple player-side units from M3 on (§11.2). | The system it needs ships in M6 anyway, and multi-unit support is cheap to build in now but costly to add later. |

M1 scoping decisions, settled live on 2026-12-07:

| # | Question | Outcome | Why |
|---|---|---|---|
| D9 | **Where the add-on lives** | The `Dreamfold/` subfolder is the add-on and gets the junction. Docs, `Tools/` and `tests/` stay in the repository root. `AssetInventory.lua` moves to `Tools/` (§11.1). | The folder is exactly what ships, so packaging means zipping one folder, and the client never sees dev files. |
| D10 | **Building `Assets.lua`** | Hand-curated keys with a meaning, added when the feature that uses them is built, each with candidates and a bundled fallback. `Tools/check_assets.lua` checks candidates against the inventory offline (§2.2). | A generated alias table has no meaning and no fallback chains, and those are what the registry is for. The inventory is still the existence check. |
| D11 | **How the game is opened** (library requirement replaced by D156: a plain button the collectors still group) | `/dreamfold` only during development. In M7 (now M9), a minimap icon through LibDataBroker and LibDBIcon, checked with MinimapButtonButton and OneForAll on Forever (§10.3). "OneForAll" here means **OneForAll - Forever**, which includes its own minimap-button collector panel (confirmed in game by the user, 2026-12-07). | The user wants a best-practice icon that button collectors can group. That's what the LDB and LDBIcon pair provides, and it isn't needed while developing. |
| D12 | **When tests start** | M1, with a hand-written runner of about 60 lines (`tests/run.lua`) under the bundled Lua 5.1; first tests cover save migrations and the registry resolver (§11.5). | Migrations protect players' saves from day one. No installs, unlike busted with LuaRocks on Windows, and M2 inherits a working runner. |

Core-loop decisions, settled live in the design and research session on 2026-12-07 (M1 is on hold until the design pass is done):

| # | Question | Outcome | Why |
|---|---|---|---|
| D13 | **Turn model** | A BG3-style hybrid: you explore freely; initiative starts when enemies spot you; each turn is Move + Action + Instant. Replaces the lockstep turns of the original draft. | Matches the rhythm the user wants. One hero with three turn slots makes each turn a meatier decision, and there are fewer inputs per floor, which suits flight paths. |
| D14 | **Instability and friction systems** | **Parked** until the core loop is proven (§6). | They came from the original draft. The loop comes first, and carried-over HP plus scarce rations may give enough pressure. |
| D15 | **Floor and run structure** | Compact floors: 3–5 rooms, 2–4 fights, 1–2 optional rooms (*room counts refined by D37*). The exit offers two doors with visible modifiers. A run is 3 acts of about 3 floors, with an act boss each. | Short exploring that still leaves room for stealth openers, plus route planning like Slay the Spire's. Acts give stopping points that fit a flight. |
| D16 | **Build engine** | Ability-driven, with HotS-style branching talents: a **fixed** tree per spec, about 6 tiers, a capstone, and a mid-run tier that teaches a new ability. Run variety comes from random gear, trinkets, relics and route modifiers. | Leveling through the kit is the WoW fantasy. A fixed tree is plannable; the research says it stays unsolved if the best pick depends on random context. |
| D17 | **Gear** | 3 slots: the weapon (one item for the whole setup), armor (one stat and at most one effect), and an on-use trinket that takes the Instant, with a turn cooldown or a once-per-battle or once-per-floor limit. | Readable at 25 px, with no affix spreadsheet. The trinket is a fun button, like WoW's on-use trinkets. |
| D18 | **Name of the bonus slot** | **Instant**: WoW's off-GCD concept. Slots are Move, Action and Instant. | WoW players already understand it, and it enables talents like Presence of Mind. |
| D19 | **Enemy intent** | Full intent on every enemy (who and where), outcome preview on hover, and a rare "?" intent as a twist. Variety comes from telegraphed reinforcements and bonus objectives, never hidden dice. | With one hero, information is fairness, and the board can be read at a glance after a break. This is the lesson of Into the Breach and Slay the Spire. |
| D20 | **Attrition** | HP carries over; resources reset every fight; no free recovery. Rations are the only healing: out of combat, about 30–35% each, start 2, cap 3. | Gives route choices and optional rooms real stakes, the WoW "drink between pulls" feel, and a decision about when to eat. The cap stops hoarding. |
| D21 | **Meta-progression** | Variety first (specs, a 3rd talent choice per tier, item pools, routes, biomes, camp features), small capped power (starting gear options, belt slots, bigger bags), and about 10 ascension tiers. | Unlocks mean new ways to play. Permanent power wears down difficulty and turns skill into grinding (Rogue Legacy). |
| D22 | **In-run economy** | Gold and vendor rooms that also sell weapons and armor. Gold is separate from the meta currency. | Lets players steer a build and adds the WoW merchant, without trading a run's survival against unlocks. |
| D23 | **Combat consumables** | Utility only, never healing. A 2-slot belt; using one takes the Instant. 1–2 extra belt slots as meta unlocks. | Ways out of a bad turn that fit full intent, while healing stays with rations. |
| D24 | **Inventory** | A 6-slot shared bag for spare gear and consumables. Sell at vendors only. Rations have their own stack. | Bag friction is core WoW (the user's call). Vendors along the route avoid the round-trip tedium the research warns about. |
| D25 | **Camping** | A light ritual: once per floor, light a fire and get Camp Benefits from the camp features you own. Features are blueprint unlocks; campfire tiers add slots (1, 2, 3). | A real nod to Forever's camping system (campfire tiers, features, "Camp Benefits"). Forever's camps don't heal; healing from food is our addition. |
| D26 | **Where detailed design lives** | DESIGN.md is the overview and decision log; detailed designs go in `docs/design/`. | Spec and content deep dives would push one file past 1,000 lines. |
| D27 | **Frost's core mechanic** | Chill stacks on enemies (each is −1 Move); 3 stacks means Frozen (rooted, not stunned); Ice Lance Shatters Frozen targets for ×4; Frost Nova freezes instantly; Fingers of Frost is a talent ([frost-mage.md](docs/design/specs/frost-mage.md)). | The state lives on the grid, where full intent already has you looking. It gives a build, build, shatter rhythm that comes from your play rather than a cooldown, and freezing becomes the answer to telegraphed attacks. |
| D28 | **Frost's mana** (replaced by D114) | A fight budget (100) with slow regen (+5 per turn); Evocation is a learn option. Base Move is 4 for every spec. | Keeps WoW's mana-bar feel without leaving you with nothing to cast. Rage builds, Energy refills each turn, and Mana is a slowly refilling budget. |
| D29 | **Starting kit** | Frost starts with Frostbolt, Ice Lance, Frost Nova and Blink. **The norm for every spec is 4 starting abilities: 3 core and 1 movement** (the user's call). | A spec must be recognizable within 3 turns, which needs both the damage loop and the control and escape tools from the first fight. |
| D30 | **Talent tier template** | T1 modify, T2 learn, T3 modify, T4 capstone (after the act 2 boss), T5 modify, T6 mastery (capstone upgrades). 22 talents per spec. The Frost tree was drafted and accepted as written. | Every act ends with a power spike. The capstone comes late enough to respond to what the run has given you. |
| D31 | **Biomes and acts** | More than the original 4 biomes. Each act draws from its own pool (Memories, then Dream or Arcane, then Corruption); the run rolls them at the start and fixes them. The Mana Rift uses desaturated, tinted textures. | Keeps the story's arc (real memories, then the Dream or Arcane layer, then the corruption underneath) while variety grows with every biome added. Biome count depends on which textures the client supports. |
| D32 | **What a biome contains** | The shared six types with biome portraits, plus 2 signature enemies, 1 biome mechanic, 1–2 elites and 1 boss. | Players learn the types once, biomes still play differently, and adding a biome is a fixed, bounded amount of work. |
| D33 | **Enemy scaling** | Moveset ranks I–III (one new trick per act that can be telegraphed), about +25% stats per act (HP revised by D110), and fights mix more types over time. Elites are handcrafted per biome, one rank above the act, and always drop a relic. | New verbs rather than bigger numbers keep the board readable and put act 3 talents to work. |
| D34 | **Boss template** | 2×2 tiles, 3 phases (100/66/33% HP) each adding one move, 8–12 rounds, full intent, phase changes telegraphed, uses the biome's mechanic. | The climax of each act should look and fight differently, while each phase stays easy to read. |
| D35 | **Who the bosses are** | Each boss is its fold's **Heart** (the circle's anchor), taking the form of that memory's echo: a canon figure where natural (Moroes, Emeriss), an original form otherwise. Medivh is kept out of the boss pool. "Fold Heart" came from the original draft and goes in the naming pass. | Recognition moments where they're strongest, a consistent story hook for the Experiment Logs, and canon figures only ever as echoes. |
| D36 | **First roster** | Vault of Echoes, Verdant Hush, Mana Rift and Nightmare Bloom drafted and accepted as written. A second probe round (M0b) comes before more biomes. | These four use textures already verified in M0; the rest need the client checked first. |
| D37 | **Floor anatomy** | A required path (entry, 2 path fights, exit), plus 1–3 optional side rooms marked by icons (fight, elite, chest, shrine, vendor, event; Trials later). No stealth-skipping ([rooms.md](docs/design/rooms.md)). | Gives a risk-and-reward decision inside every floor, which makes HP carry-over matter, while keeping floor length bounded. Stealth shapes how a fight starts, not whether it happens. |
| D38 | **Route doors** (superseded, pending: D151) | Each door shows one guaranteed reward and may carry one twist (a floor rule that adds risk); twisted doors pay more. Shared and per-biome twists; a pity timer covers rest and vendor doors. | "Safe and small, or risky and big" gives two doors real weight, and twists are cheap variety that reuses existing systems. |
| D39 | **Events** | Dream-echo encounters: a character with a portrait and 2–3 choices, every outcome stated, gambles show odds. Event chains across acts, one active per run. Grid Trials later. | Cheap, readable and quick to put down. The main way the story reaches you during a run, while keeping the full-information rule. |
| D40 | **Rest sites** | Choose one: Rest (about 40% HP), Temper (+1 quality step on an equipped item, up to Epic) or Forage (rations to the cap plus a consumable). | The stop before every boss becomes a real decision based on your HP, rations and gear. |
| D41 | **Gear quality and legendaries** | White, green and blue add stats; Epic wakes the item's dormant effect (deterministic, visible from the start). Standard Tempering stops at Epic. Legendaries are found (bosses, rare events, event chains) or tempered from an Epic with a **Heart Ember**, which act bosses only rarely offer in place of a relic. At most one Legendary worn. | Epics feel like WoW epics (an effect line you want), and Temper gets a payoff moment. Legendaries stay rare finds and story moments (the user's call) rather than a guaranteed outcome of a rest site. |
| D42 | **The Hub** | One illustrated screen, **the Slumbering Gate**, with clickable stations (the Waking Stone, Spec Altar, Quartermaster, Workshop, Archive) and a host. **The player's own character stands at the Gate** (the user's idea), dressed in the chosen class's iconic set if the probe allows. | Feels like a place, but starting a run is one click. Showing your own character gives "any spec on any character" a story reason: the Dreamfold lets you take on roles you couldn't otherwise. |
| D43 | **The host** | **Arcanist Merrow Vale,** the circle's last survivor, who is secretly **Somnaris, a female green dragon** who joined the circle in mortal form (the user's idea). | Insider and outsider in one person. She ties straight into the Bloom (Emeriss is her lost kin) and fits WoW's dragons-in-disguise tradition, while staying fictional. |
| D44 | **The reveal** | Hidden, then hinted in Experiment Logs, then **fully revealed through her own event chain** (the user's call), which unlocks after enough hint-logs or the first win. | The player pursues the reveal rather than just receiving it, and it reuses the event-chain system. |
| D45 | **Endings** | Three tiers: the first win, then layer 1 through the host's chain, then layer 2, a true ending in a fourth act against Medivh's echo, unlocked by collecting every Guardian's Note. More story arcs can come in later releases. | Each layer gets its own payoff, the saved-up Medivh echo finally lands, and dedicated players get a goal past the first win. |
| D46 | **Names** | Currency **Lucidity**; relics **Reveries**; fold bosses keep **Heart** (and the Heart Ember); the Hub is **the Slumbering Gate**; the host is Merrow Vale, whose true name is Somnaris; the circle stays unnamed for now. | Each name points at the dream. "Dream Dust" was ruled out because it clashes with a real Classic item. |
| D47 | **Friction** (the Unraveling is set aside, D156) | **The Unraveling:** instability inside each fight. After about 6 calm rounds, one escalating, telegraphed dream effect fires each round, and the meter resets every fight. In the story, combat and strife weaken a fold's fabric (the user's framing). The run-wide meter, Dreamshifts and the Arcane–Dream balance are dropped. | The only pressure gap left was stalling inside a fight (kiting with regen). This fixes it in a way that fits the setting, follows full intent, and adds almost nothing to manage. |
| D48 | **Build order** | **A vertical slice first:** M1 skeleton, M2 grid and exploring, M3 combat core, **M4 a one-act slice** (Frost, the Vault, the Vault boss), **then a playtest on real flight paths**, then widen: M5 items, M6 Hub and meta, M7 biomes and bosses, M8 launch roster, M9 story, polish and release. M0b comes before M7. | The biggest risk is whether a run *feels* good at 25 px on a flight path, not the tech. The slice answers that with about a fifth of the content built, and it shapes everything after. |
| D49 | **The grid** (review) | **8 directions, diagonals cost 1** (Chebyshev). Ranges are squares; adjacent means 8 neighbors. No corner cutting between two blocked tiles (tightened by D109). Line of sight is center to center, blocked by walls, props and 2×2 bosses, not units. Telegraphed areas ignore line of sight. | Matches how WoW players read space, keeps ranges simple, and gives telegraphs 8 clean directions. |
| D50 | **What intents lock onto** (review) | **Split by kind:** melee locks onto you (moves toward you and hits if you're within its Move plus reach; the reach zone is shown); casts and bolts lock tiles when announced; charges lock a marked line; buffs and shields lock the named ally; a Move intent shows its destination. Intents update live. | Each kind locks the way it reads. Dodging bolts by moving stays a skill, and melee can't be dodged by stepping one tile. Bolts now also lock their target and track it within a radius (D85). |
| D51 | **Turn order** (review) | **Phased rounds:** your phase (hero, then pet), then the enemy phase in an order shown as numbers on the intents. **You always act first.** An ambush from stealth or from unseen makes enemies **Surprised** (they skip their first phase). | Full intent needs a clear "you, then them" rhythm. Numbered intents answer "who hits first" without an initiative bar. |
| D52 | **Detection** (review) | **Room-based fights:** one group per fight room, visible from the doorway with idle intents. Crossing the threshold, or attacking across it, starts the fight. Stealth specs can enter unseen, move a few tiles, then open (Surprised). Other rooms join only by explicit rules (the Fallen Delver from the Echoing twist, Unraveling reinforcements, boss summons). Sleepers wake on noise. Darkness hides groups beyond 3 tiles. | You choose when a fight starts, so there are no surprise pulls on a flight path, and stealth gets a real payoff. |
| D53 | **Resolve** (review) | Crowd control on elites and bosses: elites need 4 Chill to freeze, bosses 5; each freeze or stun adds +1 for the fight, shown as pips. A Frozen boss is rooted but still acts within reach (the Shatter window). Stuns become a **Stagger** (lose the next move, or the next intent is delayed a round; never a whole phase). A phase change clears crowd control and resets Resolve. | Control specs stay strong against big enemies without trivializing them. |
| D54 | **Healing from abilities** (review) | **Fight-scoped:** HP at the start of a fight is a ceiling, shown on the health bar. Ability heals, lifesteal and drains only restore HP lost in this fight; only rations, Camping and Rest go above it. Absorbs need no rule. Pets follow the same rule. | Self-heal specs keep their identity without making the ration economy pointless. |
| D55 | **UI layout** (review) | The block layout in §10.1: grid left; right column YOU, then TARGET, then gold, rations and floor map; top strip for location and the Unraveling; bottom bar for abilities, trinket, belt, log and End Turn; bag as a toggle pane. A mirror-layout setting from M1. Pixel layout belongs to M1's plan. | M1 builds the shell, so it needs a target. The right column matches WoW's minimap and bags, and stays apart from WoW's own unit frames. |
| D56 | **Fight length** (review) | Targets: **normal 3–5 rounds** (6 calm rounds), **elite 5–7** (8 calm; now 6–8, D116), **boss 8–12** (no calm timer; phases instead). The Frost walkthrough becomes a tuning target of about 5 rounds (less enemy HP, 2–3 enemies per room). | The Unraveling should punish stalling, not normal play, and short fights keep a run at 30–45 minutes. |
| D57 | **Conjured rations and class perks** (review) | The Mage conjures **one ration per act,** at half strength, which vanishes at the end of the act and counts toward the cap. Every class gets one small out-of-combat perk of similar size (a WoW nod), designed with its spec. | One per floor roughly quadrupled the Mage's healing. Perks for every class keep it fair. |
| D58 | **Forage** (review) | Forage gives **+1 ration** and 1 consumable, or 2 consumables if rations are at the cap. | Refilling to the cap made Forage beat Rest exactly when Rest should win. |
| D59 | **Warm Glow** (review) | A default camp feature everyone owns: the next fight starts with a shield of about 10% max HP. It fills the Basic slot until a blueprint is owned, and stays selectable. | Camping did nothing on a first run, which is the run that should teach it. |
| D60 | **Standard Rules** (review) | The daily seed uses every content pool in its data version, the baseline talent tree, no bought power and ascension 0. Shared seeds use your own unlocks unless the seed carries the Standard Rules flag (`DF1-S-…`). | Seeds only compare when the pools match. It also gives new players a taste of locked content. |
| D61 | **Starting unlocks** (review) | **Frost Mage and Arms Warrior** are open from the start; the other launch specs are bought with Lucidity in any order, the first one cheap. **Talent options are earned** through a per-spec mastery track, never bought. | A real first choice, specs stay the biggest reward, and talent options reward playing the spec. |
| D62 | **Enemy base stats** (review) | Written in **relative units:** HP in hits to kill with the spec's main attack, damage as % of the hero's HP (table in [enemies.md](docs/design/enemies.md#base-stats-in-relative-units-d62)). +25% per act (HP revised by D110). Act 3 elites cap at rank III, with +1 helper and +1 Resolve pip instead of a rank IV. | The design stays meaningful whatever the final numbers are, and needs no rank IV mechanics used by one act's elites. |
| D63 | **Headless balance sim** (review, the user's request) | `Tools/sim.lua` plays seeded fights and runs under the bundled Lua 5.1 with no client, and reports rounds, HP lost, Unraveling triggers, win rates, rations used and run length. **One judgement:** the `Game/` outcome-preview function drives the UI previews, enemy AI and the sim bot (Basic and Good levels). All tuning numbers live in `Data/Balance.lua`. Fight sim in M3, full-run sim in M4. | crib.exe showed headless balancing works when the sim shares the game's own judgement. The flight-path playtest still decides readability and fun. |
| D64 | **Guardian's Notes** (review) | A **fixed checklist** of about 10 Notes, each with one known source (first kills of each act's Heart, particular chains, wins with 3 specs, a few ascension milestones **no higher than 5**). The Archive shows missing Notes as silhouettes with hints. About 25–40 runs for a committed player. | The true ending shouldn't need high ascension or rare luck. Ascension 6–10 stays pure challenge. |
| D65 | **Biome pins** (review) | Accepting a chain whose finale needs a biome pins it for the run; accepting Somnaris's chain pins act 3 to the Nightmare Bloom. | Her finale always happens, using one override to the start-of-run roll. |
| D66 | **Small flows** (review) | Full bag: a swap panel; dropped items stay on the floor until you leave it, and juggling them via the vendor is allowed. Death and victory screens open on your character waking at the Gate. Abandon counts as death on the current floor. The Fallen Delver falls back to a circle arcanist. 2×2 units need all 4 tiles passable. Stitched Fold rooms roll from biomes already seen. Lucidity prices in `Data/Balance.lua`. Key map in §10.2. | Defaults for flows the design hadn't covered, settled so nothing is improvised during the build. |
| D67 | **Tile size and readability** (review) | **40 px tiles** by default (UI scale 32 / 40 / 48), not 25. **Fight rooms are capped at 15×11** so a whole fight fits in the grid area (about 16×12 tiles); the camera follows while exploring. Fixed layers (ground, tile state, telegraph, unit, at most 2 corner badges); shape and pattern carry meaning, never color alone; Alt inspect mode. | 25 px came from fitting a whole 24×16 floor on screen. Room-based fights (D52) only need one room visible, and static portraits cost the same at any size. |
| D68 | **Force-quit** (review) | Accepted and documented: a force-quit reverts to the last reload or logout, and can't be detected. An optional **Save & continue** button on the floor-exit screen calls `ReloadUI()` (off by default). | Single-player and honor-system like the daily (D4). The button protects against real crashes without a loading screen every floor. |
| D69 | **v1 content counts** (review) | The M9 "done" bar in §12 (Reveries about 30, events about 15 plus 3 chains, and so on). **Each item pool holds at least 3× what one run shows.** The counts are ceilings for v1; M4 needs only a few of each. | Makes "done" checkable and gives Lucidity pacing something to measure against. |
| D70 | **Previews and platform** (review) | Previews run the action on a cheap clone of `Game/` state, cached per ability and target per turn, computed on hover only. `/dreamfold` in combat lockdown is refused and opens when combat ends. All player text in `Data/` string tables. The daily uses the **UTC date.** **The active run moves to account-wide storage** (changes D2's storage), so it resumes on any character. | Keeps hover fast and shared with the AI and sim. One run per account suits playing whoever is on the flight path, and a UTC daily is the same everywhere. |
| D71 | **Onboarding** (review) | No separate tutorial. The account's **first run starts on a teaching floor** (2 constrained fights, no twists, one chest), and **Merrow gives one-line hints** the first time each mechanic appears, once per account. A "hints off" setting and a "Replay tutorial" option. | Teaches inside a real run, costs little content, and never repeats for veterans or alts. |
| D72 | **Accessibility** (review) | Animation speed Normal / Fast / Instant. **Move undo** until an Action or Instant follows it; no undo after an Action resolves. **End Turn safety:** a second click if an Action is unused (on by default). | Misclicks in turbulence shouldn't cost a run; undoing movement reveals nothing, and previews already cover Actions. |
| D73 | **The Instant budget** (review) | A rule for writing specs: the starting kit has exactly 1 Instant (its movement ability); talents add at most 2 more; capstone Instants are once per fight; "make X an Instant" effects are procs. Added to the §7.3 checklist; the sim tracks trinket use. | Keeps the Instant slot free most turns for trinkets and belt items without adding a fourth slot. |
| D74 | **Milestone fit** (review) | **M4 is an explicit list of minimal versions** (Rest, Temper and Forage, one vendor, Warm Glow, all 6 types at rank I, a Vault elite, 2×2 boss support, waking screens, the teaching floor and more). **M0b runs just before M4.** A timed full-run playtest joins M6; a basic Bestiary moves to M6; the tank and healer prototypes (D8) become a post-v1 item. | The slice relied on later milestones and left out things it needed. Writing it out makes the playtest build honest. |

M1 build decisions, settled live on 2026-12-07:

| # | Question | Outcome | Why |
|---|---|---|---|
| D75 | **What resizing does** | The right column (240 px), top strip (28 px) and bottom bar (88 px) are fixed; extra space goes to the grid pane, which shows more of the floor while exploring. The minimum size is a 15×11 room at the current tile size plus the chrome (868×588 at 40 px). | Fight rooms always fit, text never scales, and tile size stays the job of the 32/40/48 setting (D67). |
| D76 | **What happens when combat ends** | Nothing reopens by itself. The paused button turns from a dim "in combat" into a glowing "Resume"; a click or `/dreamfold` reopens the window. An explicit open request made during combat (D70) still opens when combat ends. | Open-world fights come in clusters; a window popping up between pulls would be worse than one click. |

M2 build decisions, settled live on 2026-12-07:

| # | Question | Outcome | Why |
|---|---|---|---|
| D77 | **How much of a room you see** | A room lights whole only while you stand on its doorway or inside it. Elsewhere, including corridors and glimpses diagonally through a door, you see true line of sight within 4 tiles. Explored tiles stay dimmed. The Darkness twist is a 3-tile radius with no whole-room lighting. A wall beside a seen open tile is seen too, within the radius (session 13): centre-to-centre lines clipped a corridor's side walls, so its floor showed without them. Side by side always; diagonally only at a corner (both tiles between block), so a seen doorway doesn't light the walls of an unseen corridor past it. | Rooms read as a whole and fights start on the threshold (D52), so the room is fully known before you commit. The first version lit a room whenever its doorway was in sight, which showed rooms from angles you shouldn't see into. |
| D78 | **Vault of Echoes art for now** (superseded by D87) | The verified outdoor set: Duskwood cobblestone floor (187071), cobblestone path for corridors (187072), and rock base for walls (187095) darkened to (0.55, 0.55, 0.6), under the soft grid at 60%. All registry keys ending in a bundled fallback. | Ships M2 on verified assets; a later asset probe swaps them in one line each. |
| D79 | **How the camera moves** | It keeps the middle-third dead zone but glides to the new spot over 0.4 s with an ease-out, instead of jumping. Click-walking is 0.14 s per tile. | A jump was jarring; 0.25 s and 0.08 s per tile both felt too fast in client. |

M3 build decisions, settled live on 2026-12-08:

| # | Question | Outcome | Why |
|---|---|---|---|
| D80 | **Can Move be split around the Action?** | **Yes:** Move is a 4-tile budget spent in any pieces, before, between or after the Action and the Instant. Undo (D72) covers only the steps since your last Action or Instant. | Allows "step in, Frost Nova, step out" plays; cheap to build, and undo stays honest because an Action locks in what came before it. |
| D81 | **What the Unraveling does in M3** (set aside, D156) | After the calm rounds, one effect per round, announced at the start of your phase and fired at the end of the round, alternating and growing: **collapse** 1, 2, 3+ tiles near the hero (void: impassable, see-through; a unit caught on one takes 25% of its max HP and is shunted to the nearest free tile) and **echo** (a Swarmer-strength enemy on a marked tile away from you). The biome mechanic speeding up waits for M4. | Collapses squeeze a staller's space and echoes add pressure, both readable a round ahead. Picks come from the fight's own seed, so fights still replay. |
| D82 | **Fight length** (sim tuning) | **The Brute becomes a 2-hit enemy** (16 HP) instead of 3, amending D62's table. | One damaging Action per round means rounds track total hits: with a 3-hit Brute, Brute + Caster + Swarmer took 6 rounds and only ~75% of fights fit 3–5. With 2 hits, 96% do (mean 3.9). |
| D83 | **HP loss** (sim tuning) | Rank I hits are **12 / 9 / 4** (Brute / Caster / Swarmer, about 20 / 15 / 7% of your HP). The 15–25% "played well" target is read as a **band between the sim's bots**: the Basic bot (never dodges) wins 95%+ and loses at most 50%, the Good bot (1-ply search through Preview) wins every fight and loses at most 25%. | With full intent, Blink and Nova, a perfect-information bot dodges almost everything (~5% HP lost at any damage level), so damage numbers move only the Basic bot. A skilled human sits between the two. Whether rank I is too avoidable is the M4 playtest's question; run-level targets are D94 ([open-questions.md](docs/design/open-questions.md#6-run-level-balance-targets-resolved-2026-12-08)). |

M3 fight UI decisions, settled live on 2026-12-08:

| # | Question | Outcome | Why |
|---|---|---|---|
| D84 | **How much threat the board shows** | **Always shown:** each enemy's intent badge (icon, damage, acting order), bolt tiles, and the tile a moving enemy will stop on, with a line along its route. **On hover:** an enemy's full threat zone (Move plus reach; for a caster, every tile it could mark); Alt dims the rest and adds its stats. **On a Move tile:** who could hit you there, from a preview of that move followed by the enemy phase. | The badges answer the glance test (§10.1) without filling the board; zones on hover keep the board quiet until you ask. The Move-tile preview runs the real enemy phase on a clone, so it can never disagree with what happens (D63, D70). |
| D85 | **Bolt tracking** (session 06, open-questions §7) | A bolt locks its **target and that target's tile** when announced. It hits the target if the target stands within radius **track** of the tile when it fires (Chebyshev; a 3×3 zone at 1), and otherwise misses. It **never hits another unit** (this reverses M3's "whoever stands there" rule). `track` is set **per enemy spell** with a **per-type override** in `Data/Balance.lua`; the rank I Caster tracks at 1. The board washes the whole zone, with the bolt icon on the locked tile. | One step dodged a bolt, so it never hit anyone paying attention. Escaping now costs 2 of your 4 Move, a real trade against positioning, and Blink gains a job. A per-spell, per-type value keeps an elite caster's longer tracking a data change. |
| D86 | **Cast-time Move cost** (session 06, open-questions §7) | A player ability with a WoW cast time costs Move, to stand for the cast: a per-ability **`moveCost`**, about the cast in seconds. **Frostbolt costs 2**; Ice Lance, Frost Nova and Blink are free. It's **paid in full or the spell can't be cast.** The cast is an Action, so it locks in the steps before it (D72, D80); the cost comes off the Move left. The tooltip always shows it, the button greys out with a reason when you can't pay, and hovering a cast previews the spend ("Move 4 > 2"). | Ice Lance becomes the spell you cast on the move. Later specs' cast-time spells (Fireball, Shadow Bolt, Aimed Shot) set their own value. With D85, dodging a bolt and casting Frostbolt fill a turn. The sim barely moved (Basic 96% wins / 40% HP lost, Good 100% / 5→6%): the Basic bot never dodged and rarely walks, and the Good bot searches around both rules, so the effect lands on human play and is the M4 playtest's question. |
| D87 | **Vault of Echoes indoor art** (M0b; replaces D78) | Karazhan's dungeon textures: **BM_KZN_COBBLESTONE01 (127725)** for floors, **BM_LDRN_COBBLESTONE01 (127733)** for corridors and doorways, **JLO_KZN_MARBLEFLR (127818)** for walls, still darkened in code. **KZN_STONEFLOOR01 (127730)** is the picked floor patch, unused until the renderer draws patches. 154 of 157 indoor candidates drew. | The Vault is an indoor place; Duskwood's outdoor set was a stand-in. One registry line each, as D78 planned. |
| D88 | **The five probe biomes are verified** (M0b) | Frozen Reverie, Ashen Memory, Drowned Memory, Primordial Dream and Blighted Echo all have passing ground tiles (25–32 each, Primordial 10) and at least 3 passing creature displays for every archetype. The Bloom gains nightmare creatures: **dragonspawn** (Brute), **dragonwhelp** and **lasher** (Swarmer). | Any of them can fill the v1 biome count (D69); which ones is still a content choice, no longer an asset question. |
| D89 | **Boss portraits** (M0b) | The **Dragons of Nightmare use their own displays**: Emeriss 15366, Lethon 15365, Taerar 15363, Ysondre 15364. **Karazhan's NPC displays aren't in Forever**, so Moroes, Attumen and Midnight use stand-ins: a human noble (103, 227, 429) or caster (108, 190, 198) for Moroes, a mounted knight (1545, 10952) for Attumen, a horse (229, 235, 2402) for Midnight. The original fallbacks (*Steward's Echo*, *Bloom-Wyrm*) stay as backups. | The dragons are exact; a dressed-up human reads as Moroes at 40 px, and the boss frame names him. **Changed for Moroes in session 11:** he's undead, so a wight (14697) for now; the user picks in the client. |
| D90 | **Mana Rift tint** (M0b) | The Verdant ground desaturated and tinted **violet (0.6, 0.4, 0.9)**, plus additive glow cracks with a slow alpha pulse. It **reads as the Mana Rift** (by eye). Cost on the probe PC: the floor itself costs about 5% of frame rate; the tint and glow add about 1%, and 24 portraits on top another 1%. | The trick is effectively free next to drawing the floor at all, so the Rift needs no textures of its own. |
| D91 | **Player model: Dungeon Set 2 try-on; animations found** (M0b) | `DressUpModel` try-on works in Forever **for items the client has records for**. T0, T1 and T2 have no rows in Forever's public item table yet (their raid tiers aren't open), so they strip the model and add nothing. **Dungeon Set 2 (T0.5) loads for all five classes**: Sorcerer's (Mage), Heroism (Warrior), Darkmantle (Rogue), Beastmaster's (Hunter), Deathmist (Warlock). Your own gear by link and a single piece over your gear also load. So **every class dresses in its T0.5 set** (the user's call: they look good and are available now); the class-colored aura stays the fallback for a set that fails. T1/T2 can be re-probed when those raids open. Animations work with `SetAnimation`: **99** standing into sleep, **100** asleep, **101** waking; a **death jolts with 8 then 0** (stand), a win plays 101 then 0. | Try-on was the risky half; the waking screens (D66) keep their real animations. |
| D92 | **Hub picks** (M0b) | **Merrow:** human female caster display **109**. **Somnaris:** display **15366**, the same model as Emeriss (both green dragons of the flight). **Backdrop:** the **Karazhan loading screen** (`LoadScreenKarazhan`), **cropped with `SetTexCoord` to cut the expansion branding**; the exact crop is set by eye when the Hub is built (M6). | Karazhan's art ties the Hub to the Vault and Moroes; cropping keeps Blizzard's logo off our screen. |
| D93 | **Act 1 is measured on its required path** (M4, session 08) | An act is **3 floors** (6 path fights), then a rest site (Rest +40% or Forage +1 ration; Temper waits for gear) and the boss door. "Clearing act 1" is **reaching the boss door**; the full-run sim (`Tools/runsim.lua`) also reports HP at the door, raw and **effective** (plus every ration left, eaten up to max). Rations heal 33% (conjured 50% of that), start 2, cap 3; Camp's Warm Glow is a 10% shield. Path fights drop **no rations** by default (`Balance.run.rationDrop`, swept at 0/25/50%). | The required path is the run's difficulty floor: anyone can skip side rooms, so targets set on it hold whatever side rooms later give. The sweep showed rations alone barely move a weak player (Basic 25% → 37% at 0 → 50% drops). |
| D94 | **Run-level targets** (revised by D104; settles [open-questions §6](docs/design/open-questions.md#6-run-level-balance-targets-resolved-2026-12-08)) | **Basic bot** reaches the boss door **20–35%** on the required path at 0% drops, and **35–50%** over the whole act once side rooms exist. **Good bot** reaches it **≥90%**, eating **1–2 rations** and losing about **8–12% HP per fight**: this replaces D83's 15–25% per-fight band as the Good-bot target (the fight sim's ≤25% stays as a guard). Baseline (session 08): Basic 25% ✓; Good 100%, 0.9 rations, ~5% per fight ✗. | Six fights at 15–25% would need 2–5 rations, far past "1–2"; the run is the unit that matters. Side rooms should be worth about +10–15 points to a weak player. |
| D95 | **The boss is tuned on arrival HP** (the Basic target is replaced by D121) | When the Vault boss exists, `runsim` adds its fight: the **Good bot wins ≥90% from its p10 effective arrival HP**, and a Basic bot that reached the door wins **about 50% from its median**. | The boss is the act's last attrition check, not a separate wall tuned from full HP. |
| D96 | **Closing the Good-bot gap: harder to avoid, not harder-hitting** | No numbers change now. The next M4 slice is the **Skirmisher, Warden and Echo at rank I** plus **Restless Furnishings**, judged by `runsim` against D94. More 3-enemy groups only as a fallback if the Good bot stays under 8% per fight. **Standing rule:** no lever may push Basic below 20% on the required path. | D83 showed damage moves only the Basic bot; the gap is avoidability, and each of these is built against perfect dodging (hit-and-step-back, held ground, your own Action echoed, sliding props). |
| D97 | **Skirmisher, rank I** (session 09) | It closes with its full Move 4, hits for 5, then takes **2 free retreat steps** to the tile farthest from its target on foot. Each Chill takes a step off the retreat, and Frozen means none. No hit, no retreat. Its intent shows the way back as a dashed line. | It never ends its turn beside you, so Frost Nova can't catch it for free. It was the one D96 lever that moved the Good bot (5% to 6% HP per fight). |
| D98 | **Warden, rank I** (the user's rule, session 09) | In priority order: it guards a room **objective** (within 2 tiles) if there is one; otherwise it **bodyguards an ally** (a Caster first, else the nearest; kept until it dies), staying within 1 tile of it; once it's the last enemy, it fights like a Brute. Beside its ally it **tops the ally's shield up to 6** each turn, and the shield goes when the Warden dies. It starts the fight next to that ally. Rank I: 24 HP, 6 damage, Move 2. | A guard that never chases can be sniped, so it needs a job. The shield makes "kill the Warden first, or Shatter through" a real choice. Runsim cut its HP from 32 to 24 to keep Basic at or above 20%. |
| D99 | **Shields are layers with a lifetime** (session 09) | Each shield on a unit has an amount, a source and a lifetime: **fight** (until spent or the fight ends: Warm Glow), **source** (while its giver lives: a Warden's shield, topped up rather than stacked), or **round** (until that unit's side's next phase). Damage drains the one that ends soonest first. | Different shields can sit on one unit without their lifetimes getting mixed up. |
| D100 | **The Shatter window: Frozen lasts through your next turn** (fixes D27's timing, session 09) | A unit frozen in a round stays Frozen through the following player phase and **thaws as the next enemy phase begins**. A frozen enemy is rooted for its next turn, and you can still Shatter it on your following turn. The same rule applies to the hero. | Under the old timing, Frozen ended on the enemy's own turn, so Frost Nova then Ice Lance never Shattered (the user caught it). frost-mage.md's worked example already assumed this. |
| D101 | **Echo, rank I** (session 09) | At the start of your phase it announces the **last Action you used this fight**. It fires it on its turn at **50% damage, with its frost effect on you**: Frostbolt deals 4 and gives you 1 Chill, Ice Lance deals 2, and Frost Nova walks up, deals 2 and roots you. A copied bolt locks your tile like a Caster's (dodge beyond track 1). Its badge shows your ability's icon. The hero's Chill and root last through their next turn. Until you've cast an Action, it keeps its distance like a Caster. | It aims straight at dodging: the effects cost you Move. The Unraveling's summoned "echoes" are `u.summoned` in code, so the type id is free. |
| D102 | **Restless Furnishings pulled** (session 09) | Built (sliding props aimed at the hero), then **pulled by the user**: furniture drawn as item icons didn't read on the grid. The Vault has no mechanic for now. Cosmetic floor variety may come back later as its own thing. | Flat icons were the cheap render path, chosen because render cost was flagged up front. Proper furniture art would be needed before trying again. |
| D103 | **The fight camera and the fight room's look** (playtest, session 09) | When a fight's room fits the view, the camera **glides** to centre it and holds it there. **Right-drag pans** (a right-click that doesn't move still cancels), and the next move re-centres. Before the fight, a room shows its **actual group**, with its fight portraits, on the tiles where the fight starts them (`State:FightGroup`). | The user saw enemies shift at the threshold and parts of the room off-screen. They have no middle mouse button, so the pan isn't on one. |
| D104 | **The Good bot is the perfect-play ceiling** (revises D94, session 09) | The Good bot sees every telegraph and searches every option, so it dodges whatever is telegraphed: every D96 lever landed on the Basic bot instead. Its D94 targets become **reach the door at least 90% of the time** and **eat at least 1 ration**. Its HP lost per fight becomes a **guard (at most 25%)**, no longer an 8–12% target. Basic stays at **20–35%**. **Next:** a "not too bad" bot, the Good bot with forced slips, to stand for played-well human play. | D83 had already warned that a perfect-information bot dodges almost everything. The user's call: treat it as the ceiling and model fallibility separately. |
| D105 | **Reading intents is the skill** (session 10, the "not too bad" bot) | Two new sim bots are the Good bot with **intent blindness**: on a slip turn it plans as if enemies sat out the enemy phase, then plays that plan for real. **Decent** ignores every intent on half its turns; **Blind** never reads one. runsim: Good 100%, Decent 99%, ignoring one enemy every turn 91%, Blind 37%, Basic 24%. | The gap between the bots is reading the board, not tactics (Blind keeps perfect tactics and still mostly dies), and reading every other turn is enough, so the run is forgiving to a half-attentive player. The user is happy that reading and playing well is the game's skill expression. |
| D106 | **Difficulty levers** (session 10) | **3-enemy groups become the baseline**, and the run's slack gets tighter (rations, Conjure, Camp). Both are tuned in the session 10 difficulty pass, on the final M4 content. | A misread is cheap because fights end in about 4 rounds and rations soak up the damage. More enemy turns and less slack make misreads add up. |
| D107 | **Where elites appear** (session 10) | **Floors 1–2: elites are optional, in side rooms.** **Floor 3's second path fight is a required elite**, the act's gatekeeper before the rest site and the boss. Elites drop +1 ration plus a relic placeholder until relics exist (M5). "Elite on the Path" stays a door twist that adds a second required elite. The required path (D93) now includes the gatekeeper. | Optional elites are a risk-and-reward call that HP carry-over makes interesting. A required gatekeeper gives every act a rising shape and means the boss is never your first elite. |
| D108 | **Run-level targets by reading skill** (session 10; replaces D94's Basic band and D96's floor) | On the required path at 0% drops: **Blind reaches the boss door 15–35%** (a ceiling only since D112), **Decent 90%+**, Good 90%+ with its ration and HP guards (D104). **Basic is a report line only.** | D105 showed Basic models a player who doesn't read the board, which Blind measures directly. D96's "Basic ≥20%" floor blocked every lever that challenges competent play. |
| D109 | **No corner clipping** (revises D49, session 10) | A diagonal step needs **both** orthogonal tiles beside it to be open: to move northwest, north and west must both be traversable. **Terrain only** (walls, props, void); units never block a diagonal. It applies to every unit, exploring and in fights. Melee reach and line of sight are unchanged. | The user's rule: D49 refused a diagonal only between two blocked tiles, so units slid through wall corners. |
| D110 | **Three difficulty dials** (the user's principle, session 10; revises the +25% HP per act in D33 and D62) | **Turns to kill sets how long a fight lasts. Damage sets how much a mistake costs. Enemy mix and tricks set how hard mistakes are to avoid.** Set them in that order: an enemy's threat is its damage times the turns it lives, so a change in turns to kill means retuning damage. **Enemy HP grows only as fast as the hero's damage,** to hold turns to kill on target; damage and rank tricks carry the difficulty across acts. No single hit should take too much of your max HP (a starting guide for act 1 is 25–30%). **A guideline, not final numbers:** it can't be settled until equipment and player growth exist. | Most damage can be avoided by reading intents (D105), so damage tests reading, while extra HP only slows everyone down. Good play barely notices bigger hits it always dodges, so challenging it takes overlapping threats. |
| D111 | **Fights are built on a budget of Actions to kill** (the user's idea, session 10; carries out D106's 3-enemy baseline) | A group's cost is the fewest Actions that kill it, worked out from the balance numbers with Frost's Frostbolts and Shatters: Swarmer 1; Caster, Skirmisher, Echo 2; Brute, Warden 3; +1 when a Warden guards a melee enemy. **Budgets: floor 1 is 3–4, floor 2 is 4–5, floor 3 is 5, elites 6–7.** Groups stay handpicked, mostly 3 enemies, and tests fail if one fits no floor. Every fight room has 4 enemy spots, so no group is cut short. | The hero has one Action a turn, so cost predicts the Good bot's rounds almost exactly (cost 3, 4, 5 took 3.0, 4.0, 5.1). Budgets by floor also give a run a rising shape. Specs that hit several enemies at once will need their own look. |
| D112 | **Blind is a check, not a tuning target** (the user's call, session 10; revises D108) | Blind has a **ceiling only: it reaches the boss door at most 35%** of the time. There's no minimum, and no number is tuned to help it. Decent (90%+) and Good (90%+ with its guards) are what the game is tuned for. | Reading intents is the skill (D105). The Blind bot is there to confirm that ignoring it is punished. |
| D113 | **Chill freezes sooner, and the Brute is worth Shattering** (session 10; revises D27's and D53's thresholds and D82's Brute; Brute HP now 27, D117) | **Chill to freeze: normal 2 (was 3), elites 3 (was 4), bosses 4 (was 5)**; elites and bosses still add 1 per freeze. The hero's own threshold stays 3. **Brute 28 HP (was 16), still 12 damage.** | Most normal enemies died before a third Chill could land, so the Good bot Shattered in 5% of fights; now it's 32%. At 28 HP, two Frostbolts and a Shatter take 3 Actions against 4 for plain Frostbolts. With D111's groups, Decent reaches the door 98% of the time and 93% of the Good bot's fights last 3–5 rounds. |
| D114 | **Frost has no Mana** (the user's call, session 10; replaces D28's mana budget) | Frost's abilities cost no resource. Its economy is the Action and Instant slots, cooldowns (Frost Nova 4, Blink 3) and Frostbolt's 2 Move. The engine still supports Mana, so a spec built around managing it can have it; **Arcane Mage** is the likely one. Frost talents that used Mana need new effects before they're built ([frost-mage.md](docs/design/specs/frost-mage.md#no-resource-d114)). | It plays well without Mana being an active concern. Normal fights are short enough that it rarely mattered, and in a very long one it could leave you with nothing to cast. |
| D115 | **Summoned enemies fall with the real ones** (session 10) | A Necromancer's raised skeletons crumble when it dies. Once no real enemy is left, every summoned one falls and the fight is won, the Unraveling's echoes included. | A sim run never ended: the Necromancer was dead, but echoes arrived as fast as they could be killed. It also makes rushing the Necromancer a real choice. |
| D116 | **The Necromancer and the melee mix** (session 10 tuning; finishes D106, revises D56's elite length) | **Bone Choir Necromancer: 40 HP, a Skirmisher as its helper, 1 starting bone pile,** up to 2 skeletons alive. **Elite fights aim for 6–8 rounds** (was 5–7; the calm is still 8). Two Caster groups became **Brute + Skirmisher** and **2 Skirmishers + Swarmer**. **Rations, Conjure and Camp stay as they are.** | With a Warden helper, the Good bot took no damage from the act's hardest required fight, because only one thing threatened it at a time. 40 HP makes the Shatter save an Action. Over 200 runs per bot, Decent reached the door 92% of the time and the Good bot ate 1.1 rations, so every run target (D108, D112) passed with no slack to cut. |
| D117 | **The Brute dies to a full Nova rotation** (from the user's play, session 11; revises D113) | **Brute 27 HP (was 28).** Frost Nova 3 + Shatter 16 + Frostbolt 8 kills it exactly. | The rotation left it on 1 HP, which felt bad. It still takes 4 plain Frostbolts, or 3 Actions with a Shatter, so the Shatter stays worth it and the fight budgets (D111) don't move. Raising Frost Nova to 4 would have changed every fight. **In general, check enemy HP against whole rotations, not only Frostbolts.** |
| D118 | **Moroes's phase 3 is the midnight chimes** (session 11; replaces the furniture storm, pulled with D102) | Each round the Vault's clock marks **2 full rows or columns, one of them through you**, and strikes them at the end of the round. They hit you and the guests, never Moroes. | Keeps the storm's idea of reading lines and moving, with no furniture art. A collapsing room was the alternative, but it would feel like the Unraveling and could box in a 2×2 boss. |
| D119 | **Vanish** (session 11) | His turns alternate **the cane and Vanish**. He marks a 2×2 landing spot over you a turn ahead and **stays targetable**. On his turn he appears there and strikes everything on it or within 1 tile, his own guests included. **If he's Frozen on that turn, it's cancelled.** | If he really disappeared, phase 1 would waste a turn with nothing to hit. On open ground, 2 steps clear it, which is what Frostbolt leaves you. The cancel gives Chill a purpose, and Resolve keeps it from working every time. |
| D120 | **The dinner guests** (session 11) | At phase 2, **once**: a melee guest and a caster guest, **8 HP each**, on tiles marked a turn ahead. Standing on a mark doesn't block them. They fall when he dies (D115). | Each costs 1 Action, so clearing them or racing Moroes is a real choice within an 8–12 round fight. |
| D121 | **How hard the act 1 boss is** (session 11; replaces the Basic half of D95) | **Decent wins 70–80%** of the boss fights it reaches. **Good wins 90%+** from its p10 effective arrival HP, as before. | Basic is only a report line since D108. This makes him clearly the act's hardest fight, but one most decent players get past. |
| D122 | **How boss phases change** (session 11; details of D34 and D53) | New phases come at 2/3 and 1/3 HP (moved to 3/4 and 1/2 in D126). Crossing one **announces the next phase at the start of your next turn** and clears his Chill, Frozen and Resolve; the change then **takes his turn**. Phases come one at a time, and freezing doesn't stop them. | You always get a turn to prepare, and a big hit can't skip part of the fight. |
| D123 | **The boss on screen** (session 11) | Overlapping marks keep their icons: a chime lane shows its bell inside a Vanish's lighter zone, and Blink's target tiles show the Vanish or bell icon where you would still be hit. His name sits in the location line, not over the bar. | Blink is the main way out, so picking it must not hide what you are escaping. Beside the title plate there are only 150 px at 32 px tiles, too few for his name. |
| D124 | **Freeze text says what a freeze can and can't do** (session 11, from play) | A phase announcement adds "Freezing him won't stop it", as Vanish says "Freeze him to stop it". Spell previews on elites and bosses show the Chill they reach ("Chill 2 of 4") when that falls short of a freeze. This advice shows only for a spec that can freeze. The rules (D53, D122) are unchanged. | The user cast Frost Nova to stop the guests; nothing said that Nova only adds 2 Chill to a boss, or that a phase change can't be stopped. |
| D125 | **Control comes in types** (session 11, the user's idea) | **Slow** (less Move), **root** (can't move, still acts), **interrupt** (stops a cast) and **stun** (loses its turn; a Stagger on elites and bosses, D53). Each enemy ability lists the types that stop it (`ns.EnemyAbilities`), each spec lists the types it has, and tooltips name only yours: "Stopped by: root (Frozen)". Vanish: root or stun. Bolts and raises: interrupt or stun. Melee hits: stun. Phase changes: nothing. Frozen is a root that can also be Shattered. **Types say what control does; Resolve still says how hard it is to land:** Frost Nova keeps adding 2 Chill to bosses instead of rooting them. Interrupts and stuns get their rules with the first spec that has one. | One list instead of a check per ability as enemies and specs are added. An outright Nova root (cooldown 4) could cancel up to half his Vanishes. |
| D126 | **Moroes tuned: earlier phases, softer hits** (session 11, after the user's first win) | 72 HP as before; phases 2 and 3 begin at **3/4 and 1/2 HP** (54 and 36; `phaseAt`); cane 10 → **9**, Vanish 15 → **12**, chimes 10 → **8**. In full runs Decent wins 74% of 192 boss fights and Good 100% of 100, 65% of them in 8–12 rounds (median 12). Act 1's other targets still pass. | The user killed him before a chime struck. More HP mostly made the fight longer (84 HP: 14 rounds, Decent 51%). Earlier phases alone dropped Decent to about 50%, so hits got softer. Known: Shatters on him are rare (14% of Decent's fights, 38% of Good's), because phase changes clear Chill. |
| D127 | **Chime lanes are 3 wide** (session 11, the user's idea after playing) | Each chime lane covers its row or column and one either side (`chime.width = 3`), so dodging the one centred on you takes 2 of your 4 Move. A lane parallel to yours keeps at least one clear line between them. Damage 8 → **7**. Full runs: Decent beats him 76% of 192 times, Good 100% of 100, 68% in 8–12 rounds. A safe tile is within 4 steps in about 999 rounds of 1,000; the rest need Blink. | 1-wide lanes took one step to dodge, so they didn't need dodging. With 8 damage the Decent bot dropped to 70%, the edge of D121. |
| D128 | **Talent timing in the slice** (session 12) | T1 is picked after act 1's floor 1 (D30). **In the M4 slice only, T2 is picked at the rest site, before the boss door**, so the one-act slice gets both tiers; D30 is unchanged for the full game. A pick that's due blocks walking, Rest/Forage and the boss door; eating still works. Whether a pick is due is worked out from where the run is, so saves from before talents get theirs. | D30 puts T2 after the act 1 boss, where the slice ends, so the pick UI and the T2 spells would never be played. |
| D129 | **Mana-free T2** (session 12; after D114) | **Cone of Cold**: Action, 5 damage and +1 Chill to everything in it, cooldown 3. **Ice Barrier**: Instant (shares the slot with Blink), a 15-point shield for the fight, cooldown 5. **Evocation moves to Arcane.** **Frostfire Bolt** becomes T2's third, unlockable option, built once damage over time exists. | Both spells assumed Mana, which Frost lost (D114); cooldowns and the slots already limit them. Evocation only refilled Mana. |
| D130 | **Cone of Cold's shape** (session 12, the user's design) | You aim at one of the 4 tiles beside you (cardinal only). The cone is that tile, then 2 rows of 3 beyond it: 7 tiles. A tile is hit only if you can see it (my call). Picking it marks the 4 aims; hovering one shows the cone and its preview. | Reads at a glance and fits the grid; cardinal aims keep it to 4 clear choices. |
| D131 | **Ice Shards, and only ★ talents for now** (session 12) | Ice Shards: when Frostbolt hits, a shard strikes one enemy touching the target (diagonals count) for 50% (4) and +1 Chill; the one with the least HP if several (ties: lower id). It is shown everywhere: a mark on the enemy it would hit when you hover a target, a shard in playback, and a log line. **Each tier offers its 2 ★ options**; the third (Winter's Chill, Frostfire Bolt) shows locked until the mastery track (M6). Arctic Reach is a flat +1 range; its staff/wand +2 waits for gear (M5). | From play: the user couldn't tell whether Ice Shards did anything, because it only fires when enemies touch and nothing showed it. |
| D132 | **Abilities are data** (session 12, the user's request) | Each ability has a `delivery` (bolt, area, self, move), an area `shape` (around, cone) and a list of `effects` (damage with built-in Shatter, chill, freeze, shield) whose numbers live in Balance. One handler per delivery runs them; a talent that splashes is a rider on bolt hits. The Echo, the overlays, playback and the sim bot work from these fields, so a new spell is data and strings. | Every spell had its own branch in the engine, the Echo, the renderer, playback and the bot. |
| D133 | **An Echo copies area spells as telegraphed casts** (session 12, the user's design) | For an area spell (Frost Nova, Cone of Cold) the Echo locks a spot it can reach, an aim and the tiles from that spot, and marks its route and the shape at its destination. **A root stops the walk, not the cast:** if it falls short it casts from where it stops, re-aimed at the tile it locked; if no spot covers you it still casts your way. Stun and interrupt stop the cast (`EnemyAbilities.area`, D125). Ice Barrier and Blink aren't copied; an unknown delivery is copied as a bolt. | A copied Nova used to be an unmarked melee hit. Telegraphed areas are dodgeable, and an Echo that can't reach still leaves a zone to avoid. |
| D134 | **The sim picks talents** (session 12) | `runsim` picks each tier's ★ talents at random from the run's seed by default; `build=shards+cone` (or any pair) pins one build and `build=none` is the talentless baseline. Reports split by build. The Good bot casts a self Instant (Ice Barrier) when it saves HP that round. The fight sim stays talentless. | One build per process gives clean comparisons; random matches what players spread across. |
| D135 | **Chimes back to 8 for a talented slice** (session 12, the user's call) | Moroes' chime damage 7 → **8** (D127 had lowered it). Full runs, 200 each: Decent with random talents beats him **78%** of 193 times (each build 73–81%; Arctic Reach builds 81%, within the noise of ~±6 at this size); talentless **73%**; Good 100% with random talents and without, 72% of wins in 8–12 rounds. Every other act 1 target still passes. | With T1 and T2 both before him in the slice (D128), Decent beat him 82% (Arctic Reach builds 83%), over D121's 70–80%. |
| D136 | **Gear's stats in M4** (session 13, the user's pick) | A weapon adds **damage to every damaging hit** you deal; armor adds **max HP**. Quality steps: white **+0**, green **+1 damage / +6 HP**, blue **+2 / +12** (Epic and up are M5). The hero starts in a white staff and a white robe, so the old tuning is the baseline. Arctic Reach's weapon range stays parked for M5. | Easy to read and to sim, and they move the turns-to-kill and HP dials (D110). Flat armor was the alternative, but +3 armor would erase the swarmer's 4-damage hit. |
| D137 | **M4's items** (session 13, the user's pick) | Two slots (weapon, armor) and a **6-slot bag**; selling only at a vendor, for **1/3** of the price. 3 weapons (staff, wand, dagger) and 3 armors (robe, vestments, garb), all rolled white, green or blue; in M4 they differ only in look. Trinkets, consumables and the belt wait for M5. Changing max HP moves current HP by the same amount, so swapping armor out and back is worth nothing. | Enough to make finds a choice (wear, bag, sell) without M5's full system. |
| D138 | **Gold** (session 13, the user's pick; starting numbers) | Path fight **8–12** (seeded per fight), plain fight side room **double**, elite **25**, chest gold **20–30**, the boss nothing. Prices: white 15, green 30, blue 50, ration 15, Reverie 40. Lost when the run ends (D22). The sim's bots earn about 130–150 gold an act and spend about 70. | Fights and chests both pay, so a player who skips side rooms still has something to spend. |
| D139 | **The M4 vendor** (session 13, the user's pick) | Each vendor's stock is **seeded per room**: 1 weapon and 1 armor (white or green; blue possible on floor 3; no white since D156), 1 Reverie you didn't hold, and rations. Sell is in; Restock and Cleanse are M5. One goblin-trader look. A bought item waits as a find (Equip / To bag / Leave). **The room has one shape** (7×5): a U of **wooden counter** (a see-through tile you can't walk on), 5 wide and 3 deep, stands against the wall facing the door; the goblin (a creature bust with a yellow neutral ring) stands inside it one row out, with **shelves showing the stock** around him (a sold item leaves its shelf; hovering one shows it and its price). The trade opens when you **step up to the counter** (any tile touching it), not on the threshold; walking along the counter doesn't reopen it, and clicking the goblin or the counter walks you up (the user's client check). Each trader is a male (7093) or female (7909) goblin, seeded per room (the user's pick in the client; `/dreamfold goblin` overrides until reload). | "Fixed stock" read as no rerolls, not the same items every run. |
| D140 | **The M4 side-room pool** (session 13, the user's pick) | Side rooms are fight, elite, chest or vendor. Shrines (M5) and events (M6) left the pool; the full list is still shuffled, so floor layouts didn't change, only the icons. A **plain fight side room is a real optional fight** (up to 3 enemies, double gold). Fight and elite side rooms are **7–10 × 5–7** (chests and vendors stay 5–8 × 4–6), since 3 enemies in a 5×4 room left no room to kite (the user's client check). Chests are plain, with one seeded roll: about **50% gold, 35% gear, 15% a Reverie**. The find **lies on a tile in the room**, shown as its icon, and you pick it up by stepping on it, rather than a dialog on the threshold (the user's client check). A Reverie you already hold by then turns to gold. A gold find lies in **3–4 piles** on separate tiles (the same total), each picked up as you walk over it without stopping the walk. Locked and cursed chests wait. **Side-room doors show no icon for now** (D37's door icons are behind a switch, `GridRenderer.SIDE_DOOR_ICONS`). | Wires up every icon the slice shows, so no door does nothing. |
| D141 | **Reveries are spec-neutral** (session 13, the user's rule) | A Reverie hooks only generic data (damage dealt, a cast's Move cost, max HP, ration heals, gold) and never names a spec's ability, talent or status. Spec-flavoured Reveries wait for per-spec pools. A test checks the data. | Frost is the only spec so far; this keeps the shared pool from quietly becoming a Frost pool. |
| D142 | **M4's seven Reveries** (session 13) | Common: **Dreamer's Mantle** (+8 max HP), **Glinting Purse** (fights pay +50% gold), **Dreamer's Appetite** (rations heal +50%), **Frayed Echoes** (enemies start each fight with 3 less HP). Uncommon: **Quickened Dream** (your first cast each fight that costs Move costs none), **Opening Strike** (your first damaging hit each fight deals +5). Rare: **Emerald Bloom** (a flower grows where an enemy falls; stepping on it heals 4, under D54's ceiling, and locks in the Move). Sources: an **elite offers 1 of 3** (replacing D107's relic placeholder), a chest can hold one, the vendor sells one. Each is held at most once. | Deterministic, no % chances (rooms.md). |
| D143 | **Temper at the rest site** (session 13) | A third choice beside Rest and Forage: **+1 quality step on a worn piece**, white → green → blue (blue is M4's cap). Forage stays +1 ration, since consumables are M5. | D40's Temper, minimal. The bots temper when Rest would mostly be wasted. |
| D144 | **Moroes retuned for a geared hero** (session 13) | With the economy, Decent beat him 97% at the old numbers. Moroes HP **72 → 84**, cane **9 → 11**, chimes **8 → 10**. Full runs, 200 each, random talents, economy on: Decent reaches the door **91%** and beats him **77%** (builds 76–79%); Good 100%, 95% of wins in 8–12 rounds; Blind reaches the door 10%. The roomier fight side rooms (D140) took Decent to 93% and 81%, so HP went **84 → 88**: Decent **93% / 75%**, Good 100%, 86% of wins in 8–12 rounds, Blind 11%. Decent skipping every side room: door 96%, boss **66%**, so side rooms are worth about **+7 points** of act clears (D94 asked +10–15). The bots take a side fight at 75%+ HP, an elite side room at 90%+. | Turns to kill first (D110): HP alone pushed his fights past 12 rounds before the win rate fell, so damage took the rest. |
| D145 | **Blizzard's terms and how we publish** (session 14, checked 2026-12-11) | Checked against the Blizzard EULA (rev. 2024-03-21, which covers every Blizzard game; Forever has no separate terms), the Blizzard Legal FAQ and the UI Add-On Development Policy. **Dreamfold is compatible:** it gives no advantage over other players, never controls the character, sends no network or chat traffic and uses only the add-on API. It is free, its Lua is plain and visible, and it ships none of Blizzard's assets (client files are referenced by ID). **Rules from here on (the user's commitments):** no paid or premium version and **never any donation request, of in-game or real-world value, anywhere**; no ads; no domain name for the project; distribution only on **CurseForge**, with a related **Discord server**. The CurseForge page, README and Discord say it's **fan-made, not affiliated with or endorsed by Blizzard**, with Blizzard's trademark notice. Soft spots, accepted: Blizzard can disable any add-on at its discretion, and the story content (Medivh's echo, the fourth act) sits nearer fan fiction than most add-ons. That's still an in-game add-on, not the "adaptation" in other media that the FAQ forbids. | The listing needs to be clean before anyone outside sees it. Not legal advice, so recheck if Blizzard publishes Forever-specific terms. |
| D146 | **The beta's specs** (session 14, the user's pick) | The CurseForge beta ships **Frost Mage, Arms Warrior and Affliction Warlock**, each fully implemented: T1–T6 plus mastery (22 talents, D30) and the §7.3 identity checklist. Frost and Arms are open from the start; Affliction is the first Lucidity purchase (D61). **Beast Mastery** headlines the first post-beta update; Subtlety comes later. | Three playstyles for the least new engine: control, melee, and ranged attrition (damage over time, drains under D54). The pet is the biggest new system and deserves its own tuning time. Subtlety's stealth needs the most thought about fitting intent reading (D105). |
| D147 | **The beta's biomes and Hearts** (session 14, the user's pick) | Full 3-act runs through **the Vault, Verdant Hush and Nightmare Bloom**, one Heart each (D35). Act 2's Dream-or-Arcane roll (D31) is fixed to the Hush until the **Mana Rift** arrives in the first post-beta update. | A biome is the biggest unit of content: signature enemies, ranks II–III, a twist and a Heart. Three is the fewest that give a full run. |
| D148 | **The beta's Gate and meta** (session 14, the user's vision) | A working Slumbering Gate:<br>• your **logged-in character** in the middle (a DressUpModel), dressed in a fixed outfit for the selected spec;<br>• spec select;<br>• links to the **Dungeon Journal** (the Bestiary) and the **Lucidity shop**;<br>• a stone ring with layered, rotating circles floating behind the character.<br>The full Lucidity loop comes with it: Affliction bought per D61, per-spec mastery tracks for talent options, run history. Merrow's Gate lines, campfire tiers and the event framework wait for v1. The detailed design gets its own decision session when it's built, after an in-client probe of DressUpModel and TryOn. | The hub is the player's own character dreaming before the gate. The model only renders on the Gate screen, never during a run. |
| D149 | **Two friends-and-family rounds** (session 14) | **F&F 1** ends M4, on the act-1 Frost slice. **F&F 2** comes on the feature-complete beta build, before CurseForge. Both are shared as a zip in a private channel on the Discord (D145). The F&F 1 scope is in §12's release gates; it includes a copy-paste run summary for bug reports. | Learn whether the core loop works for other people before building two specs and two biomes, then shake out the beta before strangers see it. Testers rarely write good bug reports, so the summary does it for them. |
| D150 | **Merrow's hints and the teaching floor, built** (session 14; refines D71) | **15 hints,** once per account: intents, Chill, Frozen and Shatter, telegraphs and locks, rations and Eat, Camp, the Unraveling, the talent pick, finds on the floor, the vendor, the rest site, the boss door, and three the user added: picking an ability (click a target; a right-click without dragging cancels), self-casts (their key again, or click yourself), and End Turn's second press. D71's "pair of doors" waits for route doors. **The bubble:** Merrow's portrait (display 109) with a speech bubble at the grid's top-left. It closes on its ×, when the next hint replaces it, or 12 s after your next action. Hints show in the bubble only, not the log (the user's call after a first look), and simultaneous hints queue. Only the × takes clicks. **The teaching run:** the account's first unseeded run. Floor 1 has fixed path fights (a Brute, then a Brute with 2 Swarmers) and one chest room; floors 2–3 are normal. The flag is set when it starts, so it happens once. **The cog menu** has a "Merrow's hints" checkbox and **Replay tutorial**, which resets the hints and the teaching floor. | Testers learn inside a real run. The double-press and right-click cues were only log lines before, which was easy to miss. |
| D151 | **Route doors dropped; an act choice proposed instead** (session 15; supersedes D38, pending) | Route doors are **out of M4**, and the floor exit stays the single 2×2 portal. While the twists were being worked through, the user preferred a different idea: **at the start of acts 2 and 3, choose 1 of 2 biomes, each with an act-long modifier.** It needs more biomes than the beta has (act 2 is fixed to the Hush until the Mana Rift, D147), so it waits, and whether it adds enough is still open (open-questions §10). Candidate modifiers, from the twist talk: **Elite on the Path** (as D38 wrote it, the usual elite drop), **Bounty** (+1 enemy every fight, gold ×2), **Lean Times** (rations and Warm Glow halved). Darkness is weak as written, since rooms light whole and fights show everything. D71's "pair of doors" hint goes with the doors. The Vault mechanic stays out too (D102). | Doors added a choice every floor that mostly restated the reward tables. A choice per act is rarer and bigger, and fits biomes, the largest unit of content. |
| D152 | **The Gate, built** (session 15; fills D148, refines D42, D66 and D91) | **G1** With no run, the Gate fills the main window (grid, column and bar hidden; the strip with the cog and × stays). **G2** The art came from a client probe (`/probe gate`): the Great Tree's Emerald Dream portal model (`WorldTreePortal01`, 197068), pitched to face you, inside three turning rune rings (AuraRune A and B, AURARUNE1), standing in a Vault room drawn as a perspective floor with the Vault's wall behind and a soft shadow under the gate. **G3** A button starts the run; the gate is cosmetic. **G4** A row of spec icons: Frost selectable; Arms and Affliction locked, "Coming in the beta". The selected spec dresses your character in its T0.5 set. **G5** Dungeon Journal and Lucidity buttons shown locked; a live "Last run" line reopens the summary. **G6** Merrow gives hints only (her model maybe later). **G7** D42's stations map as Waking Stone → Enter, Spec Altar → the spec row, Quartermaster and Workshop → Lucidity, Archive → Journal and Last run. **Coming back** (replaces D66's waking, the user's design after trying it): you fade in falling out of the portal (animation 40), land (39), then cheer (68) after a win or cry (77) after a death; the summary then rises in near the Gate's top. A win first lingers a moment on the cleared board. **Leaving:** Enter turns you to the portal, walking (4), and you jump (37) up toward it and fade out; then the run starts. Fast halves these, Instant skips them, and a click skips ahead (session 16: the linger is gone, and both swaps fade through black, D155). **The hero's grid token** is now a frozen live model in the same T0.5 set, an exception to D1 (one model, about 1–6% of a frame, M0's probe); its square corners are rounded off by masked copies of its tile (floor, grid line, wash). | The sleep-and-wake animations didn't blend well on the dressed model; falling back through the portal reads better and mirrors leaving. Locked entries show testers what the beta adds without building it. |
| D153 | **Save & Reload UI** (session 15; replaces D68's Save & continue button) | An item in the cog menu: it stops any walk and reloads the interface, then reopens the window once the world is in (half a second later, so the hero's model is ready). The run is saved as you play, so you come back where you stood. The user may remove it if it causes trouble. | A clean way to save to disk without a logout. A menu item is less clutter than a bar button behind a setting, which was tried first. |
| D154 | **The panel rework** (session 16; refines D55) | **The right column** is YOU, TARGET (taller, 240 px), then a scrolling **log** (last 100 lines); the floor map panel is gone, and gold and rations sit at the foot of YOU. **The bottom bar** (74 px) holds only player controls: 40 px icons for abilities, trinket and belt; Eat, Camp, Conjure and Gear as icons, right-aligned (bread, the Basic Campfire Kit, a cinnamon roll, a bag); Undo Move and End Turn in a fight; and one line of how to use the picked ability (the targeting prompt left the log). The "ABILITIES · TRINKET · BELT · LOG" label is gone. **The Gear pane** shows an empty trinket slot. **The boss's** phase and phase-marked HP moved from the top strip into TARGET when he's the target. | The map panel duplicated the grid, and the log needed room. Controls in one place, with the how-to line beside them, read faster than log lines. |
| D155 | **Modern window chrome, one panel skin, fades** (session 16) | **The window** is WoW's `PortraitFrameTemplate` by default, with Dreamless Waking's icon (spell 1270648) as its portrait; `/dreamfold chrome classic|refined|modern` switches (the user compared all three in the client). **Every panel, card and the hint bubble** share one skin (`UI.Skin`): modern is a flat dark fill with a 1 px edge (InsetFrameTemplate's nine-slice stretched on small panels). **The add-on list icon** is the same art (`INV_Legion_Faction_DreamWeavers`), and the future minimap button should use it. **A fade through black** (0.25 s each way) covers the Gate → run and run → Gate swaps; your figure stays gone through it; Fast halves it, Instant skips it, and a closed window still finishes the swap. A win now fades as soon as its last hit has played (D152's linger dropped). **Gate polish:** "Whose dream will you walk?", "Enter the Dreamfold", plain link buttons, a black horizon, and the summary in one spot. | A frame that matches the client's own windows looks finished, and one skin keeps panels consistent. The fade hides the swap's pop. |
| D156 | **A content pass and the minimap button** (session 17, the user's calls after playing; revises D11, D47/D81 and D139) | **The Unraveling is set aside** (`Balance.unraveling = false`): no calm rounds, collapses or echoes, no strip bar, and its Merrow hint is out of the list (15 → 14). The module and its tests stay, so it can come back later as a boss mechanic or an ascension modifier. **Vendors stock no white gear:** white's share goes to green (floors 1–2 all green, floor 3 70/30 green/blue). Chests still find whites, as something to sell. **Ice Barrier** becomes an emergency button: 10 shield (was 15), lasting until your next turn (a `"round"` layer) instead of the fight, cooldown 7 (was 5). **Cone of Cold** adds 2 Chill (was 1), so it freezes every normal enemy it hits; cooldown 4 (was 3), the same as Frost Nova. An Echo's copy puts 2 Chill on you (you root at 3). **The minimap button** (pulled forward from M9 for F&F): a plain minimap child button with Dreamless Waking's icon. Left-click toggles the window (refused in combat), right-click opens the cog menu, drag moves it around the rim (angle saved), and the cog menu or `/dreamfold minimap` hides it. It's listed in the Addon Compartment where one exists. **Replaces D11's LibDataBroker/LibDBIcon requirement:** MinimapButtonButton and OneForAll - Forever both collect it (the user checked). Sims (Decent, 200 runs): door 94–96%, Moroes 74% with random talents; by T2, Cone 79–81% and Barrier 68–75%. | The Unraveling rarely came up and added nothing. White shop stock was no upgrade, with no visible Epic effect to temper toward (that's M5), so it wasted shelf slots. Barrier was pressed on cooldown, not saved for a dangerous turn. Cone lacked impact, and the longer cooldown pays for the mass freeze. D11 wanted collectors to group the button, and they do without the libraries. |
| D157 | **M4 closed; the beta build order** (session 18, the user's calls) | **M4 is closed** with F&F 1 out (`0.2.1-ff1`): D48's playtest on real flight paths is F&F 1, and testers' feedback is taken as fix rounds when it comes, without holding up beta work. **The beta is built in seven chunks:** B1 a 3-act skeleton (Frost T3–T6 and mastery, 3-act runs with a Vault stand-in for acts 2–3, full-run sim), B2 Verdant Hush, B3 Arms Warrior, B4 Nightmare Bloom, B5 the meta loop (Journal, Lucidity, mastery tracks, run history), B6 Affliction Warlock, B7 beta polish, then F&F 2 and CurseForge (§12's release gates). **M5's items are spread through the chunks:** B1 brings what a longer power curve needs (the Epic step, trinkets, boss relics), and each biome and spec adds its share. Each chunk gets its own decision session. | Every later piece (biome tuning, Lucidity pacing, item pools) needs a full-length run to tune against, so the frame comes first. Arms arrives while there are two biomes to catch Frost bias in, and act 3 is then tuned for two specs. Affliction is bought with Lucidity, so the meta loop comes before it. Items sized against real acts avoid pools built for content that doesn't exist yet. |
| D158 | **B1's run structure** (session 18, the user's calls) | **D30's talent timing comes back:** T2 after act 1's boss, T3 after act 2's floor 1, T4 after act 2's boss, T5 and T6 after act 3's floors 1 and 2; D128's rest-site T2 ends. The non-★ options stay shown locked until B5's mastery tracks. **Ranks II–III of all six shared types are built in B1,** as enemies.md drafts them, and acts 2 and 3 are played in the Vault's look until B2 and B4 add each biome's signature enemies, elites and Heart. **The Warden's rank II is a short ranged attack** (3 tiles, when you're out of melee) instead of Bulwark; rank III keeps Taunting Roar. | The rank tricks are shared by every biome and the beta needs them anyway, so the long run is tuned on real content, not scaled rank I. Bulwark only added more of what the rank I Warden already does (delay the kill); a ranged attack makes it a threat (the user's session-10 idea). |
| D159 | **The Unformed Heart, a placeholder boss** (session 18, the user's call) | A reusable boss template for spinning up any new biome or act, ending acts 2 and 3 in B1. **A 2×2 body** whose name and display ID come from the act's data (a neutral default). **Three phases** at 100/66/33% (D34), with D122's phase rules. **Phases are additive:** phase 1 a strike or bolt; phase 2 adds summoning adds at the act's rank; phase 3 keeps both and adds a telegraphed area attack. **Everything is tunable per biome and per act** in data: HP, damage, the add count and types, the area's shape and the cooldowns. A real Heart replaces it by pointing the act at its own boss data or module. The **act-end hooks** (the Heart falls → the boss relic pick → the next act) are shared by every boss. | More biomes are coming, so the plug-in is built once rather than a throwaway per act. Runsim needs a boss-sized fight at every act's end for the run's curve to be right. |
| D160 | **A full heal between acts** (session 18) | When an act's Heart falls, the next act starts at full HP. Rations carry over; Conjure resets per act as before. An ascension tier may cut the heal later. | Each act becomes a clean chapter ("I'll clear act 1 before I land") and can be tuned on its own, so act 1's tuning stays valid. Slay the Spire does the same, with a later ascension tier trimming it. |
| D161 | **Icy Veins without Mana** (session 18; revises the drafted T4) | **Icy Veins** (Instant, once per fight): for 3 turns, **Frostbolt costs no Move** and applies +2 Chill. T6's Veins of Ice and Lasting Veins are unchanged. | The draft's "Frost spells cost half" did nothing once Frost lost Mana (D114). Frostbolt's real cost is its cast time (D86), so the capstone halves the thing Frost actually pays and keeps the faster, colder fantasy. |
| D162 | **B1's items** (session 18; part of M5, sized for the beta) | **Epic quality**, +3 damage / +18 HP, with **a spec-neutral dormant effect on each of the 6 items**, shown greyed out from the start and woken at Epic; **Temper caps at Epic**. **4 spec-neutral trinkets:** on-use, they take your Instant, one limit each (a cooldown, once per fight or once per floor). **A boss relic pool of 6**, offered as pick 1 of 3 when the act 1 and act 2 Hearts fall (the last Heart ends the run). **Reveries grow from 7 to about 12.** Belt consumables wait for a later chunk. The actual effects are drafted as a list for the user's review before they're built. | A 3-act run needs a power curve beyond blue, and tempering whites needs somewhere to lead (open-questions §9). A run shows about 6–9 Reveries, so 7 ran dry. |
| D163 | **Full-run difficulty targets** (session 18) | Act 1's targets are unchanged (D94, D121). **Acts 2 and 3 each:** the Decent bot reaches the door ≥85% of the time and beats the Heart 70–80%, measured from the act's start. **A whole run:** Decent wins about **25–35%**, Good wins **≥60%**. Blind stays a check only (D112). Tuning iterates on 100-run batches and signs off on 200 (about 45–75 min, watched). | Each act keeps act 1's feel, and a decent player wins about one run in three, a usual base-difficulty rate for the genre; ascension carries the challenge later. |
| D164 | **Rank II changes from the CP2 check** (session 18) | **Pounce** is picked live like a melee hit, so it follows you (escape it by getting past its 3-tile leap or by rooting it). **The Warden's shot** is always telegraphed when it's out of melee: it shades its 3-tile range from where it will stand and whiffs outside it. **Hamstring replaces Pack Tactics** for the Swarmer: each hit costs you 1 Move next turn (it stacked at first; since session 18 it doesn't: a pack's bites cost 1 Move in all) (first called Nip; renamed in the same session, and the Skirmisher's rank III root is provisionally **Hobble**). **The Bone Choir Necromancer** bolts like a Caster of its rank. **Act 1's elites stay rank I**; from act 2, elites fight a rank up (D62). A ranged shared type is open question 11. | The user's call after playing it. Pack Tactics needed you surrounded, which a Frost mage avoids, and a locked pounce was too easy to sidestep. Move is a Frost mage's defence, so Hamstring works against kiting from the first hit. |
| D165 | **The rank II Echo copies your last Instant** (session 18) | Alongside your last Action, a rank II Echo copies your last Instant, decided at the start of your phase like the Action. A movement Instant (Blink) is used when it helps: to reach a spot where its copied Action covers you, or to get a clear shot. Otherwise it walks. The landing tile is marked. A root stops it (the cooldown it first had was dropped in D166). Self Instants have nothing to copy. This replaced "copies the movement ability you used this phase". | The user's idea after the CP2 check. Copying only the same phase's Blink almost never showed, because the Echo's plans are set at the start of your phase. Copying the last Instant lets it plan the jump and telegraph it, and makes the Blink-in-and-Nova combo possible. |
| D166 | **No dead turns for casters; the Echo as a hazard** (session 18) | **A cast costs an enemy 2 Move** (as D86 for you); the Caster's Move is 4. Out of range or sight at the start of your phase, a bolt-caster (Casters, the Necromancer's bolt turns, an Echo's copied bolts) plans a walk of its Move less the cost, then marks the in-range tile in sight that's closest to you. The walk and the 3×3 zone are both telegraphed and locked. A Chill or Freeze after the lock cuts the walk short, but the cast still goes off. **The Echo:** its copies (Actions and Instants) ignore cooldowns. A copied bolt follows the caster rule, Blinking first at rank II if it must. A copied area spell **follows you live**, like a pounce, rather than locking at the start of your phase. A copy costs it what it costs you. All ranks, act 1 included; CP7 retunes. | The user's call: casters spent whole turns just walking, which melee enemies never do. The Echo should make you think about what you're enabling it to do whenever you use an ability near it. |
| D167 | **The rank II Echo copies self Instants too** (session 18) | Rank I copies your last Action. Rank II copies your last Action and your last Instant, whatever its delivery: a movement Instant (Blink) it uses to get in range (D165), and an Instant you cast on yourself (Ice Barrier) it casts on itself, at its 50% share (a 5 shield), at the start of its turn. Both are fixed at the start of your phase, like the Action. The copy is generic, by delivery, so other classes' self buffs work with no extra code. Replaces D165's "self Instants have nothing to copy". What rank III does is open (open question 13). | The user's call: rank II copies both of your choices each turn, so every Instant you use near an Echo feeds it, not only Blink. |
| D168 | **Conjure is a free Eat** (session 18) | The Mage's Conjure (D57) heals on the spot, once per act: half a ration's heal, with no ration used or added. It no longer counts toward the ration cap or vanishes at the act's end. It needs HP to heal, like Eat. Eating stays unlimited and back to back, so Conjure then a ration is fine. A save holding an old conjured ration gets Conjure back instead. Greyed-out bar buttons (Eat, Camp, Conjure) now show their tooltips, with the reason they can't be used. | The user's call: a conjured ration in the stack didn't read well. A tooltip that vanishes when the button greys out hid exactly the information you need then. |
| D169 | **Rank III, and the Charge follows through** (session 18, B1 CP3) | The rank III Brute gets **Sunder** instead of Cleave: its hit leaves you taking +2 from every enemy hit until your next turn ends (no shield piercing). A **missed Charge follows through**: the Brute stops at the first tile of its rush that has you in reach and hits normally, so only getting 2 tiles clear of the line dodges it (session 18: with Move 3 and a 3-tile line, walking the leftover Move from the line's end only ever hit beside the end). **Hobble** roots you once every 3 rounds; **Rally** gives the rest of the pack +1 damage per fallen Swarmer for the fight, stacking (not +1 Move: they reach you anyway). **Ward** and **Taunting Roar** are built as planned (Roar every 3 rounds, within 4 and in sight, tracking you). The Necromancer gets the Caster's Ward at rank III. The rank III Echo Splits (D170). | The user's calls: Cleave did nothing without a pet, and a debuff makes the Brute a setup for the rest of the room (closer to WoW's Sunder Armor). A dodged Charge was a free turn. The cooldowns are my call so a rank III room can't root or pull you every turn; CP7 tunes them. |
| D170 | **The rank III Echo Splits** (session 18, B1 CP3) | Rank I copies your last Action; rank II also your last Instant; rank III also **Splits**: the first time a hit leaves it below half HP (a killing blow doesn't count), a rank I Echo with half its max HP tears off it onto the nearest free tile. Once per Echo; a split never splits. Its HP bar marks the half line until then. | Settled live (open question 13). It works the same for every class (it's about HP, not your kit), it's readable, and it fits the theme. Most-used-ability copies were nearly always Frostbolt; Mirror was hard to read and messy for control effects across classes; full-strength copies were only numbers. |
| D171 | **The Archer, a 7th shared type** (session 18, B1 CP3b) | Fragile (10 HP at rank I, two Frostbolts), Move 3, a 4-tile shot that tracks you like the Warden's and fires even beside you. Rank I holds its tile when it can shoot you, otherwise walks to one nearest 3 from you; it never flees. Rank II **Disengage**: beside you, it jumps up to 2 tiles away (marked), then shoots; a root stops the jump. Rank III **Aimed Shot**: every 3 rounds, when it can shoot you from where it stands, it aims for a turn without moving, then fires for 18 the next if you're still in range and sight; a root, interrupt or stun spoils it. New groups, at most one Archer each, always with someone in front: Archer + 2 Swarmers, Archer + Skirmisher, Archer + Skirmisher + Swarmer, Archer + Echo + Swarmer, Archer + Brute, Archer + 3 Swarmers, Archer + Warden (about a third of fights from act 1's floor 3 on). It counts as ranged for a Warden's ward and group costs. Skeleton portraits stand in. | Open question 11, settled live: the user wanted a hard-to-avoid, high-priority, fragile shooter. Holding and never fleeing at rank I keeps it readable; fleeing and the wind-up arrive with rank. The numbers are starting points for CP7. The first three groups proved too rare in the client; three more were added, keeping floor 3 at least half 3-enemy groups (D106). |
| D172 | **Camp in the boss antechamber** (session 18) | The boss floor counts as a floor of its own for Camp: you can Camp in the antechamber (Warm Glow for the boss fight), even if you Camped on floor 3. | The user's call. Leaving it out was a build-time accident (M4 CP4 counted only path floors), not a decision. Bosses get a little easier; CP7 re-tunes them. |
| D173 | **A root stops your walking, not your casting** (session 18) | When you're rooted (Hobble, or an Echo's copied Frost Nova), you keep your Move for casting (D86) but can't walk; the Move pip reads "Rooted: N Move to cast". Blink still works. Hobble shows as Rooted with a net icon, not Frozen. Enemies are unchanged. | The user's call: a root in WoW stops movement, not spells, and zeroing Move also stopped every cast that costs Move. |
| D174 | **Bolts never mark the same place** (session 18) | When a bolt's marked area (its tile and the tiles within `track`) would overlap one another bolt already marks this phase, it marks a tile 3 from yours instead, as far from its caster as it can mark, clear of the others. It applies to every bolt: Casters, twin bolts, the Necromancer's bolt turns and an Echo's copied bolt. | The user's call: the challenge of a bolt is getting out of its range, and two bolts on one spot were dodged with one step. Spread like the twin bolt (D158), they split your escape. |
| D175 | **The Charge lines you up, every 3 rounds** (session 18) | A rank II–III Brute's Charge has a 3-round cooldown, counted from when it goes off. Out of line, it locks a walk within its Move to a tile that lines you up (fewest steps). The 3-tile rush costs no Move; a miss follows through at the first tile beside you, else it chases with the Move it didn't walk. Beside you it just hits and keeps the Charge; a root, stun or blocked walk doesn't spend it. Locked at the start of your phase, like before. | The user's calls: lining up like an Echo's copies, locked rather than live (readable, and it can't re-aim), and a free rush with a cooldown rather than a Move cost, so it's a big moment every few rounds and the Brute is kitable between them. CP7 tunes the numbers. |
| D176 | **Debug tools live in a separate add-on** (session 19, the user's idea) | **Dreamfold Dev** (`Tools/DreamfoldDev`, grown from AssetProbe) holds every dev command, the test panel and the asset probe. The game keeps one hook, the `DreamfoldNS` global, and a test fails if a dev command turns up in it. **Testing never touches your own run:** it plays on a copy, and Dreamfold's save file only ever holds your own. A **Reports** checklist tracks what needs a look in the client: Confirmed or Discuss, with a note. | Builds for testers and CurseForge shouldn't carry debug code, and jumps used to overwrite the run in progress. Client reports lived only in session logs, where they were easy to lose track of. |
| D177 | **The Charge follows you, every 4 rounds** (session 19; replaces D175's lock and D169's follow-through) | The Brute's walk and rush line are planned live as you move, like a pounce, and it hits you for its full damage. Its cooldown goes from 3 rounds to 4. You avoid it by getting out of its reach, with an obstacle or another enemy in the way, or by rooting it. CP7 checks the damage (20 and 25), which now lands more often. | The user's call after testing it: a Brute that ignored your movement looked wrong. The longer cooldown pays for a sidestep no longer dodging it. |
| D178 | **Aimed Shot ignores roots; displacement is a control type** (session 19; amends D125, D171) | A root no longer stops the Archer aiming or firing. An interrupt, a stun or **displacement** (pushed, pulled or knocked off its tile) does. Only the rule exists: no ability of yours displaces yet, and what else it stops is settled with the first class that has it. | The user's call: a root stops movement, and the Archer stands still to aim. Frost still has distance, line of sight, or killing it during the aiming turn. |
| D179 | **Extra bolts stay on open floor** (session 19; amends D174) | A twin's second bolt, or one moved off another's mark, picks a tile whose whole 3×3 is open floor, then the farthest from its caster; if none fits, the most open. A bolt aimed at you is unchanged. | The user's call. An extra bolt is there to cut off your escape, and taking the farthest tile often wasted part of it on a wall. |
| D180 | **A Shard copies what its parent copies** (session 19; amends D170) | It tears off as a rank II Echo, so it copies your last Action and your last Instant. Still half its parent's max HP, and it never splits. | The user's call: it's a piece of the same Echo. |
| D181 | **An Echo opens with your basic attack** (session 19) | With no Action of yours to copy yet, it copies the first ability of your spec's kit (Frostbolt) at its usual 50%, telegraphed like any copied bolt. A copied Instant still waits until you've used one. | Its first turn did nothing. This is still your own magic, needs no new rule per class, and shows a new player what an Echo does. Remembering your last fight's Action was turned down: hard to keep in mind and easy to game. |
| D182 | **Extra bolts close in around you** (session 19; amends D174, D179) | Every extra bolt is measured from you, not from the bolt it avoids: exactly 3 tiles from you, its area against the one on you. It prefers a whole 3×3 on open floor, then the spot covering the most floor you could still walk to. With no such tile, it takes the closest other one to you. Bolts still never overlap. A Shard's first copy, locked as it tears off, follows the same rule. | The user's report: with two Casters the extra bolts looked random. The second Caster's twin was placed around its own moved bolt and usually landed 4–6 tiles from you, threatening nothing. |
| D183 | **Only Aimed Shot shades its range** (session 19; amends D164) | Ordinary Archer and Warden shots no longer shade the tiles they reach. Aimed Shot still does, on its aiming turn and its firing turn. The hovered threat zone is unchanged. | The user's report: the line to you and the move preview already say what will hit you. Aimed Shot is the one to plan a turn around. |
| D184 | **Debuff icons in YOU and TARGET** (session 19) | One row of icons in each, with tooltips: name, effect with its numbers (an elite's "2 of 4 Chill to freeze it"), when it ends. No numbers on the icons, and nothing shows before it's applied (the user's check). YOU: Hamstrung, Sundered, Rooted, Frozen, Chill. TARGET: Chill, Frozen, Rooted, Rally's bonus. They replace the words on YOU's HP bar and TARGET's status line. Move shows what Hamstring and Chill took: "Move 3 (-1)". | The user's report: what's on you was hard to find. Icons stay readable when several stack up, and later classes' effects join the same row. |
| D185 | **TARGET stays on the last enemy you moused over** (session 19) | Moving the mouse off an enemy leaves it in TARGET. Hovering another, Tab or a click changes it; if it dies, TARGET goes to the enemy acting first. An enemy sliding under a still mouse during the enemies' turn doesn't take it. | The user's request. It also lets you reach TARGET's icons to read their tooltips. |
| D186 | **Two Unformed Hearts** (session 19; refines D159) | Act 2 ends with a caster (bolts, keeps its distance), act 3 with a brute (chases, hits up close). Phases, summons, the area attack and the panels are shared (`Game/Heart.lua`); each version is data. Both are called "The Unformed Heart" and wear a stone golem for now. | A full run meets it twice, and bigger numbers alone would repeat the fight. The user's reason: each version is tuned to where that act's boss should sit, so the real Hearts have a difficulty target. |
| D187 | **The Heart plays a fixed order, one move a turn** (session 19; amends D159) | Each phase is a list, repeated: attack / summon, attack, attack / area, attack, summon, attack. Phases 2 and 3 begin at 3/4 and 1/2 HP, not 66/33%. | You can learn it and plan ahead ("the burst is two turns away, I'll keep Blink"), and a big move costs it its attack. Cooldowns were harder to read; extra moves on top of its attack, like Moroes's chimes, crowd a room that has adds too. The phase marks follow D126. |
| D188 | **The Heart keeps summoning** (session 19) | One add per summon turn, at most two alive, on a marked tile; with two up it attacks instead. Act 2 calls Swarmers (8 HP), act 3 will call Archers. | Killing the add or pushing the boss is a choice every time, and slow play builds pressure without a timer. One at a time because Frost has one Action a turn. |
| D189 | **An area attack per Heart** (session 19) | Act 2: a 5×5 burst over you. Act 3: a shockwave from the Heart through you to the wall, 3 tiles wide near it and 5 from 4 tiles out. Both are marked a turn ahead, never move, hit the adds too, and can always be left with 3 Move. | The burst makes Blink worth saving. The shockwave makes distance, Frost's usual safety, cost more. A slam around the brute would rarely reach a Frost mage. |
| D190 | **The act 2 Heart hits harder where you stand** (session 19; amends D188, D189) | Three bolts, not two. Each summon brings two adds, one from each side of the hall, up to four alive. Each burst marks one more area than the last (one, two, three...). Extra bolts and bursts are only placed where 3 Move still gets you clear of them all. | The user's call: the first version was way too easy (one hit taken on a first attempt), and the Strong bot won without losing HP. |
| D191 | **Act 2 Heart targets and first tuning** (session 19) | Besides D163's 70-80% for the Decent bot, the Strong bot should be hit in nearly every fight, lose a third to half its HP, and still win 90%+. To reach that: the adds are a Swarmer and an Archer with 13 HP, phase 2 starts at 85% HP, the Heart has 108 HP, bolts hit for 8 and the burst for 18 (from 17 and 28). Fresh runs: Decent 69% of 183, Strong 98% of 148 with HP 80 -> 51. `runsim` now prints HP in and out for acts 2 and 3. | Bigger hits never touched a player who dodges; they only punished mistakes. Adds that outlast one spell, one of them shooting, are what costs good play HP. Swarmers alone, at any HP, didn't. |
| D192 | **The Heart's bursts close in for real** (session 19; amends D189, D190) | Each extra burst takes fresh floor beside the marks already there, with no overlap while there's room; its centre may lie in the wall to cover a strip along it. The first can be walked out of with 3 Move; the second always leaves a tile a Blink reaches; from the third on nothing is promised. Bolts keep their 3 Move way out. | The user's report: overlapping bursts with a guaranteed walk out didn't take away safe floor. The Strong bot was hit by 1 of 218. Blink's cooldown (3) is shorter than the burst's cycle (4), so a saved Blink is always there for the second. |
| D193 | **Eat and Conjure preview their heal** (session 19) | Hovering either button shows a pale green piece on YOU's health bar for the HP it would add, up to full; nothing when it can't be used. | The user's request. The number stays in the tooltip (D185). |
| D194 | **The act 2 Heart bursts every 3 turns** (session 19; amends D187, D191) | Phase 3 is burst, summon, attack (one bolt turn dropped). The Heart has 106 HP, bolts hit for 7 and the burst for 17. Fresh runs: Decent 70% of 183, Strong 95% of 148 with HP 80 -> 53. | A third burst, the first that can shut you in, was reached in only 13% of the Strong bot's fights; now about 36%. Blink's 3-round cooldown still comes back in time if it's used as a burst is marked. |
| D195 | **Enemies can be inspected before a fight** (session 20) | Mousing over any enemy you can see outside a fight shows its full tooltip: name, type and rank, HP, stats, tricks, Freeze point, and a boss's phases. It has no intent or turn order yet. TARGET shows it too, stays on the last one moused over until it's out of sight, and keeps it when you step into its room. Both read the fight the room really holds (`State:BuildFight`). | The user's request: reading the room is part of the skill (D105), so it should start at the threshold. |
| D196 | **Arms and items before more tuning** (session 20; reorders D157) | The rest of B1 and B3 merge, in this order: **1** a Mana trial for Frost (D197); **2** a design session for Arms (kit, Rage, talents) and one item pool for both specs, including 2-3 Legendaries for the beta; **3** the items (Epic effects, trinkets, boss relics and their pick, Reveries); **4** Arms' starting kit and T1-T2, with the Frost-only UI gone and a sim bot that plays Arms; **5** act 3's Heart; **6** T3-T6 and mastery for both specs; **7** full-run tuning with both. Then obstacles in fight rooms, the Hush, the Bloom, the meta loop, Affliction, polish. Until step 7, every tuned number is provisional, act 2's Heart (D194) included. | The user's calls: everything so far is tuned without the power items bring, and against a single spec. Designing gear for both specs at once also tests whether "spec-neutral" effects really are. |
| D197 | **A Mana trial for Frost** (session 20, the user's idea; may reverse D114) | Frost gets a small Mana pool, full at the start of each fight, with a higher regen per turn than before D114. Blink is free and Ice Lance always affordable, so low Mana means a weaker turn, never an empty one. It's expected to matter on elites and bosses, not in normal fights. Built off by default (Dreamfold Dev's Loadout tab turns it on); the user decides after playing with it. Starting numbers: pool 10, 2 back a turn; Frostbolt and Cone of Cold 4, Frost Nova and Ice Barrier 3, Ice Lance 1. **Watch for:** free stalling against a lone slow enemy, and one limit too many on top of slots, cooldowns and Move. | D114 was decided while the Unraveling still punished a turn spent kiting (set aside since, D156). Backing off to recover is now a fair choice, something to tune, and something to build items around. |
| D198 | **Frost has Mana again** (session 20, the user's call after playing the trial; reverses D114, settles D197) | Pool 10, full at each fight's start, **3 back a turn**. Frostbolt and Cone of Cold cost 4, Frost Nova and Ice Barrier 3, Ice Lance 1, Blink nothing. Cooldowns and Frostbolt's 2 Move stay. The bar shows between fights too, full. | It felt fine to play: friction the player can be given ways to ease. The trial's 2 a turn was too harsh in boss fights (100 runs, acts 1-2: Decent beat Moroes 41% against 79% without Mana, the Heart 20% against 72%). At 3: Moroes 76%, the Heart 62% (47 fights), Strong unchanged at 98%, with about one dry turn a boss fight and almost none in normal fights. The Frostbolt, Frostbolt, Shatter rhythm pays for itself; spamming Frostbolt doesn't. To be looked at again in the final tuning (D196), once items can ease it. |
| D199 | **You're only offered what your spec can use** (session 20, the user's call; refines D141) | Items, Reveries, trinkets and consumables may name the specs or the resource they're for. Drops, shops and picks skip what doesn't apply: no Mana items for Arms, no Rage items for Frost. Most of the pool stays spec-neutral, and each spec's own pool must be big enough by itself (the 3x rule, D69, counts per spec). | An option you can't use is a wasted slot in a 1-of-3 pick. |
| D200 | **Arms is the Duelist** (session 21) | Rage starts at 0, holds 10, and comes mostly from landing hits (Strike and Charge 3 each); being hit gives 1; backing off costs nothing. **Making an attack miss lights up Overpower** against the enemy that missed: one whose intent would have hit you at the start of your phase, and didn't. Full design: [arms-warrior.md](docs/design/specs/arms-warrior.md). | HP carries over, so Rage from being hit would reward bad play. Overpower's WoW trigger, a dodge, becomes reading intents (D105). Brawler (Rage from being hit) and hit-and-run were turned down. |
| D201 | **Arms' starting kit** (session 21; amends D73) | 70 HP. **Strike** (Action, +3 Rage, 8), **Mortal Strike** (Action, 5 Rage, 16), **Overpower** (Instant, only when lit, free, 8), **Charge** (Instant, +3 Rage, 2–5 tiles, cooldown 3). Passive **Victory Rush:** a kill heals 5 (D54). Overpower is a second starting Instant, allowed because it exists only when lit. No stances. | The same pace as Frost: 32 damage in three Actions. As an Action, Overpower would only be a better Strike. |
| D202 | **Arms' 22 talents** (session 21) | T1 Rend, Weaponmaster, Improved Overpower; T2 Hamstring, Sweeping Strikes, Spearing Strike; T3 Bloodthrill, Tactical Mastery, Improved Charge; T4 Execute, Recklessness, Retaliation; T5 Deep Wounds, Anger Management, Deflection; T6 two upgrades per capstone and Arms Mastery. The third option of T1–T5 is the unlockable one. | Slows and multi-target hits fill the kit's gaps at T2. Each modify tier has an option that depends on the run. Bleeds need damage over time, which Frostfire Bolt waits for too. |
| D203 | **Gear for two specs** (session 21; fills D162) | **Each spec has its own weapons; armor shares its effects and only looks different.** Nine Epic effects, listed in [progression.md](docs/design/progression.md#the-betas-item-pool-session-21). A weapon's bonus damage doesn't apply to bleeds. Arms starts in a white Axe and Breastplate. | Weaponmaster needs weapon types, and a Warrior shouldn't find robes. Sharing the armor effects keeps the work at 9 effects, not 12. |
| D204 | **Six trinkets, plain and +** (session 21; replaces D41's trinket qualities and D162's four) | Four for everyone (Warding Charm, Hourglass Shard, Trickster's Mirror, Tidal Charm), one for Mana (Mana Ruby), one for Rage (Diamond Flask). **No rarity:** a trinket is plain or **+**, which improves one number. They come from chests and vendors. Tidal Charm is the player's first stun and stops everything D125 lists for one. | The + is the user's idea: a trinket is one effect, so four quality steps would be mostly filler. |
| D205 | **Boss relics** (session 21; fills D162) | Eight: four for everyone, two per spec, so each spec can see 6. Each has a real drawback. Pick 1 of 3 when the act 1 and act 2 Hearts fall, **or leave them for 40 gold.** | With drawbacks on all of them, a forced pick could punish beating a boss (the user's question). |
| D206 | **Nine new Reveries** (session 21; fills D162, refines D141) | 16 in all, 13 that each spec can find: 3 more for everyone, 3 for Frost, 3 for Arms. **Lingering Rage** carries up to 3 Rage into the next fight, an exception to resources resetting. | A run shows 6–9. The Frost ones, with the Staff, Wand, Mana Ruby and Bottomless Vial, are how Mana is eased (open questions §18), so no talent is needed. |
| D207 | **Three Legendaries for the beta** (session 21; narrows D41) | **Atiesh** (Frost's staff), **Gorehowl** (Arms' axe) and the **Shroud of the Last Guardian** (armor, both), with Epic stats and a unique effect. **The Heart Ember is the beta's only source:** at each Heart's relic pick there's a 1 in 5 chance that one replaces a relic; at a rest site, Ember plus Temper turns an Epic into your Legendary for that slot. | A Legendary costs a boss relic, a Temper and an Epic. Events and Trials, D41's other sources, aren't in the beta. |
| D208 | **Merging two copies** (session 21; settles open questions §17) | Two of the same item at the same quality become one of the next. **Anywhere between fights, free**; a worn item counts and stays worn. It stops at Epic. Two plain trinkets make a +, and Temper can too. Reveries and relics don't merge. | The user's idea. It gives whites and duplicates a purpose beside Temper, and bag space is its cost. It never creates gold: two greens cost 60, a blue 50. |
| D209 | **How D199's rule is applied** (session 21) | **Resource items follow the resource** (Mana Ruby goes to any spec with Mana), **ability items follow the spec** (Frozen Moment, Atiesh), and **weapons follow a list of types per spec.** | Later specs get a pool for free wherever it fits them. |
| D210 | **Arms' perk between fights: Battle Shout** (session 21; fills D57) | Once per act, before a fight: your hits deal +2 for that whole fight. If the sim shows it's only ever worth using on a boss, it's limited to normal fights and elites. | About the size of Conjure, but it asks which fight is worth it rather than when to heal. |
| D211 | **Firewood** (session 21; amends D25 and D58) | **Camping costs firewood, and stays limited to once per floor** (the boss antechamber counts, D172). One wood lights one camp feature; the campfire tier caps how many. Start with 1, hold 3, in its own stack. About 3 an act, from chests, vendors (about 10 gold) and side rooms, and Forage gives 1 with its ration. **Built with the first camp features;** until then Camp stays free once per floor. | The user's idea: friction for when camps can do more. Free camping had no decision but when. Keeping the floor limit is the user's call. |

---

## 14. References to verify in the client

Checked in M0 (see `Tools/probe_report.md`):

- [x] The exact Forever interface number: `16001`
- [x] Classic-era spell and item icons: 4,154 verified, which covers every v1 spec's ability icons
- [x] Display IDs for candidate monsters in each biome: 134 usable
- [x] Model-frame render cost and clipping inside a scrolling grid
- [x] Classic zone ground textures for terrain at 25 px: all 87 draw; continuous ground with a soft grid looks right
- [x] Classic UI frame textures (dialog borders, backgrounds): 399 verified

Still open:

- [ ] Sounds for hits, spells, level up and UI clicks: can't be verified automatically; listening pass in M9
- [ ] Recheck the interface number and a sample of assets after each Forever patch
