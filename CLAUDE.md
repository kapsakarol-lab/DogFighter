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


#Session state (last updated after the session that made all flight mechanics per-craft data-driven and gave enemies real AI)#

This section exists so a fresh session (or a human) can pick up mid-project without re-deriving the architecture. Update it at the end of a session that changes the shape of things, not every session.

**Where things stand:** Step 1/2 of §21's vertical slice is essentially complete — flight, altitude, bands, a nose gun, three enemies with real steering AI and hit points, an island field, and a depth-perception effect all exist and are wired together. Enemies fly under the exact same physics code as the player. No fuel, damage-to-player, quests, or real UI yet.

**Architecture, by piece:**
- **Craft stats are entirely data-driven, and now cover the WHOLE craft, not just speed.** `data/craft_stats.csv` is the spreadsheet — one row per craft archetype, one column per tunable (22 columns: turn rate, throttle steps, engine accel, drag, turn drag, starting altitude, dive rate, climb angle, dive speed gain/growth/max multiplier, velocity realign rate, agility reference speed, visual scene, sprite scale/unscaled width, hitbox radius, hit points, avoidance radius/strength, steering gain). `scripts/craft_stats.gd` (`CraftStats`, a `Resource`) defines the fields; `scripts/craft_stats_loader.gd` (`CraftStatsLoader`) reads the CSV by column *name*. Five rows exist: `red_baron`, `sky_devil`, `dreadnought`, `tail_gunner` (player-side — differ only by speed so far) and `enemy_fighter` (red visual, otherwise numerically identical to red_baron — no combat balancing done yet). Adding a new archetype is one spreadsheet row, no code change.
- **Flight physics live in one shared place.** `scripts/flight_controller.gd` (`FlightController`, a plain `RefCounted`, not a scene/node) holds real momentum (`velocity: Vector2`), banking, drag, and the climb/dive trade. Both `player.gd` and `enemy.gd` construct one of these (`FlightController.new(self, stats)`) and feed it turn/climb input each physics frame — the player's input comes from the keyboard, the enemy's from its AI. This is why enemies fly identically to the player instead of a simplified pursuit hack.
- **Climb/dive is a real angle trade, not a flat debuff.** `climb_angle_deg` (currently 20°) is used with actual trig each frame: `climb_rate_fps = speed_in_ft/s * sin(angle)`, and horizontal speed is reduced using `(1 - cos(angle))` as a drag-style decay rate (not reapplying `cos(angle)` directly every frame, which would compound to ~97% loss/sec — this was checked before implementing).
- **Turning gets harder at high speed ("agility").** `_realign_velocity()` in the flight controller rotates the velocity vector toward the nose at a rate that's divided down once speed exceeds `agility_reference_speed` — this is what gives faster/heavier craft a wider effective turn radius, and is fully per-craft via the CSV.
- **Two autoload singletons**, both scene-wrapped (not bare scripts) so their `@export` values stay Inspector-editable rather than only live-tunable during Play: `GameState` (`scripts/game_state.gd`) carries the chosen craft from the select menu into the flight scene; `Bands` (`scripts/world_bands.gd`, `scenes/world_bands.tscn`) owns `band_height` (100ft, matches the design doc), `perspective_camera_height` (600ft), culling thresholds, and helpers (`get_band()`, `feet_to_pixels()`/`pixels_to_feet()`, `get_apparent_scale()`, `is_culled()`).
- **Band vs. band-delta are deliberately two different things.** `current_band` (an int, floored) is used for ALL collision/hit matching — two things only interact if their integer bands match exactly, since Godot's physics has no concept of altitude (CLAUDE.md's "not physics layers" rule). A separate continuous float, band-delta, is used only for §17's visual perspective scaling and culling (`cull_bands_above`=6, `cull_bands_below`=10) — never for hit detection.
- **Craft visuals are swappable per-craft.** `stats.visual_scene_path` names a scene instanced at runtime, scaled against a FIXED `reference_viewport_width` (1152) rather than the live window size (fullscreen previously made ships oversized — nothing else in the game scales with window size, so this stays pinned). Player craft use `standard_visual.tscn`; enemies use `enemy_visual.tscn` — same geometry, colored red, so enemies read visually as "the same kind of thing, but hostile."
- **Combat:** left-click fires two bullets from the nose's front corners; a bullet stamps its firing craft's current band at the moment of firing and keeps it for its whole flight. Enemies have `hit_points` (3, from the CSV) — shown as black text on the tail, with the current band shown as white text on the nose. ANY same-band contact costs 1 HP: a bullet, another enemy, or an island. Enemy-vs-enemy collisions are symmetric without double-counting — each side only ever calls `_take_hit()` on itself, never on the other.
- **Enemy AI:** proportional steering, not teleport-toward-target — `turn_input = clamp(heading_error * steering_gain, -1, 1)`. Each enemy is nudged away from other same-band enemies and islands within `avoidance_radius` (simple repulsion/"boids," not real `NavigationAgent2D` pathfinding — deliberately chosen as good enough unless it visibly fails). Enemies never avoid the player — ramming an enemy into terrain or another enemy is meant to stay a viable player escape tactic. Patrol/flee states are explicitly NOT built yet — pinned as a later "world-building" concern, not an engine one.
- **World:** `scripts/island_field.gd` spawns a 10×10 checkerboard-staggered grid of islands (100 total) across a 10-band altitude range at `_ready()`, rather than hand-placed nodes. Islands use the same band-matching and §17 scaling/culling rules as craft.
- **Depth perception:** `scripts/depth_ring.gd` draws a ring of streaks around the player showing proximity to the next band threshold. Deliberately does not touch sprite scale, since §17 already reserves apparent size for band-delta perspective — stacking a second scale effect would make that visual channel ambiguous.

**Known rough edges / genuinely open decisions (not forgotten — need a human call):**
- **Reminder queued by the user: revisit tuning `agility_reference_speed` for a "cat and mouse" dogfight feel, even if they don't bring it up first.** The user said movement doesn't feel like it has enough "gravity" and wants chases to feel like cat and mouse. Discussed (not yet applied): `flight_controller.gd`'s `_realign_velocity()` divides the momentum-realignment rate by a factor that grows with speed past `agility_reference_speed` — lowering that value makes high speed cost more maneuverability (forcing real overshoot-and-reposition chases) without dulling low-speed handling, which is what a flat cut to `velocity_realign_rate` would do instead (that one nerfs turning at every speed, including standing still, and is more of a blunt "make the plane heavier" dial). No CSV values have been changed yet — this is a live suggestion waiting on the user's go-ahead. Clear this bullet once it's acted on or explicitly dropped.
- **What happens when the PLAYER touches an island is still undecided.** Right now `player.gd`'s `_on_area_entered` just prints a debug line on same-band contact — no damage, bounce, or other consequence is wired up. (The enemy side of this WAS decided — enemies lose 1 HP on island contact, same as any other collision.)
- Patrol/flee AI states — pinned by explicit request, revisit when doing world/encounter design rather than engine work.
- Full obstacle-aware pathfinding (`NavigationAgent2D`) — skipped in favor of simpler steering/repulsion; only worth it if that steering visibly breaks down with more islands/enemies.
- Air density (ρ) thinning with altitude, and a V²-based (rather than linear) lift/drag curve — both flagged as later tuning experiments tied to design doc §12's service-ceiling plans, not implemented.
- Climb/dive/speed values still need real playtested tuning — current numbers are reasoned guesses, not measured.
- Only one craft silhouette exists (`standard_visual.tscn` / its red twin `enemy_visual.tscn`) — Sky Devil/Dreadnought/Tail Gunner are visually identical to Red Baron, and craft in the CSV besides `enemy_fighter` aren't yet combat-differentiated (only speed varies).
- No per-section damage/hitboxes yet (design doc §5) — the visual-scene split exists partly to make that easier to add later without restructuring again.
- Bullet speed is still a stopgap (`fastest craft's top speed + a margin`), not a real per-weapon value.
- A recurring GDScript gotcha worth remembering: `:=` (type inference) fails on `abs()`, `min()`, `max()`, `pow()`, `clamp()` — use an explicit `: float` (or whatever type) instead of `:=` when the right-hand side calls one of those. Also: `get_nodes_in_group()` returns generic `Node`, not the specific class — cast explicitly (e.g. `as Node2D`, `as Island`) before accessing class-specific properties.