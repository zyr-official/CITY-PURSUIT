extends Node
## Global gameplay event hub.
## Register as an Autoload named "EventBus" when wiring the systems.
## Events carry lightweight values only; nodes/resources remain owned by their systems.

signal game_started
signal game_paused
signal game_resumed
signal game_over(reason: String)

# Player / arcade driving
signal player_speed_changed(speed_kmh: float)
signal player_drift_changed(is_drifting: bool, intensity: float)
signal player_damaged(zone: String, severity: float, impact_direction: Vector3)
signal player_destroyed

# Score and economy
signal score_changed(total: int, delta: int, reason: String)
signal cash_changed(total: int, delta: int)
signal combo_changed(multiplier: float, remaining_seconds: float)

# Police pursuit
signal wanted_level_changed(level: int, heat: float)
signal police_spawn_requested(unit_type: String, world_position: Vector3)
signal police_unit_removed(unit_id: int)
signal pursuit_mode_changed(mode: String)
signal roadblock_requested(world_position: Vector3, direction: Vector3)
signal spike_strip_triggered(world_position: Vector3)

# Missions
signal mission_started(mission_id: String)
signal mission_objective_updated(objective_id: String, progress: float, target: float)
signal mission_completed(mission_id: String, reward: int)
signal mission_failed(mission_id: String, reason: String)
signal checkpoint_reached(checkpoint_id: String)
signal pickup_collected(pickup_id: String, reward: int)

# Streamed city chunks
signal city_chunk_requested(chunk_coord: Vector2i)
signal city_chunk_activated(chunk_coord: Vector2i)
signal city_chunk_deactivated(chunk_coord: Vector2i)

# Destruction, pooling, audio and presentation
signal prop_destroyed(prop_type: String, world_position: Vector3, impulse: Vector3)
signal pooled_effect_requested(effect_id: StringName, world_position: Vector3, intensity: float)
signal audio_event_requested(event_id: StringName, world_position: Vector3, intensity: float)
signal ui_notification_requested(message: String, duration: float)


## Emit a score update with the authoritative total supplied by the score owner.
func report_score(total: int, delta: int, reason: String = "") -> void:
	if delta != 0:
		score_changed.emit(total, delta, reason)


func notify(message: String, duration: float = 2.0) -> void:
	var clean_message := message.strip_edges()
	if not clean_message.is_empty():
		ui_notification_requested.emit(clean_message, maxf(duration, 0.1))
