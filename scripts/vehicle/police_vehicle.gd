extends CharacterBody3D
class_name PoliceVehicle
## پایه حرکت آرکید خودروی پلیس — Arcade police vehicle controller.
## Model forward is +Z. The GLB is kept unrotated in VisualModel.

@export var max_speed: float = 42.0 # m/s
@export var acceleration: float = 16.0 # m/s²
@export var turn_speed: float = 2.4 # rad/s at full steering
@export var brake_force: float = 24.0 # m/s²
@export var gravity: float = 24.0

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


func _ready() -> void:
	unit_id = int(get_instance_id() & 0x7fffffff)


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
