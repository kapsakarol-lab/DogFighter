This game will be developed using Godot 4.7. GDScript, 2D nodes only - Never Node3D
Dont suggest APIs from other 4.x versions without saying so. 
Altitude is a plain float per entity, not encoded in physics layers. 
Dont modify docs/game-design-master.md 

Design docs live in `docs/design/` (generated from Notion — canonical source, do not hand-edit):
- `mechanics-and-engine.md` — systems & engine; read before implementing a feature.
- `decision-log.md` — past coding problems and how they were solved; check before re-solving anything.
- `dialogue-and-quests.md` — world content & objectives (relevant later).
- `content.md` — fiction/lore (rarely needed for code).
Refreshed on demand via the `sync-design-doc` skill, not automatically. Read only the section relevant to the task. `docs/game-design-master.md` is the older monolithic doc these are superseding.

Current phase is described in §21 - we are building and testing the flying mechanics and the altitude mechanics first and foremost.
I need to ensure that navigating in the engine is pleasant and makes sense. 

Every tunable feel value must be @export. 
This includes climb rate, turn rate, throttle steps, camera height, band height. I need to be able to adjust these in the inspector. 
Numbers in the design docs are guesses, derived from reasoning and have not been playtested. 

I'm new to game development. Very mininimal understanding of code. 
Keep developments contained to steps simple enough that you can describe what you did afterwords. 
Be very blunt about what elements of the design are going to be hard to make work in practice. 


#Conventions# 
- GDScript, `snake_case` for files, variables, and functions; `PascalCase` for classes and node names. 
- Scenes in `scenes/`, scripts in `scripts/`, design docs in `docs/`
- Prefer composition and small scenes over deep inheritance. 
- Comment the _why_, not the _what_


#Session state (last updated 2026-12-22, engine rebuilt from scratch, now at version 4)#

This section exists so a fresh session (or a human) can pick up mid-project without re-deriving the architecture. Update it at the end of a session that changes the shape of things, not every session.

**Where things stand:** The mechanics in the design doc are built, except story, quests, factions, named pilots, saving between runs, the log and unlocks. Karol asked for those narrative parts to be left out. Nothing has been tuned by a human yet. `docs/how-to-play-and-build-maps.md` is the player and map guide. `docs/build-choices.md` lists what Claude decided, and the known risks.

**Architecture:**
- **Units are feet everywhere.** `pos` is x/y in feet and `altitude` is a float. Nothing else sets screen positions: `View` (autoload) projects every `WorldEntity` with real perspective (scale AND parallax) from a camera 600 ft above the player that lags behind height changes. That lag and the parallax are what make climbing visible.
- **Autoloads** (`scenes/autoload/`, scene-wrapped so values are editable in the Inspector): `Rules` (all world tunables), `View` (camera), `Sounds`. `Game` holds the state of the current run.
- **The lens** (`scripts/ui/lens.gd`, `lens.gdshader`): the world is wide, and a circle round the player is drawn again close up. Anything drawn on the overlay must use `View.seen()`, not `View.project()`, and mouse positions go through `View.from_lens()`.
- **Data:** `data/craft_stats.csv`, `enemies.csv`, `upgrades.csv`, read by column name through `scripts/core/table.gd`. A new craft or enemy is a new row.
- **Flight** (`scripts/craft/flight_model.gd`): height and speed are one currency. Player and AI both only set `turn_input`, `climb_input` and gear, so they obey the same physics.
- **Damage** (`damage_model.gd`): named sections from the CSV `sections` column. Each hurts what it does. Fires spread and are put out by diving. Losing a wing or tail kills enemies but only cripples the player (`has_player`), who must choose to bail out.
- **Shooting** (`scripts/weapons/combat.gd`): `Combat.solve` is the single answer to "can this gun hit that", used by guns, HUD markers and AI. Bullets are swept line checks, not Area2D, because fast bullets tunnelled.
- **AI:** `ai_pilot.gd` is a small state machine. `director.gd` spawns enemies and hands out attack turns. Bosses are `zeppelin_boss.gd` and `dragon.gd`.
- **Landing** (`scripts/world/landing_path.gd`): plans a turn, straight, turn route to either runway end that hits no rock, then `SkyWorld` flies the craft along it.
- **Replay** (`scripts/ui/replay.gd`): notes positions 30 times a second and acts them out with stand-ins while the game is paused. Anything new that flies must join the `replayed` group.
- **Sights** (`scripts/map/landmark_plan.gd`): castles, lakes and so on are stacks of blocks. `MapLandmark` places them, `Landmark` builds them on the island below. Big islands prepare their drawing over several frames.
- **Maps:** `@tool` pieces in `scenes/map_pieces/` placed under a `WorldMap` root. `SkyWorld` reads them at start and builds the real objects. Every scene in `scenes/levels/` is listed in the menu automatically, and F6 plays the open map.

**Checks** (`godot` = the Godot 4.7 program):
- `godot --headless --fixed-fps 60 res://tests/run_tests.tscn -- flight` (also `combat`, `replay`, `landing`, `world`, `bailout`, `sights`, `levels`)
- `tests/battle.tscn` lets a bot fly a level and reports the result. `tests/film.tscn` saves pictures from a scripted flight. Usage is at the top of each script.

**Open, needs Karol:**
- Unequipped free fall is too long with too little control. Karol pinned this to work out together, so do not retune it alone.
- Is Duel fun? Everything else depends on it.
- Gravity, `agility_speed`, camera height and boss difficulty need tuning by hand.
- Overrule anything in `docs/build-choices.md`.

**GDScript gotchas:** `:=` fails on `abs()`, `min()`, `max()`, `pow()` and `clamp()`, so write the type. `get_nodes_in_group()` returns plain `Node`, so cast it. `Sky` is a built-in class name, so ours is `SkyWorld`. Exports must include `data/*.csv` in the preset's include filter.
