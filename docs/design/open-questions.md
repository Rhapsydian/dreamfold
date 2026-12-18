# Open questions (from the design review, 2026-12-07)

A deep review of every design doc: an independent read plus a session read. The contradictions it found (stale text, room counts, rest and pity rules, log and Legendary sources, the rank II Caster's guessing, Darkness during fights, and the Frost example's maths) were **fixed on 2026-12-07**. Every section was then decided live: sections 1 and 3 as D49–D66, sections 4 and 5 as D67–D74. Sections 1–5 are all settled; sections 6 and 7 were raised on 2026-12-08. Section 7 was settled in session 06 (D85, D86) and section 6 in session 08 (D93–D96). All sections are settled. Mark items resolved as they're decided, with a link to the decision.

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

## 4. Risks: all resolved 2026-12-07

- ~~Reading the board at 25 px~~ → **D67:** 40 px tiles, fight rooms capped at 15×11, fixed layers, shape over color, Alt inspect (DESIGN.md §10.1).
- ~~A force-quit escapes a losing fight~~ → **D68:** accepted and documented, plus an optional Save & continue button.
- ~~No explicit v1 content counts~~ → **D69:** the v1 content bar in DESIGN.md §12, with the 3× pool rule.
- ~~CPU cost of hover previews~~ and ~~platform details~~ → **D70:** cloned-state previews with caching; combat-lockdown refusal; text in `Data/`; a UTC daily; the active run moves account-wide.
- ~~No tutorial or onboarding~~ → **D71:** the teaching floor and Merrow's hints ([hub-and-story.md](hub-and-story.md)).
- ~~Accessibility~~ → **D72:** animation speeds, Move undo, End Turn safety ([combat.md](combat.md#in-a-fight)).
- ~~The crowded Instant slot~~ → **D73:** the Instant budget, added to the §7.3 checklist.

## 5. Milestone fit: all resolved 2026-12-07

- ~~The M4 slice depends on M5 and M6 pieces~~ and ~~M4's unlisted needs~~ → **D74:** M4 is an explicit list of minimal versions, and M0b runs just before it.
- ~~A timed full-run playtest~~ → joins M6's "done when" (D74).
- ~~The Bestiary and the tank and healer prototypes~~ → a basic Bestiary moves to M6; the prototypes become a post-v1 item (D74).

## 6. Run-level balance targets: resolved 2026-12-08

**Resolved in session 08** against the first full-run sim (`Tools/runsim.lua`, required path only, 100 runs per bot):
- **D93:** act 1 is measured on its required path, and "clearing" means reaching the boss door.
- **D94:** the targets.
  - Basic: 20–35% on the required path, 35–50% over the whole act.
  - Good: at least 90%, eating 1–2 rations and losing about 8–12% per fight. This replaces D83's per-fight band.
- **D95:** the boss is tuned on effective arrival HP.
- **D96:** the levers, in order: the 3 remaining types and Restless Furnishings, then group makeup. No lever may push Basic below 20%.

Baseline at 0% drops:
- Basic reaches the door 25% of the time (passes);
- Good reaches it 100% of the time, eating 0.9 rations and losing about 5% per fight (fails: too easy).

The original question follows.

Raised on 2026-12-08, after the M3 fight sim; settle it at the start of M4.

The M3 fight sim tunes single fights (D82, D83), but no doc says how often a **run** should be won, so M4's full-run sim (D63) would have nothing to tune toward. Single fights are meant to be won: the threat is attrition across fights (D20), since HP carries over and rations are the only healing. The M3 numbers show why fight-level win rates mislead:

- the Basic bot wins 96% of fights but loses about 40% HP in each, so it would likely die in the second or third fight of a run;
- the Good bot loses about 5% per fight and could clear an act without a ration. Rank I may be too avoidable for skilled play, which damage numbers can't fix ([D83](../../DESIGN.md#13-decisions)).

To decide live once the full-run sim exists, against real numbers. Starting suggestions only:

- the Basic bot clears act 1 about 30–50% of the time;
- the Good bot clears act 1 about 90% of the time, using 1–2 rations;
- what levers close the gap if the Good bot finds act 1 trivial (the Vault's furniture mechanic, the elite, group makeup, enemies that are harder to dodge: see §7).

## 7. Bolt tracking and cast-time Move cost: resolved 2026-12-08

**Resolved in session 06:** bolt tracking as [D85](../../DESIGN.md) (R per enemy spell with a per-type override; rank I Caster at 1; hits only its target) and the Move cost as [D86](../../DESIGN.md) (per-ability `moveCost`, Frostbolt 2, paid in full; previewed and explained in the UI). The original proposal follows.

Raised on 2026-12-08, after playing the M3 fight UI; settle both **at the start of the next session, before the M4 balance pass** (§6), so the pass tunes the new rules rather than the old ones. Both make you weaker: Basic-bot win rates were already the worrying number (D83), so run the sim before and after.

**Bolt tracking.** An enemy's single-target spell (today, the Caster's bolt, D50) is dodged by stepping one tile off the marked tile, so it almost never hits anyone paying attention. Proposal:
- the bolt keeps its target and the tile it locked a round ahead, and still hits the target if it stands **within radius R** of that tile when it fires;
- suggested R = 1 (a 3×3 zone): escaping costs 2 of your 4 Move, so dodging becomes a real trade against positioning, and Blink gains a job as the clean escape;
- the board shows the zone instead of one tile; the Move-tile danger preview needs no change, as it plays the real enemy phase (D84);
- to decide: R per enemy type or tier (an elite caster tracking farther), and confirming the bolt hits only its target, never another unit in the zone.

**Cast-time Move cost.** Player spells that have a cast time in WoW cost Move, to stand for the cast. Proposal:
- a flat Move cost of about the cast time in seconds: Frostbolt costs 2 Move; Ice Lance, Frost Nova and Blink stay free (instant in WoW), so Ice Lance becomes the spell you cast on the move;
- no partial payment: with fewer than 2 Move left, Frostbolt can't be cast that turn;
- applies to every later spec's cast-time spells (Fireball, Shadow Bolt, Aimed Shot and the like) through `Data/Balance.lua`, so it needs a per-ability field, not a Frost special case;
- to decide: the cost per spell, and how it interacts with D80 (split Move) and D72 (undo is locked in by an Action).

Together, dodging a tracked bolt (2 Move) and casting Frostbolt (2 Move) fill a turn: good tension, but a large shift.

## 8. For the second spec: open (raised 2026-12-10, session 11)

To settle when the second spec is designed. Until then Frost is the only one, so players see none of this.

- ~~Cancelling Vanish without a freeze~~ → **D125:** a stun stops it too. Still to decide: specs with neither a root nor a stun, and the exact rules for interrupts and stuns.
- ~~**UI still fixed to Frost's kit**~~ → done in session 23 (Arms CP2, D222): the bar, keys, default click, hints and Frozen text follow the spec.
- **Already done:** advice about freezing shows only for a spec with `freezes = true`, and "Stopped by" only for the types in its `control` (D124, D125).

## 9. Future notes: open (raised 2026-12-11, session 13)

The user's notes for later sessions; nothing decided yet.

- ~~**The floor gate (the exit between floors):** a mouse-over tooltip, and make it 2×2.~~ → **Done in session 14:** a 2×2 gate in the middle of an always-6×6 exit room, with a tooltip saying where it leads and whether it's open.
- ~~**The rest site's Temper buttons need fixing.**~~ → **Done in session 14:** the rest site is four cards in a 2×2 (Rest, Forage, Temper weapon, Temper armor). Temper shows the rarity step by name in its colour, and the stat change. Item quality uses WoW's rarity names.
- ~~**The vendor counter's planks:** mine or Shadowfang's (`/dreamfold planks`).~~ → **Settled in session 14:** mine planks (`MM_MINEPLANKS_01`), as built. They may be revisited later.
- ~~**The add-on's icon (session 16):** use Dreamless Waking's for the **minimap button** when one is built.~~ → **Done in session 17 (D156):** the minimap button uses it, and the add-on list's `## IconTexture` uses its file, `INV_Legion_Faction_DreamWeavers` (1394953).
- **The Unraveling, set aside (session 17, D156):** it barely came up in fights and added nothing, so it's switched off (`Balance.unraveling`), with its code and tests kept. It may come back as **a boss mechanic or an ascension modifier**.
- **White gear's purpose:** whites are only sale fodder until **dormant Epic effects (M5)** show what tempering one leads to. Once they do, revisit whether vendors stock whites again. Merging (D208) gives whites a use. → **B1 builds the Epic step and dormant effects (D162);** revisit vendor whites once they're visible in play.
- **A Reverie that gives Move on a kill** (session 22, CP3 check): the user's idea, beside Lucid Instant's Action on a kill.
- **Decorations and visual variation within a biome:** options for breaking up the Vault's look, such as floor-texture variants, props or decals. Flag the render cost of each option up front.

## 15. ~~To do: queued changes~~ → built in session 20 (raised 2026-12-14, B1 CP3 check)

The user's requests.

- ~~**Inspect a room's enemies before you enter**~~ → **D195**, built in session 20: the full tooltip and TARGET, with no intent yet.

## 16. Beta work with no home yet: open (raised 2026-12-16, session 20)

- **Frost's 7 unlockable talents** (Winter's Chill, Frostfire Bolt, Shatter Splash, Cold Snap, Frostbite, Second Snap, Snap Freeze): the beta needs all 22 (D146), but B1 builds the 15 others (done in session 25). Frostfire Bolt waits for damage over time, which Arms' bleeds now provide.
- **Arms' 7** (Improved Overpower, Spearing Strike, Improved Charge, Retaliation, Deflection, Second Wave, Riposte): in the same place, since session 25.
- **Belt consumables:** D162 left them for "a later chunk".

## 17. ~~Merging two copies of an item~~ → **D208** (raised 2026-12-16, session 20; settled in session 21)

Free, anywhere between fights, up to Epic; two plain trinkets make a +; Reveries and relics don't merge. The original note follows.

The user's idea, to toss around in the Arms and item design session (D196): **two copies of the same item at the same rarity merge into one of the next rarity.**

- **What it could bring:** a reason to keep duplicates instead of selling them, and a choice between gold now and a better item later.
- **The user's calls so far:** it sits **beside Temper**, which keeps raising an item one step at the rest site (D162). Pairs getting rarer as the item pool grows is fine; merging is still a nice use for them.
- **To settle:**
  - where you merge (anywhere between fights, the rest site, a vendor) and whether it costs gold;
  - whether it stops at Epic like Temper, or can make a Legendary;
  - whether trinkets or Reveries merge too;
  - how often pairs turn up: a bigger item pool, split over two specs, makes exact copies rarer, and bag space limits holding them.

## 18. ~~Ways to ease Mana~~ → **D203–D206** (raised 2026-12-16, session 20; settled in session 21)

Through items, not talents: the Staff, the Wand, Mana Ruby, Clearwater, Mana Motes and the Bottomless Vial ([progression.md](progression.md#the-betas-item-pool-session-21)). Mana potions wait for the belt (§16). The original note follows.

After playing the Mana trial (D197), the user found it "fine overall": a source of friction the player can be given ways to ease. Ideas for the Arms and item design session (D196), now that Mana is in for good (D198):

- **Reveries:** a bigger pool; more Mana back each turn; Mana on a kill; a kill that **drops Mana you have to walk over to pick up** (Emerald Bloom's flowers already work this way).
- **Mana potions** on the belt, once it exists (§16). They restore Mana, not HP, so they fit "utility only, never direct healing".
- **Talents:** Evocation, and the first Icy Veins ("Frost spells cost half"), are possible again.
- ~~What a Mana item does for a spec without Mana~~ → **D199:** it's never offered to one. Arms gets Rage items of its own.

## 19. Shadow Priest instead of Affliction: open (raised 2026-12-16, session 21)

The user's idea: make **Shadow Priest** the beta's third spec (D146) instead of Affliction Warlock. Not decided yet; settle it before that spec's design session (B6).

- **For it (recommended):** Shadow is Priest's only true damage spec and overlaps Affliction in many ways (damage over time, draining, attrition). Warlock can come later as Destruction or Demonology, which play differently.
- **Cost:** little. Only Affliction's locked icon and text at the Gate exist. Damage over time is needed either way.
- **To check:** whether a Priest outfit set loads in the client. D91 only tested the five v1 classes.

## 20. Keywords and a glossary: open (raised 2026-12-17, session 23)

Mechanics with rules of their own keep turning up in tooltips, and each text explains them again at length. Examples: **evade** (session 23; was "misses you"), Frozen and Shatter, bleed, slowed, lit, Victory Rush's wait, Resolve and Stagger, the ceiling marker. The user's idea:
- **A keyword system:** a term marked in tooltip text, with its meaning shown, for example a second tooltip line or panel beside the first, as in WoW's linked keywords.
- **A glossary:** every keyword in one place, for example a tab of the help or the Gate.
- **Open:** how a keyword is marked and shown in a tooltip; where the glossary lives; which terms count. When to build it: likely before more specs add their own terms.

## 14. Obstacles in fight rooms: open (raised 2026-12-14, B1 CP2 check)

Fight rooms have no pillars or rubble, and most are too small to stand out of a Caster's range. So line of sight never matters in a fight, and walk-then-cast (D166) for Casters and an Echo's copied bolt mostly shows only at a fight's start, when a Caster spawns at the far edge of a big room. The user couldn't check the cut-short walk or the Echo's bolt walk in the client for this reason; tests cover both.

- **Open:** whether fight rooms get obstacles that block sight (and movement), and how many; how map generation places them so a room stays fair (no sealed-off corners, no spawn behind a wall); what the sims need to learn.
- **Touches:** MapGen, the AI's sight checks (already in place), Blink targeting, the bots in `Tools/sim.lua`, and tuning (CP7).

## 13. ~~What the rank III Echo does~~ → **D170: Split** (raised and settled 2026-12-14, session 18)

Rank I copies your last Action; rank II copies your last Action and your last Instant (D165, D167). The CP3 plan's rank III ("repeats the ability you've used most this fight, at full strength, telegraphed 2 turns ahead") is reopened by the user. Decide before CP3 builds it.

- **It must work for every class, not just Frost.** The Echo copies whatever kit the player has, so its rank III trick should be written by delivery (bolt, area, move, self) and by effect, never by ability id. Abilities other classes will bring that it has to handle, or deliberately skip: heals, pets and summons, ground effects and channels (Blizzard, CP6), stances or toggles, multi-turn effects, and abilities that depend on a resource the Echo doesn't have.
- **It should stay readable:** whatever it does, the telegraph has to tell you before you feed it.
- **Settled live:** **Split** (D170). "Most-used ability, full strength, 2 turns ahead" was dropped (for Frost it's nearly always Frostbolt), as were Mirror (hard to read; control copies get fiddly across classes) and full-strength copies (only numbers).

## 11. ~~A ranged shared type~~ → **D171: the Archer** (raised 2026-12-14, B1 CP2 check; built in session 18, CP3b)

At its CP2 check, the user noted that **no shared type just stands back and shoots you.** The Caster's bolt can be dodged and is tracked, and the Warden's shot (D158) is a fallback for when it's out of melee. A **ranger** could be a 7th shared type, with ranks I–III and art for each biome.

- **Decide live before the first new-biome chunk (Hush, D157),** when that biome's roster is set. It's kept out of B1 so the Unformed Heart and items aren't pushed back.
- **Open:** how it differs from the Caster (an unmarked direct shot that follows you, versus a marked bolt you can dodge); what counters it (line of sight, closing in, roots); its three rank tricks; whether it replaces something in the 3-enemy groups (D106) or is added to them.
- **Settled live (session 18, 2026-12-14):**
  - **The shot tracks you,** like the rank II Warden's: telegraphed, it hits if you're in range and sight on its turn. It's meant to be hard to avoid, so the counter is to **kill it first: it's fragile** (Swarmer-like HP). Its range and Move are the tuning knobs that keep it from being oppressive. A locked line shot was considered and turned down.
  - **Rank I holds its ground:** it walks to a tile in range and sight (preferring 3 from you) and shoots; when you close in it shoots from where it stands and doesn't flee.
  - **Rank II: Disengage.** Only when you're next to it, it jumps back 2 tiles, then shoots; otherwise it holds as at rank I. (An always-flee was turned down: fragile, hard to avoid and slippery made killing it a chase.) **Rank III: Aimed Shot, a wind-up.** On a cooldown, it spends a turn aiming at you without moving (telegraphed: "Aiming at you: N next turn"), then fires a big tracking shot on its following turn. Your answers: kill it, get out of its range, or use your control on it (for Frost, Freeze or Frost Nova; later classes' interrupts and stuns) to cancel it. (A same-turn shot that spends all its Move was turned down: a bigger hit with no answer.)
  - **Built in B1,** as its own checkpoint right after CP3 (rank III), so CP7's tuning sees it.
  - **New groups, at most one ranger in each,** within the 3-enemy cap (D106), each pairing it with something that guards it (e.g. Brute + Ranger, Swarmer + Swarmer + Ranger). It doesn't replace the Caster anywhere. The exact groups are chosen at CP3b.

## 12. ~~To do: queued changes~~ → built in session 18 (D168)

Conjure as a free half-strength Eat, and tooltips with a reason on greyed-out bar buttons. Both requests came from the B1 CP2 check.

## 10. An act choice instead of route doors: open (raised 2026-12-13, session 15)

Route doors (D38) were dropped from M4 (D151). The user's idea in their place: **at the start of acts 2 and 3, choose 1 of 2 biomes, each with a modifier for the whole act.** It waits until there are enough biomes to choose from (after the Mana Rift, D147).

- **Open:** whether it adds enough to the game to build; how the two biomes are drawn; whether the modifier pays (more gold, a better reward) or is just flavour.
- **Candidate modifiers** (from the route-door twists): **Elite on the Path** (an elite on the required path, with the usual elite drop); **Bounty** (+1 enemy in every fight, gold ×2; later "enemies one rank up" once rank II exists); **Lean Times** (rations and Warm Glow halved). **Darkness** doesn't work as written: rooms light whole and fights show everything. **Echoing** later. **Haunted** is out (the Vault mechanic, D102).
