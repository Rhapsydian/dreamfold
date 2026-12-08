# Dreamfold of Karazhan

A free, fan-made, non-canon turn-based roguelike add-on for **World of Warcraft: Forever**.
Not affiliated with or endorsed by Blizzard Entertainment.

Long ago, Medivh began an experiment beneath Karazhan: a way to speak with the leaders of his day through dreams. He abandoned it and sealed it away. After his death, a circle of arcanists found it and tried to finish it. Each attempt tore loose an unstable pocket dimension where arcane magic and the Emerald Dream mix. Players dive into these dreamfolds as heroes based on WoW: Forever's classes and specs.

- Full design: [DESIGN.md](DESIGN.md) (decision log in §13)
- **M0, Asset probe: done (2026-12-07).** Results in [Tools/probe_report.md](Tools/probe_report.md); the verified inventory is `Tools/AssetInventory.lua`.
- **Design pass and design review: done (2026-12-07).** Detailed design is in [docs/design/](docs/design/): core loop, combat, progression, enemies, rooms, Hub and story, plus the Frost Mage spec and the research notes. Every gap the review found is resolved ([open-questions.md](docs/design/open-questions.md)). Decisions D1–D74 are in DESIGN.md §13.
- **M1, Skeleton: done (2026-12-07).** The `Dreamfold/` add-on loads in Forever: `/dreamfold` opens an empty §10.1 layout shell (movable, resizable, with a mirror setting), saved data has a migration chain, assets resolve through the registry, and combat auto-pauses behind a Resume button. Decisions D75–D76.
- Next: **M2, Grid & exploring.** Then combat (M3, with a headless balance sim), the asset probe round 2 (M0b), a one-act vertical slice (M4) and a flight-path playtest, then widening (DESIGN.md §12).

## Installing for development

The add-on is the `Dreamfold/` folder. Link it into the client once (no admin rights needed):

```powershell
New-Item -ItemType Junction -Path "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\Dreamfold" -Target "<repo>\Dreamfold"
```

New media files (TGAs) need a full client restart; code changes only need `/reload`.

In game: `/dreamfold` opens or closes the game; `/dreamfold mirror` flips the layout; `/dreamfold assets` lists registry candidates that weren't found.

## Dev tools

Run from this folder with the bundled Lua 5.1 (`Tools\lua\`, not committed):

- `Tools\lua\lua5.1.exe tests\run.lua [filter]` runs the offline tests (a stubbed WoW API loads the whole add-on).
- `Tools\lua\lua5.1.exe Tools\check_assets.lua` checks every `Dreamfold/Data/Assets.lua` candidate against the verified inventory.
- `Tools\lua\lua5.1.exe Tools\make_fallbacks.lua` rewrites the bundled fallback textures in `Dreamfold/Media/Textures/`.
- `Tools\lua\lua5.1.exe Tools\build_candidates.lua` rebuilds the AssetProbe candidate list (needs the listfile and the two `wowf` tables in `Tools\listfile\`).
- `Tools\lua\lua5.1.exe Tools\convert_probe.lua "<WTF\Account\<acct>\SavedVariables\AssetProbe.lua>"` turns a probe run into `Tools/AssetInventory.lua` and `Tools/probe_report.md`.
- In game, AssetProbe's commands are listed by `/probe`.
