This game will be developed using Godot 4.7. GDScript, 2D nodes only - Never Node3D
Dont suggest APIs from other 4.x versions without saying so. 
Altitude is a plain float per entity, not encoded in physics layers. 
Dont modify docs/game-design-master.md 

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

#Git workflow# 
This project is developed from cloud sessions. The cloud container is ephemeral and gets wiped after inactivity — the ONLY thing that survives between sessions is whatever has been committed and pushed to GitHub. Local disk state, uncommitted edits, and anything not pushed simply disappears.
- Commit and push after every meaningfully complete step, not just at the end of a session. Don't let more than one working feature/fix sit uncommitted.
- Never end a session (or go quiet for a while) with uncommitted or unpushed work sitting in the container.
- If asked to "check everything's saved," verify against the actual GitHub remote (git ls-remote / compare local HEAD to origin), not just local git status — local state alone doesn't prove anything survived.


#Session state (last updated after the session that built combat + depth ring)#

This section exists so a fresh session (or a human) can pick up mid-project without re-deriving the architecture. Update it at the end of a session that changes the shape of things, not every session.

**Where things stand:** Step 1/2 of §21's vertical slice — flight, altitude, bands, a nose gun, one simple enemy, and a depth-perception effect all exist and are wired together. No fuel, damage, quests, or real UI yet.

**Architecture, by piece:**
- **Craft stats are entirely data-driven.** `data/craft_stats.csv` is the actual spreadsheet (one row per craft, one column per tunable). `scripts/craft_stats.gd` (`CraftStats`, a `Resource`) defines the fields; `scripts/craft_stats_loader.gd` (`CraftStatsLoader`, static functions) reads the CSV by column *name* into a `CraftStats` instance. Four craft exist: `red_baron`, `sky_devil`, `dreadnought`, `tail_gunner` — only their speeds differ so far, nothing else is differentiated yet.
- **Movement is real momentum**, not instant per-gear speed. `player.gd` tracks `velocity: Vector2`; engine thrust, drag (plus extra drag while turning), and the climb/dive speed trade all push on it. Climbing has a speed floor (`climb_min_speed_fraction` of current gear target); diving has a speed ceiling (`dive_max_speed_multiplier` of the *top* gear) and an exponential ramp (`dive_gain_growth_rate`) that builds the longer you hold the dive.
- **Two autoload singletons**, both scene-wrapped (not bare scripts) specifically so their `@export` values stay Inspector-editable rather than only live-tunable during Play: `GameState` (`scripts/game_state.gd`) carries the chosen craft from the select menu into the flight scene; `Bands` (`scripts/world_bands.gd`, `scenes/world_bands.tscn`) is the single source of truth for `band_height` (currently 1000, widened 10x from the design doc's ~100ft) and `get_band(altitude)`.
- **Craft visuals are swappable per-craft**, not baked into `player.tscn`. `stats.visual_scene_path` names a scene instanced at runtime; all four craft currently point at the same `scenes/craft_visuals/standard_visual.tscn` (a cross/plane shape built from 4 `Polygon2D` pieces: nose, tail, and two wings flush against the nose). A craft with a different silhouette or section count later is a new scene file plus one CSV cell — no code change.
- **Combat, first pass:** left-click fires two bullets (`scripts/bullet.gd`/`scenes/bullet.tscn`, an `Area2D`) from the two front nose corners. A bullet stamps the firing craft's *current band* at the moment it's fired and keeps that band for its whole flight (no altitude tracking in flight — a stand-in until attitude-based aiming exists). `scripts/enemy.gd` is a slow `Area2D` circle that pursues the player directly across x, y, *and* altitude as one unified 3-axis vector (uses `Vector3` purely as math, not as 3D anything). An enemy disappears only when hit by a bullet whose stamped band matches the enemy's *current* band — 2D overlap alone doesn't mean a hit, since Godot's physics has no concept of band (CLAUDE.md's "not physics layers" rule), so the script checks the band numbers manually and lets mismatched hits pass through untouched.
- **Depth perception:** `scripts/depth_ring.gd` draws a ring of streaks around the player showing proximity to the next band threshold — closes in while climbing, radiates outward from the ship while diving, flashes on breach. Deliberately does **not** touch sprite scale, because §17 of the design doc already reserves apparent size for band-delta perspective between craft — stacking a second scale-based effect on top would make that channel ambiguous once it's built.

**Known rough edges / open TODOs:**
- Climb/dive/speed values need real tuning — current numbers are guesses. Worth looking at real aircraft flight-dynamics numbers or other 2D dogfighting games for reference curves rather than continuing to guess blind.
- The dive currently kicks in the instant the dive key is pressed. Intended: a brief "floating" moment first (nose pitching down) before gravity/engine acceleration actually starts — noted as a TODO comment in `player.gd`'s `_handle_altitude`, not implemented.
- Only one craft silhouette exists; Dreadnought/Tail Gunner are visually identical to Red Baron/Sky Devil for now.
- No per-section damage/hitboxes yet (design doc §5) — the visual-scene split was built partly to make that easy to add later without restructuring again.
- §17's band-delta sprite-scaling system (other craft rendering bigger/smaller by altitude difference) is not built yet.
- A recurring GDScript gotcha worth remembering: `:=` (type inference) fails on `abs()`, `min()`, `max()`, `pow()`, `clamp()` — use an explicit `: float` (or whatever type) instead of `:=` when the right-hand side calls one of those. 