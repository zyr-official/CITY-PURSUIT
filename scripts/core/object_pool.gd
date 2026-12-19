extends Node
class_name ObjectPool
## Bounded scene pool. Acquire/release are the only lifecycle entry points.

var packed_scene: PackedScene
var max_capacity: int = 5
var _available: Array[Node3D] = []
var _active: Dictionary = {}


func configure(scene: PackedScene, initial_capacity: int = 2, capacity_limit: int = 5) -> void:
	packed_scene = scene
	max_capacity = maxi(1, capacity_limit)
	var prewarm := mini(maxi(0, initial_capacity), max_capacity)
	for _i in range(prewarm):
		var instance := _create_instance()
		if instance == null:
			break
		_store_inactive(instance)


func acquire() -> Node3D:
	while not _available.is_empty():
		var cached: Node3D = _available.pop_back() as Node3D
		if is_instance_valid(cached):
			_activate(cached)
			return cached
	if _active.size() >= max_capacity or packed_scene == null:
		return null
	var instance := _create_instance()
	if instance == null:
		return null
	_activate(instance)
	return instance


func release(instance: Node3D) -> bool:
	if not is_instance_valid(instance):
		return false
	var instance_id := instance.get_instance_id()
	if not _active.has(instance_id):
		return false
	_active.erase(instance_id)
	if instance.has_method("set_active"):
		instance.call("set_active", false)
	else:
		instance.set_physics_process(false)
		instance.set_process(false)
		instance.visible = false
	_available.append(instance)
	return true


func get_active_count() -> int:
	return _active.size()


func get_available_count() -> int:
	return _available.size()


func _create_instance() -> Node3D:
	var instance := packed_scene.instantiate() as Node3D
	if instance == null:
		push_error("ObjectPool scene root must inherit Node3D.")
		return null
	add_child(instance)
	return instance


func _store_inactive(instance: Node3D) -> void:
	if instance.has_method("set_active"):
		instance.call("set_active", false)
	else:
		instance.set_physics_process(false)
		instance.set_process(false)
		instance.visible = false
	_available.append(instance)


func _activate(instance: Node3D) -> void:
	_active[instance.get_instance_id()] = true
	if instance.has_method("set_active"):
		instance.call("set_active", true)
	else:
		instance.visible = true
		instance.set_process(true)
		instance.set_physics_process(true)
