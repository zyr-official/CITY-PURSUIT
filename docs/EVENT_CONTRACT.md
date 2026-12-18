# CITY-PURSUIT — Event Bus Contract

**Status:** Contract for the current `scripts/core/event_bus.gd`  
**Engine:** Godot 4.3 / GDScript 2.0  
**Global node name (planned):** `EventBus`  
**Rule:** This document lists the signals currently declared in the EventBus script. It does not silently add proposed future events.

## 1. Contract rules

- EventBus is a transport contract, not a state store. The system that owns a value remains authoritative.
- Signal names, parameter order and parameter types are API. Renaming or changing them requires updating this document and all subscribers in the same change.
- Emit only after the owning system has validated and committed the state transition.
- Use lightweight values. Do not pass Nodes, scene trees, Resources containing mutable runtime state, or UI references through global signals.
- Subscribers must connect once and disconnect when their lifecycle ends. Avoid duplicate connections.
- Subscribers must tolerate events arriving when their presentation scene is not active.
- Event handlers should be short and non-blocking. Defer expensive work and apply per-frame budgets.
- Do not create circular emit/subscribe loops. A subscriber should not re-emit the same event without a clear ownership transition.
- Signals are synchronous in Godot. Do not assume an event is queued or delivered on another thread.
- EventBus is intended to be registered as an Autoload named `EventBus` during integration. The current documentation does not mean that Autoload registration has already been performed.

## 2. Lifecycle events

### `game_started()`
**Parameters:** none  
**Emitter/owner:** Game/session lifecycle owner.  
**Meaning:** A gameplay session has entered its active state.  
**Subscribers:** HUD, audio manager, mission/session presentation and performance monitor.  
**Rules:** Emit once per session start, not on every frame or scene redraw.

### `game_paused()`
**Parameters:** none  
**Emitter/owner:** Game lifecycle owner.  
**Meaning:** Gameplay has transitioned into the paused state.  
**Subscribers:** Audio manager, HUD/pause presentation and systems that need to suspend cosmetic work.  
**Rules:** Emit after pause state is committed.

### `game_resumed()`
**Parameters:** none  
**Emitter/owner:** Game lifecycle owner.  
**Meaning:** Gameplay has resumed from pause.  
**Subscribers:** Audio manager, HUD and time-sensitive presentation systems.  
**Rules:** Emit after the game is active again.

### `game_over(reason: String)`
**Parameters:**
- `reason` — human-readable or stable reason identifier describing why the session ended.

**Emitter/owner:** Game/session lifecycle owner.  
**Meaning:** The current gameplay session has ended.  
**Subscribers:** Results UI, audio manager, mission/session coordinator and save/progression layer.  
**Rules:** Emit once per session. Prefer stable reason identifiers for programmatic handling; localize text in presentation.

## 3. Player and arcade-driving events

### `player_speed_changed(speed_kmh: float)`
**Parameters:**
- `speed_kmh` — current player speed in kilometers per hour; non-negative display magnitude unless the game explicitly adopts signed reverse speed.

**Emitter/owner:** Player vehicle movement controller or its state adapter.  
**Meaning:** Player speed changed enough to update presentation.  
**Subscribers:** Speedometer, HUD, audio state adapter and gameplay systems that explicitly need speed changes.  
**Rules:** Do not emit redundant identical values every physics tick. Throttle updates to a useful UI/audio cadence.

### `player_drift_changed(is_drifting: bool, intensity: float)`
**Parameters:**
- `is_drifting` — whether the player is currently considered to be drifting.
- `intensity` — normalized drift intensity, conventionally 0.0–1.0.

**Emitter/owner:** Vehicle drift component.  
**Meaning:** Drift state or meaningful drift intensity changed.  
**Subscribers:** HUD/score system, drift smoke and vehicle audio.  
**Rules:** Clamp intensity to its documented range. Emit state transitions and throttled intensity changes, not unbounded high-frequency noise.

### `player_damaged(zone: String, severity: float, impact_direction: Vector3)`
**Parameters:**
- `zone` — stable damage-zone identifier, such as `front`, `rear`, `left`, `right`, `wheel` or `engine`.
- `severity` — normalized or configured impact severity; consumers must use the same scale defined by the damage configuration.
- `impact_direction` — world-space impact direction vector.

**Emitter/owner:** Player damage component after accepting an impact.  
**Meaning:** Player vehicle received damage.  
**Subscribers:** Damage visuals, smoke/impact FX, audio, HUD and score/mission observers.  
**Rules:** Direction must be in world space. This event is feedback; health remains owned by the damage component.

### `player_destroyed()`
**Parameters:** none  
**Emitter/owner:** Player damage component or vehicle lifecycle owner.  
**Meaning:** Player vehicle reached its destroyed state.  
**Subscribers:** Game lifecycle, results/mission flow, HUD and audio.  
**Rules:** Emit once only. Do not use this as a repeated low-health notification.

## 4. Score and economy events

### `score_changed(total: int, delta: int, reason: String)`
**Parameters:**
- `total` — authoritative score total after the change.
- `delta` — signed score change.
- `reason` — stable reason identifier or short explanation.

**Emitter/owner:** Score system.  
**Meaning:** Score total changed.  
**Subscribers:** HUD, mission results and save/progression presentation.  
**Rules:** `total` is authoritative; consumers must not independently add `delta` to their own authoritative score. A zero delta is normally suppressed by `report_score()`.

### `cash_changed(total: int, delta: int)`
**Parameters:**
- `total` — authoritative cash total after the transaction.
- `delta` — signed cash change.

**Emitter/owner:** Economy/progression owner.  
**Meaning:** Player currency changed.  
**Subscribers:** Garage, reward UI and progression presentation.  
**Rules:** The owner validates purchases/rewards before emitting. Consumers display, never authorize transactions.

### `combo_changed(multiplier: float, remaining_seconds: float)`
**Parameters:**
- `multiplier` — current score combo multiplier.
- `remaining_seconds` — time remaining before combo expires.

**Emitter/owner:** Score/combo system.  
**Meaning:** Combo multiplier or remaining time changed.  
**Subscribers:** HUD and score presentation.  
**Rules:** Remaining time must be non-negative. Avoid emitting every frame unless a UI countdown explicitly requires it; a local timer can animate between authoritative updates.

## 5. Police pursuit events

### `wanted_level_changed(level: int, heat: float)`
**Parameters:**
- `level` — current wanted level. Target gameplay levels are 1–5; zero may represent no active pursuit if the implementation uses that convention.
- `heat` — current pursuit heat value on the wanted system's documented scale.

**Emitter/owner:** Wanted-level system only.  
**Meaning:** Wanted level or meaningful heat state changed.  
**Subscribers:** Wanted UI, police spawner, pursuit director, audio and mission logic.  
**Rules:** This is the authoritative notification of wanted-state changes. Do not let UI or spawner calculate wanted level independently.

### `police_spawn_requested(unit_type: String, world_position: Vector3)`
**Parameters:**
- `unit_type` — stable police unit type identifier (for example patrol, interceptor or heavy).
- `world_position` — requested world-space spawn position.

**Emitter/owner:** Pursuit director / wanted escalation owner.  
**Meaning:** A police unit spawn is requested.  
**Subscribers:** Police spawner.  
**Rules:** A request is not proof that a unit spawned. The spawner must validate geometry, player clearance, chunk availability and unit caps. Use `police_unit_removed` only for removal notification; this contract currently has no dedicated spawn-confirmed signal.

### `police_unit_removed(unit_id: int)`
**Parameters:**
- `unit_id` — runtime identifier of the police unit being removed.

**Emitter/owner:** Police spawner or police unit lifecycle owner.  
**Meaning:** A police unit was removed/despawned and its active slot can be released.  
**Subscribers:** Pursuit director, police counters and performance monitor.  
**Rules:** Emit once per unit removal. Do not reuse a runtime ID while an old removal event could still be processed.

### `pursuit_mode_changed(mode: String)`
**Parameters:**
- `mode` — stable pursuit mode identifier, such as `search`, `pursue`, `flank`, `intercept`, `roadblock` or `disengage`.

**Emitter/owner:** Pursuit director / police brain.  
**Meaning:** High-level pursuit behavior changed.  
**Subscribers:** HUD messaging, audio and police coordination.  
**Rules:** Use stable identifiers, not localized display strings. This event does not replace per-unit internal state.

### `roadblock_requested(world_position: Vector3, direction: Vector3)`
**Parameters:**
- `world_position` — desired roadblock center in world space.
- `direction` — desired road-aligned direction vector in world space.

**Emitter/owner:** Pursuit director / police brain.  
**Meaning:** A roadblock placement is requested.  
**Subscribers:** Roadblock builder.  
**Rules:** Builder validates road alignment, collision clearance, player distance, chunk ownership and pool availability. A request does not guarantee placement.

### `spike_strip_triggered(world_position: Vector3)`
**Parameters:**
- `world_position` — world-space position where a spike-strip trigger event occurred.

**Emitter/owner:** Spike-strip gameplay component.  
**Meaning:** A vehicle triggered a spike strip.  
**Subscribers:** Vehicle impact/damage response, FX/audio and HUD feedback.  
**Rules:** Emit only on a valid trigger, with per-vehicle re-trigger protection. This event does not itself specify which tires were affected; detailed tire effects remain owned by the vehicle damage/handling interface.

## 6. Mission and objective events

### `mission_started(mission_id: String)`
**Parameters:**
- `mission_id` — stable mission Resource identifier.

**Emitter/owner:** Mission manager.  
**Meaning:** A mission became active.  
**Subscribers:** HUD, mission audio and save/progression observers.  
**Rules:** Emit after mission data and initial objective state are loaded.

### `mission_objective_updated(objective_id: String, progress: float, target: float)`
**Parameters:**
- `objective_id` — stable objective identifier within the active mission.
- `progress` — current objective progress.
- `target` — completion target.

**Emitter/owner:** Mission manager/objective runtime.  
**Meaning:** Objective progress changed.  
**Subscribers:** Mission HUD and mission analytics/progression observers.  
**Rules:** Keep progress and target on the same unit/scale for a given objective. Clamp or validate according to objective type.

### `mission_completed(mission_id: String, reward: int)`
**Parameters:**
- `mission_id` — completed mission identifier.
- `reward` — reward amount granted or approved by the mission owner.

**Emitter/owner:** Mission manager.  
**Meaning:** Mission completion was validated.  
**Subscribers:** Results UI, economy/progression and audio.  
**Rules:** Emit once. Reward granting must be idempotent and owned by progression/economy logic.

### `mission_failed(mission_id: String, reason: String)`
**Parameters:**
- `mission_id` — failed mission identifier.
- `reason` — stable failure reason identifier or short explanation.

**Emitter/owner:** Mission manager.  
**Meaning:** Mission failure condition was validated.  
**Subscribers:** Mission UI, results flow and audio.  
**Rules:** Emit once. Presentation localizes the reason.

### `checkpoint_reached(checkpoint_id: String)`
**Parameters:**
- `checkpoint_id` — stable checkpoint identifier.

**Emitter/owner:** Checkpoint/mission gameplay owner.  
**Meaning:** Player reached a valid checkpoint.  
**Subscribers:** Mission manager, HUD, score and audio.  
**Rules:** Validate checkpoint order and duplicate activation before emitting.

### `pickup_collected(pickup_id: String, reward: int)`
**Parameters:**
- `pickup_id` — stable pickup identifier/type.
- `reward` — reward value granted or approved.

**Emitter/owner:** Pickup/coin gameplay owner.  
**Meaning:** A pickup was collected.  
**Subscribers:** Coin/economy manager, score, HUD and audio/FX.  
**Rules:** Collection must be atomic; the same pickup cannot grant rewards twice.

## 7. City chunk streaming events

### `city_chunk_requested(chunk_coord: Vector2i)`
**Parameters:**
- `chunk_coord` — integer grid coordinate of a 50m × 50m chunk.

**Emitter/owner:** Chunk manager.  
**Meaning:** The chunk manager requests that a chunk be made available/loaded.  
**Subscribers:** Chunk loading/creation service.  
**Rules:** Coordinates use the same world-to-chunk mapping everywhere. A request may be deduplicated if already loading or active.

### `city_chunk_activated(chunk_coord: Vector2i)`
**Parameters:**
- `chunk_coord` — activated chunk coordinate.

**Emitter/owner:** Chunk manager after successful setup.  
**Meaning:** Chunk content is ready and active.  
**Subscribers:** Traffic/prop systems, minimap presentation and world observers.  
**Rules:** Emit only after the chunk is initialized and safe for consumers.

### `city_chunk_deactivated(chunk_coord: Vector2i)`
**Parameters:**
- `chunk_coord` — chunk coordinate being deactivated.

**Emitter/owner:** Chunk manager.  
**Meaning:** Chunk is leaving the active world window.  
**Subscribers:** Traffic/prop systems, pooled-object owners and world observers.  
**Rules:** Subscribers must stop chunk-owned work and return owned pooled instances before the chunk is freed. The chunk manager remains authoritative for activation state.

## 8. Destruction, pooling, audio and presentation events

### `prop_destroyed(prop_type: String, world_position: Vector3, impulse: Vector3)`
**Parameters:**
- `prop_type` — stable destructible prop type identifier.
- `world_position` — world-space destruction position.
- `impulse` — world-space impulse direction/magnitude supplied to the destruction response.

**Emitter/owner:** Destructible prop after destruction is accepted.  
**Meaning:** A destructible world prop was destroyed.  
**Subscribers:** Destructible manager, object pool, FX, audio, score and mission observers.  
**Rules:** Emit once per destruction. Consumers must not spawn unlimited fragments; use capped pools and short lifetimes.

### `pooled_effect_requested(effect_id: StringName, world_position: Vector3, intensity: float)`
**Parameters:**
- `effect_id` — registered effect key/identifier; not an arbitrary scene path.
- `world_position` — world-space effect position.
- `intensity` — normalized/configured effect intensity.

**Emitter/owner:** Gameplay system requesting visual feedback.  
**Meaning:** A pooled visual effect should be acquired and played.  
**Subscribers:** FX/object-pool service.  
**Rules:** Unknown IDs are ignored or logged safely. The pool enforces capacity; cosmetic requests may be dropped when full.

### `audio_event_requested(event_id: StringName, world_position: Vector3, intensity: float)`
**Parameters:**
- `event_id` — registered audio event key; not an arbitrary audio file path.
- `world_position` — world-space sound position.
- `intensity` — normalized/configured event intensity.

**Emitter/owner:** Gameplay system requesting sound feedback.  
**Meaning:** Audio manager should play the registered event if voice and priority budgets permit.  
**Subscribers:** Audio manager/world audio.  
**Rules:** Audio manager owns stream selection, attenuation, concurrency and voice limits. Unknown IDs must fail safely.

### `ui_notification_requested(message: String, duration: float)`
**Parameters:**
- `message` — short notification text or stable localization key, according to the agreed localization strategy.
- `duration` — requested display duration in seconds.

**Emitter/owner:** Gameplay/application system.  
**Meaning:** Presentation may display a transient notification.  
**Subscribers:** HUD notification presenter.  
**Rules:** UI may ignore the event when no HUD is active. Clamp duration to a safe positive range. Gameplay must not depend on the notification being displayed.

## 9. Helper methods currently present in EventBus

These are methods, not signals.

### `report_score(total: int, delta: int, reason: String = "") -> void`
Convenience method that emits `score_changed(total, delta, reason)` only when `delta != 0`. The score owner must pass the authoritative post-change total.

### `notify(message: String, duration: float = 2.0) -> void`
Trims leading/trailing whitespace and emits `ui_notification_requested(clean_message, max(duration, 0.1))` only when the cleaned message is not empty.

## 10. Current signal inventory

The current EventBus declares **27 signals**:

| Group | Signal names |
|---|---|
| Lifecycle (4) | `game_started`, `game_paused`, `game_resumed`, `game_over` |
| Player/vehicle (4) | `player_speed_changed`, `player_drift_changed`, `player_damaged`, `player_destroyed` |
| Score/economy (3) | `score_changed`, `cash_changed`, `combo_changed` |
| Police (6) | `wanted_level_changed`, `police_spawn_requested`, `police_unit_removed`, `pursuit_mode_changed`, `roadblock_requested`, `spike_strip_triggered` |
| Missions (6) | `mission_started`, `mission_objective_updated`, `mission_completed`, `mission_failed`, `checkpoint_reached`, `pickup_collected` |
| City chunks (3) | `city_chunk_requested`, `city_chunk_activated`, `city_chunk_deactivated` |
| Destruction/presentation (4) | `prop_destroyed`, `pooled_effect_requested`, `audio_event_requested`, `ui_notification_requested` |

**Inventory rule:** When a signal is added, removed or changed in `scripts/core/event_bus.gd`, update this document in the same commit. Proposed future events must be labeled as proposals and must not be counted as current signals.

## 11. Known contract gaps (not silently changed in this documentation phase)

The following useful events are not currently declared in EventBus. They may be proposed during a later implementation phase, but must not be assumed to exist:
- Player health changed / vehicle repaired.
- Traffic vehicle spawned/despawned.
- Coin spawned / coin pool exhausted.
- Roadblock placed/removed confirmation.
- Spike strip deployed/expired confirmation.
- City chunk load failed.
- Camera/quality preset changed.
- Save completed/failed.

If a future system requires one of these events, first define ownership, exact payload, ordering and subscriber behavior, then update the EventBus script and this contract together in an approved implementation phase.

## 12. Change-control checklist

Before merging any EventBus change:
1. Confirm the owning system and why the event must be global.
2. Define stable name, typed parameters, units, coordinate space and valid ranges.
3. Define who emits and who subscribes.
4. Define duplicate/re-entrancy behavior and lifecycle timing.
5. Update `scripts/core/event_bus.gd`, this contract and affected tests in one coherent change.
6. Search all emit/connect references and verify no stale subscribers remain.
7. Run Godot 4.3 parse/import and headless smoke checks.
