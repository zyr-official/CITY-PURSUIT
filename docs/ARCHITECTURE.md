# CITY PURSUIT — Engineering Architecture

Target: Godot 4.x / GDScript 2.0 / Android (Compatibility renderer).

## Current project baseline

The current project already contains a procedural 400x400 city, a CharacterBody3D arcade player vehicle, wheel-ray visual suspension, basic damage and detachable panels, AStarGrid2D police navigation, flanker/blocker pursuit modes, a wanted heat value, backup police, a helicopter, temporary roadblocks, traffic cars, generated GLB vehicles, missions, garage, HUD, and a basic procedural engine/siren sound.

This document is the integration contract for the next implementation phases. New systems must extend these existing systems rather than create parallel unused prototypes.

## Architecture rules

- Composition over inheritance: vehicle, damage, audio, AI, and mission responsibilities live in focused Nodes/Resources.
- State machines own AI decisions; movement remains in the vehicle/controller layer.
- Event-driven communication: gameplay systems emit signals; HUD/audio/VFX subscribe instead of being called directly by unrelated systems.
- Data-driven content: vehicle handling, damage zones, police unit profiles, mission definitions, traffic routes, and weather presets are Resources or configuration data.
- Mobile-first budgets: cap active traffic/pedestrians, use distance-based update rates, pool short-lived effects, avoid per-frame allocations, and disable expensive shadows on small props.
- Deterministic lifecycle: every spawned unit/effect has an owner, lifetime, and cleanup path.
- Keep the existing 400m world-wrap behavior consistent across player, police, and traffic until world streaming replaces it.

## Target directory layout

```
scenes/
  main.tscn
  city/
  vehicles/
  missions/
scripts/
  core/                 # Event bus, pooling, performance budgets
  city/                 # District streaming, traffic, pedestrians, weather, lighting
  vehicle/              # Driving, suspension, drift, audio
  vehicle/damage/       # Damage zones, deformation state, debris
  police/               # Pursuit director, state machine, units, roadblocks, spikes
  missions/             # Mission resources, objectives, director
  audio/                # Vehicle and world audio
assets/
  cars/ city/ audio/ effects/
tests/
  vehicle/ police/ city/ missions/
docs/
  ARCHITECTURE.md
```

Existing scripts under scripts/ remain the source of truth during migration. Files are moved only after all references and CI are updated.

## Dependency direction

- Core -> no gameplay dependencies.
- City -> Core and shared world interfaces.
- Vehicle -> Core; may publish events but must not depend on HUD or mission UI.
- Damage -> Vehicle interfaces and Core events.
- Police -> Core + world navigation + vehicle interfaces.
- Missions -> Core + public gameplay interfaces; never manipulate vehicle internals directly.
- Audio/UI -> subscribe to gameplay events and read public state.
- Main scene -> composition root only: creates systems, injects references, and owns high-level lifecycle.

## Phased delivery

### Phase 1 — Architecture and integration contract
Deliverables: this document, dependency rules, target folder layout, phase gates, mobile budgets.
Acceptance:
- Existing gameplay remains the baseline; no duplicate parallel systems.
- Every new subsystem has a clear owner, public API, and teardown path.
- CI import/parse and headless runtime smoke test pass.

### Phase A1 — Living city
Deliverables:
- Traffic director with density caps, lane/route data, intersection yielding, collision avoidance, and distance-based update cadence.
- Lightweight pedestrian agents on sidewalks with pooled visuals and safe road-crossing points.
- Weather presets (clear/rain/fog) that alter visuals and grip through a shared surface/weather interface.
- Time-of-day lighting controller with bounded shadow distance and no per-frame material duplication.
- District activation/visibility budgets; use MultiMeshInstance3D for repeated props where suitable.
Acceptance:
- No unbounded spawning; explicit caps for traffic and pedestrians.
- Weather changes both presentation and vehicle grip.
- District transitions preserve world-wrap and mission coordinates.
- Headless smoke test passes and no persistent orphan nodes after teardown.

### Phase B1 — Vehicle handling and damage
Deliverables:
- Separate handling/suspension/drift components with data-driven profiles.
- Damage zones (front/rear/left/right/wheels/glass/engine) with impact direction and impulse-based severity.
- Damage affects steering, braking, acceleration, wheel alignment, and max speed.
- Visual damage states: dents/panel displacement, broken lights/glass, detachable low-mass debris with strict lifetime/pool limits.
- Audio/VFX events emitted from impact results.
Acceptance:
- Identical impact inputs produce stable damage outcomes within configured tolerances.
- Repeated impacts cannot spawn unlimited debris or particles.
- Damage is visible and affects handling; repair restores all component states.
- Player and AI vehicles share the same damage API.

### Phase C1 — Tactical pursuit
Deliverables:
- PursuitDirector owns wanted level, escalation timers, cooldowns, and unit budgets.
- PoliceBrain finite-state machine: SEARCH, PURSUE, FLANK, INTERCEPT, ROADBLOCK_APPROACH, DISENGAGE, RECOVER.
- Roles: patrol interceptor, flanker, heavy SUV blocker, helicopter spotter, spike-strip unit.
- Roadblocks and spike strips use telegraphed placement, collision-safe spawn validation, and cleanup/pooling.
- Pursuit difficulty scales from player behavior and elapsed chase time, not only distance.
Acceptance:
- No unit spawns inside the player or inside blocked geometry.
- Units transition states without rapid oscillation.
- Wanted level rises/falls with clear thresholds and cooldowns.
- Active AI count and navigation refresh rate remain within mobile budgets.

### Phase D — Missions and content
Deliverables: Resource-based mission definitions, multiple route layouts/district challenges, objective chains, fail/success conditions, rewards, and replay data.
Acceptance: each mission can be loaded from data without editing the mission manager; all outcomes persist correctly.

### Phase E — Audio
Deliverables: per-vehicle engine profiles, layered RPM/load loops, tire/skid, impacts, police siren variants, ambience, and distance/priority mixing.
Acceptance: no procedural audio generation on every vehicle; voice count and stream memory are capped.

### Phase F — Android performance and release validation
Deliverables:
- Device profiling matrix for low/mid/high Android devices.
- Frame-time, memory, thermal, and battery measurements.
- LOD and visibility ranges, occlusion strategy where it helps the Compatibility renderer, MultiMesh batching, object pools, and texture/audio budgets.
- Automated CI import, smoke, and export checks plus manual on-device test checklist.
Acceptance:
- Target frame time: 33.3ms for 30 FPS on the agreed low-end device, with no sustained thermal collapse during a 15-minute chase.
- Memory and active object counts stay within measured budgets.
- APK installs and runs on real devices; CI success alone is not considered device validation.

## Initial mobile budgets (tune only after profiling)

| System | Initial cap / policy |
|---|---|
| Active traffic | 18–24 near the player; fewer on low preset |
| Active pedestrians | 12–18, sidewalk-only |
| Tactical police | 4 ground units + 1 helicopter maximum |
| Debris | 12 active pieces, 5–7 second lifetime |
| Impact particles | pooled, short-lived, reduced on low preset |
| AI navigation | stagger refreshes; never rebuild shared grid per agent |
| Shadows | sun shadow distance bounded; no small-prop shadows |
| Districts | only nearby district logic active; distant visuals use LOD/visibility |

These are starting limits, not performance claims. Final values must come from device profiling.
