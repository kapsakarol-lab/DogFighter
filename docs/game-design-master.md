# [WORKING TITLE] — Master Design Document

> **How to use this file.** Section 1 is a standing summary of the whole game — read it first, keep it current. Every system section carries a **Status** line: `LOCKED` (decided, don't relitigate), `DRAFTED` (a working answer exists, open to revision), or `OPEN` (not decided). Section 21 is the active development plan. Section 22 logs decisions *with reasoning* so old ground doesn't get re-covered. Section 23 holds open questions.
>
> **Revision 9.** Engine: Godot. **Prototype phase — see §21.**

---

## 1. Core Pitch and Design Pillars

**Status: DRAFTED**

A **top-down** 2D dogfighting roguelike where altitude is the third dimension. You start at a mountain-top base camp and climb toward a kingdom in the sky, fighting, trading, and taking quests on floating islands along the way. Setting is late 19th / early 20th century — canvas, props, balloons, zeppelins.

**Pillars:**

1. **Altitude is the whole game.** Movement, combat eligibility, hazards, economy, and progression all key off a single vertical axis.
2. **Climbing is expensive; falling is cheap.** Retreat downward is always available, but every foot lost must be repurchased at a steep premium.
3. **The craft is the character.** Pilots set the run's genre; the craft determines how it plays.
4. **No mode switches.** Travel, combat, and exploration all happen at the same speed in the same space. Fleeing or picking a fight is always an option, never a triggered phase.
5. **Readable, not simulated.** Physics should be internally consistent and plausible, but legibility beats realism where they conflict.
6. **Variance comes from the fleet, not the generator.** Craft asymmetries are extreme enough that the same world is a different route problem per pilot.

---

## 2. Altitude System

**Status: DRAFTED** — core numbers provisional pending playtest

- Altitude is continuous and ticks up linearly, foot by foot. No snapping between levels.
- HUD shows an analog scrolling altimeter (the film-dogfight ribbon), plus a raw number.
- **Bands are ~100 feet.** Within a band you are functionally level: craft can collide, crews can board, flat-firing weapons can engage.
- The band mechanic does **not** need to be physically rigorous. A machine gun's real range far exceeds 100 feet; the band abstracts a useful firing cone.

### Vertical scale

| Value | Number | Notes |
|---|---|---|
| Start altitude (base camp) | ~5,000 ft | Mountain aerodrome. Lowered from 8,000 once degradation was modelled honestly |
| Ceiling | **Varies by craft** | 20,000–60,000 ft service ceilings; absolute boundary at the Armstrong limit, ~63,000 ft |
| Destinations | 12,000–35,000 ft | Chosen so pure climbing lands near ~20 min for every pilot |
| Reference fighter climb rate | ~1,200 ft/min at base | Degrades toward zero at ceiling |
| Controlled dive | ~2,500 ft/min | Falling is 2–3× climb speed |
| Pure climbing time, reference fighter | ~17–22 min | |

### Habitation bands — where people actually are

**The binding constraint on population is physiology, not aviation.** Permanent human habitation on Earth tops out around 16,000–17,000 ft (La Rinconada, Peru, ~16,700 ft, is the highest permanent settlement). Above ~18,000 ft the body cannot fully acclimatise — you deteriorate regardless of how long you stay.

| Band | Character | Share of islands |
|---|---|---|
| **5,000–16,000 ft** | **The inhabited world.** Towns, farms, trade, most waystations | ~60% |
| **16,000–25,000 ft** | **The frontier.** Outposts, monasteries, mines. Hardy specialists and seasonal crews, no families | ~25% |
| **25,000–40,000 ft** | **Uninhabited.** Ruins, temples, wrecks. Nothing that needs to breathe | ~12% |
| **40,000–60,000 ft** | **The dead zone.** Whatever was left behind, or was never human | ~3% |

**Infrastructure thins with altitude, which gives a difficulty curve requiring no enemy scaling.** Above 25,000 ft there is nowhere to refuel or repair. The high map is hard because it is *logistically empty*, not because enemies got tougher. The upper reaches become a genuine expedition — carry what you need or don't come back — and the Dreadnought's fuel appetite becomes acute exactly where it hurts most.

**This also answers §20's open question about the summit.** 60,000 ft is uninhabitable, so whatever is up there is necessarily abandoned, or was never ours. The intended ambiguity is a physical fact rather than a narrative choice.

Monasteries land naturally in the frontier band — the Tibetan analogue — giving the religious orders (§16) a real geography.

### Climb rate, ceilings, and destinations

**Correction (revision 6): balloons do not climb faster than aircraft.** Piccard's 1931 ascent to 51,775 ft took roughly an hour — about 860 ft/min, comparable to a Sopwith Camel's initial climb. **The balloon's advantage is that it keeps climbing when aircraft have stalled out.** Everything climbs at broadly similar rates near the ground; what separates craft is **where the degradation curve bites**. This makes falloff the differentiating stat rather than a second stat competing with climb rate.

**Historical anchors:**

| Craft | Real service ceiling |
|---|---|
| Sopwith Camel | ~19,000 ft |
| SPAD XIII | ~21,800 ft |
| WWI "height-climber" Zeppelin | ~20,000+ ft — crews suffered severe cold and altitude sickness |
| Spitfire Mk I | ~34,000 ft |
| Spitfire Mk IX (two-stage supercharger) | ~43,000 ft |
| Ju 86P (pressurised recon) | ~42,000–49,000 ft |
| Piccard's balloon, 1931 | 51,775 ft |

**Degradation model:** `R_eff = R₀ × (1 − altitude / ceiling)`

Climb time from *a* to *b* = `(C / R₀) × ln((C − a) / (C − b))`

**Base camp: ~5,000 ft.** (Lowered from 8,000 — a WWI fighter with a ~20,000 ft ceiling has almost nowhere to go from 8,000 once degradation is modelled honestly.)

**Map hard cap: 60,000 ft**, just below the Armstrong limit (§12). Reachable, but only by full investment.

| Pilot | Base climb | Base ceiling | Max upgraded | Destination | Climb time |
|---|---|---|---|---|---|
| **Sky Ace** | 1,200 ft/min | 20,000 | ~45,000 | 15,000 (outpost) | ~18 min |
| **Sky Knight** | 1,200 ft/min | 20,000 | ~45,000 | 16,000 (dragon, frontier edge) | ~22 min |
| **Heavy** | 500 ft/min | 22,000 | ~40,000 | 12,000 (trade hub) | ~23 min |
| **The Adventurer** | 1,500 ft/min | 52,000 | 60,000 | 28,000 (Sky Temples) | ~23 min |
| **Sky Missionary** | 1,500 ft/min | 55,000 | 60,000 | 40,000 | ~35 min |

**Adventurer-family craft start highest** — balloons and gliders have the greatest initial altitude potential, and fighters must be upgraded into that territory.

A fighter reaching the 60,000 ft summit needs the full chain: three supercharger stages, a turbocharger, and a pressurised cockpit. That costs roughly a whole run's income — **possible, not plausible**, the same standard set for buying a replacement craft (§8).

**The Ace's short climb is deliberate** — the most room for quests, which suits the starter pilot. **The Missionary's run is climb-dominated**, which suits an endgame unlock.

**Two consequences of modelling degradation properly:**

1. **Superchargers improve climb *time*, not just ceiling.** Raising the Ace's ceiling from 20,000 to 26,000 cuts his climb to 15,000 ft from ~18 min to ~14, because less of the trip is spent in the degraded zone. Physically correct, and it makes them more attractive than a pure gate-opener.
2. **At ~+6,000 ft per stage** (Merlin two-stage superchargers gained roughly 9,000), the Ace needs **three stages** to reach the Sky Temples at 28,000 ft. Expensive, rare, achievable — exactly the soft ceiling intended.

**Quest destination ≠ reachable altitude.** Run length equalises through where each pilot's *objective* sits. Every altitude remains reachable by every pilot (see soft ceilings below); anything above your objective is opt-in overtime.

**The altitude ladder is therefore also the unlock ladder** (§20).

**Content density should invert with altitude:** dense and busy low down where every pilot passes, sparse and strange up high where only one or two ever go. Good budgeting for a fixed map, and the right feel for thin air.

### Ceilings are soft — everything is reachable, at a price

**Design requirement: no pilot is locked out of any altitude.** Locking the Dreadnought out of the high reaches would pigeonhole players into specific classes to see the map. The opportunity must always be on the table, however impractical.

**The enforcement stays physical; the limit becomes purchasable.** A craft's service ceiling is a hard wall — the engine starves and the climb simply stops, no rule needed. But the ceiling is a *stat*, raised by **superchargers** (and later turbochargers): the actual historical reason aircraft ceilings rose through the 1920s–30s. Expensive, rare, and in some runs unavailable.

**Superchargers raise ceiling, not peak climb rate.** They still *improve climb time* indirectly, by keeping you out of the degraded zone — which is physically correct. But peak rate at low altitude is unchanged, so the balloon's identity survives: it is the craft that keeps climbing where others stall, not the craft that climbs fastest. A three-stage supercharged Sky Ace can reach the Sky Temples. He pays for it.

**The Dreadnought needs no gate; the numbers already are one.** At 500 ft/min base with a 22,000 ft ceiling, reaching the Sky Temples at 28,000 requires at least one supercharger stage *and* a climb measured in hours under the degradation curve. The barrier is real, self-imposed, and requires no wall.

Its actual route up is the **lift network** — chaining rides on climbing cargo airships, plus geysers where the map offers them. Its path to the high reaches isn't flying, it's freight-hopping, which is exactly the logistics playstyle its weakness implies. **A Dreadnought at 60,000 ft should be one of the game's genuine achievements**, not a locked door.

### Two gating mechanisms — be deliberate about which

| Range | Binding constraint | Enforcement | Raised by |
|---|---|---|---|
| Up to ~50,000 ft | **The craft.** Service ceiling — engine runs out of air | Physical. The craft simply stops climbing | Superchargers / turbochargers |
| Above ~50,000 ft | **The pilot's body.** Pressure and oxygen | Pilot survival | Either a pressurised cabin (craft) or a suit and mask (pilot) — see §12 |
| Above ~63,000 ft | **The Armstrong limit** | Absolute | Pressurisation only |

Historically the constraint really does switch: Piccard needed a pressurised gondola, not a better balloon. So the lower sky is gated by craft and the upper sky by pilot, which is a clean mechanism shift rather than an arbitrary one.

**Keep the distinction visible.** A service ceiling is physical and needs no rule. A talisman that "overcomes thin air" is a magic exemption, which reintroduces *the limit is whatever we declare*. Both are usable, but mixing them carelessly means the elegant version quietly stops being the rule.

**Deliberate ambiguity:** does the Thunderbird talisman work, or does the Missionary simply fly higher because he is willing to die, and the survivors write the accounts? This never needs answering, and it feeds the Archaeologist/religious-order tension (§16) directly.

### Geysers and thermals

**Reinstated** (previously rejected). Geothermal vents on the floating islands provide free lift.

The original objection was that free lift disproportionately helps the balloon, which already climbs best. **A fixed world (§14) inverts this:** a geyser becomes route knowledge rather than a random gift, and the balloon is the one craft that cannot steer precisely enough to sit in a narrow updraft. The best climber is the worst exploiter. Make the lift column **narrow and positional** and it self-balances.

They also earn their keep thematically: geothermal venting on shattered floating rock is physical evidence of the rupture — something for the Archaeologists to study and the religious orders to interpret.

Keep them **scarce**.

**Also — the lift network.** Docking with a friendly craft to request passage (§6) generalises: climbing cargo airships can be ridden for lift. Slow heavies become dependent on a lift network they must find and pay for, turning their weakness into a *logistics* playstyle rather than waiting.

### Enemy indicators

**Status: OPEN**

Three things need signalling: hostility, vendor status, and band delta. **Do not stack three halos** — at 6–8 craft onscreen that's 24 icons and unreadable.

| Information | Carried by |
|---|---|
| Above/below, coarse | **Perspective.** Size scaling does this for free (§17) |
| Band delta, precise | Small chevron + numeral, shown **only** for craft in or near your engagement envelope |
| Hostility | Sprite outline or tint — always on |
| Vendor | Badge, non-hostiles only |

**Note:** the combat-critical read isn't "above or below," it's **"can I hit them right now"** — which shifts with dive angle under the attitude-aiming rule (§4). The indicator should answer that question, not the raw altitude one.

---

## 3. Flight Model and Controls

**Status: DRAFTED**

PC first, keyboard and mouse.

| Input | Action |
|---|---|
| **W / S** | Climb / dive |
| **A / D** | Bank left / right |
| **Q / E** | Throttle up / down |
| **Mouse** | Aim swivel weapons only |
| **Click** | Fire |

- **No reverse.** Forward-only movement; you bank to turn. Turning-circle duels are the intended texture of a dogfight.
- Fixed guns fire where the nose points. Mouse aims **only** weapons with swivel potential.
- **Throttle is discrete gears** — 3 or 5 by model, or simply Coast / Fast / Faster. Discrete beats analog for readability, and makes fuel burn a flat rate per gear rather than a curve.

**Asymmetric speed is deliberate.** Fast horizontally, slow vertically. Changing altitude is a planned commitment, not a twitch reaction.

- The reference fighter can afford roughly **five band changes in a 90-second dogfight**. Each is a real decision.
- Only a few craft can genuinely zip up or dive out of danger; that's their identity, not a stat bump.
- **Climb rate is the stat that most defines a craft's character.**

---

## 4. Weapons and Engagement Rules

**Status: DRAFTED**

| Weapon | Engagement envelope |
|---|---|
| Forward-firing prop / nose guns | Same band only |
| Gun turrets | Swivel up and down — spans roughly three bands |
| Bombs (bomb bay) | Target must be below you |
| Tesla coil / lightning | ~50 ft radius in all directions, no aiming |
| Non-human enemies (dragons, giant birds) | Same band only, no ranged attack |

**Attitude-based aiming (to implement):** your nose points where you're heading, so a flat-firing gun can shoot into the band below while diving. The engagement band shifts with vertical velocity. This makes climbing and diving *offensive* actions, and enables the classic dive-attack — hit them from the band above before you arrive.

---

## 5. Damage Model

**Status: DRAFTED**

- **Damage is a hidden stat.** No health bar. Per-section condition is inspectable from a menu.
- **Condition ladder:** mint → weathered → damaged → smoking → on fire → out of commission → powered down.
- **Split the ladder by visibility:**
  - *Mint through damaged* — invisible in flight, felt only through **handling**.
  - *Smoking and on fire* — visible on the sprite.
  - The menu is for **repair decisions at a waystation**, not mid-fight reads.
- Coarse damageable sections. A fighter splits into ~4: engine, left wing, right wing, tail. Larger craft get more. A balloon is roughly basket + envelope.
- **Governing rule:** each section's degradation must change *handling* in a way the player can feel. Engine hits cost climb; wing hits cost turning; tail hits cost control. If a hit doesn't change something the player would notice, that section shouldn't exist as its own damage zone.
- A damaged balloon tears, climbs progressively slower, then begins to fall.

---

## 6. Bailing Out and the Descent

**Status: DRAFTED**

When your craft is destroyed you bail out. This is a chance at a second life, not a second life.

### Fall physics

- **The player accelerates toward terminal velocity** rather than starting at it. Roughly 12 seconds and ~1,500 ft to reach terminal.
- **Below ~50 ft above an island you can survive an unequipped fall.**

| Value | Number |
|---|---|
| Terminal velocity | ~10,000 ft/min (~120 mph) |
| Fall distance before death | ~2 km (~6,600 ft) |
| Free-fall time | ~41 sec (with acceleration) |
| With hang glider (⅓ speed) | ~60 sec |
| With parachute (⅕ speed) | ~3 min 20 sec |

Acceleration doesn't disturb the budget: 12 sec over 1,500 ft leaves 5,100 ft at full speed, so 2 km still resolves at ~41 sec.

For scale: a fighter needs **6+ minutes** to reclimb what you fall in 41 seconds.

- The parachute buys time to think and plot an exit, but offers little steering and leaves you extremely vulnerable to being shot.
- 3:20 of drift is enough to reach a waystation, which makes **parachute + cash a coherent build** (§8).

### Island-hopping

You may land on a lower island with no craft for sale, provided you're slow enough on impact (glider or parachute). But you have no craft, so your only option is to jump again and restart the fall counter.

**Self-limiting by design** — every hop takes you further from the gates, so it costs the run anyway. No additional restriction needed.

### Hijacking

- The **grappling hook** lets you attach to an enemy craft and attempt to take it.
- Odds by tool: bare-handed ~1 in 3 · knife ~1 in 2 · gun guaranteed.
- Only **single- or two-crew craft** (pilot, or pilot + gunner) can be hijacked. Visually obvious. Zeppelins are threats, never prizes.
- A hijacked craft may be *worse* than what you lost. Success can still be close to starting over, except you keep altitude and quest progress.
- Requires stats for most enemy craft, acceptable since most enemies fly single/double props similar to the starting craft.

### The magnet

**Status: OPEN**

Pilot equipment. Shorter range than the grappling hook, but it **drags you vertically into another band** if a craft passes overhead — the only way to gain altitude while falling.

- **Suggested restriction: metal craft only.** Rules out balloons and canvas biplanes, creates a targeting decision rather than a universal tool, and is period-plausible.

### Friendly docking

Connecting to a friendly craft instead of hijacking it: **request safe passage** to the nearest waystation.

- Sky-capitalist airships eject you if you can't afford to buy a craft from them.
- Generalises into the **lift network** (§2).

### Equipment split

- **Pilot equipment persists** through losing a craft: sheepskin jacket, gas mask, parachute, hang glider, grappling hook, magnet, knife, gun, faction emblems.
- **Craft upgrades are lost** with the craft — including **insulated and pressurised cabins**, which protect you only while you are inside (§12). Losing a cabin craft at altitude means immediate exposure.
- **Crew are lost with the craft** (§11) — including the grease monkey.
- This is *not* a reason to prefer pilot gear. Pilot gear is insurance, and insurance only pays out when you fail — money spent on it means a weaker craft, which makes failure likelier. A risk posture, not a better buy.

---

## 7. Run Structure and the Map

**Status: DRAFTED**

- Roguelike, run-based. Death is a full reset.
- **Movement is free in both directions.** Backtracking and revisiting are core, and are what makes multi-stage quest chains possible.
- **Target run length: ~50 minutes** for a direct run. Quest-heavy runs run longer, which is a real choice rather than padding.
- Fuel is what makes vertical freedom cost something.

---

## 8. Fuel and Economy

**Status: DRAFTED** — no prices set

### Fuel burn

| State | Rate |
|---|---|
| Climbing | **1.5×** |
| Cruising | 1.0× |
| Descending | **0.5×** |

Modified by throttle gear, craft size, and armour.

**The asymmetry compounds, and it's stronger than the multipliers look.** Descending 2,000 ft takes 0.8 min at 0.5× (0.4 fuel-units). Reclimbing takes 2 min at 1.5× (3.0 fuel-units). **The reclimb costs 7.5× what the descent saved**, because the rate difference and the duration difference multiply. The descent discount is near-cosmetic; the climb penalty is the mechanic. If descent should ever feel genuinely *rewarding*, the discount must widen substantially to register.

Other rules:
- Fuel is a **leash, not a clock**. Players should die to combat far more often than to fuel. Its job is keeping you tethered to waystations.
- Larger craft have worse economy. Armour worsens it further — **armour and endurance pull against each other**, which is what makes builds feel different.
- Balloons and blimps are largely exempt.
- The glider runs on **gas canisters** instead (§10).

### Income channels

**Each pilot archetype has a primary income channel.** This reinforces "pilot sets the genre of the run" rather than fighting it.

| Channel | Mechanic | Primary for |
|---|---|---|
| **Bounties** | Killing sky bandits auto-pays a reward scaled to **notoriety**, which maps onto their skill and the difficulty of the fight | Ace, Knight |
| **Loot** | Inverted bounty system — raiding innocent parties yields cargo | Raider |
| **Freight** | Constant economy of moving goods between islands; limited **cargo slots** per craft rather than a fuel cost | Adventurer |

Bounty income scales with risk, which is the FTL loop and correct. But it would leave combat-avoidant pilots poor by construction — **freight is the structural fix, not a patch.**

Cargo slots can compete with armour or fuel capacity for the same hardpoints, giving another build trade.

### Pricing framework — express everything as a fraction of run income

**Define R = one run's total income for a competent player.** Price everything in R rather than absolute currency. Tuning income then never invalidates the price list, and the significance of any price is legible at a glance.

| Tier | Range | Character |
|---|---|---|
| Routine | 0.03–0.10 R | Bought most runs without thinking |
| Meaningful | 0.10–0.35 R | A real choice; forecloses something else |
| Run-defining | 0.40–1.00 R | Reshapes the entire run |

**Costs:**

| Item | Price |
|---|---|
| Fuel, full tank | 0.05 R |
| Repair, one section | 0.03–0.08 R |
| Smoke canister | 0.04 R |
| Gas canister (glider) | 0.05 R |
| Thermal gear | 0.06 R |
| Oxygen mask | 0.08 R |
| Parachute | 0.10 R |
| Grappling hook | 0.12 R |
| Cargo expansion | 0.15 R |
| Supercharger I | 0.15 R |
| Hang glider | 0.18 R |
| Pontoons | 0.20 R |
| Magnet | 0.20 R |
| Lookout / scouts | 0.20 R |
| Pressure suit | 0.25 R |
| Grease monkey | 0.25 R |
| Supercharger II | 0.30 R |
| Aviary | 0.40 R |
| Pressurised cockpit | 0.40 R |
| Supercharger III | 0.50 R |
| **New craft** | **0.80–1.00 R** |

**Income:**

| Source | Yield |
|---|---|
| Bounty, notoriety 1 | 0.01 R |
| Bounty, notoriety 2 | 0.02 R |
| Bounty, notoriety 3 | 0.04 R |
| Bounty, notoriety 4 | 0.08 R |
| Bounty, notoriety 5 | 0.15 R |
| Freight delivery | 0.06–0.15 R |
| Raid haul | 0.10–0.30 R, plus reputation cost |

**Sanity check:** six fights of ~5 bandits at notoriety 2 yields ~0.6 R; three or four freight deliveries adds ~0.4 R. Total ≈ 1.0 R, as defined.

**Consequences that fall out:** maxing superchargers costs 0.95 R — essentially a whole run's income, which is why a fighter at 60,000 ft is a deliberate project. And a new craft at 0.80–1.00 R competes directly with the full upgrade chain, so the two run-defining purchases are genuinely exclusive.

### Buying a craft

**Possible, but not plausible in most runs.** Price should sit near the total income of a full run, making it run-defining rather than routine.

**Starting money as a pilot balance lever:** underpowered pilots (gyrocopter, balloon) start with more, easing upgrades or a replacement craft after a bailout.

- **Caution:** money is fungible. Extra starting cash will mostly be spent immediately on upgrades, not held as crash insurance. If it must function as insurance specifically, it needs to be a **non-transferable voucher or escrow**, not cash.

---

## 9. Islands, Landing, and Destinations

**Status: DRAFTED**

**Landing must never be a fiddly minigame.** It's the reward, not the challenge.

- Every waystation has a landing strip with a translucent green/yellow **chevron approach corridor**, ~150 ft.
- You must be in the right altitude band *and* approaching from the right direction. Then one button press autopilots you in and cuts to a landing animation.
- Alignment check, not dexterity check. Under fire it becomes a real decision, because lining up means flying predictably.

| Type | Role |
|---|---|
| **Waystations** | Reliable infrastructure — fuel, repairs, stores, engineering shop. Owned by the sky capitalists. |
| **Water islands** | Require **pontoons**. Unique items, interactions, requests. Exploration gated by build choice. |
| **Merchant airships** | Mobile — you dock rather than land. Find one once and it may be gone next time. |
| **Quest sites** | e.g. the killer-bee mountain peak (§15). Rare and interesting goods live here, not at waystations. |

**Island distribution follows the habitation bands (§2).** Roughly 60% of islands sit in the inhabited world below 16,000 ft, 25% in the frontier band, 12% in the uninhabited zone, and 3% in the dead zone above 40,000. **Waystations are effectively absent above 25,000 ft** — possibly one, run by fanatics, which would be a memorable place precisely because it shouldn't exist.

**Design principle:** waystations are functional; everything *memorable* is somewhere else.

---

## 10. Craft Types

**Status: DRAFTED**

| Craft | Identity |
|---|---|
| **Single-prop fighter ("Red Baron")** | The reference craft. 30 ft, ~1,000 ft/min climb, nose guns. Baseline for all balance. |
| **Double-prop** | Faster, somewhat heavier. |
| **Dreadnought / sky fortress** | Enclosed cockpit — immune to cold and oxygen hazards. Very high fuel consumption, slow, poor awareness, **slow climb**. Tanky. Dependent on waystations and the lift network. |
| **Hot air balloon** | Climbs **faster than the reference fighter**, descends only slowly — **cannot flee downward**. Must rise above trouble. Can't steer under own power; reliant on wind. Light weapons, offset by a lightning/Tesla weapon that hits everything in the band with no aiming. Propellers are an available upgrade: grants steering, sacrifices the fuel-free advantage. |
| **Glider with tow balloons** | Always slowly descending. ~5 gas canisters, each inflating a tail balloon that tows it up — a hard ceiling of five climbs per run. Canisters replaceable at waystations (its economy in place of fuel). **Can never be upgraded to actually climb.** Nimble and heavily armed; a small motor can be added for speed. Extremely vulnerable while towing — the balloon pops easily, so deploying mid-fight is disastrous. **Every glider dogfight therefore happens while losing altitude.** |
| **Steampunk gyrocopter** | Sketch only. Alternative power source (hamster wheels as a joke item worth keeping). Underpowered — candidate for extra starting money. |
| **Rocket-assisted fighter** | Fastest craft. Preloaded firework-style canisters — expensive, limited-use bursts rather than continuous thrust. |

**Emerging pattern:** the strongest craft designs give a *limited-use burst resource* rather than a better stat. Glider canisters, rocket boosts. Worth reusing.

---

## 11. Crew and Companions

**Status: OPEN** — new category

Sits between pilot equipment and craft upgrades. Rides the craft, behaves like a person. **Lost with the craft on bailout**, which makes losing one a loss with a face on it rather than a lost armour plate.

| Crew | Effect |
|---|---|
| **Lookout / scouts** | Adds a minimap showing ~6,000 ft instead of the ~600 visible. Period-appropriate — no radar, just a man with binoculars. |
| **Aviary** (large craft only) | Messenger pigeons or bats, à la Westerfeld's *Leviathan*. Living radar — birds physically fly out and return, slower than a lookout but far longer-ranged. Can reveal islands off-map. The Noah's-ark beat: the bird returns with proof of land, returns with nothing, or doesn't return. |
| **Grease monkey** | A monkey that rides the craft and slowly repairs damaged sections in flight. Visual comedy: hitting things with wrenches, donning a tiny sheepskin jacket at altitude, a little oxygen mask. **Caps field repair at "damaged"** — it must not replace waystations. |
| **Escort** | The Adventurer's companion (§13). Fights on his behalf, lowering combat volume. |

Base visibility is the ~600 ft the screen shows. Everything beyond must be bought. This resolves the zeppelin: slow and blind, but it can afford the crew to see.

---

## 12. Hazards

**Status: DRAFTED**

Two layers, deliberately:

1. **Altitude bands set baseline conditions.** These simply *are* — you prepare or you don't go up.
2. **Weather zones drift across the map as local events.** Storms — lightning strikes, obscured visibility. A storm you can fly around is a decision.

### The altitude hazard ladder — two pathways at every tier

**No hazard has a single solution.** Each can be answered by the craft or by the pilot, which is what keeps every altitude open to every class (§2).

| Tier | Threat | Craft solution | Pilot solution |
|---|---|---|---|
| ~10,000 ft+ | **Cold** | Insulated cabin | Sheepskin jacket, thermal gear |
| ~15,000–40,000 ft | **Oxygen** | Sealed cabin | Oxygen mask |
| ~40,000–63,000 ft | **Pressure** | Pressurised cabin | Pressure suit — or a Thunderbird talisman, allegedly |
| Above ~63,000 ft | **The Armstrong limit** | Pressurisation only | None exists |

Above ~40,000 ft an oxygen mask alone stops being sufficient, because ambient pressure is too low for gas exchange even on pure oxygen — pressure breathing or a suit is required. At roughly **63,000 ft** water boils at body temperature. Nothing unpressurised survives there at all.

**This gives the map one genuinely absolute boundary, and it's a real physical constant rather than a designer's number.** The Missionary's 60,000 ft destination sits just beneath it, at the literal edge of human survivability — a far better justification for talismans and faith than a balance figure would have been.

### The cabin/gear asymmetry at bailout

**A cabin protects you only while you are in the craft.**

A Dreadnought pilot is comfortable at 45,000 ft right up until his craft is destroyed — at which point he is in shirtsleeves at 45,000 ft with a parachute and no oxygen. An open-cockpit pilot who bought a mask and a jacket has been cold and miserable the whole climb, and survives the bail.

**Cabins are cheaper and safer until the exact moment they aren't.** This slots directly into the insurance framing of §6: the optimal high-altitude cabin play is buying pilot gear you will never use in flight, purely as bailout insurance — a genuinely interesting purchase to be tempted to skip.

### Other

Storms obscuring the engagement indicators is worth exploring: hazard as **information denial** rather than damage.

Certain enemies concentrate at certain altitudes.

**PROMOTED — climb rate degrading with altitude is now load-bearing** (was parked in revision 1).

Thinning air is what makes the service ceiling physical rather than declared. A craft approaching its ceiling climbs slower and slower until it cannot go higher. **No artificial gate, no "you may not go here" message** — the engine just stops.

But the ceiling is **purchasable, not fixed** (§2). Superchargers push the wall higher, so no pilot is permanently locked out of any altitude — they simply pay for the privilege in money, time, and fuel.

Implementation needs a curve per craft: normal climb up to some fraction of ceiling, then asymptotic falloff. Supercharger stages shift the whole curve upward without changing peak climb rate.

---

## 13. Pilots

**Status: DRAFTED**

Pilot choice sets the **genre of the run**, not just the loadout. This is the main source of replay value, and it means quests need non-combat resolutions designed in from the start.

Each pilot has a personalised quest line. All climb; each has a different reason.

| Pilot | Concept | Destination | Income |
|---|---|---|---|
| **Sky Ace** | The Red Baron archetype. Single prop, nose guns, no gimmicks. Reference pilot for balance. Deliver a message to an outpost. | 15,000 ft | Bounties |
| **Sky Knight / Sky Baron** | Knight-coded, flying on a warrant. Hunting a **dragon** for its scale on behalf of his king. | 16,000 ft | Bounties |
| **Sky Pirate / Bandit** | Unlocks the **raid** option — takes from islands rather than trading. Flips the economy. Attracts sky-capitalist mercenaries. | OPEN | Loot |
| **The Adventurer** | *Around the World in Eighty Days* — a gentleman adventurer with a **balloon**; the Fogg archetype, escort as Passepartout. Holds safe passage from certain factions (e.g. a pirate guild pass) and an escort who fights for him. The run is about talking and exploring; combat volume is much lower. Belongs to the Explorers. Explores the **Sky Temples**. | 28,000 ft | Freight |
| **Sky Missionary** | Carries **talismans of the Thunderbird**, said to let a craft overcome the thinning air and climb beyond even balloon range. Belongs to the religious orders. Whether the talismans work is deliberately never resolved (§2). Endgame unlock — the run is climb-dominated. | 40,000 ft | OPEN |
| **Sky Acrobat** | **Hard mode.** Starts with most pilot equipment (parachute, hang glider, gun, grappling hook, magnet) and **no craft** — shot out of a cannon into hang-glider mode, and must hijack a craft to begin at all. Can then settle into a normal run or keep craft-hopping. Makes the bailout minigame the core loop; needs no new systems. | OPEN | Mixed |

**Design principle emerging: each major faction gets a playable pilot.** Adventurer→Explorers, Missionary→religious orders, Pirate→pirate guilds. **Gap:** the Knight serves a crown that isn't in the faction list (§16) — the state issuing warrants and wanting dragon scale is unnamed, and that omission is now conspicuous.

---

## 14. World Structure

**Status: LOCKED** — fixed world, randomized encounters

**The world is completely fixed.** All major landmarks, islands, quest sites, boss locations, waystations and geysers sit in the same place at the same altitude every run.

**What is randomized:**

| Fixed | Randomized |
|---|---|
| Island locations, identities, and types | Which event fires at a given island (drawn from that island's table) |
| Major landmarks and quest sites | Airborne enemy encounters — composition, timing, position |
| Boss locations | Which quests are active |
| Waystations, geysers | Weather zones |
| Altitude of everything | Merchant airship positions |

**Why this is safe from being "solved": the gates are capability, not knowledge.** Knowing the Sky Temples sit at 28,000 ft does nothing for a fighter without three supercharger stages. **Keep this true while authoring** — if a landmark's only barrier is knowing where it is, it becomes worthless on the second run.

The reasoning that led here: FTL randomizes layout because its story is ambient flavour text with no continuity requirements. This game has a mystery (the rupture), factions with a shared unresolved question, and pilot-specific endings. Random island placement doesn't damage that; random *story* placement does. And craft asymmetries already supply the route variance procgen normally provides — the balloon can't descend, the glider has five climbs, pontoons gate the water islands, the acrobat starts with no craft. **Variance comes from the fleet, not the generator.**

Practical argument: a generator is systems work — build it, tune it, then handle every degenerate case. A handcrafted world is content work: slower per unit, but it never breaks.

### Completion target

**Filling the log should take most players several runs with each craft** — roughly 24 completed runs across six craft, plus failures, so 35–40 total at 35–50 min each. **Approximately 20–22 hours to 100%.**

Sustaining discovery across that many runs requires roughly **135–160 log entries**:

| Category | Count |
|---|---|
| Islands | 40–50 |
| Quests (including 6 pilot lines) | 25–30 |
| Enemy types | ~30 |
| Island events and encounters | 30–40 |
| Bosses and major landmarks | 8–12 |

**Design against the checklist failure mode.** Fixed world plus completion log tends to decay into rote collection. Mitigation is **layered entries**: an island logs on arrival, but its *secret* logs only when a quest there resolves. Same island, two entries, and the second can't be farmed by flying past.

---

## 15. Quests and Story

**Status: DRAFTED**

FTL-inspired optional quests, but more involved than "have item X at node Y" checks. Because the map allows backtracking, quests can be genuinely **multi-stage** — pick something up low, deliver it high, come back down.

**Key structural tension:** the climb pulls you up, the quest chain pulls you down, and fuel makes you choose. Quests are the only reason to voluntarily give up altitude, which is otherwise pure loss — and at 7.5× reclimb cost, that's a real price.

Stories should surface differently by pilot archetype (§14).

### Worked example — the psychedelic honey

Killer bees on a mountain-peak island produce a psychedelic honey. The **War Boys** (§16) want it.

- **With a smoke canister:** harvest cleanly.
- **Without one:** the bees become a pursuing enemy type. You've traded the War Boys for the swarm, and must lose them or fight them off.
- **Deliver to the War Boys:** they stop attacking you.
- **Consume it yourself:** visual distortion, and possibly an encounter with a sky-god / thunderbird figure. Gambles a rare quest item for a vision.

Every branch has teeth. The smoke canister isn't a checkbox — it determines whether you leave with honey or with a swarm. This is the template.

---

## 16. Factions and Reputation

**Status: OPEN** — concepts sketched, no system designed

| Faction | Concept |
|---|---|
| **Sky capitalists** | Own the waystations, and therefore fuel, and therefore your climb. Benign to most players — you can't simply fight them, you can only owe them. Pay the bounties. Raid their sky caravans as a bandit and they send mercenaries. Eject you from their airships if you can't pay. |
| **War Boys** | A nod to the recent *Mad Max* films, with planes instead of cars. Berserker kamikaze types who attack everything. Their economy runs on the psychedelic honey. |
| **Explorers / Archaeologists** | Recover relics and investigate sites, trying to discover what caused **the rupture** — the event that shattered the earth upward. The Adventurer's faction. Their quests are inherently backtracking, since relics are scattered across altitudes rather than waiting at the top. |
| **Religious orders** | Religion as widespread texture, **not** one odd sect against a secular default. Everyone has an account of the rupture; they disagree violently. Genesis myth tied to the fracturing — direct tension with the Archaeologists: same question, incompatible methods. |
| **Pirate guilds** | Issue the safe-passage pass the Adventurer carries. |

**Reputation** gives backtracking teeth: burn an island and you can't return for repairs, making raiding a real gamble rather than free loot.

---

## 17. UI, Camera, and Readability

**Status: DRAFTED**

The design leans heavily on parsing altitude relationships mid-fight, so this is load-bearing.

### Horizontal scale, derived not arbitrary

| Value | Number |
|---|---|
| Standard craft length | 30 ft |
| Player sprite | ~5% of screen width (10% judged too big) |
| Resulting view | ~600 ft across, ~340 ft tall at 16:9 |
| Comfortable enemy count | 6–8 before it feels crowded |

Because these are derived, if the fighter feels too small in playtest the whole scale shifts together.

**World scale is fixed at ~600 ft of view for all craft.** Larger craft fill more screen rather than seeing further — otherwise a zeppelin would gain omniscience, which is backwards.

### Camera height

The camera sits **H feet above the player**. A craft Δ bands above renders at `H / (H − 100Δ)` times normal size.

At **H = 600 ft**:

| Band offset | Apparent size |
|---|---|
| +3 | 2.00× |
| +2 | 1.50× |
| +1 | 1.20× |
| **0** | **1.00×** |
| −2 | 0.75× |
| −5 | 0.55× |
| −10 | 0.38× |

Two consequences:

1. **Perspective is naturally asymmetric.** Craft above balloon in size fast and occlude; craft below shrink slowly and stay legible for many bands. This is the right bias — threats above are the dangerous ones, and they announce themselves by being huge.
2. **Hard ceiling on clutter.** At +6 bands a craft is at the camera plane. Practical limit is **2–3 bands of visible airspace above**. Islands and obstacles more than ~300 ft above the player should fade or cull rather than render.

Raising the camera to 1,000 ft reduces clutter but flattens the size cue to ~11% per band, probably too subtle to read mid-fight. **Anchor at 600 ft** and treat it as the same derived number as the view width.

### Other

- Analog scrolling altimeter ribbon + numeric readout.
- Enemy indicators per §2.
- Minimap only when crewed (§11) — awareness is a purchasable stat.

**The hardest problem in the design:** keeping dogfights fast and legible while adding a z-axis. Mitigation is the asymmetric speed of §3 — altitude as tactics, not reflexes.

---

## 18. Enemies and Encounter Design

**Status: OPEN**

- ~40% of enemies expected to be standard single/double-prop fighters.
- Encounter scaling: **~3** small skirmish · **~6** standard · **~12** boss wave (overwhelming by design).
- Killer bees as a pursuing swarm enemy (§15).
- Sky bandits carry **notoriety** ratings driving bounty payouts (§8).

**OPEN:** full roster, spawn logic, how difficulty scales with altitude.

---

## 19. Bosses

**Status: DRAFTED**

**Governing principle: each boss should force a different relationship with altitude.**

- **Zeppelins / flying fortresses** — mini-bosses. Force you to get *above* them for bombs.
- **The Dragon** — no ranged attack, engages only in your band, so phase one is a pure altitude duel. Phase two adds fire breath for range; later phases shift bands, climbing above you and diving. Uses the altitude system *as* the boss mechanic. Ties to the Sky Knight's quest line.

---

## 20. Meta-Progression

**Status: DRAFTED**

FTL model: you keep **nothing** between runs except a wider menu of starting points — and the log.

- Unlock new starting **craft**.
- Unlock new **pilots**, each with starting traits, equipment, starting money, and their own quest line.
- No raw power creep. Unlocks add variety, not strength.

### The log

**The one thing besides unlocks that persists.** A global codex of islands, quests, enemies, encounters, and landmarks — the completion target (§14).

**Categories:**

- Islands discovered
- Quests completed
- Upgrades employed / unlocked
- People met
- Relics collected

- **Aggregate, not per-craft.** One log; any pilot can fill any entry. Per-craft completion would mean re-logging the same islands six times, which is grind rather than difficulty.
- **Breadth is forced naturally instead** — pilot-specific quests only exist for their pilot, and high-altitude entries need either an adventurer-family craft or a heavily upgraded fighter.
- **Entries are layered** — arrival logs the island; resolving its quest logs the secret. The second can't be farmed by flying past.

**Endings are now genuinely separate places, not one place read differently** (revised — see §2). The Knight ends at the dragon around 16,000 ft; the Adventurer at the Sky Temples around 28,000; the Missionary at 35,000. Different pilots no longer converge on an identical ending screen, which is the right call for a fixed world.

**The altitude ladder is the unlock ladder.** Roughly: Sky Ace (lowest, shortest climb, most room for quests) → Heavy → Knight → Adventurer → Missionary (highest, climb-dominated).

**What's at the very top (60,000 ft):** the habitation bands (§2) answer this physically. Nothing can live at 60,000 ft, so whatever is there is necessarily abandoned, or was never human. The ambiguity is a fact about the world rather than a narrative choice — which is the version worth keeping.

---

## 21. Development Plan

**Status: ACTIVE** — this is the current work

**Everything above is theory until the core dogfighter is proven fun.** If band-switching mid-fight turns out to be bookkeeping rather than tactics, all of it is decoration on a game nobody wants to play — and the same content could be skinned onto entirely different mechanics.

**The only question the prototype answers: is switching altitude bands a satisfying decision?**

### Vertical slice — what's in

An infinite empty sky, the player craft, and up to six enemies.

- Forward-only flight, banking to turn
- Discrete throttle (Q/E)
- Asymmetric climb and dive
- Camera at 600 ft with per-band sprite scaling
- Same-band nose gun
- Attitude-based aiming (diving extends the envelope downward)
- Band indicators
- Enemy AI that changes bands with intent
- Hidden hit points, few hits to kill

### Explicitly OUT of the prototype

Islands · landing · fuel · economy · quests · factions · reputation · bailout · component damage · crew · hazards · upgrades · persistence · the log

### Build order — each step independently testable

| # | Step | What it proves |
|---|---|---|
| 1 | Flight alone. No altitude, no enemies | Is banking and throttling around an empty screen pleasant? Answerable in an afternoon; gates everything else |
| 2 | Altitude + camera scaling, still no combat | Can you read your own altitude without looking at the number? |
| 3 | One stationary dummy at a fixed band | Can you tell at a glance whether you could hit it? |
| 4 | Nose gun, same-band rule only | The core loop exists |
| 5 | Attitude aiming | Does diving-to-shoot feel like a manoeuvre or a trick? |
| 6 | **One enemy that changes bands deliberately** | **The real test.** Everything before this is setup |
| 7 | Scale to three, then six | Does legibility hold under load? (§17's hardest problem) |

**Step 6 is where you learn whether the game exists.** If band-switching duels are fun against one opponent, the design is sound and the rest is content. If not, that's a fortnight spent rather than a year.

### Technical notes

- **Keep altitude as a plain float per entity** and gate hits in code with a simple comparison. Do NOT encode bands into Godot's physics layers or collision masks — that means fighting the engine constantly.
- **Straight 2D with manual sprite scaling**, not 3D. Perspective is just a scale factor driven by band delta (§17), which gives exact control and is far simpler.

---

## 22. Decisions Log

*Why things are the way they are — so we don't re-litigate.*

| Decision | Reasoning |
|---|---|
| Ceiling cut from 60,000 → ~25,000 ft | 60,000 couldn't reconcile with a realistic ~1,000 ft/min climb inside a sane run length. |
| Bands widened from 20 ft → 100 ft | At 1,000 ft/min a craft crosses a 20 ft band in ~1 second, so bands stopped meaning anything tactically. 100 ft ≈ 6 seconds: fast but readable. Well within a machine gun's real reach, so no physics is bent. |
| **No separate travel/map phase** | Considered and rejected. FTL-style beacon-jumping would have reconciled the climb rate, but fleeing and entering fights must always be available, and nothing should trigger a mode switch. |
| Fall distance doubled to ~2 km | 1 km at terminal velocity is only ~20 seconds — too short for real decisions. |
| Fall acceleration added | Doesn't disturb the budget (~41 sec vs 40), and enables surviving sub-50 ft falls unequipped. |
| Sprite at 5% of screen, not 10% | 10% forces the view to ~300 ft, too cramped — enemies would pop in with no warning. |
| Fixed world scale rather than fixed sprite % | Fixed percentage lets big craft see further, which is backwards. A zeppelin should feel lumbering, not omniscient. |
| **Camera at 600 ft** | Gives a ~20%/band size cue — readable without being extreme. 1,000 ft flattens it to ~11%, too subtle mid-fight. Caps visible airspace above at 2–3 bands, which solves island clutter. |
| **Deleted "bands across screen width"** | Incoherent. Bands run along Z, into the screen; they don't map to screen width or height at all. Came from a bad sanity check. |
| Indicators divided by channel, not stacked | Three halos × 8 craft = 24 icons. Perspective carries coarse above/below for free; icons carry only what perspective can't. |
| Discrete throttle gears on Q/E | Readable, and makes fuel burn a flat rate per gear rather than a curve. |
| Damage tiers split by visibility | Mint→damaged felt through handling; smoking/fire shown on the sprite. Keeps the menu for repair planning, not mid-fight reads. |
| Island-hopping left unrestricted | Self-limiting — every hop takes you further from the gates, so it costs the run anyway. |
| Thermals rejected as a climb shortcut | Free lift disproportionately helps the balloon, which already climbs best. The lift network helps slow heavies instead, which is the craft that needs it. |
| Freight income for combat-avoidant pilots | Bounty income scales with risk, which is correct, but would leave the Adventurer poor by construction. Per-archetype income channels are structural, not a patch. |
| Balloonist and Adventurer merged | They were always one class. Phileas Fogg is a gentleman adventurer with a balloon; the escort is Passepartout. |
| Grease monkey capped at "damaged" | Field repair must not substitute for waystations. |
| Crew lost on bailout | Losing a companion is a loss with a face on it — more memorable than losing an armour plate. |
| Pilot gear ≠ strictly better than craft upgrades | Corrected from an earlier overstatement. It's insurance, and insurance only pays if you fail — buying it means a weaker craft, which makes failure likelier. |
| Hijacking limited to 1–2 crew craft | Legible rule, caps the Acrobat's ceiling, keeps zeppelins as pure threats. |
| Magnet restricted to metal craft | Creates a targeting decision rather than a universal tool; rules out balloons and canvas; period-plausible. |
| Sky Knight's quest: dragon over fugitive | A dragon gives the run a boss to build toward; the fugitive hunt was just a chase. |
| **Prototype before content** | Everything in this document is theory until band-switching is proven fun. If it's bookkeeping rather than tactics, the same content could be skinned onto different mechanics — so the vertical slice comes first, and it excludes almost every system described here. |
| **Prices expressed as fractions of run income** | Absolute numbers go stale the moment income is tuned. Fractions of R keep the price list valid and make each price's significance legible at a glance. |
| **World structure LOCKED: fixed world, randomized encounters** | Random layout doesn't hurt ambient storytelling but does hurt authored mysteries and pilot-specific endings. Craft asymmetries already supply route variance. Safe from being solved because the gates are capability, not knowledge. |
| **Completion log is aggregate, not per-craft** | Per-craft completion would force re-logging identical islands six times — grind rather than difficulty. Breadth is forced instead by pilot-locked quests and altitude gates. |
| **Log entries are layered** | Fixed world plus a completion list decays into a checklist. Splitting arrival from resolution means the second entry can't be farmed by flying past. |
| **The log persists between runs** | Breaks the otherwise strict "keep nothing" rule of §20, deliberately. Recorded so the contradiction isn't discovered later as a bug. |
| **Destinations differ by pilot; ceiling no longer fixed** | Solves climb-rate variance outright rather than constraining it. Run length equalises at ~20 min of climbing while craft identity is preserved at full strength. Also historically accurate: balloons genuinely outclimbed aircraft by 30,000+ ft in this era. |
| **Altitude degradation promoted from parked to load-bearing** | It makes the service ceiling physical rather than declared — the engine starves and the climb stops, so no rule is needed. |
| **Ceilings are soft: purchasable, not fixed** | Hard per-craft ceilings would pigeonhole players into specific classes to see the whole map. Making the ceiling a *stat* raised by superchargers keeps the physical enforcement while putting every altitude on the table. Historically correct too — forced induction is exactly why ceilings rose in the 1920s–30s. |
| **Superchargers raise ceiling, not climb rate** | Otherwise the balloon's identity erodes as every craft buys its way into being a good climber. Kept separate, a supercharged fighter reaches 60,000 ft but takes twice as long as the balloon to get there. |
| **No gate needed on the Dreadnought** | At 500 ft/min, 60,000 ft is ~104 minutes of pure climbing against a ~50 minute target run. The numbers already discourage it. Its real route up is the lift network and geysers, which is the logistics playstyle its weakness already implied. A Dreadnought at 60,000 ft should be an achievement, not an impossibility. |
| **Numbers rerolled to period-accurate figures** | Destinations now sit inside real WWI/early-WWII service ceilings (15,000–35,000 ft) rather than the earlier 22,000–60,000. Base camp lowered 8,000 → 5,000, since a fighter with a ~20,000 ft ceiling has nowhere to go from 8,000 once degradation is modelled honestly. |
| **Correction: balloons don't climb faster than aircraft** | Earlier revisions claimed they did. Piccard's 1931 ascent averaged ~860 ft/min, comparable to a Camel's initial climb. The balloon's real advantage is that it keeps climbing where aircraft stall. Better mechanic anyway — it makes the degradation curve the differentiating stat rather than a second stat competing with climb rate. |
| **Habitation bands derived from physiology** | Permanent settlement caps near 16,000–17,000 ft in reality, which divides the sky into inhabited / frontier / uninhabited / dead zone without inventing anything. Gives island distribution, faction geography, and a difficulty curve in one move. |
| **Difficulty curve is logistical, not combat** | Infrastructure thins with altitude; above 25,000 ft there is nowhere to refuel. The high map is hard because it's empty, which needs no enemy scaling and makes the upper reaches a real expedition. |
| **Map hard cap restored to 60,000 ft** | Revision 6 compressed the world too far in pursuit of realism. 60,000 sits just under the Armstrong limit, keeps the mythic summit, and stays physically defensible. Fighters reach it only via the full upgrade chain. |
| **Superchargers improve climb time as well as ceiling** | Falls out of the degradation model rather than being designed in: a higher ceiling means less of the trip is spent in the degraded zone. Physically correct, and makes them more attractive than a pure gate-opener. |
| **Two pathways at every hazard tier** | Cold, oxygen, and pressure can each be answered by the craft (cabins) or by the pilot (gear). Multiple routes to altitude, so no class is pigeonholed. |
| **Cabins don't survive bailout; gear does** | A cabin protects only while you're inside it, so a cabin pilot destroyed at 45,000 ft is instantly exposed. Creates a real insurance temptation — buying pilot gear you'll never use in flight. |
| **Armstrong limit (~63,000 ft) as the absolute ceiling** | A real physical constant (water boils at body temperature) rather than a designer's number. Gives the map one genuine hard boundary and puts the Missionary's 60,000 ft destination at the edge of survivability, which justifies talismans far better than a balance figure would. |
| **Two gating mechanisms, deliberately distinguished** | Below ~50,000 ft the constraint is the craft (service ceiling, physical). Above it, the constraint is the pilot's body (pressure and oxygen). Historically real, and it keeps the magic exemption from silently replacing the physical rule. |
| **Geysers/thermals reinstated** | The original objection (free lift helps the balloon most) is inverted by a fixed world: a geyser becomes route knowledge, and the balloon can't steer precisely enough to sit in a narrow updraft. Best climber, worst exploiter. Keep them narrow, positional, and scarce. |
| Shared destination abandoned | §20 previously promised "same place, different meaning." Differentiated destinations trade that for genuinely separate endings, which is better for a fixed world — pilots don't converge on one ending screen. A real trade, not a free win. |

---

## 23. Open Questions

- **Name the crown.** The Knight serves a state that isn't in the faction list (§16). Every other pilot maps to a faction; this gap is conspicuous.
| We can just establish that there is an Ancien Regime for now. There is a monarchy and a monarchist class. They are associated with the conventional Christian-style religious order. They are trying to maintain control over the Floating Territories, since the Territories split away from the Kingdom's lands, but the presence of other religious groups, bandits, capitalists, etc. is threatening to errode their control. | 
- **Total island count** — the 40–50 target from §14 needs translating into an actual authored map with band percentages applied.
- **Per-island event tables** — how many events each island can draw from, and whether tables overlap between islands.
- **Whether one waystation exists above 25,000 ft** — run by fanatics, memorable precisely because it shouldn't be there.
  | This question was Claude generated. ANSWER: Yes, there should be waystations above 25k feet. The complete absence thereof would make exploration at high altitudes nigh impossible.| 
- **Destinations for the Pirate, Acrobat, and Heavy pilot** — currently unassigned.
- **Missionary's income channel** — bounties and freight both sit oddly with a missionary. Tithes? Alms? Relic recovery?
- Service ceiling curve per craft — where degradation begins as a fraction of ceiling, and how sharp the falloff is.
- **Supercharger economics** — how many stages, cost per stage, how rare. Should be expensive enough that a high-altitude Dreadnought run is a deliberate project, not a default.
- **Life support pricing** — cabins vs gear should cost differently enough that the trade is real. Cabin is bundled into the craft; gear is per-item but survives bailout.
- Enemy indicator design — chevron numerals vs something more diegetic.
- Lift network specifics — cost, availability, whether it's schedulable or opportunistic.
- Geyser placement and how visible an updraft column should be.
- Economy: absolute currency values, once R is measured from actual playtest income. The fraction framework (§8) is set; the multiplier isn't.
- Whether starting money needs escrowing to function as crash insurance.
- Reputation system — per-faction or per-island? Display? Decay?
- Full island archetype list.
- Full enemy roster and spawn logic.
- Factions of the sky — the political order. Should firm up once pilots settle, since pilot motives dictate which powers need to exist.
- Whether climb rate should degrade with altitude (parked, §12).
- Game title.

---

## 24. Glossary

- **Band** — a ~100 ft slice of altitude. Craft within one band are functionally level: they can collide, board, and engage with flat-firing weapons.
- **Band delta** — how many bands separate you from another craft; the core combat read.
- **The rupture** — the unexplained event that shattered the earth and left the islands floating. Contested by the Archaeologists and the religious orders.
- **Armstrong limit** — ~63,000 ft, where water boils at body temperature. The map's one absolute ceiling; nothing unpressurised survives above it.
- **Service ceiling** — the altitude at which a craft can no longer climb, as thinning air starves the engine. A hard physical wall, but a movable one.
- **Supercharger** — craft upgrade that raises the service ceiling without changing climb rate. The mechanism by which any craft can eventually reach any altitude.
- **Sky Temples** — the Adventurer's destination, ~48,000 ft.
- **Talisman of the Thunderbird** — the Missionary's relic, said to let a craft climb past the thinning air. Efficacy deliberately unresolved.
- **Waystation** — an island with a landing strip, fuel, repairs, and shops.
- **Chevron corridor** — the translucent approach lane above a landing strip, ~150 ft.
- **Tow balloon** — the glider's single-use inflatable, driven by a gas canister, that hauls it up one increment.
- **Lift network** — climbing cargo airships that can be ridden for altitude; the slow-craft mitigation.
- **Notoriety** — a sky bandit's rating, driving both fight difficulty and bounty payout.
- **Pilot equipment** — gear carried on the person; survives losing your craft.
- **Craft upgrades** — gear fitted to the craft; lost with it.
- **Crew** — companions riding the craft; lost with it.
