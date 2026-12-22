# How to play, and how to build your own maps

## Start the game

1. Open the project in Godot 4.7 and press **F5** (the play triangle, top right).
2. Pick a craft on the left and a level on the right.

The first time you open the project Godot spends a moment importing files. A red
line about a missing font during that first import is harmless.

## Controls

| Key | What it does |
|---|---|
| A / D | Turn |
| S / W | Climb / dive (swap them in the Esc menu) |
| Q / E | Throttle down / up |
| Left click or Space | Fire |
| Right click or F | Your craft's trick. Light craft flip over and reverse direction. The dreadnought drops bombs |
| Hold S while flipping | Flip over the top instead: gains height, costs speed |
| C | Rocket, or the glider's tow balloon |
| Mouse wheel | See further or closer |
| L | Magnifier on or off |
| R | Land, dock or let go. When chevrons turn green and a dotted line appears, press it and the craft lands itself |
| Tab | Damage report |
| Hold X | Bail out. Nothing ever does this for you |
| Esc | Pause and settings, or skip a replay |

While falling: **1** parachute, **2** hang glider, **click** a craft to grapple it,
hold **F** for the magnet, **Space** to jump off again. You need to own the gear.

**Landing.** Every runway can be landed on from both ends. Close in, you must be
lined up. Further out there is a wide cone, and directly overhead you can circle down.

**When you are badly hit.** Losing a wing or the tail leaves you flying, only just. The
screen flashes and tells you to hold X. Stay in too long and you go down with the craft,
which ends the run.

**Replays.** Your last moments, and the end of an ace or a boss, play back in slow motion.
Pause with Esc to watch the last few seconds at any time.

**The one idea to learn:** height and speed are the same money. Dive to get speed,
climb to spend it. The small number beside an enemy is how many hundreds of feet
above (+) or below (-) you they are.

## Levels to try, in this order

1. **Climbing school.** No enemies. Judge whether climbing and diving *look* right.
2. **Duel.** One enemy. This is the test of whether the game is fun.
3. **High ground**, then **Low ground.** The same fight from above and from below.
4. **Rock chase.** Cat and mouse between islands.
5. **The big world.** Sightseeing. Trouble waits only near the fortress, the volcano,
   the needles and the high castle.
6. **War Zeppelin** and **Dragon** once the rest feels comfortable.

## Build your own map

The main map is `scenes/world_map.tscn`. The test levels are in `scenes/levels/`.

**Make a new level**
1. In the FileSystem panel (bottom left), right-click
   `scenes/levels/16_sandbox.tscn`, choose **Duplicate**, and name it, for example
   `17_my_level.tscn`. It appears in the game's menu by itself.
2. Double-click it, then click **2D** at the top of the editor.
3. Click **Level** in the Scene panel to set its title, description, starting money
   and whether it ends when every enemy is beaten.

**Place things**
1. Open the `scenes/map_pieces` folder in the FileSystem panel.
2. Drag a piece onto the map: `island`, `mountain`, `small_rock`, `waystation`,
   `vent_island`, `ruin`, `storm`, `merchant_airship`, `enemy_patrol`,
   `war_zeppelin`, `dragon` or `player_start`.
3. With it selected, change its **Altitude** in the Inspector on the right.
   Island shape, size and peak, and enemy type and number, are there too.
4. Rotate a waystation to aim its runway. Keep rocks out of the two pale wedges.
5. Press **Ctrl+S**, then **F6** to fly that map at once.

**Add sights**
Drag any `sight_...` piece onto an island: `castle`, `fortress`, `lake`, `forest`,
`village`, `mountain`, `volcano`, `lighthouse`, `windmill`, `temple`, `stone_circle` or
`statue`. It stands on whichever island is under it, so you do not set its height. If
islands overlap on the map, set its **Altitude** near the one you mean. **Size** 0 means
the usual size. Tick **River** on a lake and turn the piece to choose where the water runs
off the edge. `scenes/levels/00_big_world.tscn` is a worked example.

One editor unit is one foot. Colour shows height. To see only one layer of sky,
click **Level** and set **Show From** and **Show To**.
The red ring around a patrol is how close you must come before it appears.

## Change how it feels

| To change | Open | Then click |
|---|---|---|
| Weight, guns, crash damage, falling | `scenes/autoload/rules.tscn` | Rules |
| Camera height, zoom, how climbing looks | `scenes/autoload/view.tscn` | View |
| Any craft's speed, turning, health, guns | `data/craft_stats.csv` | |
| Enemy types and where they appear | `data/enemies.csv` | |
| Shop items and prices | `data/upgrades.csv` | |

The magnifier around your plane is in View, under **Lens**. **Lens Margin** is how
much bigger the circle is than your craft, and a lower **Lens View Width Ft**
magnifies more. **View Width Ft** is how much sky
you see. The wheel changes it only until you close the game, so once you find a
width you like, type it there.

Three dials to try first: **Gravity** in Rules (weight), **Camera Height** in View
(lower makes depth more dramatic), and the `agility_speed` column in
`craft_stats.csv` (lower makes fast flying cost more turning).
