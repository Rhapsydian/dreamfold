# The Hub, story and names

Settled live on 2026-12-07 (Decisions D42–D46 in [DESIGN.md §13](../../DESIGN.md#13-decisions)). It builds on the setting in DESIGN.md §3: Medivh's abandoned dream experiment, the circle that tried to finish it, and the two-layer reveal.

## The Hub: the Slumbering Gate (D42)

- **One illustrated screen, not a walkable map.** A Karazhan-stone backdrop beneath the tower shows a great arcane gate, half-asleep. It was sealed twice, and now it only sleeps. Each element is a clickable **station**:

  | Station | What it does |
  |---|---|
  | **The Waking Stone** | Start a run, front and center: one click from opening the add-on to diving in. Also where you choose a seed or the daily |
  | **The Spec Altar** | Choose a spec, buy new specs with Lucidity, and see its talent tree and mastery track |
  | **The Quartermaster** | Spend Lucidity on item, blueprint and capped-power unlocks |
  | **The Workshop** | Camp-feature blueprints and campfire tiers |
  | **The Archive** | Experiment Logs, Guardian's Notes, Bestiary and run history |

- **Your own character stands at the Gate** (the user's idea), as a live player model. It's one model, off the grid, so it costs almost nothing to draw.
  - **The story reason:** the Dreamfold lets you take on roles your character could never hold. A Warrior can wake as a Frost Mage. This is the in-world reason for "any spec on any character" (D5).
  - **When you choose a spec,** the model is dressed in that class's Dungeon Set 2 (T0.5), using the dressing-room "try on" function. *M0b: Forever loads Dungeon Set 2 (T0.5) for all five launch classes; T1 and T2 aren't in the client yet. So the model wears the spec's T0.5 set, with the class-colored aura as the fallback (D91).*
  - ~~**Waking up (D66):** the death and victory screens open on this model waking at the Gate. On a death you jolt awake; on a win you wake calmly. Then the run summary slides in.~~ → **D152:** you come back through the portal instead (below).
- **The beta's Gate (D148, session 14):** a simpler screen than the stations above.
  - Your character stands in the middle, dressed for the selected spec.
  - Beside them: spec select, and links to the Dungeon Journal (the Bestiary) and the Lucidity shop.
  - Behind them floats a stone ring, with layered, rotating circles inside it.
  - It carries the full Lucidity loop, the mastery tracks and run history. Merrow's lines, campfire tiers and events wait for v1.
  - **Built in session 15 (D152).** The window shows the Great Tree's Emerald Dream portal inside three turning rune rings, in a Vault room; your character stands before it in the selected spec's T0.5 set. On the left, "Who will you be?": spec icons (Frost; Arms and Affliction locked, "Coming in the beta") and **Enter the fold**. Bottom right: Dungeon Journal and Lucidity, locked for now. Bottom left: the last run, with a Summary button.
  - **Stations, mapped:** Waking Stone → Enter; Spec Altar → the spec row; Quartermaster and Workshop → Lucidity; Archive → Journal and Last run.
  - **Coming back and leaving.** After a run you fade in falling out of the portal, land, and cheer (a win) or cry (a death); then the summary rises in. Enter turns you to the portal and you jump into it. This replaces the waking below, which didn't blend well on the dressed model.
- **The host** stands beside the Gate and speaks a line after every run.
- **She's also the tutorial (D71).** On the account's first run, the first floor is a **teaching floor**: the required path's 2 fights (a Brute, then a Brute with 2 Swarmers), no twists, and one chest room. Merrow gives a **one-line hint the first time each mechanic appears**: the first intent, Chill stack, ration prompt, Camp, pair of doors and Unraveling tick. Each hint is a small speech bubble from her portrait. It never blocks a click and appears once per account. A "hints off" setting silences them, and **Replay tutorial** in the Hub's settings resets them. *Built in session 14 (D150): 15 hints, the bubble at the grid's top-left, and the cog menu's "Merrow's hints" and Replay tutorial until the Hub exists.* Her lines change with your progress and with the logs you've found.

## The host: Arcanist Merrow Vale / Somnaris (D43)

- **Her public face: Merrow Vale,** the last surviving member of the circle. She's the one who wakes the Gate and asks you to dive.
- **Her secret: she's Somnaris,** a **green dragon of Ysera's flight** who joined the circle in mortal form. She meant to watch over the experiment, or quietly sabotage it. She failed: the folds tore loose, and the Nightmare got in. She's fictional, which keeps us within the canon rules (D7).
- **Why she's both insider and outsider:** she's the circle's last voice, and the dragonflight's eyes inside it.
- **The link to the Bloom:** the act 3 boss, *Echo of Emeriss*, is a green dragon lost to the Nightmare. To Somnaris, that's **family.**
- She was made female on purpose, to respect the green flight's character, from Ysera down (the user's call).

## How the reveal unfolds (D44)

1. **Hidden.** She appears as a human arcanist, and nothing in the Hub says otherwise.
2. **Hinted.** Experiment Logs from the other circle members drop hints: the colleague who never seems to age, who always knows where the Dream is thin, who smells of rain.
3. **Revealed through her event chain** ([rooms.md](rooms.md#events-dream-echo-encounters-d39)):
   - **Unlocks** once enough hint-logs are found, or after your first win, whichever comes first.
   - **A later run offers it** at the start of act 1, as a marked event.
   - **Act 1:** a circle member's echo questions *you* about Merrow.
   - **Act 2:** you find an echo of her past, in a form that isn't quite human.
   - **Act 3, in the Bloom:** her **true form** appears, standing against the echo of Emeriss. That's the reveal.
   - **Reward:** a Legendary or a Heart Ember, like any chain. **In the Hub, her portrait and lines change permanently.**
   - It uses the run's one chain slot, so chasing her story competes with chasing a legendary chain.
   - **Accepting it pins act 3 to the Nightmare Bloom** for that run (D65), so the finale can always happen. The act track shows "The Bloom calls."

## Endings: three tiers (D45)

| Tier | How you reach it | What you learn |
|---|---|---|
| **The first win** | Destroy the act 3 Heart | The fold collapses, and the credits roll. Merrow is still hiding something |
| **Layer 1: the host's chain** | Complete Somnaris's chain | The Nightmare is leaking into the folds, and the green dragons already knew |
| **Layer 2: the true ending** | Collect every **Guardian's Note** to unlock a special final run | A **fourth act: the original sealed fold beneath Karazhan.** **Medivh's echo** is its final Heart, and the reveal is what he was reaching for, and what reached back through him |

- **Guardian's Notes are a fixed checklist, not random drops (D64).** There are about 10, each with one known, reachable source, for example:
  - the first kill of each act's Heart;
  - finishing particular event chains;
  - a first win with 3 different specs;
  - a couple of ascension milestones, **never above ascension 5.**

  The Archive shows missing Notes as silhouettes with a vague hint ("Found where the Vault's Heart falls…"). A committed player should reach the true ending in about 25–40 runs.
- The fourth act reuses the Vault's textures and the boss template. Its main cost is one boss plus the story beats.
- **Future releases can add new story arcs** if the game finds an audience (the user's call). An arc is a new chain, new logs, and perhaps a new fold, with no change to the core.

## The story during a run

- **Experiment Logs:** the circle's records. They're found mostly through dream-echo events (the Circle Arcanist), some vendors (the circle's quartermaster), and boss rewards. Some carry the hints about Merrow.
- **Guardian's Notes:** Medivh's fragments. They're much rarer, each tied to a milestone (D64), and they drive the true ending.
- **Bestiary:** fills in as you meet enemies. **Mechanics show once you've met an enemy or boss, lore once you've defeated it** (the user, session 11). A boss counts as met when its fight starts, and all its phases show at once.
  - **As a dungeon journal (the user's idea, session 11; to design in M6):** like WoW's, it lists the enemies, elites and bosses you've **encountered** and explains the mechanics each one uses: its abilities, a boss's phases and where they begin, and what stops each ability (root, interrupt, stun).
  - Numbers and "stopped by" should come from the same data as the fight (`Data/Balance.lua`, `Data/Monsters.lua`), so entries can't go stale when something is tuned.
  - **Where it opens (the working plan; confirm in M6):** anywhere, including mid-fight, but not while enemy actions play out. From a book button by the settings cog and a key; from an enemy in a fight, straight to its entry; and from the Archive at the Gate.
- **The circle stays unnamed** for now. Its name could be revealed in a log later.

## Names (D46)

| Thing | Name |
|---|---|
| Meta currency (was "Dream Residue") | **Lucidity**: each run makes you more lucid, more in control of the dream |
| Relics | **Reveries**: dream-memories made solid |
| Fold bosses | **Heart** ("Echo of Emeriss, Heart of the Bloom"); the shard is the **Heart Ember** |
| The Hub | **The Slumbering Gate** |
| Start-a-run station | **The Waking Stone** |
| The host | **Arcanist Merrow Vale**; her true name is **Somnaris** |

## For the M0b probe

*Answered 2026-12-08 (D91, D92): try-on loads Dungeon Set 2 (T0.5), not T1/T2; Somnaris uses display 15366 (Emeriss's); Merrow uses display 109; the backdrop is the Karazhan loading screen, cropped to hide the branding; animations 99 / 100 / 101, with 8 then 0 for a death's jolt.*

- Does a dressed player model (try on) load Classic set appearances in Forever?
- A green dragon portrait for Somnaris's true form (shared with the Emeriss check).
- A human portrait or model for Merrow.
- A Hub backdrop: our own art, or Classic UI art from the inventory.
- ~~Can the Hub's player model play sleep and stand animations (`SetAnimation`) for the waking screens?~~ → Yes (D91), but the sleep-to-wake blend looked poor on the dressed model; session 15 uses falling, landing, cheer and cry instead (D152).

## Still open

- The Experiment Log and Guardian's Note texts (a writing pass, not design).
- The exact unlock thresholds (v1 aims for about 20 logs and 10 Notes, D69). The Guardian's Note checklist itself is written with the story pass.
- Merrow's line set.
