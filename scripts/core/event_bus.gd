extends Node
## Central, typed gameplay event hub.
## Keep payloads primitive/lightweight; never pass scene-tree ownership through events.
## Systems emit facts. Subscribers decide how to react.

signal game_started
signal game_paused
signal game_resumed
signal game_over(reason: String)

signal player_speed_changed(speed_kmh: float)
signal player_drift_changed(is_drifting: bool, intensity: float)
signal player_damaged(zone: String, severity: float, impact_direction: Vector3)
signal player_destroyed

signal score_changed(total: int, delta: int, reason: String)
signal cash_changed(total: int, delta: int)
signal combo_changed(multiplier: float, duration: float)

signal wanted_level_changed(level: int, heat: float)
signal police_unit_spawn_requested(unit_type: String, world_position: Vector3)
signal police_unit_removed(unit_id: int)
signal pursuit_mode_changed(mode: String)
signal roadblock_requested(world_position: Vector3, direction: Vector3)
signal spike_strip_triggered(world_position: Vector3)

signal mission_started(mission_id: String)
signal mission_objective_updated(objective_id: String, progress: float, target: float)
signal mission_completed(mission_id: String, reward: int)
signal mission_failed(mission_id: String, reason: String)

signal city_chunk_requested(chunk_coord: Vector2i)
signal city_chunk_activated(chunk_coord: Vector2i)
signal city_chunk_deactivated(chunk_coord: Vector2i)

signal prop_destroyed(prop_type: String, world_position: Vector3, impulse: Vector3)
signal pooled_effect_requested(effect_id: StringName, world_position: Vector3, intensity: float)
signal audio_event_requested(event_id: StringName, world_position: Vector3, intensity: float)

signal ui_notification_requested(message: String, duration: float)
signal checkpoint_reached(checkpoint_id: String)
signal pickup_collected(pickup_id: String, reward: int)


## Convenience methods validate common event payloads at the boundary.
func publish_score(delta: int, reason: String = "") -> void:
	if delta == 0:
		return
	score_changed.emit(0, delta, reason)


func publish_notification(message: String, duration: float = 2.0) -> void:
	if message.strip_edges().is_empty():
		return
	ui_notification_requested.emit(message, maxf(duration, 0.1))
