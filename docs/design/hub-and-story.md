# The Hub, story and names

Settled live on 2026-12-07 (Decisions D42–D46 in [DESIGN.md §13](../../DESIGN.md#13-decisions)). It builds on the setting in DESIGN.md §3: Medivh's abandoned dream experiment, the circle that tried to finish it, and the two-layer reveal.

## The Hub: the Slumbering Gate (D42)

- **One illustrated screen, not a walkable map.** A Karazhan-stone backdrop beneath the tower shows a great arcane gate, half-asleep. It was sealed twice, and now it only sleeps. Each element is a clickable **station**:

  | Station | What it does |
  |---|---|
  | **The Waking Stone** | Start a run, front and center: one click from opening the add-on to diving in. Also where you choose a seed or the daily |
  | **The Spec Altar** | Choose a spec and see its talent tree and which options you've unlocked |
  | **The Quartermaster** | Spend Lucidity on unlocks |
  | **The Workshop** | Camp-feature blueprints and campfire tiers |
  | **The Archive** | Experiment Logs, Guardian's Notes, Bestiary and run history |

- **Your own character stands at the Gate** (the user's idea), as a live player model. It's one model, off the grid, so it costs almost nothing to draw.
  - **The story reason:** the Dreamfold lets you take on roles your character could never hold. A Warrior can wake as a Frost Mage. This is the in-world reason for "any spec on any character" (D5).
  - **When you choose a spec,** the model is dressed in that class's iconic Classic set, using the dressing-room "try on" function. *This needs the M0b probe (do Forever's item appearances load?). The fallback is a class-colored aura.*
- **The host** stands beside the Gate and speaks a line after every run. Her lines change with your progress and with the logs you've found.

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

## Endings: three tiers (D45)

| Tier | How you reach it | What you learn |
|---|---|---|
| **The first win** | Destroy the act 3 Heart | The fold collapses, and the credits roll. Merrow is still hiding something |
| **Layer 1: the host's chain** | Complete Somnaris's chain | The Nightmare is leaking into the folds, and the green dragons already knew |
| **Layer 2: the true ending** | Collect every **Guardian's Note** (rare: high ascension tiers, rare events, chain rewards) to unlock a special final run | A **fourth act: the original sealed fold beneath Karazhan.** **Medivh's echo** is its final Heart, and the reveal is what he was reaching for, and what reached back through him |

- The fourth act reuses the Vault's textures and the boss template. Its main cost is one boss plus the story beats.
- **Future releases can add new story arcs** if the game finds an audience (the user's call). An arc is a new chain, new logs, and perhaps a new fold, with no change to the core.

## The story during a run

- **Experiment Logs:** the circle's records. They're found mostly through dream-echo events (the Circle Arcanist), some vendors (the circle's quartermaster), and boss rewards. Some carry the hints about Merrow.
- **Guardian's Notes:** Medivh's fragments. They're much rarer, and they drive the true ending.
- **Bestiary:** fills in as you meet enemies. A Heart's entry unlocks when you defeat it.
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

- Does a dressed player model (try on) load Classic set appearances in Forever?
- A green dragon portrait for Somnaris's true form (shared with the Emeriss check).
- A human portrait or model for Merrow.
- A Hub backdrop: our own art, or Classic UI art from the inventory.

## Still open

- The Experiment Log and Guardian's Note texts (a writing pass, not design).
- How many logs and notes there are, and the exact unlock thresholds.
- Merrow's line set.
