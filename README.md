# Dreamfold of Karazhan

A free, fan-made, non-canon turn-based roguelike add-on for **World of Warcraft: Forever**.
Not affiliated with or endorsed by Blizzard Entertainment.

Long ago, Medivh began an experiment beneath Karazhan: a way to speak with the leaders of his day through dreams. He abandoned it and sealed it away. After his death, a circle of arcanists found it and tried to finish it. Each attempt tore loose an unstable pocket dimension where arcane magic and the Emerald Dream mix. Players dive into these dreamfolds as heroes based on WoW: Forever's classes and specs.

- Full design: [DESIGN.md](DESIGN.md) (decision log in §13)
- **M0, Asset probe: done (2026-12-07).** Results in [Tools/probe_report.md](Tools/probe_report.md); the verified inventory is `Data/AssetInventory.lua`.
- **Design pass: done (2026-12-07).** Detailed design is in [docs/design/](docs/design/): core loop, combat, progression, enemies, rooms, Hub and story, plus the Frost Mage spec and the research notes. Decisions D1–D48 are in DESIGN.md §13.
- Next: **M1, Skeleton.** TOC, main frame, slash command, SavedVariables, auto-pause on combat. After that, the plan is a one-act vertical slice (M4) and a playtest, then widening (DESIGN.md §12).

## Dev tools

Run from this folder with the bundled Lua 5.1 (`Tools\lua\`, not committed):

- `Tools\lua\lua5.1.exe Tools\build_candidates.lua` rebuilds the AssetProbe candidate list (needs the listfile and the two `wowf` tables in `Tools\listfile\`).
- `Tools\lua\lua5.1.exe Tools\convert_probe.lua "<WTF\Account\<acct>\SavedVariables\AssetProbe.lua>"` turns a probe run into `Data/AssetInventory.lua` and `Tools/probe_report.md`.
- In game, AssetProbe's commands are listed by `/probe`.
