extends CharacterBody3D
class_name PoliceVehicle
## پایه حرکت آرکید خودروی پلیس — Arcade police vehicle controller.
## Model forward is +Z. The GLB is kept unrotated in VisualModel.

@export var max_speed: float = 42.0 # m/s
@export var acceleration: float = 16.0 # m/s²
@export var turn_speed: float = 2.4 # rad/s at full steering
@export var brake_force: float = 24.0 # m/s²
@export var gravity: float = 24.0
@export var model_path: String = "res://assets/models/cars/police_car.glb"

var target: Node3D
var pursuit_mode: String = "interceptor"
var current_speed: float = 0.0
var steering_input: float = 0.0
var target_speed: float = 0.0
var brake_input: float = 0.0
var active: bool = true
var unit_id: int = 0

@onready var _collision_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
@onready var _brain: Node = get_node_or_null("PoliceBrain")
@onready var _visual_model: Node3D = get_node_or_null("VisualModel") as Node3D


func _ready() -> void:
	unit_id = int(get_instance_id() & 0x7fffffff)
	# Defer visual children until the packed scene has completed tree setup.
	call_deferred("_load_visual_model")


## Load the user-supplied GLB when it exists; keep a lightweight editor/CI fallback.
func _load_visual_model() -> void:
	if not is_instance_valid(_visual_model):
		return
	if ResourceLoader.exists(model_path):
		var packed_scene := load(model_path) as PackedScene
		if packed_scene != null:
			var imported_model := packed_scene.instantiate() as Node3D
			if imported_model != null:
				imported_model.name = "PoliceCarGLB"
				_visual_model.add_child(imported_model)
				return
	push_warning("Police GLB not found at %s; using the simple fallback model." % model_path)
	_create_fallback_visual()


func _create_fallback_visual() -> void:
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.72, 0.55, 4.65)
	body.mesh = body_mesh
	body.position.y = 0.62
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = Color(0.88, 0.9, 0.92)
	body_material.roughness = 0.42
	body.material_override = body_material
	_visual_model.add_child(body)

	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.48, 0.68, 2.25)
	cabin.mesh = cabin_mesh
	cabin.position = Vector3(0, 1.15, -0.18)
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = Color(0.035, 0.075, 0.12)
	glass_material.metallic = 0.12
	glass_material.roughness = 0.22
	cabin.material_override = glass_material
	_visual_model.add_child(cabin)

	var lightbar := MeshInstance3D.new()
	var lightbar_mesh := BoxMesh.new()
	lightbar_mesh.size = Vector3(1.08, 0.14, 0.32)
	lightbar.mesh = lightbar_mesh
	lightbar.position = Vector3(0, 1.58, 0)
	var lightbar_material := StandardMaterial3D.new()
	lightbar_material.albedo_color = Color(0.025, 0.03, 0.04)
	lightbar.material_override = lightbar_material
	_visual_model.add_child(lightbar)


## Brain submits intent; movement and collision remain owned by this CharacterBody3D.
func set_drive_command(speed_mps: float, steering: float, braking: float = 0.0) -> void:
	target_speed = clampf(speed_mps, 0.0, max_speed)
	steering_input = clampf(steering, -1.0, 1.0)
	brake_input = clampf(braking, 0.0, 1.0)


func set_target(value: Node3D) -> void:
	target = value


func set_pursuit_mode(value: String) -> void:
	if pursuit_mode == value:
		return
	pursuit_mode = value
	var bus := get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("pursuit_mode_changed"):
		bus.emit_signal("pursuit_mode_changed", pursuit_mode)


## Pool lifecycle: pause both body and brain, and disable collision while inactive.
func set_active(value: bool) -> void:
	active = value
	visible = value
	set_physics_process(value)
	if is_instance_valid(_brain):
		_brain.set_physics_process(value)
		if _brain.has_method("set_active"):
			_brain.call("set_active", value)
	if is_instance_valid(_collision_shape):
		_collision_shape.disabled = not value
	if not value:
		target = null
		current_speed = 0.0
		target_speed = 0.0
		steering_input = 0.0
		brake_input = 1.0
		velocity = Vector3.ZERO
	else:
		brake_input = 0.0


func _physics_process(delta: float) -> void:
	if not active:
		return

	# Smooth arcade acceleration and braking.
	if brake_input > 0.0:
		current_speed = move_toward(current_speed, 0.0, brake_force * brake_input * delta)
	else:
		current_speed = move_toward(current_speed, target_speed, acceleration * delta)

	# +Z is the forward axis for the supplied police GLB.
	var steering_gain := clampf(absf(current_speed) / 8.0, 0.35, 1.0)
	rotate_y(steering_input * turn_speed * steering_gain * delta)

	var forward := global_transform.basis.z.normalized()
	velocity.x = forward.x * current_speed
	velocity.z = forward.z * current_speed

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = -0.5

	move_and_slide()
