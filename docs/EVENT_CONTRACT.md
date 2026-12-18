# CITY-PURSUIT — Event Bus Contract

**Engine target:** Godot 4.3 / GDScript 2.0  
**Source of truth:** `scripts/core/event_bus.gd` (blob SHA verified for this documentation pass: `8a24c4ebc4ad831eaff858b525e194f7d57d21b0`)  
**Intended Autoload name:** `EventBus`  
**Current inventory:** 30 existing signals, 2 helper methods  
**Status labels:** `[EXISTS]` means declared in the current script. `[TODO - Phase X]` means a proposal only; it is not implemented and must not be emitted or connected until approved and added to the script.

> Preservation rule: every existing signal listed below must remain available. No existing signal may be removed or silently renamed. Any future signature change requires explicit approval and a coordinated migration. This documentation task does not modify GDScript.

## 1. Contract rules

1. EventBus transports notifications and requests; it is not the authoritative store for game state.
2. The system that owns a state value validates and commits it before emitting the corresponding event.
3. Names, parameter order, types, units and coordinate spaces are API. Keep them synchronized with the script.
4. Global events carry lightweight values only. Do not pass Nodes, scene trees, UI references or mutable runtime Resources.
5. Connect once and disconnect when the subscriber leaves its lifecycle. Subscribers must tolerate inactive UI scenes.
6. Godot signals are synchronous. Handlers should be short; expensive work must be deferred or budgeted.
7. Avoid circular event chains and duplicate emissions. Requests are not confirmations unless the signal explicitly says so.
8. Register the script as an Autoload named `EventBus` when wiring is approved. The existence of the script alone does not mean it is registered or connected.
9. Use local Node signals for private parent/child details; use EventBus for cross-system contracts.

## 2. Existing signals — current script

### 2.1 Lifecycle

- **[EXISTS] `game_started()`**  
  Parameters: none.  
  Owner: game/session lifecycle.  
  Meaning: a gameplay session has entered the active state. Emit once per session start.

- **[EXISTS] `game_paused()`**  
  Parameters: none.  
  Owner: game lifecycle.  
  Meaning: gameplay has transitioned to paused. Emit after pause state is committed.

- **[EXISTS] `game_resumed()`**  
  Parameters: none.  
  Owner: game lifecycle.  
  Meaning: gameplay has resumed. Emit after the active state is restored.

- **[EXISTS] `game_over(reason: String)`**  
  Parameter: `reason` — stable reason identifier or short reason text.  
  Owner: game/session lifecycle.  
  Meaning: the current session has ended. Emit once.

### 2.2 Player vehicle

- **[EXISTS] `player_speed_changed(speed_kmh: float)`**  
  Parameter: `speed_kmh` — speed in km/h.  
  Owner: player vehicle/controller.  
  Meaning: meaningful player speed change for HUD/audio/gameplay observers. Avoid redundant per-physics-frame emissions.

- **[EXISTS] `player_drift_changed(is_drifting: bool, intensity: float)`**  
  Parameters: `is_drifting` — current drift state; `intensity` — drift strength on the implementation's agreed normalized scale (recommended 0–1).  
  Owner: drift/vehicle controller.  
  Meaning: drift state or meaningful intensity changed. FX/audio/UI observe; they do not calculate authoritative handling.

- **[EXISTS] `player_damaged(zone: String, severity: float, impact_direction: Vector3)`**  
  Parameters: `zone` — damage zone identifier; `severity` — impact severity on the damage system's configured scale; `impact_direction` — world-space impact direction.  
  Owner: player damage component.  
  Meaning: accepted damage event. Health remains owned by the damage component.

- **[EXISTS] `player_destroyed()`**  
  Parameters: none.  
  Owner: player damage/vehicle lifecycle.  
  Meaning: player vehicle reached its destroyed state. Emit once only.

### 2.3 Score and economy

- **[EXISTS] `score_changed(total: int, delta: int, reason: String)`**  
  Parameters: `total` — authoritative total after change; `delta` — signed change; `reason` — reason identifier/text.  
  Owner: score system.  
  Meaning: score changed. Consumers display the total; they must not independently maintain an authoritative score.

- **[EXISTS] `cash_changed(total: int, delta: int)`**  
  Parameters: `total` — authoritative cash total after transaction; `delta` — signed change.  
  Owner: economy/progression system.  
  Meaning: currency changed. UI cannot authorize purchases based on this event.

- **[EXISTS] `combo_changed(multiplier: float, remaining_seconds: float)`**  
  Parameters: `multiplier` — current combo multiplier; `remaining_seconds` — time remaining.  
  Owner: score/combo system.  
  Meaning: combo state changed. Remaining time must be non-negative.

### 2.4 Police and pursuit

- **[EXISTS] `wanted_level_changed(level: int, heat: float)`**  
  Parameters: `level` — wanted level; `heat` — heat value on the wanted system's scale.  
  Owner: wanted-level system.  
  Meaning: authoritative wanted/heat update. Target active levels are 1–5; define explicitly whether 0 means no pursuit.

- **[EXISTS] `police_spawn_requested(unit_type: String, world_position: Vector3)`**  
  Parameters: `unit_type` — stable police type ID; `world_position` — requested world-space spawn position.  
  Owner: pursuit director/wanted system. Consumer: police spawner.  
  Meaning: request to spawn, not confirmation of successful spawn. Spawner validates caps, clearance and chunk availability.

- **[EXISTS] `police_unit_removed(unit_id: int)`**  
  Parameter: `unit_id` — runtime police unit ID.  
  Owner: police unit/spawner lifecycle.  
  Meaning: unit removed; emit once per removal.

- **[EXISTS] `pursuit_mode_changed(mode: String)`**  
  Parameter: `mode` — stable mode ID (for example pursue, flank, intercept, roadblock, disengage).  
  Owner: pursuit director/police brain.  
  Meaning: high-level pursuit mode changed. Do not use localized display text as the ID.

- **[EXISTS] `roadblock_requested(world_position: Vector3, direction: Vector3)`**  
  Parameters: `world_position` — requested roadblock center; `direction` — desired world-space road alignment.  
  Owner: pursuit director/police brain. Consumer: roadblock builder.  
  Meaning: placement request only. Builder validates safe placement and pool capacity.

- **[EXISTS] `spike_strip_triggered(world_position: Vector3)`**  
  Parameter: `world_position` — world-space trigger position.  
  Owner: spike-strip gameplay component.  
  Meaning: a vehicle triggered a strip. Apply per-vehicle re-trigger protection; detailed tire effects belong to vehicle handling/damage.

### 2.5 Missions and pickups

- **[EXISTS] `mission_started(mission_id: String)`**  
  Parameter: `mission_id` — stable mission Resource ID.  
  Owner: mission manager.  
  Meaning: mission entered active state.

- **[EXISTS] `mission_objective_updated(objective_id: String, progress: float, target: float)`**  
  Parameters: `objective_id` — stable objective ID; `progress` — current progress; `target` — completion target.  
  Owner: mission manager/objective runtime.  
  Meaning: objective progress changed. Progress and target must use the same unit/scale.

- **[EXISTS] `mission_completed(mission_id: String, reward: int)`**  
  Parameters: `mission_id` — completed mission ID; `reward` — approved reward amount.  
  Owner: mission manager.  
  Meaning: mission completed. Emit once; reward granting must be idempotent.

- **[EXISTS] `mission_failed(mission_id: String, reason: String)`**  
  Parameters: `mission_id` — failed mission ID; `reason` — stable failure reason or short text.  
  Owner: mission manager.  
  Meaning: mission failure validated. Emit once.

- **[EXISTS] `checkpoint_reached(checkpoint_id: String)`**  
  Parameter: `checkpoint_id` — stable checkpoint ID.  
  Owner: checkpoint/mission gameplay.  
  Meaning: valid checkpoint reached. Validate ordering and duplicates before emission.

- **[EXISTS] `pickup_collected(pickup_id: String, reward: int)`**  
  Parameters: `pickup_id` — stable pickup ID/type; `reward` — approved reward amount.  
  Owner: pickup/coin gameplay.  
  Meaning: pickup collected. Collection must be atomic so it cannot pay twice.

### 2.6 Streamed city chunks

- **[EXISTS] `city_chunk_requested(chunk_coord: Vector2i)`**  
  Parameter: `chunk_coord` — integer chunk-grid coordinate. Under the locked world spec, each coordinate represents a 50m × 50m chunk.  
  Owner: chunk manager.  
  Meaning: request chunk creation/loading. Deduplicate already-loading/active coordinates.

- **[EXISTS] `city_chunk_activated(chunk_coord: Vector2i)`**  
  Parameter: `chunk_coord` — coordinate of the activated chunk.  
  Owner: chunk manager after successful setup.  
  Meaning: chunk is initialized and ready for consumers.

- **[EXISTS] `city_chunk_deactivated(chunk_coord: Vector2i)`**  
  Parameter: `chunk_coord` — coordinate being deactivated.  
  Owner: chunk manager.  
  Meaning: chunk leaves active window. Chunk-owned objects must be returned/cleaned before freeing.

### 2.7 Destruction, FX, audio and UI notification

- **[EXISTS] `prop_destroyed(prop_type: String, world_position: Vector3, impulse: Vector3)`**  
  Parameters: `prop_type` — stable prop type ID; `world_position` — world-space destruction position; `impulse` — world-space impulse vector.  
  Owner: destructible prop.  
  Meaning: prop destruction accepted. Emit once; fragments/effects must be pooled and capped.

- **[EXISTS] `pooled_effect_requested(effect_id: StringName, world_position: Vector3, intensity: float)`**  
  Parameters: `effect_id` — registered effect key, not arbitrary scene path; `world_position` — world-space position; `intensity` — configured effect intensity.  
  Owner: gameplay system requesting feedback. Consumer: FX/pool service.  
  Meaning: request a pooled visual effect. Cosmetic requests may be dropped when pool is full.

- **[EXISTS] `audio_event_requested(event_id: StringName, world_position: Vector3, intensity: float)`**  
  Parameters: `event_id` — registered audio event key; `world_position` — world-space position; `intensity` — configured audio intensity.  
  Owner: gameplay system requesting sound. Consumer: audio manager.  
  Meaning: request registered audio playback subject to priority and voice limits.

- **[EXISTS] `ui_notification_requested(message: String, duration: float)`**  
  Parameters: `message` — short message or localization key; `duration` — display duration in seconds.  
  Owner: application/gameplay system. Consumer: HUD notification presenter.  
  Meaning: request transient presentation. Gameplay must not depend on UI being present.

## 3. Existing helper methods (not signals)

- **[EXISTS] `report_score(total: int, delta: int, reason: String = "") -> void`**  
  Calls `score_changed.emit(total, delta, reason)` only when `delta != 0`. The caller must provide the authoritative post-change total.

- **[EXISTS] `notify(message: String, duration: float = 2.0) -> void`**  
  Trims whitespace; if the message is non-empty, emits `ui_notification_requested(clean_message, maxf(duration, 0.1))`.

## 4. Proposed extensions — not implemented

The items below are design proposals only. They are **not** in the current `event_bus.gd`. Do not connect to or emit them until their phase is approved and the script is deliberately extended. Existing signals remain unchanged.

### Phase 0 — Contract and integration readiness

- **[TODO - Phase 0] `player_health_changed(current: float, maximum: float)`** — publish authoritative health for damage HUD/repair feedback.
- **[TODO - Phase 0] `vehicle_repaired(vehicle_id: int)`** — notify presentation/gameplay observers that repair completed.
- **[TODO - Phase 0] `city_chunk_load_failed(chunk_coord: Vector2i, reason: String)`** — report failed chunk setup so the streamer can retry or show fallback behavior.
- **[TODO - Phase 0] `city_chunk_load_progress(chunk_coord: Vector2i, progress: float)`** — optional loading progress for streaming diagnostics; omit if no consumer needs it.

### Phase 1 — World streaming, traffic and pooling

- **[TODO - Phase 1] `traffic_unit_spawned(unit_id: int, chunk_coord: Vector2i)`** — confirm a pooled traffic vehicle became active.
- **[TODO - Phase 1] `traffic_unit_removed(unit_id: int, chunk_coord: Vector2i)`** — confirm traffic unit returned to pool or was removed.
- **[TODO - Phase 1] `pool_capacity_reached(pool_id: StringName)`** — diagnostic notification when a pool cannot satisfy an acquire request; should not be emitted per frame.
- **[TODO - Phase 1] `pool_metrics_changed(pool_id: StringName, active_count: int, available_count: int)`** — optional diagnostics for performance monitor; throttle updates.

### Phase 2 — Police deployment and road hazards

- **[TODO - Phase 2] `police_unit_spawned(unit_id: int, unit_type: String, world_position: Vector3)`** — successful spawn confirmation, distinct from existing `police_spawn_requested`.
- **[TODO - Phase 2] `roadblock_placed(roadblock_id: int, world_position: Vector3)`** — confirmation that a requested roadblock was safely placed.
- **[TODO - Phase 2] `roadblock_removed(roadblock_id: int)`** — roadblock cleanup confirmation.
- **[TODO - Phase 2] `spike_strip_deployed(spike_id: int, world_position: Vector3)`** — deployment confirmation.
- **[TODO - Phase 2] `spike_strip_expired(spike_id: int)`** — spike strip lifetime ended/returned to pool.

### Phase 3 — Destruction, progression and settings

- **[TODO - Phase 3] `vehicle_damage_state_changed(vehicle_id: int, damage_ratio: float)`** — generalized damage presentation for player and AI vehicles; retain existing player-specific damage signal.
- **[TODO - Phase 3] `coin_spawned(coin_id: int, world_position: Vector3)`** — optional coin spawn observer for diagnostics/minimap.
- **[TODO - Phase 3] `quality_preset_changed(preset: StringName)`** — notify presentation/quality consumers after settings change.
- **[TODO - Phase 3] `save_completed(success: bool, slot_id: StringName)`** — report persistence completion to menus/diagnostics.

Only add a proposed event if at least one real consumer requires it. Prefer reusing an existing event or a local signal when a global event is unnecessary. Finalize exact parameter units and ownership before implementing any TODO.

## 5. Inventory and preservation checklist

Current script inventory: **30 signals**, verified directly against `scripts/core/event_bus.gd` (4 lifecycle + 4 player + 3 score/economy + 6 police + 6 mission/pickup + 3 city chunk + 4 destruction/presentation = 30).

| Category | Existing count |
|---|---:|
| Lifecycle | 4 |
| Player vehicle | 4 |
| Score/economy | 3 |
| Police/pursuit | 6 |
| Missions/pickups | 6 |
| City chunks | 3 |
| Destruction/FX/audio/UI | 4 |
| **Total** | **30** |

Before any future EventBus change:
1. Compare the script's declarations with the [EXISTS] inventory.
2. Preserve all 30 existing signal names and signatures unless the user explicitly approves a migration.
3. Mark additions as TODO in documentation until actually implemented.
4. Update this document and script in the same implementation commit.
5. Search all emit/connect references; run Godot 4.3 parse/import and headless smoke checks.
6. Verify no duplicate signal emissions or circular event loops.
