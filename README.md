# Dreamfold of Karazhan

A free, fan-made, non-canon turn-based roguelike add-on for **World of Warcraft: Forever**.
Not affiliated with or endorsed by Blizzard Entertainment.

Long ago, Medivh began an experiment beneath Karazhan: a way to speak with the leaders of his day through dreams. He abandoned it and sealed it away. After his death, a circle of arcanists found it and tried to finish it. Each attempt tore loose an unstable pocket dimension where arcane magic and the Emerald Dream mix. Players dive into these dreamfolds as heroes based on WoW: Forever's classes and specs.

## Status

- **Done:** M0–M4. M4, the one-act slice, is a full act 1 for the Frost Mage: three Vault floors with six enemy types and an elite, the Echo of Moroes boss, talents T1–T2, gold, gear and Reveries, the rest site and a goblin trader, Merrow's teaching hints, and the Slumbering Gate between runs.
- **Friends and family, round 1:** testers download the [0.2.1-ff1 release](https://github.com/Rhapsydian/dreamfold/releases/tag/v0.2.1-ff1) ([install guide](docs/release/INSTALL.txt)). Their feedback comes in as fix rounds.
- **In progress:** the CurseForge beta ([beta build order](DESIGN.md#release-gates-d146d149-session-14), D157), starting with **B1, the 3-act run skeleton**. Done: 3-act runs, enemy ranks II and III with their tricks, the Archer, the Unformed Heart as placeholder boss of acts 2 and 3, and inspecting a room's enemies before you enter. Frost's items are in too: Epic gear with effects, trinkets, 13 Reveries, boss relics and two Legendaries. **Arms Warrior** is playable too, with its own items, tuned to Frost's pace. Both specs have all six talent tiers, picked at the portals between floors. Next (D196): full-run tuning.
- Milestones: [DESIGN.md §12](DESIGN.md#12-milestones). Session history: [docs/session-logs/](docs/session-logs/). Notes for later: [open questions §9](docs/design/open-questions.md#9-future-notes-open-raised-2026-12-11-session-13).

## Documentation

- [DESIGN.md](DESIGN.md), the full design:
  [pitch](DESIGN.md#1-pitch) ·
  [core loop](DESIGN.md#4-core-loop) ·
  [classes and specs](DESIGN.md#7-classes--specs) ·
  [UI and UX](DESIGN.md#10-ui--ux) ·
  [technical architecture](DESIGN.md#11-technical-architecture) ·
  [milestones](DESIGN.md#12-milestones) ·
  [decision log](DESIGN.md#13-decisions)
- [docs/design/](docs/design/), the detailed design:
  [core loop](docs/design/core-loop.md) ·
  [combat](docs/design/combat.md) ·
  [enemies](docs/design/enemies.md) ·
  [rooms](docs/design/rooms.md) ·
  [progression](docs/design/progression.md) ·
  [Hub and story](docs/design/hub-and-story.md) ·
  [Frost Mage](docs/design/specs/frost-mage.md) ·
  [Arms Warrior](docs/design/specs/arms-warrior.md) ·
  [research notes](docs/design/research-notes.md)
- [Open questions](docs/design/open-questions.md): the design review's items (all settled) and the questions still open.
- [Session logs](docs/session-logs/): goals, decisions and work for each dev session.
- [Asset probe report](Tools/probe_report.md): the verified Classic-era assets (inventory in `Tools/AssetInventory.lua`).

## Installing for development

The add-on is the `Dreamfold/` folder. Link it into the client once (no admin rights needed):

```powershell
New-Item -ItemType Junction -Path "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\Dreamfold" -Target "<repo>\Dreamfold"
```

New media files (TGAs) need a full client restart; code changes only need `/reload`.

In game: `/dreamfold` (or the minimap button) opens or closes the game; `/dreamfold minimap` hides or shows that button; `/dreamfold summary` reopens the last finished run's summary (with a line to copy into a bug report); `/dreamfold mirror` flips the layout; `/dreamfold chrome modern|refined|classic` switches the window frame; `/dreamfold speed normal|fast|instant` sets the fight animation speed (also in the cog menu); `/dreamfold tiles 32|40|48` sets the tile size; `/dreamfold abandon` ends the current run; `/dreamfold assets` lists registry candidates that weren't found.

## Packaging a test build

`powershell -ExecutionPolicy Bypass -File Tools\package.ps1` builds `dist\Dreamfold-<version>.zip`, using the version from `Dreamfold.toc`. The zip holds the `Dreamfold` folder and the testers' install guide, [docs/release/INSTALL.txt](docs/release/INSTALL.txt). Builds are published as pre-releases on [GitHub Releases](https://github.com/Rhapsydian/dreamfold/releases).

## Dev tools

Run from this folder with the bundled Lua 5.1 (`Tools\lua\`, not committed). `Tools\luajit\luajit.exe` (built from source, not committed) runs the tests and sims 2–4× faster with the same results.

- `Tools\luajit\luajit.exe tests\run.lua [filter]` runs the offline tests (a stubbed WoW API loads the whole add-on) in about 20 s, and has Lua 5.1 parse every add-on file, since WoW runs 5.1. `Tools\lua\lua5.1.exe tests\run.lua` (2–3 minutes) is the full check before a commit.
- `Tools\lua\lua5.1.exe Tools\sim.lua [fights] [basic|blind|decent|good|both|all] [slip] [elite|boss] [hp]` runs the headless balance sim: seeded fights, a report and pass/fail tuning targets. Add `elite` (after a slip, normally `0.5`) for the Necromancer, or `boss` for Moroes, with an optional starting HP. The Unformed Heart is played by `runsim.lua`, or alone on saved runs by `heartsim.lua` (usage in its header).
- `Tools\lua\lua5.1.exe Tools\runsim.lua [runs] [basic|blind|decent|good|both|all] [0|sweep|<drop>] [slip] [blind] [build=...]` plays whole 3-act runs, bosses included (`acts=<n>` stops after n acts), and checks the run-level targets (D108, D112, D121). Talents are picked at random per run by default; `build=shards+cone` (or any pair) pins one build and `build=none` plays talentless. `spec=arms` plays Arms (both sims).
- Both sims split each batch across worker processes at below-normal priority (cores less 4; `jobs=<n>` to choose, `jobs=1` for one process). A 200-run batch takes about 2 minutes on Lua 5.1.
- Set `DREAMFOLD_SET` (such as `monsters.brute.hp=24,freezeAt=3` or `monsters.moroes.phaseAt.2=0.75`) to try balance numbers in either sim without editing files.
- `Tools\lua\lua5.1.exe Tools\check_assets.lua` checks every `Dreamfold/Data/Assets.lua` candidate against the verified inventory.
- `Tools\lua\lua5.1.exe Tools\dump_floor.lua <seed> [<seed>...]` prints generated floors as ASCII.
- `Tools\lua\lua5.1.exe Tools\make_fallbacks.lua` rewrites the bundled fallback textures in `Dreamfold/Media/Textures/`.
- `Tools\lua\lua5.1.exe Tools\build_candidates.lua` rebuilds the asset probe's candidate list (needs the listfile and the `wowf` CreatureModelData and CreatureDisplayInfo tables in `Tools\listfile\`).
- `Tools\lua\lua5.1.exe Tools\convert_probe.lua "<WTF\Account\<acct>\SavedVariables\DreamfoldDev.lua>"` turns a probe run into `Tools/AssetInventory.lua` and `Tools/probe_report.md`.
- **Dreamfold Dev** (`Tools/DreamfoldDev/`) is a second, dev-only add-on that never ships. Link it into AddOns the same way as `Dreamfold`. All debug code belongs there; a test fails if a dev command turns up in `Dreamfold/`.
  - `/dreamfold dev` opens its panel: jump to any act and place, change the loadout (talents, gear, trinkets, Reveries, relics, gold, rations, HP), set up a fight against any enemies (Fight lab), the checklist of things to look at in the client (Reports, with a Suggested test button that equips the item and goes to a fight or place that shows it), and the asset screens (`/probe`).
  - The same jumps as commands: `/dreamfold act <n> [rest|boss] [keep]`, `floor <n>`, `boss [display ID]`, `seed <text>` (`elite4` has an elite on floor 1; `shop1` a vendor, a chest and a side fight). `goblin`, `planks`, `wake fell|won` and `anim <id>` compare looks.
  - Jumps, loadout changes and lab fights play on a test run. Your own run is set aside, and `/dreamfold back` returns to it.
