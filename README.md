# Dreamfold of Karazhan

A free, fan-made, non-canon turn-based roguelike add-on for **World of Warcraft: Forever**.
Not affiliated with or endorsed by Blizzard Entertainment.

Long ago, Medivh began an experiment beneath Karazhan: a way to speak with the leaders of his day through dreams. He abandoned it and sealed it away. After his death, a circle of arcanists found it and tried to finish it. Each attempt tore loose an unstable pocket dimension where arcane magic and the Emerald Dream mix. Players dive into these dreamfolds as heroes based on WoW: Forever's classes and specs.

## Status

- **Done:** M0 and M0b (asset probes), the design pass and review, M1 (skeleton), M2 (grid and exploring) and **M3 (combat core)**. A run generates a seeded Vault of Echoes floor; fight rooms are real turn-based fights with full intent, outcome previews, threat zones, animated playback, the Unraveling, death and HP carry-over. Bolts track their target and cast-time spells cost Move (D85, D86). The Vault now uses Karazhan's indoor textures (D87).
- **M4 (the one-act slice) is under way:** act 1's required path is playable (3 floors; rations, Conjure and Camp; the rest site; the boss door). It has all six shared enemy types at rank I and the first elite, the Bone Choir Necromancer, in side rooms and as floor 3's gatekeeper. Fights are built on a budget of Actions to kill (D111), and the full-run sim passes every target (D108, D112).
- **The act 1 boss, Echo of Moroes,** ends the act: a 2×2 boss in three phases (Vanish, dinner guests, midnight chimes), tuned so a Decent player beats him about 75% of the time (D117–D127).
- **Frost's talents T1–T2** are picked in the run (T1 after floor 1; T2 at the rest site in the slice): Ice Shards or Arctic Reach, then Cone of Cold or Ice Barrier. Abilities are now data, so the Echo copies any spell, telegraphing area ones (D128–D135).
- **The economy (session 13):** gold, weapon and armor from white to blue with a 6-slot bag, seven spec-neutral Reveries, Temper at the rest site, and side rooms for optional fights, elites, chests (the find lies on the floor) and a goblin trader behind a counter (D136–D144).
- **The first friends-and-family build (session 14), `0.2.0-ff1`:** a teaching floor with Merrow's hints, a run summary with a line to copy for bug reports, an animation speed setting, rest-site cards, a 2×2 floor gate, and save and resume checked. The first release: [0.2.0-ff1](https://github.com/Rhapsydian/dreamfold/releases/tag/v0.2.0-ff1).
- **The Slumbering Gate (session 15):** between runs, your character stands in their spec's T0.5 set before the Great Tree's portal and its turning rune rings, with spec select (Frost now; Arms and Affliction locked), Enter, and the last run. Runs end with you falling back out of the portal to cheer or cry, and start with you jumping into it. The hero's grid token is now your dressed character. The cog menu has Save & Reload UI. Route doors were dropped (D151–D153).
- **UI polish (session 16):** a scrolling log column, a taller Target panel (with the boss's phase), an icon bar with a how-to line for the picked ability, WoW's modern window frame with one panel skin, and quick fades through black between the Gate and a run (D154–D155).
- **A content pass and F&F 1's refresh (session 17), `0.2.1-ff1`:** the Unraveling is set aside, vendors sell no white gear, Ice Barrier is an emergency shield and Cone of Cold freezes, and a minimap button opens the game (D156). Testers download it from the [0.2.1-ff1 release](https://github.com/Rhapsydian/dreamfold/releases/tag/v0.2.1-ff1) ([install guide](docs/release/INSTALL.txt)).
- **Next:** M4's build list is done. Feedback from F&F 1 on `0.2.1-ff1`, then close out M4. After that, a second F&F round and a CurseForge beta with three specs and full three-act runs ([release gates](DESIGN.md#release-gates-d146d149-session-14)). Notes for later sessions: [open questions §9](docs/design/open-questions.md#9-future-notes-open-raised-2026-12-11-session-13).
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

In game: `/dreamfold` (or the minimap button) opens or closes the game; `/dreamfold minimap` hides or shows that button; `/dreamfold summary` reopens the last finished run's summary (with a line to copy into a bug report); `/dreamfold mirror` flips the layout; `/dreamfold chrome modern|refined|classic` switches the window frame; `/dreamfold speed normal|fast|instant` sets the fight animation speed (also in the cog menu); `/dreamfold tiles 32|40|48` sets the tile size; `/dreamfold abandon` ends the current run; `/dreamfold seed <text>` and `/dreamfold floor <n>` are for testing (seed `elite4` has an elite on floor 1, `shop1` a vendor, a chest and a side fight); `/dreamfold boss [display ID]` jumps to the boss door, optionally trying another portrait; `/dreamfold goblin [display ID]` and `/dreamfold planks` compare the trader's portrait and the counter's wood; `/dreamfold assets` lists registry candidates that weren't found; `/dreamfold wake fell|won` replays coming back at the Gate, and `/dreamfold anim <id>` plays one animation on the Gate's figure.

## Packaging a test build

`powershell -ExecutionPolicy Bypass -File Tools\package.ps1` builds `dist\Dreamfold-<version>.zip`, using the version from `Dreamfold.toc`. The zip holds the `Dreamfold` folder and the testers' install guide, [docs/release/INSTALL.txt](docs/release/INSTALL.txt). Builds are published as pre-releases on [GitHub Releases](https://github.com/Rhapsydian/dreamfold/releases).

## Dev tools

Run from this folder with the bundled Lua 5.1 (`Tools\lua\`, not committed). `Tools\luajit\luajit.exe` (built from source, not committed) runs the tests and sims 2–4× faster with the same results.

- `Tools\luajit\luajit.exe tests\run.lua [filter]` runs the offline tests (a stubbed WoW API loads the whole add-on) in about 20 s, and has Lua 5.1 parse every add-on file, since WoW runs 5.1. `Tools\lua\lua5.1.exe tests\run.lua` (about 50 s) is the full check before a commit.
- `Tools\lua\lua5.1.exe Tools\sim.lua [fights] [basic|blind|decent|good|both|all] [slip] [elite|boss] [hp]` runs the headless balance sim: seeded fights, a report and pass/fail tuning targets. Add `elite` (after a slip, normally `0.5`) for the Necromancer, or `boss` for Moroes, with an optional starting HP.
- `Tools\lua\lua5.1.exe Tools\runsim.lua [runs] [basic|blind|decent|good|both|all] [0|sweep|<drop>] [slip] [blind] [build=...]` plays whole act-1 runs, boss included, and checks the run-level targets (D108, D112, D121). Talents are picked at random per run by default; `build=shards+cone` (or any pair) pins one build and `build=none` plays talentless.
- Both sims split each batch across worker processes at below-normal priority (cores less 4; `jobs=<n>` to choose, `jobs=1` for one process). A 200-run batch takes about 2 minutes on Lua 5.1.
- Set `DREAMFOLD_SET` (such as `monsters.brute.hp=24,freezeAt=3` or `monsters.moroes.phaseAt.2=0.75`) to try balance numbers in either sim without editing files.
- `Tools\lua\lua5.1.exe Tools\check_assets.lua` checks every `Dreamfold/Data/Assets.lua` candidate against the verified inventory.
- `Tools\lua\lua5.1.exe Tools\dump_floor.lua <seed> [<seed>...]` prints generated floors as ASCII.
- `Tools\lua\lua5.1.exe Tools\make_fallbacks.lua` rewrites the bundled fallback textures in `Dreamfold/Media/Textures/`.
- `Tools\lua\lua5.1.exe Tools\build_candidates.lua` rebuilds the AssetProbe candidate list (needs the listfile and the `wowf` CreatureModelData and CreatureDisplayInfo tables in `Tools\listfile\`).
- `Tools\lua\lua5.1.exe Tools\convert_probe.lua "<WTF\Account\<acct>\SavedVariables\AssetProbe.lua>"` turns a probe run into `Tools/AssetInventory.lua` and `Tools/probe_report.md`.
- In game, AssetProbe's commands are listed by `/probe`.
