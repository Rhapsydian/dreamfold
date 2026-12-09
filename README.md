# Dreamfold of Karazhan

A free, fan-made, non-canon turn-based roguelike add-on for **World of Warcraft: Forever**.
Not affiliated with or endorsed by Blizzard Entertainment.

Long ago, Medivh began an experiment beneath Karazhan: a way to speak with the leaders of his day through dreams. He abandoned it and sealed it away. After his death, a circle of arcanists found it and tried to finish it. Each attempt tore loose an unstable pocket dimension where arcane magic and the Emerald Dream mix. Players dive into these dreamfolds as heroes based on WoW: Forever's classes and specs.

## Status

- **Done:** M0 and M0b (asset probes), the design pass and review, M1 (skeleton), M2 (grid and exploring) and **M3 (combat core)**. A run generates a seeded Vault of Echoes floor; fight rooms are real turn-based fights with full intent, outcome previews, threat zones, animated playback, the Unraveling, death and HP carry-over. Bolts track their target and cast-time spells cost Move (D85, D86). The Vault now uses Karazhan's indoor textures (D87).
- **M4 (the one-act slice) is under way:** act 1's required path is playable (3 floors; rations, Conjure and Camp; the rest site; the boss door). All six shared enemy types exist at rank I (the Skirmisher, Warden and Echo joined in session 9), and the full-run sim passes the run-level targets (D94, revised by D104).
- **Next:** a "not too bad" sim bot, the Good bot with forced slips (D104); then the rest of M4.
- Milestone details: [DESIGN.md §12](DESIGN.md#12-milestones). What happened each session: [docs/session-logs/](docs/session-logs/).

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

In game: `/dreamfold` opens or closes the game; `/dreamfold mirror` flips the layout; `/dreamfold tiles 32|40|48` sets the tile size; `/dreamfold abandon` ends the current run; `/dreamfold assets` lists registry candidates that weren't found.

## Dev tools

Run from this folder with the bundled Lua 5.1 (`Tools\lua\`, not committed):

- `Tools\lua\lua5.1.exe tests\run.lua [filter]` runs the offline tests (a stubbed WoW API loads the whole add-on).
- `Tools\lua\lua5.1.exe Tools\sim.lua [fights] [basic|good]` runs the headless balance sim: seeded fights with a Basic and a Good bot, a report and pass/fail tuning targets (about 80 s for 200 fights).
- `Tools\lua\lua5.1.exe Tools\runsim.lua [runs] [basic|good] [0|sweep|<drop>]` plays whole act-1 runs with both bots and checks the run-level targets (D94; about 2.5 min per 100 runs per bot).
- `Tools\lua\lua5.1.exe Tools\check_assets.lua` checks every `Dreamfold/Data/Assets.lua` candidate against the verified inventory.
- `Tools\lua\lua5.1.exe Tools\dump_floor.lua <seed> [<seed>...]` prints generated floors as ASCII.
- `Tools\lua\lua5.1.exe Tools\make_fallbacks.lua` rewrites the bundled fallback textures in `Dreamfold/Media/Textures/`.
- `Tools\lua\lua5.1.exe Tools\build_candidates.lua` rebuilds the AssetProbe candidate list (needs the listfile and the `wowf` CreatureModelData and CreatureDisplayInfo tables in `Tools\listfile\`).
- `Tools\lua\lua5.1.exe Tools\convert_probe.lua "<WTF\Account\<acct>\SavedVariables\AssetProbe.lua>"` turns a probe run into `Tools/AssetInventory.lua` and `Tools/probe_report.md`.
- In game, AssetProbe's commands are listed by `/probe`.
