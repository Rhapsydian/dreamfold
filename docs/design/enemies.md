# Enemies, biomes and bosses

The structure was settled live on 2026-12-07 (Decisions D31–D36 in [DESIGN.md §13](../../DESIGN.md#13-decisions)). The roster below is a **first draft** for review. Every number is a placeholder. The portraits come from the creature displays verified in M0 (`Tools/AssetInventory.lua`); the second probe round (M0b, D87–D92) verified the rest.

## Structure

- **Acts draw from biome pools** (D31). At the start of a run, one biome is rolled from each act's pool. It's shown to the player and fixed for the run.

  | Act | Pool | Biomes (✓ means its textures are verified) |
  |---|---|---|
  | 1 | **Memories** of real places | Vault of Echoes ✓ · Frozen Reverie ✓ · Ashen Memory ✓ · Drowned Memory ✓ |
  | 2 | **Dream or Arcane** | Verdant Hush ✓ · Mana Rift ✓ (tinted) · Primordial Dream ✓ |
  | 3 | **Corruption** | Nightmare Bloom ✓ · Blighted Echo ✓ |

  **Stitched Fold** shows up as a rare floor variant in any act. **Rules (D66):** each room rolls one biome from those the run has already seen, and that biome's enemies and mechanic apply inside the room. Each door shows its room's biome icon.
- **What each biome contains** (D32):
  - the **six shared types**, shown with that biome's portraits;
  - **2 signature enemies**;
  - **1 biome mechanic**;
  - **1–2 elites**;
  - **1 boss**.
- **Scaling** (D33): each type has **ranks I, II and III**, one per act, and each rank adds one new trick that can be telegraphed. Damage grows about 25% per act; HP grows only as fast as the hero's damage (D110). Fights mix more types as the run goes on.
- **Elites:**
  - handcrafted per biome, fighting one rank above the current act;
  - **in act 3 they cap at rank III** (D62). Their edge becomes **+1 helper and +1 Resolve pip**, so no rank IV is needed;
  - crowd control on elites and bosses goes through **Resolve** ([combat.md](combat.md#resolve-crowd-control-on-elites-and-bosses-d53));
  - they bring 1–2 helpers and always drop a relic;
  - random elite affixes are a possible future ascension tier.
- **Bosses** (D34, D35):
  - **2×2 tiles** (an 80 px portrait at the default 40 px tiles).
  - **Three phases**, at 100%, 66% and 33% HP, each adding one move. A phase change is telegraphed a turn ahead.
  - **Fights run 8–12 rounds**, and each boss uses its biome's mechanic.
  - **Every boss is its fold's Heart:** the circle's anchor for that fold. It takes the form of that memory's echo: a canon figure where one fits naturally, an original form where none does. The name follows the pattern *"Echo of X, Heart of the Y."* Medivh is kept out of the boss pool and saved for the story reveal.
  - Destroying the Heart collapses the fold and ends the act.
- **The Unformed Heart, a placeholder boss** (D159): a reusable template for any new biome or act until its real Heart exists; it ends acts 2 and 3 in B1.
  - A 2×2 body; its name and display ID come from the act's data (a neutral default).
  - **Two versions** (D186): act 2's is the caster (**built**, B1 CP4), act 3's the brute (**built** in session 24; its numbers are a rough pass until after T3–T6, D236). Each is tuned to where that act's boss should sit, so the real Heart has a target to match.
  - Three **additive** phases, at 3/4 and 1/2 HP (act 2: 85% and 1/2, D191) (D187): phase 1 attacks; phase 2 adds summoning; phase 3 adds a telegraphed area attack.
  - **One move a turn, in a fixed repeating order** (D187), written as a list in the data: attack / summon, attack, attack / area, summon, attack (D194). A phase change takes its turn and starts the new order from the top.
  - **Summons** (D188, D190): two adds at a time, one from each side of the hall, on marked tiles; at most four alive (it brings what there's room for, and attacks instead when full). They crumble when it dies.
  - **Area attack** (D189, D190, D192): marked at the start of your turn and never moves; it hits the adds too. It **escalates**: the first cast marks one area, the second two, and so on, the extra ones taking fresh floor beside the marks already there, never overlapping while there's room (D192). You can always walk out of the first burst (and the bolts) with 3 Move, so Hamstring never traps you there; a Blink always gets you out of the second; from the third on nothing is promised. Tests check the first two from every tile of the hall.
  - An interrupt or stun stops a summon or an area attack; a root doesn't.
  - **Later (the user's call, session 19):** once a biome is chosen, its boss can start as a reskin of that act's Heart: its own portrait, name, adds, numbers and lines, with the difficulty already tuned, plus ideally one signature move. The plain Heart stays as the placeholder for any biome without a boss. The battle lines (`L.heart`) are shared by every Heart today and need to become per boss for this.
  - **Act 2, the caster:** three bolts, one on you and two closing in around you. Closer than 5 tiles, it first backs off with the Move its cast leaves it. It summons a Swarmer and an Archer. Its area is a **burst**, 5×5 over you: walking out costs the Move a Frostbolt needs, so you Blink, or walk and Ice Lance.
  - **Act 3, the brute** (D233–D236): hit, Charge / summon, Charge, hit / shockwave, summon, Charge.
    - Its **Charge** is the Brute's with a 2×2 body: it walks to line up, rushes up to 7 tiles and follows you. A root or a blocked line stops it.
    - Its area is a **shockwave** from its body to the wall. It starts 4 tiles wide and grows to 8 (D243). The first goes toward you; each later one covers one more side, up to three, and the corners between them. One side is always open, but after the first it may be too far to walk.
    - It summons a Caster and an Archer. Below half HP, the Caster Wards it.
  - Tunable **per biome and per act** in data: HP, damage, the add count and types, the area's shape, the cooldowns.
  - A real Heart replaces it by pointing the act at its own boss data or module; the act-end hooks (the Heart falls → the boss relic pick → the next act) are shared.

## Base stats, in relative units (D62)

Stats are written relative to the hero, so they stay meaningful whatever the final numbers are. M3 and M4 turn them into real values in `Data/Balance.lua`, and the headless balance sim (D63) checks them.

- **HP** is counted in **hits to kill** with the spec's main attack (Frostbolt for Frost).
- **Damage** is a **percentage of the hero's max HP.**

| Type | Act 1 HP (main hits) | Hit (% of your HP) | Move |
|---|---|---|---|
| Brute | 3 with a Shatter, 4 without (27 HP, D117) | ~20% (D83) | 3 |
| Skirmisher | 2 | ~8% (5, D97) | 4 |
| Caster | 2 | ~15% (bolt, D83) | 3 |
| Swarmer | 1 | ~7% (D83) | 4 |
| Warden | 3 (24 HP, D98) | ~10% (6) + a 6 shield on its ally | 2 |
| Echo | 2 | 50% of your last Action, plus its frost effect on you (D101) | 3 |
| Archer | 2 (10 HP, D171) | ~8% (a 5 shot, 4 tiles) | 3 |

- **The sim tuned the three M3 types** (session 04, D82, D83): rank I is now Brute 27 HP / 12 damage (16 HP until D113, 28 until D117), Caster 16 / 9, Swarmer 8 / 4, against a 60 HP Frost Mage. Session 09 built the other three at rank I (D97, D98, D101) and tuned the Warden with runsim.
- **A normal act 1 fight** (usually 3 enemies) takes 3–5 Actions to clear, by floor (D111), and costs about 15–25% of your HP when played well. That matches the 3–5 round target (D56) and rations healing about a third.
- **Each act adds about 25% to damage**, plus the next rank's trick. **HP keeps pace with the hero's damage**, so turns to kill stays on target (D110). Real numbers wait for equipment and player growth.
- **2×2 units** (engine support built in session 11) path only where all 4 tiles are passable, and distance is counted from the nearest tile they occupy. You can target one if any of its tiles is in range and in sight. It blocks sight to whatever is behind it, for you and for enemies (D49). Boss rooms are built with corridors at least 2 tiles wide (D66).
- **Echoes and the Fallen Delver** use the same single `Game/` judgement as every other enemy. When an Echo copies one of your abilities, its intent shows *your* ability's icon (D66).

## The six shared types, ranks I–III

| Type | Rank I (act 1) | Rank II adds (act 2) | Rank III adds (act 3) |
|---|---|---|---|
| **Brute** | A heavy melee hit | **Charge** (every 4 rounds): walks to line you up, then rushes up to 3 tiles in a straight line and hits you; it follows you as you move (D177) | **Sunder:** its hit leaves you taking +2 from every enemy hit until your next turn ends (D169; replaced Cleave) |
| **Skirmisher** | Hits, then steps back 2 tiles | **Pounce:** leaps up to 3 tiles to a marked tile, then hits | **Hobble** (provisional name; Hamstring went to the Swarmer): every 3 rounds, its hit roots you for your next turn |
| **Caster** | A bolt at you, tracked within 1 of the marked tile (D85) | **Marks two tiles,** and both get hit, each for a little less damage | **Ward:** shields an ally below 50% HP instead of attacking |
| **Swarmer** | A weak hit; comes in packs of 2–3 | **Hamstring:** its hit costs you 1 Move on your next turn; more Swarmers don't add to it (replaced Pack Tactics, D164) | **Rally:** when one dies, the rest gain +1 damage for the rest of the fight, stacking (D169) |
| **Warden** | Guards a room or objective and won't chase past it | **A short ranged attack:** 3 tiles, when you're out of melee (D158; replaced Bulwark) | **Taunting Roar:** every 3 rounds, pulls you up to 2 tiles toward it when you're within 4 and in sight |
| **Archer** | Shoots you within 4 tiles (in sight), even beside you; holds its tile, preferring 3 from you, and never flees (D171) | **Disengage:** beside you, it jumps up to 2 tiles away (marked), then shoots | **Aimed Shot:** every 3 rounds it aims a turn without moving, then fires for 18; an interrupt, stun or displacement spoils it (D178) |
| **Echo** | Repeats the last Action you used, at 50%, telegraphed; opens with your basic attack (D181) | Also copies your last **Instant**: a movement one (Blink) to get in range (D165), a self one (Ice Barrier) onto itself at 50% (D167) | **Split:** the first time it drops below half HP, a Shard with half its max HP tears off it and copies what it copies (D170, D180) |

**Rank II is built (B1 CP2).** Numbers are in `Balance.ranks` and read through `Combat.Stats`; act n's normals are rank n, elites one higher, summons the act's rank. How each trick plays:
- **Charge** (D177) comes every 4 rounds and is picked live, like a pounce, so its walk and its line follow you as you move. If you're 2–3 tiles away in a clear straight line, it rushes that line; if not, it walks first (within its Move) to a tile that lines you up, fewest steps first. The rush costs no Move. To avoid it, get out of its reach, put a pillar, a hole or another enemy in the way, or root it. Beside you, or with no clear line, it fights as at rank I and keeps the Charge. (Until session 19 it locked its line at the start of your phase and followed through when you stepped off: it looked odd, rushing at where you had been.)
- **Pounce** is picked live, like a melee hit, so it follows you as you move (the user's call, CP2 check). Whenever you're out of its reach, it leaps to a free tile beside you within 3 tiles in sight, marked, and hits, then steps back. To escape it, get beyond its leap, or freeze or root it.
- **Two tiles:** the second lands 3 from you, its area right against the one on you, placed to cut off your escape (D182, below).
- **Hamstring** (D164; called Nip until session 18's check) replaced Pack Tactics, which rarely came up because a Frost mage avoids being surrounded. A Swarmer hit costs you 1 Move on your next turn. It doesn't stack (session 18): a pack's bites cost 1 Move, not one each. Shields don't stop it.
- **The Bone Choir Necromancer** bolts like a Caster of its rank: two marked tiles from rank II (D164). Act 1's elites stay rank I, so act 1 is unchanged; from act 2, elites fight a rank up.
- **The Warden's shot** is always telegraphed when it can't reach you in melee from inside its zone (the user's call, CP2 check). The intent shows the shot; its range isn't shaded (D183: its line and the move preview say it). It updates as you move. Outside that range it whiffs, and the badge shows no number.
- **Bolts never mark the same place** (D174): a bolt whose area would overlap another bolt's this phase marks another tile instead. Every such extra bolt, a twin's second one included, is placed around **you** (D182): exactly 3 from you, on open floor if it can (D179), then over the most floor you could still walk to, then farthest from its caster. If there's no such tile, it takes the closest other one to you. Two rank II Casters so close off up to three sides and leave you a gap to find. A bolt aimed at you stays on you, wall or not.
- **Casters never waste a turn** (D166): see [combat.md](combat.md). The Bone Choir Necromancer's bolt turns and an Echo's copied bolts use the same rule.
- **The Echo is a hazard** (D166). Its copies ignore cooldowns, so what you use near an Echo, it can use every turn. A copied bolt follows the Caster rule: it's locked at the start of your phase, and the Echo walks (or Blinks) first if it must. A copied area spell (Nova, Cone) **follows you like a pounce**: its spot and tiles are planned live as you move, so you dodge it by getting beyond its reach or by rooting it. A copy costs the Echo the same Move it costs you.

**Rank III is built (B1 CP3).** Rank III enemies keep their rank II tricks. How each new one plays:
- **Sunder** (Brute, D169): its hit (a Charge's or a plain one) leaves you Sundered: +2 on every enemy hit until your next turn ends, shown as an icon in YOU (D184) and in every enemy's intent number. A new Sunder replaces the old.
- **Hobble** (Skirmisher): its hit (a pounce's too) roots you for your next turn, once every 3 rounds, so it can't lock you down every turn. Its intent says so when it's ready.
- **Ward** (Caster, and the Necromancer on its bolt turns): when an ally is below half HP in its range and sight at the start of your phase, it shields the most hurt one for 8 instead of bolting (topping up, gone when the Caster dies). An interrupt or stun stops it.
- **Rally** (Swarmer; Skirmisher + 3 Swarmers and Archer + 3 Swarmers, the first 4-enemy groups, bring packs to the later floors, session 18): when one dies, the rest of its kind gain +1 damage for the rest of the fight, and it stacks, so picking them off one by one makes the last ones hit harder; kill them together. (First built as +1 Move for a turn; the user's call: they reach you anyway.)
- **The Archer** (CP3b, D171) is a 7th shared type: fragile (two Frostbolts), with a shot that tracks you like the Warden's, so it's hard to avoid and worth killing first. It comes in its own groups, at most one an Archer, each with something in front of it: Archer + 2 Swarmers, Archer + Skirmisher, Archer + Skirmisher + Swarmer, Archer + Echo + Swarmer, Archer + Brute, Archer + Warden (who wards it): about a third of normal fights from act 1's floor 3 on (session 18: the first three were too rare). Portraits are skeleton stand-ins (Bone Archer, Skeletal Bowman). Its Aimed Shot's aiming turn shows its range shaded and says what it will do; the next turn's shot is a normal tracked shot for 18.
- **Split** (Echo, D170): the first time a hit leaves it below half HP (not a killing blow), a Shard with half its max HP tears off it onto the nearest free tile. It copies your Action and your Instant, like its parent (D180: a rank II Echo, where it was rank I), starting with what its parent is copying the moment it appears, and never splits itself. It wears its parent's portrait and is named after it ("Wailing Banshee Shard"). The target panel marks half HP on its bar until it splits. Burst it from above half to dead to avoid the second copier.
- **Taunting Roar** (Warden): once every 3 rounds, with you within 4 tiles, in sight and not beside it, it roars instead of attacking and pulls you up to 2 tiles toward it. It tracks you like its shot; the tiles you'd be pulled over and where you'd land are marked. An interrupt or stun stops it.

- **The Echo's copied Instant** (D165): it copies your last Instant alongside your last Action, decided and telegraphed at the start of your phase. When that Instant is Blink, it jumps (to any free tile in sight within Blink's range) whenever that helps its copied Action land or gets it into position, and walks otherwise. The landing tile is marked with Blink's icon. It ignores Blink's cooldown (D166), and a root stops it. The combo it enables: you Nova, then Blink away, and the Echo Blinks in and copies your Nova.

~~**Possible later: Warden variety**~~ → **Decided in D158:** rank II is a short ranged attack instead of Bulwark, rank III keeps Taunting Roar. (The user's session-10 idea: at rank I the Warden mostly delays the kill on the ally it shields; Skirmisher-style movement was the other option.)

## Vault of Echoes (act 1 · Memories)

- **Feel:** Karazhan's ruined halls and libraries. Textures from Deadwind Pass and Duskwood ✓.
- **Shared types:**
  - Brute: flesh golem / gargoyle
  - Skirmisher: worgen / darkhound
  - Caster: skeleton mage / necromancer
  - Swarmer: rat / skeleton
  - Warden: wight / shade
  - Echo: ghost / banshee
- **Mechanic, Restless Furnishings** *(pulled, D102: item icons didn't read as furniture; the Vault has no mechanic for now)*: marked props (bookcases, chairs, candelabras) **slide 2 tiles in a telegraphed line**, hitting whatever they reach and stopping as walls. Clever players line enemies up in front of them.
- **Signature enemies:**
  - **Spectral Servant** (ghost): a Skirmisher that **moves through props and walls.** Its intent shows the path it will take.
  - **Fallen Delver** (ghost): **the echo of a hero from your own run history** who died in a Vault. It uses that spec's starting kit, at low stats. (This is the original draft's "echoes of past runs" idea.)
- **Elites:**
  - **Stone Gargoyle:** a Warden that **turns to stone** (immune) every other turn, shown in its intent.
  - **Bone Choir Necromancer** *(built in session 10, tuned in D116)*: a Caster with 40 HP that **alternates raising a skeleton and casting a bolt.**
    - **Raise:** it marks a bone pile a round ahead, and a skeleton with Swarmer stats rises there. **Stand on the pile to block it.** At most 2 skeletons are alive at once; with none to raise, it bolts.
    - **Bone piles:** the room starts with 1, and every enemy that dies leaves one. Raised skeletons don't.
    - **When it dies, its skeletons crumble** (D115).
    - **Helper:** a Skirmisher, which keeps the pressure on while you deal with the raises.
    - **Where:** optional side rooms on floors 1–2, and floor 3's required second fight (D107). It drops +1 ration, and a relic once relics exist.
- **Boss: *Echo of Moroes, Heart of the Vault*** (portrait: an undead stand-in, a wight for now, D89; Forever lacks Karazhan's NPC models).
  - **Fallback:** the original *Steward's Echo*, a wight portrait.
  - *(Built and tuned in session 11, D126; numbers in `Data/Balance.lua`.)*
  - **Phase 1:** alternates **cane** strikes and **Vanish** (D119). He marks a 2×2 landing spot over you a turn ahead, stays targetable, then appears there and strikes everything within 1 tile. **A root (Frozen) or a stun that turn cancels it** (D125).
  - **Phase 2** (3/4 HP, D126): calls **two dinner guests**, once (D120): one melee, one caster, 8 HP each, on marked tiles.
  - **Phase 3** (1/2 HP, D126): the **midnight chimes** (D118). Each round 2 marked lanes, 3 rows or columns wide, are struck; one is centred on you. They hit the guests too, but not him.
    - **Lanes are 3 wide (D127),** so dodging one takes 2 of your 4 Move. A second lane parallel to yours leaves at least one clear line between them.
  - **Phase changes** are announced a turn ahead, clear his crowd control and take his turn (D122).
  - **Where:** through the boss door after the rest site, a small antechamber (you can eat and Camp there: it counts as a floor of its own, session 18) and a bare 13×9 hall. Crossing into the hall starts the fight. Beating him clears act 1, which ends the run until act 2 and boss rewards exist.

## Verdant Hush (act 2 · Dream)

- **Feel:** a peaceful Emerald Dream glade. Moonglade and Dream textures ✓.
- **Shared types:**
  - Brute: ent / dire furbolg
  - Skirmisher: cat / stag
  - Caster: dryad / keeper of the grove
  - Swarmer: wisp / firefly / lasher
  - Warden: ancient protector / ancient of war
  - Echo: faerie dragon / ghost owl
- **Mechanic, Sleepers:**
  - **Many enemies start asleep** (a "Zzz" intent).
  - **Abilities make noise** in a radius shown on hover: Frost Nova is loud, Frostbolt is quiet. Noise wakes the sleepers it reaches.
  - Stealth and careful targeting shine here.
- **Signature enemies:**
  - **Lullaby Dryad:** a Caster whose song marks tiles. **Ending your turn on one puts you to dream-sleep** (no Move next turn).
  - **Thornheart Lasher:** rooted in place, it **grows vines that block a marked corridor** every 2 turns (regrowing tiles).
- **Elites:**
  - **Ancient of War:** wakes every sleeper in the room when its HP crosses 50%.
  - **Keeper of the Grove:** heals sleeping allies.
- **Boss: *The Unwaking Ancient, Heart of the Hush*** (an original form; ancient protector ✓, at 2×2).
  - **Phase 1:** root slams on marked tiles.
  - **Phase 2:** the grove wakes, and sleepers rise each round.
  - **Phase 3:** **the dream deepens.** Half the arena becomes dream-sleep tiles, with the safe paths telegraphed.

## Mana Rift (act 2 · Arcane)

- **Feel:** fractured arcane space. Dream and Moonglade textures, **desaturated and tinted violet**, plus additive glow cracks. *Verified in M0b: violet (0.6, 0.4, 0.9) reads right and costs about 1% (D90).*
- **Shared types:**
  - Brute: mana fiend / arcane golem
  - Skirmisher: mana wyrm
  - Caster: flying book / mana fiend
  - Swarmer: lesser mana fiend / arcane anomaly
  - Warden: stone golem
  - Echo: arcane void wraith
- **Mechanic, Leylines:**
  - **Paired teleport pads:** any unit that steps on one comes out at the other.
  - **Mana surges** mark tiles a turn ahead. Whoever **ends a turn on a surge tile deals +50% damage** next turn, and that includes enemies.
- **Signature enemies:**
  - **Mana Wyrm:** its hits **drain 10 of your resource.** That's scary for casters, and a reason to kill it first.
  - **Phase Anomaly:** **teleports to a marked tile** every turn. You have to predict where it will be.
- **Elites:**
  - **Arcane Golem:** every 3rd spell that hits it charges a **discharge** around it, telegraphed.
  - **Greater Mana Fiend:** feeds on surges.
- **Boss: *The Unbound Formula, Heart of the Rift*** (an original form, the circle's own failed construct; arcane golem ✓, at 2×2).
  - **Phase 1:** arcane barrages along marked lines.
  - **Phase 2:** **splits** into 3 anomalies that rejoin if left alive for 3 turns.
  - **Phase 3:** **rift collapse.** The pads reshuffle every round, and their new links are shown a turn ahead.

## Nightmare Bloom (act 3 · Corruption)

- **Feel:** dream corruption. Felwood and Duskwood blight ✓.
- **Shared types:**
  - Brute: felbeast / nightmare steed
  - Skirmisher: satyr / felhound
  - Caster: dreadlord / imp
  - Swarmer: larva / fel bat
  - Warden: infernal / doomguard
  - Echo: fog creature
  - *Note: much of this pool is fel-demonic rather than Emerald Nightmare. M0b verified dragonspawn (Brute), dragonwhelp and lasher (Swarmer) to rebalance it (D88).*
- **Mechanic, Spreading Corruption:**
  - Corruption tiles **spread every round**, and next round's tiles are shown ahead.
  - **Enemies standing on corruption deal +2 damage.**
  - **Some enemies show "?" intent,** the act's twist.
- **Signature enemies:**
  - **Dreamrender** (satyr): shows a **"?" intent** that reveals itself at the start of its turn. You plan for the worst case.
  - **Bloom Larva:** when it dies, it **leaves corruption** on its tile and the tiles around it.
- **Elites:**
  - **Nightmare Steed:** a Brute-rank charger that **leaves a corruption trail** behind it.
  - **Dread Whisperer** (dreadlord): turns one of your belt consumables into "?" until the fight ends.
- **Boss: *Echo of Emeriss, Heart of the Bloom*** (Emeriss's own display, 15366, D89; fallback: an original *Bloom-Wyrm*).
  - **Phase 1:** breath cone, plus a tail sweep behind it.
  - **Phase 2:** **putrid mushrooms** sprout on marked tiles (a nod to Classic's Emeriss). They burst into corruption.
  - **Phase 3:** **the Nightmare floods.** Most of the arena corrupts, leaving only the telegraphed safe tiles.

## For the second probe round

*Done in M0b (2026-12-08): see D87–D92 and `Tools/probe_report.md`. Dun Morogh and Searing Gorge have no tileset folders, so Ironforge and the Badlands stood in. The list below is kept as the record.*

- **Biome ground tiles:**
  - Winterspring and Dun Morogh (Frozen Reverie);
  - Searing Gorge and Burning Steppes (Ashen Memory);
  - Swamp of Sorrows and Dustwallow (Drowned Memory);
  - Un'Goro (Primordial Dream);
  - the Plaguelands (Blighted Echo).
- **Creature displays for those biomes**, plus nightmare-themed creatures for the Bloom.
- **Boss portraits:** Moroes, Attumen, and the four Dragons of Nightmare (Emeriss, Lethon, Taerar, Ysondre), each with a fallback.
- **Cost of the tinting trick:** measure desaturate plus tint, and additive glow layers, for the Mana Rift.

## Still open

- Real numbers, from the base stats above, set in M3/M4 with the balance sim.
- Which biomes fill the v1 count of 4 plus the Stitched Fold (D69). All five probe biomes passed (D88), so it's a content choice.
