# CITY-PURSUIT — Architecture Specification

**Status:** Locked target architecture  
**Engine:** Godot 4.3  
**Language:** GDScript 2.0  
**Platform:** Android  
**Renderer:** Godot Mobile renderer  
**Texture compression:** ASTC import target, with device compatibility validation  
**Frame-rate target:** stable 60 FPS on capable devices; stable 30 FPS fallback on low-/mid-range devices  
**Vehicle controller:** `CharacterBody3D` with custom Arcade Driver; never use `VehicleBody3D`  
**Chunk dimensions:** 50m × 50m  
**Streaming window:** 3 × 3 chunks centered on the player (nine active chunks)

This document is the binding design contract. It describes the intended architecture, not a claim that every listed system is already implemented. The locked values are normative for future implementation; the runtime project must be migrated and validated where its current settings differ. This documentation-only change does not modify GDScript, scenes or project settings.

## 1. Game direction

CITY-PURSUIT is a colorful, readable low-poly arcade driving and police-chase game inspired by the pace and presentation of *Reckless Getaway 2*. It prioritizes responsive controls, readable roads, dramatic pursuit escalation and short destruction feedback over simulation realism.

Core experience:
- Elevated/isometric chase camera with smooth follow and road look-ahead.
- Responsive arcade driving and forgiving collision response.
- Handcrafted city districts, supported by deterministic procedural details.
- Simple police pursuit with Wanted Level 1–5.
- Fast destructible props and simple vehicle health/visual damage/smoke.
- Touch-first Android controls and bounded CPU/GPU/memory use.

## 2. Locked technical decisions

| System | Required decision |
|---|---|
| Engine | Godot 4.3 |
| Scripting | GDScript 2.0, typed public APIs |
| Renderer | Mobile renderer |
| Texture pipeline | ASTC target; validate GPU support and fallback import variants |
| Android frame pacing | 60 FPS target; stable 30 FPS fallback |
| Player/police/traffic driving | CharacterBody3D with custom arcade movement |
| Vehicle physics | Scripted acceleration, braking, steering, grip, drift and collision response |
| City | 50m × 50m chunk-based world from the beginning |
| Active chunks | 3 × 3 around the player |
| District design | Hand-authored districts/landmarks + bounded procedural decoration |
| Police | Arcade pursuit, Wanted 1–5, spawner, roadblock builder and spike strips |
| Destruction | Pooled prop break/throw effects; vehicle Health + Visual Damage + Smoke |
| Data | Resources, authored as .tres where appropriate |
| Cross-system communication | Signals and EventBus contract |
| Reuse | Object pooling mandatory for traffic, road obstacles, effects and coins |

### Renderer baseline discrepancy

The current repository baseline was previously observed with `gl_compatibility` in `project.godot`. The locked target is the **Mobile renderer**, so the project setting must be migrated and validated in a separate approved implementation phase. This documentation commit does not alter it. ASTC is not guaranteed on every Android GPU; build/import fallback policy must be validated against the supported device matrix.

## 3. Architectural principles

### 3.1 Component-based composition

Use focused Nodes and Resources instead of large monolithic scripts or deep inheritance. A vehicle is composed from movement, input, drift, impact, damage, stats and audio components. Police decision-making is separate from movement execution. UI is presentation only.

Every component must define:
- One responsibility and owner.
- A small public API.
- Inputs, outputs and emitted signals.
- Lifecycle and cleanup behavior.
- Testable acceptance criteria.

### 3.2 Separation of gameplay and UI

Gameplay owns authoritative state:
- Vehicle controller owns movement and speed.
- Damage component owns health/damage.
- Wanted system owns wanted level and heat.
- Chunk manager owns chunk lifecycle.
- Mission manager owns mission/objective lifecycle.
- Score system owns score/combo totals.
- Economy/progression owner owns cash and unlocks.

UI subscribes to events and displays state. Gameplay must not call HUD methods, search for UI nodes, or depend on menu scene paths. UI actions request changes through an application/gameplay owner; UI does not directly mutate private gameplay state.

### 3.3 Event-driven communication

Cross-system communication uses EventBus for global contracts and local signals for private component relationships.

Rules:
1. Existing EventBus signals are preserved exactly.
2. The owning system emits after validating/committing its state.
3. Requests and confirmations are distinct; for example, `police_spawn_requested` is not proof of a successful spawn.
4. No live Node references are passed through EventBus.
5. Signal names, parameter order, units and coordinate spaces are documented in EVENT_CONTRACT.md.
6. Subscribers connect/disconnect with lifecycle and tolerate inactive presentation scenes.
7. Avoid circular event chains and expensive synchronous handlers.
8. Do not add a global signal if a local signal or direct owned-component API is sufficient.
9. Register EventBus as an Autoload named `EventBus` during the approved integration phase; do not assume it is registered until verified.

### 3.4 Resource-driven data

Use Resources (typically .tres files) for authored configuration:
- Vehicle stats/handling profiles.
- Damage thresholds and visual configurations.
- District/chunk layouts and prop palettes.
- Mission definitions/objectives/rewards.
- Police unit profiles and wanted-level tuning.
- Audio profiles and settings presets.

Resources hold configuration, not mutable per-instance runtime state. Runtime state remains in the owning Node/component.

### 3.5 Ownership and lifecycle

Every spawned object has one owner, one spawn/acquire path, one release/despawn path, a reset contract and a hard maximum where relevant. Chunk unload must clean up chunk-owned objects and return pooled instances before freeing the chunk.

## 4. Required directory structure

Preserve the following target paths and filenames. Migration of existing files must be staged so that scene references and resource paths remain valid; do not move files in a way that breaks the playable project.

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

Dependency direction is one-way: Core → no gameplay dependencies; City/Vehicle/Police/Missions/Gameplay depend on Core contracts; Audio/FX/UI observe events and presentation interfaces; Main is the composition root. No gameplay subsystem depends on UI.

### 5.1 Core

- **event_bus.gd:** global signal declarations and helper methods only; no authoritative game state and no service-locator behavior.
- **game_manager.gd:** session lifecycle, scene transitions, pause/resume and game-over coordination; does not implement vehicle/police rules.
- **object_pool.gd:** bounded acquire/release, reset, capacity and diagnostics.
- **camera_controller.gd:** smoothed elevated/isometric follow, look-ahead, bounded zoom and impact response; never drives the vehicle.
- **save_manager.gd:** versioned persistence of progress/settings; never serializes live Nodes or transient chase state.
- **settings_manager.gd:** user graphics/audio/control/frame-rate settings.
- **performance_monitor.gd:** frame time, memory where available, active counts and quality tier; may request quality changes but cannot change gameplay outcomes.

Core must not depend on City, Vehicle, Police, Missions, Audio, FX or UI.

### 5.2 City and streaming

- **chunk_manager.gd:** maps world position to integer chunk coordinates and maintains the 3×3 active window.
- **city_chunk.gd / city_chunk.tscn:** one 50m × 50m tile, combining authored layout references with deterministic procedural detail.
- **district_data.gd:** Resource for handcrafted district identity, palette, chunk layout, landmarks, road rules and prop sets.
- **prop_spawner.gd:** deterministic, bounded prop placement from district/chunk data.
- **traffic_manager.gd:** traffic routes, density, spawn/despawn and pool ownership.
- **lighting_manager.gd:** time-of-day and district lighting presets with mobile-safe light/shadow limits.

Chunk rules:
1. A chunk is exactly 50m × 50m in world space.
2. Convert world X/Z to chunk coordinates with floor-based division: `chunk_x = floor(world_x / 50.0)`, `chunk_y = floor(world_z / 50.0)`. Do not truncate toward zero; negative coordinates must map correctly.
3. The active set is the player's current chunk and its eight neighbors: exactly a 3×3 logical window.
4. Each chunk has a stable coordinate identity and deterministic generation seed.
5. Define half-open chunk boundaries so an object belongs to exactly one chunk.
6. Stream creation and procedural work across frames with a fixed work budget.
7. On deactivation, stop chunk-owned logic and return pooled entities before freeing nodes.
8. Mission/persistent state must survive unload/reload where required.
9. If world wrapping remains part of gameplay, define a consistent mapping between wrapped positions and chunk coordinates; do not mix coordinate spaces implicitly.

City depends on Core, district Resources and shared world queries. It must not depend on HUD or menus.

### 5.3 Vehicle and damage

- **vehicle_arcade.gd:** authoritative CharacterBody3D arcade driver; acceleration, braking, steering, grip, drift integration, velocity and collision movement. No VehicleBody3D.
- **vehicle_drift.gd:** drift state, lateral slip/grip response and intensity; emits state, does not instantiate smoke.
- **vehicle_impact.gd:** converts collision contacts into impact direction/severity for damage and feedback.
- **vehicle_input.gd:** common input contract.
- **vehicle_input_player.gd:** touch/gamepad input adapter.
- **vehicle_input_ai.gd:** AI input adapter implementing the same contract.
- **vehicle_ai_driver.gd:** computes AI steering/throttle/brake intent; does not duplicate movement physics.
- **vehicle_stats.gd:** Resource for handling and vehicle tuning.
- **vehicle_audio.gd:** vehicle-local RPM/load/skid/impact audio state; global audio routing belongs to AudioManager.
- **damage_component.gd:** authoritative health and damage levels; repair/reset and one-shot destruction.
- **damage_visuals.gd:** visual damage and smoke derived from health/damage state.
- **damage_config.gd:** Resource for health, impact scaling and visual thresholds.

Damage scope is intentionally arcade/simple: health + visual state + smoke. Do not introduce expensive soft-body deformation. Damage can affect handling through explicit configured penalties, but health remains authoritative. AI and player vehicles should share the same damage interface where practical.

Vehicle depends on Core and its own Resources/components, never on UI or mission presentation.

### 5.4 Police and pursuit

- **wanted_level_system.gd:** sole authority for Wanted Level 1–5, heat, escalation/de-escalation and cooldown.
- **police_spawner.gd:** validates positions, caps and pool capacity before spawning.
- **police_brain.gd:** simple arcade decision logic (pursue, flank, intercept, block, recover/disengage); avoid unnecessary complex tactical simulation.
- **police_ai.gd:** executes movement intent through the shared vehicle/driver interface.
- **roadblock_builder.gd:** safe placement and cleanup of pooled roadblocks.
- **spike_strip.gd:** trigger behavior, vehicle response request and lifetime/cleanup.

Police depends on Core, City/world queries and vehicle public interfaces. It must not depend on HUD internals. Spawn points must not overlap the player or blocked geometry. Stagger AI updates and navigation work.

### 5.5 Missions and score

- **mission_definition.gd:** Resource describing mission identity, objectives, conditions and rewards.
- **mission_objective.gd:** objective runtime/progress evaluator.
- **mission_manager.gd:** mission lifecycle and objective sequence.
- **score_system.gd:** authoritative score, combo and reward calculations.

Mission systems observe public gameplay events and use stable interfaces. They must not mutate private vehicle/police fields.

### 5.6 Gameplay interactions

- **destructible_manager.gd:** coordinates destructible prop lifecycle, effects and pool use.
- **coin_manager.gd:** coin spawn/collection/reward coordination and coin pool ownership.

Destructible props own local hit acceptance. Managers own population, rewards and cleanup. Duplicate pickup rewards must be impossible.

### 5.7 Audio and FX

- **audio_manager.gd:** global buses, music, one-shots, priorities, voice limits and volume settings.
- **world_audio.gd:** spatial ambience and world sound sources.
- **drift_smoke.gd, impact_sparks.gd, explosion_fx.gd:** pooled, bounded, short-lived presentation only.

Gameplay requests audio/FX through EventBus IDs or private local signals; it must not reference specific audio/effect scene paths.

### 5.8 UI

- **hud_controller.gd:** subscribes to score, speed, wanted, mission and notification events.
- **speedometer.gd:** displays speed from vehicle presentation data.
- **minimap.gd:** displays player/objective/police/chunk information; it does not own world navigation.
- **wanted_level_ui.gd:** displays current wanted level and feedback.
- **menus:** present menu state and send user intent to application/gameplay owners.

UI depends on Core contracts and presentation interfaces. Gameplay never depends on UI.

## 6. Object pooling — mandatory

Pooling is required for:
- Traffic vehicles.
- Roadblocks and temporary road obstacles.
- Spike strips when dynamically spawned.
- FX (drift smoke, sparks, explosions and other transient effects).
- Coins and pickups.

Each pool must have a scene/type key, initial capacity, hard maximum and overflow policy. Acquire must initialize all state. Release must disable processing, collision, particles and audio; clear references/timers; reset transforms and gameplay state. Double-release must be harmless or rejected. Cosmetic requests may be dropped when full; gameplay-critical requests need a defined fallback. Pool metrics should be observable by PerformanceMonitor.

Chunk unload must return chunk-owned pooled objects before the chunk is freed.

## 7. Camera behavior

Camera is elevated/isometric and follows the player with smooth damping. It maintains a stable angle, shows enough road ahead, uses bounded look-ahead/zoom, avoids inheriting unwanted vehicle roll, and uses short subtle shake on impacts. It must not control movement or perform expensive post-processing.

## 8. Android performance policy

- 60 FPS budget: 16.67 ms/frame; 30 FPS fallback budget: 33.33 ms/frame.
- Enforce the nine-chunk active window and explicit caps for traffic, police and effects.
- Use distance-based AI update cadence and stagger navigation refreshes.
- Use MultiMesh for repeated static decoration where it reduces draw overhead.
- Limit dynamic lights and shadow casters; small props should not cast shadows.
- Avoid runtime material duplication, per-frame allocations and unbounded node creation.
- Use LOD/visibility ranges, simple collision and bounded particle counts.
- Provide Low/Medium/High quality tiers and a stable 30 FPS fallback.
- Validate Mobile renderer and ASTC import/fallback on real target Android devices.
- Profile CPU/GPU frame time, memory, thermal behavior and battery drain.

Budgets are hypotheses until measured. CI success, editor preview or an exported APK does not prove real-device performance.

## 9. Testing and acceptance gates

### Architecture
- Required structure and docs are present.
- Dependencies follow the direction above.
- Every [EXISTS] EventBus signature matches the script.
- No gameplay-to-UI direct calls.
- New proposed events remain TODO until implemented and tested.

### Chunk streaming
- Correct 50m mapping for positive and negative coordinates.
- Correct 3×3 active set around player.
- No duplicated/missing chunk-boundary entities.
- Repeated load/unload produces no leaked nodes or stale pool references.
- Chunk work is spread across frames.

### Vehicle and damage
- Player, police and traffic use CharacterBody3D arcade movement, not VehicleBody3D.
- Player and AI input adapters share one driver contract.
- Health is authoritative; visual damage/smoke follow it.
- Destruction event fires once; repair resets damage state.

### Police
- Wanted level is bounded 1–5 during active pursuit, with a defined inactive state.
- Spawn validation and active unit caps are enforced.
- Roadblocks/spike strips have bounded lifetime and pool cleanup.

### Android
- Godot 4.3 import/parse/headless smoke and Android export checks pass.
- Low-end device sustains agreed 30 FPS target in a representative chase.
- Capable device sustains 60 FPS where hardware permits.
- A 15-minute chase test shows no runaway memory/pool growth or sustained thermal collapse.

Report device model, renderer, quality tier, scene, test duration, frame-time percentiles, memory and thermal behavior. Never describe unmeasured targets as achieved.

## 10. Scope of this commit

This phase changes documentation only. No GDScript, scene, project setting, renderer setting, asset or gameplay behavior is changed. Phase 0 implementation begins only after explicit user approval.
