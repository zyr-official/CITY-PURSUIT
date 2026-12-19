extends Node3D
class_name PoliceSpawner
## Owns pooled police units. Spawn requests are validated here before activation.

@export var police_scene: PackedScene = preload("res://scenes/vehicles/police_vehicle.tscn")
@export_range(1, 5, 1) var initial_pool_size: int = 3
@export_range(1, 8, 1) var max_pool_size: int = 5

var pool: ObjectPool


func _ready() -> void:
	pool = ObjectPool.new()
	pool.name = "PoliceVehiclePool"
	add_child(pool)
	pool.configure(police_scene, initial_pool_size, max_pool_size)


func spawn_vehicle(world_position: Vector3, chase_target: Node3D, mode: String = "interceptor") -> PoliceVehicle:
	if not is_instance_valid(chase_target) or pool == null:
		return null
	var vehicle := pool.acquire() as PoliceVehicle
	if vehicle == null:
		push_warning("Police pool is full; spawn request skipped.")
		return null
	vehicle.global_position = world_position
	vehicle.global_rotation = Vector3.ZERO
	vehicle.scale = Vector3.ONE
	vehicle.velocity = Vector3.ZERO
	vehicle.current_speed = 0.0
	vehicle.set_target(chase_target)
	vehicle.set_pursuit_mode(mode)
	vehicle.set_active(true)
	var bus := get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("audio_event_requested"):
		bus.emit_signal("audio_event_requested", &"police_siren", world_position, 1.0)
	return vehicle


func despawn_vehicle(vehicle: PoliceVehicle) -> void:
	if not is_instance_valid(vehicle) or pool == null:
		return
	var removed_id := vehicle.unit_id
	if pool.release(vehicle):
		var bus := get_node_or_null("/root/EventBus")
		if bus != null and bus.has_signal("police_unit_removed"):
			bus.emit_signal("police_unit_removed", removed_id)
