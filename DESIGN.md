# Dreamfold of Karazhan — Design Document

> A free, fan-made, non-canon turn-based roguelike that runs as an add-on inside **World of Warcraft: Forever**.
> Not affiliated with or endorsed by Blizzard Entertainment.

**Status:** Pre-production draft · **Target client:** WoW: Forever (modern UI/API, Classic-era art) · **Secondary:** none planned for v1

---

## 1. Pitch

Deep beneath Karazhan, Medivh once began an experiment: a way to reach the minds of the leaders of his day through dreams. He abandoned it and sealed it away. After his death, a circle of arcanists found it and tried to finish it by braiding **arcane magic** into the **Emerald Dream**. Every attempt tore loose a small, unstable *dreamfold*: a pocket dimension stitched together from memories, nightmares and raw mana. The work was abandoned and sealed away a second time. It didn't stay sealed.

The player dives into these dreamfolds as a hero built on a WoW: Forever class and spec. Each fold is a procedurally generated, turn-based dungeon. Folds are unstable: the longer you stay, the more they warp. Clear enough of them and you piece together what the circle was trying to do, why they stopped, and what Medivh was really after.

**Design pillars**

1. **Downtime-friendly.** A floor takes 3–6 minutes. You can stop at any turn, and the game pauses itself when real combat starts.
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
- **The verified inventory** from M0 is `Tools/AssetInventory.lua` (generated, reference only, never loaded by the add-on; moves there from `Data/` in M1), with the summary in `Tools/probe_report.md`.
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

- Story is told through their **Experiment Logs**, found as rare floor pickups and through milestone unlocks.
- No other canon characters appear as story drivers. Canon figures may appear only as dream-echoes.
- **Two-layer reveal:**
  1. Why the circle failed: the folds aren't only collapsing; the Nightmare is leaking into them.
  2. The deeper secret: what Medivh was really reaching for, and what reached back through him.

### 3.4 Race, faction and class

- Any character can play **any spec it has unlocked**. The real character's class doesn't limit the roster.
- **Race** shows through the player portrait (`SetPortraitTexture(tex, "player")`); the hero in the fold looks like you.
- **Faction** adds small text touches only: a Hub greeting and a few variant dream-echo lines. No faction-specific content.
- **No racials.** No race or faction gives a mechanical effect.

---

## 4. Core loop

```
Hub (the Sealed Vault)
  → choose any unlocked class/spec (your character's own spec is preselected
    if unlocked), pick an unlocked Fold Seed or today's daily seed
  → Run: 8 floors + Fold Heart boss
       each floor: explore → fight → loot → choose a path → instability rises
  → death or victory
  → earn Dream Residue (meta currency) + logs + unlocks
  → back to Hub
```

- **Run length:** 30–45 minutes total, broken into 3–6 minute floors.
- **Saving:** the run state is updated every turn. After `/reload` or a relog, the run resumes at the exact turn you left it. A client crash or force-quit reverts to your last reload or logout. Reloading doesn't reset a floor, so it can't be used to escape a losing fight.

---

## 5. Dungeon generation

### 5.1 Grid & floor shape

- Tile grid, about **24×16 visible**; a floor is up to roughly 48×32, with the camera scrolling.
- Generation: rooms and corridors (BSP or room placement) as the base, then a **biome pass** that adds features, and a **dream pass** that applies instability modifiers.
- **Seeded RNG.** Every run has a seed, shown to the player, so runs can be shared and bugs reproduced. Use a custom PRNG (xorshift or similar), not `math.random`, so results are identical across clients.
- **Ground rendering (Decision 1, prototyped in M0 with `/probe ground`):**
  - **Continuous ground.** Each 25 px tile shows its own piece of a ground texture laid over the whole floor: wrap mode `REPEAT`, with texture coordinates from the tile's grid position. The texture **repeats every 4 tiles**. Squeezing a whole texture into each tile repeated the pattern every tile and looked wrong.
  - **Grid overlay:** one repeating texture over the whole floor, **soft dark at 60%**: a rounded rim that darkens toward each tile's edge, clear in the middle. It's our own art (`GridSoftDark.tga`, 64 px), so it ships with the add-on.
  - Walls use the biome's rock texture, darkened with a vertex color.
  - **Which tiles each biome uses is decided per biome when it's built** (M5–M6), with the same in-client picker.

### 5.2 Biomes

Each floor rolls a biome weighted by the run's **Arcane–Dream balance** (section 6.2).

| Biome | Feel | Main art sources (Classic-era first) | Signature mechanic |
|---|---|---|---|
| **Vault of Echoes** | Karazhan's ruined halls and libraries | Deadwind/Karazhan-exterior and Duskwood stone, candles, books | Haunted furniture; ghostly echoes of past runs |
| **Verdant Hush** | Peaceful Emerald Dream glades | Moonglade and Ashenvale foliage, nature icons | Regrowing tiles; sleeping enemies that wake on noise |
| **Mana Rift** | Fractured arcane space | Arcane spell icons, custom rift tiles | Teleport pads; mana surges that empower everyone, enemies included |
| **Nightmare Bloom** | Dream corruption | Felwood and Duskwood blight, shadow icons | Spreading corruption tiles; enemies get stronger on corruption |
| **Stitched Fold** (rare) | Pieces of the other biomes glued together | Mix of all of the above | Rooms switch biome rules |

### 5.3 Monsters

- Monsters are defined by **behavior archetypes**, with art assigned per biome:
  - *Brute* (closes distance, hits hard), *Skirmisher* (hit and retreat), *Caster* (ranged, telegraphed spells), *Swarmer* (weak, in packs), *Warden* (guards a room), *Echo* (copies one of the player's abilities).
- Display:
  - **Panels** (player, targeted monster, NPC and dream-echo dialogue) use real portraits: the player's own portrait, plus live model frames for creatures.
  - **On the grid**, creatures are **static portraits** from `SetPortraitTextureFromCreatureDisplayID` (Decision 1). The client renders them at runtime, so nothing of Blizzard's is shipped. They come out as round, head-and-shoulders tokens and cost almost nothing to draw. Live models aren't used on the grid; 8 of them cost 16% of the frame rate in M0.
  - **Fallback:** a custom archetype token tinted by biome, only for a display that fails to render. Spell and item icons aren't used for creatures.
- Dream logic justifies mixing creatures from anywhere in the original world.
- **Fold Heart bosses** end a run: one per biome, with a multi-phase telegraphed attack pattern.

---

## 6. Signature systems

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

- Collectible lore pages. Experiment Logs are the circle's records: rare floor pickups, plus guaranteed logs from bosses.
- **Guardian's Notes** are Medivh's own fragments: much rarer, and they carry the deeper reveal (§3.3).
- Unlock in the Hub; some open new Fold Seeds (biome sets) or relic pools.

---

## 7. Classes & specs

### 7.1 Scope

WoW: Forever has **9 classes and 27 specs**, using the Classic talent-tree names, with Forever's reworks. Dreamfold reproduces the *feel* of each spec using its **own** ability and balance data. It never reads the player's real spellbook.

**v1 launch roster (5 specs), chosen to cover very different playstyles:**

| Spec | Core fantasy on the grid | Main mechanic |
|---|---|---|
| **Arms Warrior** | Hard-hitting melee duelist | Rage builds from dealing and taking damage; big finishers |
| **Frost Mage** | Ranged control | Slows, freezes, shatter bonus against frozen targets |
| **Subtlety Rogue** | Stealth and positioning | Stealth on the grid; bonus from behind and from stealth; combo points |
| **Beast Mastery Hunter** | Two-unit tactics | A pet acting as a second, semi-autonomous unit; focus fire |
| **Affliction Warlock** | Attrition | Stacking damage over time; drain to sustain; life-for-mana trade |

**Beast Mastery pet (Decision 3):**

- The pet acts on its own, right after the player and before enemies. Its default behavior reuses the *Brute* archetype from `AI.lua`.
- **Stances** on the ability bar: **Attack** (focus the hunter's target), **Guard** (stay next to the hunter and intercept anything that gets adjacent), **Hold** (stay on this tile, for body-blocking a corridor). Changing stance is a free action, once per turn.
- **Pet abilities** cost the hunter's turn or focus and depend on where the pet is: **Kill Command** (an immediate extra pet attack, with a bonus if the target is adjacent to both the hunter and the pet) and **Intimidate** (a stun, only if the pet is already in reach).
- **Revive Pet** takes 2 turns and costs focus.

**Later waves:** the other 22 specs, in rough priority order: Fire Mage, Feral Combat Druid, Retribution Paladin, Shadow Priest, Elemental Shaman, Combat Rogue, then the rest.

**Tank and healer specs in a solo game** need a reinterpretation (deferred until after M6; see Decision 8 in section 13):

- *Tanks:* durability, damage reflection, controlling where enemies stand (taunt pulls them in; shields block corridors).
- *Healers:* sustain plus a **summoned ally or dream-echo companion** they keep alive and empower.

### 7.2 Spec data model

Each spec is a data file, not code:

```lua
Dreamfold.Specs["MAGE_FROST"] = {
  class = "MAGE", name = "Frost", affinity = "ARCANE",
  resource = { kind = "MANA", max = 100, regen = 5 },
  baseStats = { hp = 60, armor = 1, power = 10 },
  abilities = { "FROSTBOLT", "FROST_NOVA", "BLINK", "ICE_BARRIER", "SHATTER_PASSIVE" },
  talentPool = "MAGE_FROST_TALENTS",
  icon = "spec.mage.frost",          -- asset registry key, never a raw ID
}
```

- **Abilities** are data, with targeting shape, range, cost, cooldown in turns, effects and an icon registry key.
- **Icons** use Classic-era spell icons where available (Frostbolt, Fireball, Sinister Strike and so on), through the asset registry.
- **In-run talents:** after each floor, pick 1 of 3 from the spec's talent pool. These are deliberately simple and run-only.

### 7.3 Spec identity checklist

Every spec has to pass this before it ships:

- [ ] Recognizable within 3 turns by someone who plays that spec in Forever
- [ ] A unique resource or mechanic on the grid
- [ ] At least one meaningful positioning decision per fight
- [ ] Clears floors 1–3 with basic play; floors 6–8 require knowing the spec's mechanics

---

## 8. Combat

- **Turn structure:** the player acts, then every enemy acts in initiative order. Each action takes one turn; some abilities take two (a channel) or are instant.
- **Telegraphs:** enemy abilities that take time to land mark their target tiles a turn ahead. That's central to keeping combat readable without reflexes.
- **Visibility:** shadowcasting field of view; explored tiles stay dimmed.
- **Damage model:** small integers, kept readable (5–60 range in the early game). Armor is flat reduction. Crits are mechanic-driven (shatter, stealth) rather than mostly random.
- **Status effects:** slow, root, freeze, stun, bleed, damage over time, corruption, dream-sleep.
- **Death:** permadeath for the run; meta-progression carries over.

---

## 9. Items & progression

### 9.1 In run

- **Gear:** 4 slots (weapon, armor, trinket, relic). Rolled affixes; Classic-style quality colors.
- **Consumables:** potions, scrolls and dream-fragments (one-shot instability effects).
- **Relics:** run-defining passives that can be strange ("Your Frost Nova also plants flowers. Flowers heal you.").

### 9.2 Meta

- **Dream Residue,** spent in the Hub on:
  - new Fold Seeds (biome sets and modifiers)
  - new specs (some unlock through achievements instead)
  - small starting bonuses, capped so skill still matters
- **Experiment Logs** and a **Bestiary** fill in as you play.
- **Run history** stores the last 20 runs (seed, spec, depth, cause of death).

### 9.3 Daily seed (M7)

- The daily seed is a hash of the **server date** (`C_DateAndTime` / `GetServerTime`) and the **content data version**. The seed string carries the version (for example `DF1-8F3A`), so players on different add-on versions can see that they aren't playing the same run.
- Any unlocked spec can play it.
- Your first attempt each day is your result; later attempts are marked as practice. This is only enforced locally.
- A **share line** is plain text you copy and paste into chat yourself, for example `Dreamfold Daily 12-06: Frost Mage · Floor 7 · slain by Nightmare Bloom Warden · seed DF1-8F3A`. There's no add-on messaging code.
- A guild or party leaderboard over add-on messages is deferred until after v1.

---

## 10. UI & UX

### 10.1 Layout (default about 900×600, resizable, movable)

```
┌───────────────────────────────────────────────┬──────────────────┐
│                                               │  Target portrait  │
│              Dungeon grid                     │  (model frame)    │
│              (24×16 tiles)                    │  name / HP / intent│
│                                               ├──────────────────┤
│                                               │  Player panel     │
│                                               │  HP / resource    │
│                                               │  Instability bar  │
├───────────────────────────────────────────────┤  Arcane–Dream bar │
│  Ability bar (1–6)   ·  Consumables           ├──────────────────┤
│  Combat log (last 4 lines)                    │  Minimap          │
└───────────────────────────────────────────────┴──────────────────┘
```

- Classic-style frame art (dialog borders, parchment and stone backgrounds) through the asset registry.
- Tooltips use `GameTooltip` so the add-on feels native.

### 10.2 Input

- **Mouse:** click to move or attack (with pathfinding), right-click to inspect, click abilities and then a target tile.
- **Keyboard (only while the window has focus):** arrows or numpad to move, 1–6 for abilities, `.` to wait, `g` to pick up, `Esc` to pause or close.
- Override bindings are set when the window opens and **always released** when it hides, when combat starts, or when the add-on encounters an error.

### 10.3 Downtime behavior

- `/dreamfold` opens the game (from M1). A **minimap icon** comes in M7 (Decision 11). It uses LibDataBroker and LibDBIcon so that button collectors such as MinimapButtonButton and OneForAll can group it.
- **Auto-pause and hide** when combat starts. Optional auto-hide when a dungeon or battleground queue pops, when entering an instance, or on a ready check.
- A small "paused" button stays up so the player can return with one click.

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
    Init.lua          -- namespace, events, slash command, SavedVariables setup
    RNG.lua           -- seeded PRNG (xorshift)
    EventBus.lua      -- internal pub/sub between systems
    Save.lua          -- serialization of run state + meta state
  Data/
    Assets.lua        -- asset registry: key → { candidates..., fallback }
    Specs/            -- one file per spec
    Abilities/        -- ability definitions
    Monsters.lua
    Biomes.lua
    Items.lua
    Dreamshifts.lua
    Logs.lua          -- Experiment Log text
  Game/
    State.lua         -- authoritative game state (pure Lua, no UI calls)
    MapGen.lua
    FOV.lua
    Pathfinding.lua   -- A* on grid
    Turn.lua          -- turn loop, initiative
    Combat.lua
    AI.lua            -- archetype behaviors
    Instability.lua
  UI/
    MainFrame.lua
    GridRenderer.lua  -- pooled texture tiles
    Panels.lua
    Input.lua         -- override bindings, mouse handling
    Hub.lua
  Media/
    Textures/         -- custom tiles (TGA/BLP), grid overlay, fallback art
    Sounds/           -- optional custom OGG
    Libs/             -- embedded LibStub, CallbackHandler, LibDataBroker, LibDBIcon (M7)

Tools/                -- in the repository root, dev only, not shipped
  AssetProbe/         -- separate dev-only add-on (section 11.4)
  AssetInventory.lua  -- verified M0 inventory (reference only)
  build_candidates.lua, candidate_rules.lua, display_candidates.lua
  convert_probe.lua   -- AssetProbe results → AssetInventory.lua + probe_report.md
  check_assets.lua    -- checks every Assets.lua candidate against the inventory
  lua/, listfile/     -- Lua 5.1 interpreter and downloaded data (not committed)
```

### 11.2 Key principles

- **Game logic is pure Lua with no WoW API calls** (`Game/`). That keeps it testable outside the client with a plain Lua 5.1 interpreter and safe from API changes.
- **The UI reads state and sends commands.** It never changes game state directly.
- **Data-driven content.** Specs, abilities, monsters, biomes and Dreamshifts are tables, so adding content is mostly editing data.
- **Object pooling** for tile textures and log lines; no creating frames per turn.
- **Multiple player-side units from the start.** From M3 on, `Game/State.lua` and the turn loop support more than one friendly unit, even though Frost Mage only uses one. The Beast Mastery pet (M6) and the later healer companions depend on it.

### 11.3 Saved data

```
## SavedVariables: DreamfoldDB        -- meta progression, settings, run history
## SavedVariablesPerCharacter: DreamfoldRunDB   -- in-progress run (per character)
```

- Include a `schemaVersion` with migration functions from day one.
- The live run state is kept in `DreamfoldRunDB` and updated every turn (Decision 2): seed, floor index, the list of tile changes since generation, entities, player and pet state, instability, and the **RNG state**. Saving the RNG state keeps a resumed run deterministic, which the seed-replay test depends on.
- Store the floor as the seed plus its changes where practical. If that turns out to be awkward, storing the full 48×32 floor is acceptable (a few tens of KB).

### 11.4 AssetProbe (M0, done 2026-12-07)

A separate dev-only add-on (`Tools/AssetProbe/`, linked into the Forever AddOns folder with a directory junction) that runs in the Forever client:

1. **Candidates** (`Candidates.lua`) are generated by `Tools/build_candidates.lua`:
   - files (icons, frame art, ground tiles, sounds) come from the verified community listfile (`wowdev/wow-listfile`);
   - creature display IDs come from Forever's own `CreatureDisplayInfo` and `CreatureModelData` tables (wago.tools, branch `wowf`), resolved from a curated list of creature types per biome and archetype.
2. **`/probe auto`** self-checks each signal against a known-good and a nonsense asset, then tries every candidate by file ID and by path. Displays are checked as live models and as static portraits.
3. **Review screens:** `/probe models` (gallery), `portraits` (are 8 portraits distinct?), `tiles` (do ground textures draw?), `clip` (do models stay inside a scrolling, clipped parent?), `ground` (continuous ground and grid overlay prototype).
4. **`/probe cost <label>`** measures FPS for N = 1, 4, 8, 16, 24 creatures at 25 and 40 px, as live models (animation on and frozen) and as static portraits, against a baseline. It was run in a city and in an open zone. **Pass bar:** at N = 8, 25 px, the FPS drop is under 10%.
5. Results go to `AssetProbeDB`. `Tools/convert_probe.lua` turns them into `Tools/AssetInventory.lua` and `Tools/probe_report.md`. The semantic registry `Data/Assets.lua` (keys and fallback chains) is written by hand starting in M1 and checked against the inventory by `Tools/check_assets.lua`.

**Results:** 4,154 icons, 399 frame art and 87 ground tiles verified; 134 of 136 creature displays usable. Live models failed the cost bar (−16% at 8 in the open zone); static portraits cost about 0% even at 24. Both clipping setups held. Full numbers are in `Tools/probe_report.md`. They come from one PC and only apply to it.

### 11.5 Testing

- **Tests start in M1 (Decision 12)** with a small hand-written runner (`tests/run.lua`, no installs), run with `Tools\lua\lua5.1.exe tests\run.lua`. M1 covers the save migration chain and the registry's fallback resolver, with the WoW API stubbed out.
- Unit tests for `Game/` (map generation, FOV, pathfinding, combat math) join from M2, under the same runner.
- A seed-replay test: the same seed plus the same inputs must give the same end state.
- In-client smoke checklist each patch: load, open, start a run, enter combat (auto-pause), `/reload` mid-run, resume.

---

## 12. Milestones

| # | Milestone | Done when |
|---|---|---|
| M0 | **Asset probe** ✅ 2026-12-07 | Verified Classic-era asset list from the live Forever client; model-frame cost test run and Decision 1 settled |
| M1 | **Skeleton** | `Dreamfold/` add-on folder and junction; TOC; `/dreamfold`; an empty §10.1 layout shell (movable, resizable, Classic frame art through the registry); `DreamfoldDB` and `DreamfoldRunDB` with `schemaVersion` and a migration chain; auto-pause on combat with the "paused" button; first registry keys and `check_assets.lua`; test runner with migration and resolver tests |
| M2 | **Grid & movement** | Generated floor, FOV, click and keyboard movement, camera |
| M3 | **Combat core** | One spec (Frost Mage), 3 monster archetypes, telegraphs, death |
| M4 | **Run loop** | 8 floors + boss, save and resume, Hub, run history |
| M5 | **Dream systems** | Instability, Dreamshifts, Arcane–Dream balance, 2 biomes |
| M6 | **Launch roster** | All 5 v1 specs pass the identity checklist; 4 biomes; relics |
| M7 | **Polish & release** | Logs and Guardian's Notes, bestiary, sound (with a listening pass, since sounds can't be verified automatically), settings (including the optional auto-hides of §10.3), daily seed and share line, LibDBIcon minimap icon checked with button collectors, final name-conflict check, CurseForge/Wago listing |

---

## 13. Decisions

D1–D8 were settled live in a decision session on 2026-12-06, one at a time (D1 finished with the M0 results on 2026-12-07); D9–D12 were settled while scoping M1. Each entry gives the outcome and the main reason for it.

| # | Question | Outcome | Why |
|---|---|---|---|
| D1 | **Grid art** (was Q3) | **Creatures:** static portraits on the grid (`SetPortraitTextureFromCreatureDisplayID`); live models only in panels (the one or two on screen at a time); custom archetype tokens only as a fallback (§5.3). **Terrain:** continuous Classic ground textures repeating every 4 tiles, with a soft dark rounded-rim grid overlay at 60% (§5.1). Tile picks per biome are made when each biome is built. | Spell and item icons don't read as creatures. In M0, live models failed the cost bar (−16% at 8 in the open zone) while static portraits cost about 0% at 24, drew as distinct images and clipped correctly. One texture per tile repeated the pattern every tile; continuous ground with a soft grid looked right. Cost numbers come from one PC. |
| D2 | **Save and resume** (not in the original list) | The live run state is updated every turn; `/reload` resumes at the exact turn; a crash reverts to the last reload or logout. The floor-entry snapshot is dropped. | Restarting the floor on resume let players `/reload` out of a losing fight, which undoes permadeath. |
| D3 | **Pet AI depth** (was Q2) | The pet acts on its own, with Attack, Guard and Hold stances (free, once per turn) and pet abilities that cost the hunter's turn or focus (§7.1). | Gives a positioning decision every fight without doubling the inputs per turn. |
| D4 | **Daily and shared seeds** (was Q5) | A daily seed from the server date and data version, any spec, first attempt counts, and a share line to paste into chat. Ships in M7. The guild leaderboard is deferred until after v1. | Needs no network code. The data version keeps "the same daily" actually the same. |
| D5 | **Race, faction and class** (was Q4) | Any character can play any unlocked spec, with its own spec preselected. Race shows through the portrait, faction gets text touches, and there are no racials (§3.4). | Feels personal at no balance cost. Limiting specs by class would hurt alts and single-character players. |
| D6 | **Name** (was Q6) | **Dreamfold of Karazhan** on the listing and title screen. Code identifiers stay `Dreamfold`. A quick web search on 2026-12-06 found no conflict; a final check is part of M7. | Saved-data and namespace names are fixed from day one, so the name had to be settled now. Karazhan is the most recognizable part of the pitch. |
| D7 | **Medivh tie-in** (not in the original list) | Medium: Medivh's abandoned dream-communication experiment is the origin. He appears only as echoes and in Guardian's Notes. The fictional circle caused the folds and write the logs. Two-layer reveal (§3). | Ties the game to Karazhan's best-known figure without making a canon character the story driver. |
| D8 | **Tanks and healers** (was Q1) | **Still deferred:** prototype Protection Warrior and Holy Priest after M6. The healer companion builds on the D3 pet system. `State.lua` supports multiple player-side units from M3 on (§11.2). | The system it needs ships in M6 anyway, and multi-unit support is cheap to build in now but costly to add later. |

M1 scoping decisions, settled live on 2026-12-07:

| # | Question | Outcome | Why |
|---|---|---|---|
| D9 | **Where the add-on lives** | The `Dreamfold/` subfolder is the add-on and gets the junction. Docs, `Tools/` and `tests/` stay in the repository root. `AssetInventory.lua` moves to `Tools/` (§11.1). | The folder is exactly what ships, so packaging means zipping one folder, and the client never sees dev files. |
| D10 | **Building `Assets.lua`** | Hand-curated keys with a meaning, added when the feature that uses them is built, each with candidates and a bundled fallback. `Tools/check_assets.lua` checks candidates against the inventory offline (§2.2). | A generated alias table has no meaning and no fallback chains, and those are what the registry is for. The inventory is still the existence check. |
| D11 | **How the game is opened** | `/dreamfold` only during development. In M7, a minimap icon through LibDataBroker and LibDBIcon, checked with MinimapButtonButton and OneForAll on Forever (§10.3). | The user wants a best-practice icon that button collectors can group. That's what the LDB and LDBIcon pair provides, and it isn't needed while developing. |
| D12 | **When tests start** | M1, with a hand-written runner of about 60 lines (`tests/run.lua`) under the bundled Lua 5.1; first tests cover save migrations and the registry resolver (§11.5). | Migrations protect players' saves from day one. No installs, unlike busted with LuaRocks on Windows, and M2 inherits a working runner. |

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

- [ ] Sounds for hits, spells, level up and UI clicks: can't be verified automatically; listening pass in M7
- [ ] Recheck the interface number and a sample of assets after each Forever patch
