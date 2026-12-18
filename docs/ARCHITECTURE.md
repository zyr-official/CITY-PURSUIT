# CITY-PURSUIT — Architecture Specification

**Status:** Approved target architecture specification; implementation is not implied.  
**Engine:** Godot 4.3  
**Language:** GDScript 2.0  
**Platform:** Android  
**Renderer target:** Godot Mobile renderer  
**Texture compression target:** ASTC  
**Frame-rate targets:** 60 FPS on capable devices; stable 30 FPS fallback on low-/mid-range devices  
**Vehicle controller:** `CharacterBody3D` with a custom arcade driver; do not use `VehicleBody3D`  
**World streaming:** 50 m × 50 m chunks; 3 × 3 active chunk window

This document is the binding architecture contract for CITY-PURSUIT. Any implementation that conflicts with the locked settings or rules below must be treated as a deliberate architecture change and approved before coding.

---

## 1. Product and gameplay direction

CITY-PURSUIT is a colorful, readable, low-poly arcade driving and police-chase game inspired by the pacing and presentation of *Reckless Getaway 2*. It is not a realistic driving simulator.

The game must prioritize:
- Immediate, responsive arcade handling and forgiving collisions.
- An elevated/isometric follow camera with smooth motion and clear visibility ahead.
- Distinct handcrafted districts supported by procedural street-level detail.
- Short, legible police escalation loops driven by Wanted Level 1–5.
- Fast destruction feedback for selected props and simple, readable vehicle damage.
- Consistent performance and touch controls on Android devices.

Visual complexity must never compromise driving readability, stable frame pacing, or input response.

## 2. Locked technical decisions

| Area | Locked decision |
|---|---|
| Engine and language | Godot 4.3, GDScript 2.0 |
| Target platform | Android |
| Renderer | Mobile renderer (not Compatibility as the target renderer) |
| Texture compression | ASTC for supported Android devices; provide a safe import/fallback strategy where ASTC is unavailable |
| Frame rate | 60 FPS target; stable 30 FPS fallback |
| Player vehicle | `CharacterBody3D` + custom arcade movement |
| Vehicle physics | Scripted acceleration, braking, steering, grip, drift and collision response; no `VehicleBody3D` |
| World streaming | 50 m × 50 m chunks |
| Active world window | 3 × 3 chunks centered on the player's current chunk |
| District content | Hand-authored district layout and landmarks, with bounded procedural decoration |
| Police | Simple arcade pursuit logic, Wanted Level 1–5, spawner, roadblock builder and spike strips |
| Destruction | Pooled prop break/throw effects; simple vehicle health, visual damage and smoke |
| Communication | Signals through the central EventBus contract |
| Game data | Godot `Resource` assets, saved as `.tres` where appropriate |
| Reuse | Object pooling is mandatory for traffic, road obstacles, effects and coins |

**Baseline configuration note:** the current repository's `project.godot` uses `gl_compatibility` for rendering. That does not match the locked Mobile-renderer target. The renderer migration and Android export/import validation must be handled in an implementation phase; this documentation-only phase does not edit project settings.

ASTC is a texture import/compression target, not a guarantee that every Android GPU supports every ASTC format. Import presets and runtime/device compatibility must be validated on the target device matrix.

## 3. Architectural principles

### 3.1 Component-based composition

Prefer small Nodes and Resources with one responsibility over deep inheritance trees. A vehicle is composed from driving, input, drift, impact, damage, stats and audio responsibilities. Police decision-making is separate from vehicle movement. UI is a presentation layer, not a gameplay authority.

Components expose a narrow public API and communicate through documented signals. Avoid global mutable state and hidden dependencies.

### 3.2 Strict separation of gameplay and presentation

Gameplay systems own authoritative state:
- Vehicle controller owns speed, steering, grip and vehicle movement.
- Damage component owns health and damage state.
- Wanted system owns wanted level and escalation.
- Mission manager owns mission state and objective progress.
- Score system owns score totals and combo state.
- Chunk manager owns chunk activation and deactivation.

UI reads state through explicit presentation models or subscribes to EventBus signals. Gameplay code must not find UI nodes by path, call HUD methods, or depend on menu scene structure.

### 3.3 Event-driven communication

Cross-system communication uses signals, with EventBus as the shared event contract for global gameplay events.

Rules:
1. A system emits an event when its owned state changes or an action is requested.
2. The system that owns the requested responsibility handles the event.
3. Subscribers connect and disconnect at well-defined lifecycle points.
4. Do not use EventBus as a replacement for every local signal. Node-to-child implementation details may use local signals when the relationship is private and stable.
5. Do not pass live Node references through global events. Use IDs, enums/strings, primitive values, and small value types such as `Vector3` or `Vector2i`.
6. Do not create circular event chains. Event ownership and direction are defined in EVENT_CONTRACT.md.
7. Event handlers must be short; expensive work is deferred or budgeted.
8. The EventBus is intended to be registered as an Autoload named `EventBus` during integration. It is not considered wired merely because the script exists.

### 3.4 Resource-driven data

Authored gameplay configuration belongs in Resources, generally stored as `.tres`:
- Vehicle specifications and handling profiles.
- Damage configuration and visual thresholds.
- District metadata and chunk references.
- Mission definitions and objective configuration.
- Police unit profiles and escalation tuning.
- Audio profiles and settings presets.

Resources hold configuration, not mutable per-instance runtime state. Runtime state belongs to the owning Node or a dedicated runtime object. Avoid hardcoding content-specific values into manager logic.

### 3.5 Lifecycle and ownership

Every spawned object must have:
- One clear owner/manager.
- A defined acquire/spawn path.
- A defined release/despawn path.
- A reset method or equivalent complete state reset when pooled.
- A maximum count and lifetime where applicable.

No manager may leave pooled objects active, connected to stale targets, or carrying state from a previous use.

## 4. Target directory structure

The following structure is the required destination layout. Preserve these names and responsibilities. During migration, existing files may remain at their current paths until references and scenes are updated atomically; do not break the playable baseline merely to move files.

```text
CITY-PURSUIT/
├── scenes/
│   ├── boot.tscn
│   ├── main.tscn
│   ├── city/
│   │   ├── city_world.tscn
│   │   ├── city_chunk.tscn
│   │   └── props/
│   ├── vehicles/
│   │   ├── player_vehicle.tscn
│   │   ├── police_vehicle.tscn
│   │   ├── traffic_vehicle.tscn
│   │   └── destructible_prop.tscn
│   ├── missions/
│   │   └── mission_stage.tscn
│   ├── ui/
│   │   ├── main_menu.tscn
│   │   ├── garage.tscn
│   │   ├── hud.tscn
│   │   └── pause_menu.tscn
│   └── fx/
│       ├── drift_smoke.tscn
│       ├── impact_sparks.tscn
│       └── coin_pickup.tscn
├── scripts/
│   ├── core/
│   │   ├── event_bus.gd
│   │   ├── game_manager.gd
│   │   ├── object_pool.gd
│   │   ├── camera_controller.gd
│   │   ├── save_manager.gd
│   │   ├── settings_manager.gd
│   │   └── performance_monitor.gd
│   ├── city/
│   │   ├── chunk_manager.gd
│   │   ├── city_chunk.gd
│   │   ├── prop_spawner.gd
│   │   ├── traffic_manager.gd
│   │   ├── lighting_manager.gd
│   │   └── district_data.gd
│   ├── vehicle/
│   │   ├── vehicle_arcade.gd
│   │   ├── vehicle_drift.gd
│   │   ├── vehicle_impact.gd
│   │   ├── vehicle_input.gd
│   │   ├── vehicle_input_player.gd
│   │   ├── vehicle_input_ai.gd
│   │   ├── vehicle_ai_driver.gd
│   │   ├── vehicle_stats.gd
│   │   ├── vehicle_audio.gd
│   │   └── damage/
│   │       ├── damage_component.gd
│   │       ├── damage_visuals.gd
│   │       └── damage_config.gd
│   ├── police/
│   │   ├── police_brain.gd
│   │   ├── police_spawner.gd
│   │   ├── wanted_level_system.gd
│   │   ├── police_ai.gd
│   │   ├── roadblock_builder.gd
│   │   └── spike_strip.gd
│   ├── missions/
│   │   ├── mission_manager.gd
│   │   ├── mission_definition.gd
│   │   ├── mission_objective.gd
│   │   └── score_system.gd
│   ├── gameplay/
│   │   ├── destructible_manager.gd
│   │   └── coin_manager.gd
│   ├── audio/
│   │   ├── audio_manager.gd
│   │   └── world_audio.gd
│   ├── fx/
│   │   ├── drift_smoke.gd
│   │   ├── impact_sparks.gd
│   │   └── explosion_fx.gd
│   └── ui/
│       ├── hud_controller.gd
│       ├── speedometer.gd
│       ├── minimap.gd
│       ├── wanted_level_ui.gd
│       └── menus/
│           ├── main_menu.gd
│           ├── garage.gd
│           └── pause_menu.gd
├── assets/
│   ├── models/
│   ├── audio/
│   ├── shaders/
│   │   ├── toon_shader.gdshader
│   │   └── damage_overlay.gdshader
│   └── data/
│       ├── vehicles/
│       ├── missions/
│       └── districts/
└── docs/
    ├── ARCHITECTURE.md
    ├── EVENT_CONTRACT.md
    └── CODING_STANDARDS.md
```

## 5. Subsystem responsibilities and dependencies

### 5.1 Core

**game_manager.gd** — Owns high-level game lifecycle, scene/session transitions, pause/resume and game-over coordination. It does not own detailed vehicle, police or mission rules.

**event_bus.gd** — Defines global signal names and payload types. It carries events; it must not become a storage location for gameplay state or a service locator.

**object_pool.gd** — Provides bounded acquire/release reuse for configured scenes. It validates reset, active count, capacity and cleanup. Pooling is mandatory for traffic, road obstacles, effects and coins.

**camera_controller.gd** — Follows the player with smoothed position/rotation, fixed or gently adaptive isometric angle, look-ahead and bounded camera lag. It must not control the vehicle or own gameplay state.

**save_manager.gd** — Serializes persistent player progress and settings through versioned save data. It does not serialize live Nodes or transient chase state.

**settings_manager.gd** — Owns user-selected graphics, audio, control and frame-rate settings. Systems consume settings through a stable API/events.

**performance_monitor.gd** — Samples frame time, memory where available, active object counts and quality tier. It may request quality changes but must not modify gameplay outcomes.

Dependencies: Core has no dependency on gameplay, UI or individual scenes.

### 5.2 City and streaming

**chunk_manager.gd** — Converts player world position to chunk coordinates, maintains the 3×3 active window, requests missing chunks, and deactivates chunks outside the window. It owns streaming decisions, not district art content.

**city_chunk.gd / city_chunk.tscn** — Represents one 50m × 50m world tile. It contains authored road/building layout references and bounded procedural decoration. It must support deterministic setup and complete teardown.

**district_data.gd** — Resource describing a handcrafted district: identity, visual palette, chunk layout, landmarks, road rules, prop sets and permitted procedural decoration.

**prop_spawner.gd** — Places decorative and gameplay props using district/chunk data and deterministic seeds. Repeated static decoration should use MultiMesh where practical.

**traffic_manager.gd** — Owns traffic population, routes, spawn/despawn and pool access. Traffic density is bounded and updated less frequently at distance.

**lighting_manager.gd** — Owns time-of-day and district lighting presets with mobile-safe shadow limits.

Chunk rules:
- Chunk dimensions are exactly 50m × 50m in world space.
- Keep the player's current chunk plus its eight neighbors active (3×3).
- Chunk coordinates are integer grid coordinates; use consistent floor-based conversion for negative world coordinates.
- A chunk has a stable coordinate identity and deterministic content seed.
- Do not duplicate entities on chunk boundaries. Define ownership by a consistent half-open coordinate convention.
- Spawn/despawn must not reset mission progress or persistent world state unexpectedly.
- Preserve world-wrap behavior only if it remains an intentional world design; chunk coordinate mapping must explicitly account for it rather than silently mixing wrapped and unwrapped coordinates.
- Loading and procedural placement must be spread across frames with a per-frame work budget.

Dependencies: City depends on Core, district Resources and shared world interfaces. City must not depend on HUD or menu nodes.

### 5.3 Vehicle

**vehicle_arcade.gd** — The authoritative arcade movement controller on CharacterBody3D. Owns acceleration, braking, steering response, grip, velocity, collision movement and speed calculation. It is not a realistic tire simulation.

**vehicle_drift.gd** — Computes drift state, lateral slip response, grip reduction/recovery and drift intensity. It reports state changes; it does not draw smoke directly.

**vehicle_impact.gd** — Converts collision contacts into normalized impact information (direction, relative speed/severity and contact context) for damage and feedback.

**vehicle_input.gd** — Defines the input interface. **vehicle_input_player.gd** maps touch/game controls to normalized steering/throttle/brake values. **vehicle_input_ai.gd** provides the same interface for AI. The driver consumes an input interface rather than checking UI controls.

**vehicle_ai_driver.gd** — Produces target steering/throttle/brake for non-player vehicles. It does not duplicate vehicle movement physics.

**vehicle_stats.gd** — Resource/configuration for acceleration, max speed, braking, steering, mass feel, grip, drift tuning and health baseline.

**vehicle_audio.gd** — Emits/consumes vehicle audio state such as RPM/load, skid and impact; it does not own the global audio bus.

**damage_component.gd** — Owns health and damage accumulation. Applies simple damage levels and exposes repair/reset. It is not a detailed soft-body simulation.

**damage_visuals.gd** — Maps damage state to visual changes such as dents/panel offsets, broken lights and smoke presentation. Visual state must not become the source of health truth.

**damage_config.gd** — Resource containing health thresholds, impact scaling and visual/audio thresholds.

Vehicle damage contract: health is authoritative; visual damage and smoke are derived from it. At zero health, emit destruction once. Damage feedback must be bounded and pooled. Do not create unbounded detached debris.

Dependencies: Vehicle depends on Core and its own Resources/components. It must not depend on UI, mission screens or menu scripts.

### 5.4 Police and pursuit

**wanted_level_system.gd** — Owns Wanted Level 1–5, escalation/de-escalation thresholds, cooldowns and heat. It is the only authority for wanted level.

**police_spawner.gd** — Spawns/reuses police units according to wanted level, active unit caps, valid spawn positions and pool availability.

**police_brain.gd** — Chooses a simple arcade pursuit intent (pursue, intercept, flank, block, recover/disengage). Keep logic readable and bounded; do not introduce a heavyweight tactical simulation.

**police_ai.gd** — Executes movement/navigation intent using the shared vehicle/driver interface. Decision-making and movement remain separate.

**roadblock_builder.gd** — Validates and places pooled roadblock obstacles ahead of the player. It owns placement and cleanup, not police wanted-level calculations.

**spike_strip.gd** — Defines trigger behavior and effects on vehicle tires/grip/speed. It must have a clear active lifetime and pooled cleanup.

Police limits: enforce an explicit active ground-unit cap and one-helicopter cap if a helicopter unit is enabled. No spawn inside the player, solid geometry or an invalid chunk. AI update/navigation refreshes must be staggered.

Dependencies: Police depends on Core, City/world queries and vehicle public interfaces. It must not depend on HUD internals.

### 5.5 Missions and score

**mission_definition.gd** — Resource describing mission identity, start conditions, objectives, completion/failure conditions and rewards.

**mission_objective.gd** — Runtime objective progress/condition evaluator. It does not directly update UI.

**mission_manager.gd** — Owns current mission lifecycle and objective sequencing.

**score_system.gd** — Owns score, cash, combo and reward calculations. UI receives updates through events.

Dependencies: Missions may observe public vehicle/world/police events and use Core. They must not reach into private fields of those systems.

### 5.6 Gameplay interactions

**destructible_manager.gd** — Coordinates eligible prop destruction, pool use and cleanup. Individual props own their local hit response and destruction trigger.

**coin_manager.gd** — Owns coin spawn/collection/reward coordination and obtains coin instances from a pool.

Props and coins must not create new scenes indefinitely during play.

### 5.7 Audio and effects

**audio_manager.gd** — Owns global buses, music, one-shot routing, volume and concurrency limits.

**world_audio.gd** — Handles spatial ambience and world-level audio sources.

**drift_smoke.gd, impact_sparks.gd, explosion_fx.gd** — Present short-lived effects. They are pooled, have bounded particle counts and never own gameplay outcomes.

Audio and FX subscribe to events or receive local component signals. Gameplay systems must not reference specific audio or effect scene paths.

### 5.8 UI

**hud_controller.gd** — Subscribes to score, speed, wanted, mission and notification events and updates HUD presentation.

**speedometer.gd** — Displays speed supplied by the vehicle event/state adapter.

**minimap.gd** — Displays player, objectives and relevant police/chunk information from presentation data. It does not own navigation.

**wanted_level_ui.gd** — Displays the current wanted level and escalation feedback.

Menu scripts own menu presentation and user intent only. They request actions through the game/application layer; they do not directly mutate vehicle, police or mission internals.

Dependencies: UI depends on Core event contracts and presentation interfaces. Gameplay must never depend on UI.

## 6. Object pooling policy

Pooling is mandatory for:
- Traffic vehicles.
- Roadblocks and other temporary road obstacles.
- Spike strips if they are spawned dynamically.
- Drift smoke, impact sparks, explosions and other transient effects.
- Coins and pickups.

Pool requirements:
1. Each pool has a configured scene, initial size, hard maximum and overflow policy.
2. Acquire returns a fully initialized instance or a clear failure.
3. Release disables collision/monitoring, processing, particles and audio; clears target references and timers; resets transforms and gameplay state.
4. A pooled object cannot release itself twice.
5. A pool cannot grow without a hard cap. If full, drop/defer cosmetic requests; gameplay-critical requests must follow a documented fallback.
6. Pool metrics are visible to the performance monitor.
7. Chunk unload must return chunk-owned pooled objects before the chunk is freed.

## 7. Camera specification

The camera is an elevated/isometric chase camera:
- Follow the player with smooth damping and a stable viewing angle.
- Keep enough look-ahead to show the road and upcoming obstacles.
- Avoid excessive camera roll; small, clamped response is permitted.
- Use bounded zoom/FOV changes only when they improve speed readability.
- Avoid per-frame allocations and expensive post-processing.
- Camera shake is short, subtle and driven by impact events.
- Camera must not be parented in a way that inherits unwanted vehicle roll/pitch.

## 8. Android performance strategy

The 60 FPS goal corresponds to a 16.67 ms frame budget; the 30 FPS fallback corresponds to 33.33 ms. The game must favor stable frame pacing over occasional high peaks.

Required practices:
- Mobile renderer and ASTC import pipeline validated on actual target devices.
- Bounded active chunks (3×3), bounded traffic, police and effects.
- Distance-based update rates for non-critical AI.
- Pool frequently created gameplay/cosmetic objects.
- Use MultiMesh for repeated static decoration where it reduces draw overhead.
- Keep dynamic lights and shadow casters limited; small props should not cast shadows.
- Avoid runtime material duplication and per-frame allocations.
- Use LOD/visibility ranges and simple collision shapes.
- Provide Low/Medium/High quality tiers and a safe 30 FPS mode.
- Do not run expensive physics or navigation work for distant inactive entities.
- Profile CPU, GPU, memory, thermal behavior and battery drain on real Android hardware.

No performance target is considered achieved from editor preview or CI export alone. Report measured device, scene, duration, frame-time percentiles, memory and thermal behavior.

## 9. Testing and acceptance gates

### Architecture gate
- All required directories and docs exist.
- Dependencies follow the direction defined above.
- Event names and payloads match EVENT_CONTRACT.md.
- No new gameplay-to-UI direct calls.

### Streaming gate
- 50m chunk mapping works for positive and negative coordinates.
- Exactly the intended 3×3 window is active around the player.
- Crossing chunk boundaries does not duplicate or lose owned entities.
- Repeated load/unload does not leak nodes or pooled instances.

### Vehicle gate
- Player and AI use the same CharacterBody3D arcade movement contract.
- Input source can be switched without changing movement code.
- Damage health, visual feedback and smoke remain synchronized.
- Vehicle destruction is emitted once.

### Police gate
- Wanted Level is clamped to 1–5 when active and has a defined no-pursuit state.
- Spawning validates positions and respects caps.
- Roadblocks/spikes clean up and return to pools.

### Mobile gate
- CI import/parse/export checks pass.
- A low-end Android device sustains the agreed 30 FPS target during a representative chase.
- A capable device sustains 60 FPS where hardware permits.
- No sustained thermal collapse, runaway memory growth or unbounded pool growth during a 15-minute test.

## 10. Scope boundary for the current documentation phase

This specification does not claim that the listed systems have been implemented. The current task is documentation only. No GDScript, scenes, project settings, renderer settings or gameplay systems are to be changed until the user explicitly approves Phase 0.
