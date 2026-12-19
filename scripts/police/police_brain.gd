extends Node
## Lightweight pursuit brain. It chooses a destination; PoliceVehicle owns movement.
## منطق تعقیب فقط فرمان حرکت می‌دهد و فیزیک در PoliceVehicle باقی می‌ماند.

const WORLD_HALF := 200.0
const WORLD_SIZE := 400.0
static var shared_nav: AStarGrid2D

var vehicle: PoliceVehicle
var path_timer := 0.0
var path_points: Array[Vector2] = []
var path_index := 0
var tactical_timer := 0.0
var flank_sign := 1.0
var obstacle_timer := 0.0
var obstacle_factor := 1.0
var siren_clock := 0.0
var siren_phase := 0.0
var siren_sample_rate := 22050.0
var red_light: OmniLight3D
var blue_light: OmniLight3D
var siren_audio: AudioStreamPlayer3D


func _ready() -> void:
	vehicle = get_parent() as PoliceVehicle
	if vehicle == null:
		push_error("PoliceBrain must be a child of PoliceVehicle.")
		set_physics_process(false)
		return
	_ensure_navigation()
	flank_sign = -1.0 if randi() % 2 == 0 else 1.0
	# Presentation nodes are added deferred to avoid mutating the parent during child _ready.
	call_deferred("_setup_presentation")


func _setup_presentation() -> void:
	if not is_instance_valid(vehicle) or not vehicle.is_inside_tree():
		return
	red_light = _make_beacon(Vector3(-0.43, 1.48, 0.0), Color(1.0, 0.025, 0.01))
	blue_light = _make_beacon(Vector3(0.43, 1.48, 0.0), Color(0.02, 0.2, 1.0))
	_setup_siren()
	if not vehicle.active and is_instance_valid(siren_audio):
		siren_audio.stop()


func _ensure_navigation() -> void:
	if shared_nav != null:
		return
	shared_nav = AStarGrid2D.new()
	shared_nav.region = Rect2i(0, 0, 81, 81)
	shared_nav.cell_size = Vector2(5, 5)
	shared_nav.offset = Vector2(-200, -200)
	shared_nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	shared_nav.update()
	for x in range(81):
		for z in range(81):
			var wx := float(x) * 5.0 - 200.0
			var wz := float(z) * 5.0 - 200.0
			var dx := absf(wx - roundf(wx / 40.0) * 40.0)
			var dz := absf(wz - roundf(wz / 40.0) * 40.0)
			if dx > 6.0 and dz > 6.0:
				shared_nav.set_point_solid(Vector2i(x, z), true)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(vehicle):
		return
	siren_clock += delta
	if is_instance_valid(red_light):
		red_light.light_energy = 2.8 if fmod(siren_clock, 0.5) < 0.25 else 0.12
	if is_instance_valid(blue_light):
		blue_light.light_energy = 2.8 if fmod(siren_clock, 0.5) >= 0.25 else 0.12
	_fill_siren_audio()

	if not is_instance_valid(vehicle.target):
		vehicle.set_drive_command(0.0, 0.0, 1.0)
		return

	tactical_timer -= delta
	if tactical_timer <= 0.0:
		tactical_timer = 3.2
		if randf() < 0.24:
			flank_sign *= -1.0

	var target_image := _nearest_target_image(vehicle.target.global_position, vehicle.global_position)
	var target_forward := -vehicle.target.global_transform.basis.z
	var target_right := vehicle.target.global_transform.basis.x
	var tactical_offset := Vector3.ZERO
	match vehicle.pursuit_mode:
		"flanker":
			tactical_offset = target_right * flank_sign * 7.5 - target_forward * 5.0
		"blocker":
			tactical_offset = -target_forward * 12.0

	var goal := target_image + tactical_offset
	path_timer -= delta
	if path_timer <= 0.0:
		_refresh_path_to(goal)
		path_timer = 0.65

	var destination := goal
	if path_index < path_points.size():
		var point := path_points[path_index]
		destination = Vector3(point.x, vehicle.global_position.y, point.y)
		if Vector2(vehicle.global_position.x, vehicle.global_position.z).distance_to(point) < 6.0:
			path_index += 1

	var to_goal := destination - vehicle.global_position
	to_goal.y = 0.0
	if to_goal.length() < 0.2:
		vehicle.set_drive_command(0.0, 0.0, 0.6)
		return

	# +Z-forward steering convention.
	var desired_angle := atan2(to_goal.x, to_goal.z)
	var heading_error := wrapf(desired_angle - vehicle.rotation.y, -PI, PI)
	var steering := clampf(heading_error * 1.8, -1.0, 1.0)

	obstacle_timer -= delta
	if obstacle_timer <= 0.0:
		obstacle_timer = 0.18
		var ray_start := vehicle.global_position + Vector3.UP * 0.7
		var ray_end := ray_start + vehicle.global_transform.basis.z * 8.5
		var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
		query.exclude = [vehicle.get_rid()]
		query.collide_with_areas = false
		var hit := vehicle.get_world_3d().direct_space_state.intersect_ray(query)
		obstacle_factor = 1.0
		if not hit.is_empty():
			var distance := ray_start.distance_to(hit.position)
			obstacle_factor = clampf((distance - 2.0) / 6.5, 0.22, 1.0)

	var gap := _wrapped_distance(vehicle.global_position, vehicle.target.global_position)
	var tactical_bonus := 4.0 if vehicle.pursuit_mode == "interceptor" else 0.0
	var desired_speed := clampf(29.0 + gap * 0.035 + tactical_bonus, 23.0, vehicle.max_speed)
	desired_speed *= obstacle_factor
	vehicle.set_drive_command(desired_speed, steering, 0.75 if obstacle_factor < 0.38 else 0.0)
	_wrap_own_position()


func _refresh_path_to(goal: Vector3) -> void:
	if absf(goal.x) > WORLD_HALF or absf(goal.z) > WORLD_HALF:
		path_points.clear()
		path_index = 0
		return
	var start := _nearest_road_id(vehicle.global_position)
	var finish := _nearest_road_id(goal)
	var ids := shared_nav.get_id_path(start, finish)
	path_points.clear()
	path_index = 0
	for point_id in ids:
		path_points.append(Vector2(float(point_id.x) * 5.0 - 200.0, float(point_id.y) * 5.0 - 200.0))


func _nearest_road_id(pos: Vector3) -> Vector2i:
	var x := clampi(roundi((pos.x + 200.0) / 5.0), 0, 80)
	var z := clampi(roundi((pos.z + 200.0) / 5.0), 0, 80)
	var wx := float(x) * 5.0 - 200.0
	var wz := float(z) * 5.0 - 200.0
	var road_x := roundf(wx / 40.0) * 40.0
	var road_z := roundf(wz / 40.0) * 40.0
	if absf(wx - road_x) > 6.0:
		x = clampi(roundi((road_x + 200.0) / 5.0), 0, 80)
	if absf(wz - road_z) > 6.0:
		z = clampi(roundi((road_z + 200.0) / 5.0), 0, 80)
	return Vector2i(x, z)


func _nearest_target_image(target_pos: Vector3, from_pos: Vector3) -> Vector3:
	var result := target_pos
	var dx := result.x - from_pos.x
	var dz := result.z - from_pos.z
	if dx > WORLD_HALF:
		result.x -= WORLD_SIZE
	elif dx < -WORLD_HALF:
		result.x += WORLD_SIZE
	if dz > WORLD_HALF:
		result.z -= WORLD_SIZE
	elif dz < -WORLD_HALF:
		result.z += WORLD_SIZE
	return result


func _wrapped_distance(a: Vector3, b: Vector3) -> float:
	var dx := absf(a.x - b.x)
	var dz := absf(a.z - b.z)
	dx = minf(dx, WORLD_SIZE - minf(dx, WORLD_SIZE))
	dz = minf(dz, WORLD_SIZE - minf(dz, WORLD_SIZE))
	return Vector2(dx, dz).length()


func _wrap_own_position() -> void:
	var position := vehicle.global_position
	var changed := false
	if position.x >= WORLD_HALF:
		position.x -= WORLD_SIZE
		changed = true
	elif position.x < -WORLD_HALF:
		position.x += WORLD_SIZE
		changed = true
	if position.z >= WORLD_HALF:
		position.z -= WORLD_SIZE
		changed = true
	elif position.z < -WORLD_HALF:
		position.z += WORLD_SIZE
		changed = true
	if changed:
		vehicle.global_position = position
		path_timer = 0.0


func _make_beacon(local_position: Vector3, tint: Color) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = local_position
	light.light_color = tint
	light.light_energy = 2.8
	light.omni_range = 7.0
	light.shadow_enabled = false
	vehicle.add_child(light)
	return light


func _setup_siren() -> void:
	siren_audio = AudioStreamPlayer3D.new()
	siren_audio.name = "PoliceSirenAudio"
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = siren_sample_rate
	stream.buffer_length = 0.18
	siren_audio.stream = stream
	siren_audio.volume_db = -10.0
	siren_audio.max_distance = 105.0
	siren_audio.unit_size = 9.0
	vehicle.add_child(siren_audio)
	siren_audio.play()


func _fill_siren_audio() -> void:
	if not is_instance_valid(siren_audio) or not siren_audio.playing:
		return
	var playback := siren_audio.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	for _i in range(playback.get_frames_available()):
		var sweep := 0.5 + 0.5 * sin(siren_clock * 3.2)
		var frequency := 640.0 + sweep * 430.0
		siren_phase = fposmod(siren_phase + TAU * frequency / siren_sample_rate, TAU)
		var tone := sin(siren_phase) * 0.065
		playback.push_frame(Vector2(tone, tone))



## Pause/resume audio together with pooled vehicle activation.
func set_active(value: bool) -> void:
	if not is_instance_valid(siren_audio):
		return
	if value and not siren_audio.playing:
		siren_audio.play()
	elif not value and siren_audio.playing:
		siren_audio.stop()
