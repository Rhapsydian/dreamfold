# Open questions (from the design review, 2026-12-07)

A deep review of every design doc: an independent read plus a session read. The contradictions it found (stale text, room counts, rest and pity rules, log and Legendary sources, the rank II Caster's guessing, Darkness during fights, and the Frost example's maths) were **fixed on 2026-12-07**. Sections 1 and 3 were then decided live (D49–D66). Sections 4 and 5 are still open. Mark items resolved as they're decided, with a link to the decision.

## 1. Blocks building: all resolved 2026-12-07

1. ~~Grid rules~~ → **D49:** 8 directions, Chebyshev, no corner cutting, line of sight center to center ([combat.md](combat.md#the-grid-d49)).
2. ~~What enemy intent commits to~~ → **D50:** split locking by intent kind ([combat.md](combat.md#enemy-intent-everything-is-shown)).
3. ~~Turn order~~ → **D51:** phased rounds; you always act first; ambush makes enemies Surprised.
4. ~~Detection and stealth~~ → **D52:** room-based fights ([combat.md](combat.md#exploration)).
5. ~~Crowd control on elites and bosses~~ → **D53:** Resolve and Stagger ([combat.md](combat.md#resolve-crowd-control-on-elites-and-bosses-d53)).
6. ~~Healing from abilities~~ → **D54:** fight-scoped healing with a ceiling marker ([combat.md](combat.md#hp-and-resources)).
7. ~~The UI layout~~ → **D55:** block wireframe in DESIGN.md §10.1, with a mirror setting; pixel layout in M1's plan.

## 3. Balance and design gaps: all resolved 2026-12-07

- ~~Fight length~~ → **D56:** normal 3–5 rounds, elite 5–7, boss 8–12; calm 6/8/none ([combat.md](combat.md#encounters)).
- ~~The Mage's conjured ration~~ → **D57:** one per act at half strength, plus a small perk for every class ([core-loop.md](core-loop.md#between-fights)).
- ~~Forage beats Rest~~ → **D58:** Forage gives +1 ration and a consumable ([rooms.md](rooms.md#rest-sites-d40)).
- ~~Camping before any blueprints~~ → **D59:** Warm Glow, the default feature.
- ~~Seeds and unlocks~~ → **D60:** Standard Rules for the daily and flagged shared seeds ([progression.md](progression.md#meta-progression)).
- ~~The starting unlock state~~ → **D61:** Frost and Arms open; other specs bought; talent options earned through a mastery track.
- ~~Enemy base stats~~ → **D62:** relative units; act 3 elites cap at rank III ([enemies.md](enemies.md#base-stats-in-relative-units-d62)). Plus **D63:** the headless balance sim (the user's addition).
- ~~The true ending behind high ascension~~ → **D64:** Guardian's Notes as a fixed checklist, none above ascension 5 ([hub-and-story.md](hub-and-story.md#endings-three-tiers-d45)).
- ~~Somnaris's chain needs the Bloom~~ → **D65:** accepting a chain pins its biome.
- ~~Undesigned flows~~ → **D66:** full-bag swap panel, waking death and victory screens, abandon, Delver fallback, Echo AI, 2×2 pathing, Stitched Fold, Lucidity prices, key map.

## 4. Risks

- **Reading the board at 25 px:** layer priority, an inspect mode, colorblind-safe shapes.
- **A force-quit escapes a losing fight.** Document it, or prompt saves at floor ends.
- **No explicit v1 content counts** (Reveries, events, legendary items), so "done" is undefined.
- **CPU cost of hover previews:** needs a cloneable state and caching.
- **Platform details:**
  - block `/dreamfold` during combat lockdown;
  - localization (keep text in `Data/`);
  - daily seeds differ by region;
  - runs stranded on another character.
- **No tutorial or onboarding.**
- **Accessibility:** UI scale, animation speed (needed for the M4 playtest), the one-turn undo.
- **The crowded Instant slot:** spec Instants may crowd out trinkets and belt items.

## 5. Milestone fit

- **The M4 slice depends on M5 and M6 pieces** (Temper, Forage, vendors, camp features, the Moroes portrait from M0b). Pull minimal versions forward, or cut them from the slice.
- **M4 also needs things nobody listed:**
  - the furniture mechanic;
  - the other three enemy types;
  - Vault elites;
  - side rooms;
  - 2×2 boss support;
  - talent, HP and ration UI;
  - death and victory screens;
  - a minimal tutorial.
- **A timed full-run playtest after M6.**
- **Smaller ordering issues:** the Bestiary (M9) is shown by the Archive in M6, and the tank and healer prototypes (D8) aren't on any milestone.
