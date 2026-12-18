extends Node3D

var player
var police
var speed_label: Label
var distance_label: Label
var mission_label: Label
var status_label: Label
var nitro_label: Label
var health_label: Label
var overlay: ColorRect
var overlay_title: Label
var overlay_message: Label
var resume_button: Button
var elapsed_time := 0.0
var close_time := 0.0
var escape_time := 0.0
var game_state := "playing"

func _ready() -> void:
    randomize()
    _setup_input()
    _build_world()
    _build_city()
    _build_traffic()
    player = _build_car(Vector3(0, 0.55, 8), Color(0.05, 0.48, 0.95), false)
    player.name = "PlayerCar"
    player.set_script(load("res://scripts/car.gd"))
    police = _build_car(Vector3(0, 0.55, 20), Color(0.08, 0.08, 0.1), true)
    police.name = "PoliceCar"
    police.set_script(load("res://scripts/police.gd"))
    police.target = player
    _build_camera()
    _build_hud()
    _build_game_overlay()
    game_state = "ready"
    _set_world_running(false)
    overlay_title.text = "CITY PURSUIT"
    overlay_message.text = "Dodge traffic, build speed and keep the police far behind. Hold the touch buttons to drive."
    resume_button.text = "START PURSUIT"
    overlay.visible = true

func _process(delta: float) -> void:
    if game_state != "playing":
        return
    elapsed_time += delta
    if is_instance_valid(player) and speed_label:
        speed_label.text = "SPEED  %03d km/h" % int(player.current_speed * 3.2)
        nitro_label.text = "NITRO  %d%%" % int(player.nitro)
        health_label.text = "CAR CONDITION  %d%%" % int(player.health)
        if player.health <= 0.0:
            _finish_game(false)
            return
    if is_instance_valid(player) and is_instance_valid(police):
        var distance: float = player.global_position.distance_to(police.global_position)
        distance_label.text = "POLICE DISTANCE  %dm" % int(distance)
        mission_label.text = "SURVIVE  %02d:%02d  |  ESCAPE: %02d/12" % [int(elapsed_time / 60.0), int(elapsed_time) % 60, int(escape_time)]
        if distance < 4.5:
            close_time += delta
        else:
            close_time = maxf(0.0, close_time - delta * 0.7)
        if distance > 58.0:
            escape_time += delta
        else:
            escape_time = maxf(0.0, escape_time - delta * 0.5)
        if close_time >= 2.5:
            _finish_game(false)
        elif escape_time >= 12.0:
            _finish_game(true)

func _setup_input() -> void:
    _add_key("accelerate", KEY_W)
    _add_key("accelerate", KEY_UP)
    _add_key("brake", KEY_S)
    _add_key("brake", KEY_DOWN)
    _add_key("steer_left", KEY_A)
    _add_key("steer_left", KEY_LEFT)
    _add_key("steer_right", KEY_D)
    _add_key("steer_right", KEY_RIGHT)
    _add_key("nitro", KEY_SHIFT)

func _add_key(action: String, key: Key) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)
    var event := InputEventKey.new()
    event.physical_keycode = key
    InputMap.action_add_event(action, event)

func _build_world() -> void:
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.08, 0.18, 0.34)
    sky_material.sky_horizon_color = Color(0.55, 0.68, 0.78)
    sky_material.ground_bottom_color = Color(0.07, 0.09, 0.1)
    sky_material.ground_horizon_color = Color(0.35, 0.4, 0.42)
    sky.sky_material = sky_material
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.55, 0.64, 0.78)
    env.ambient_light_energy = 0.9
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 1.05
    env.fog_enabled = true
    env.fog_light_color = Color(0.48, 0.58, 0.68)
    env.fog_density = 0.0018
    env.glow_enabled = true
    env.glow_intensity = 0.35
    world.environment = env
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -30, 0)
    sun.light_energy = 1.25
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 90.0
    add_child(sun)
    _add_box(self, Vector3(0, -0.65, -500), Vector3(180, 1, 1200), Color(0.10, 0.18, 0.14), true)
    _add_box(self, Vector3(0, -0.12, -500), Vector3(15.5, 0.18, 1200), Color(0.24, 0.25, 0.27), false)
    _add_box(self, Vector3(0, -0.025, -500), Vector3(13, 0.12, 1200), Color(0.055, 0.065, 0.08), false)
    for side in [-1.0, 1.0]:
        _add_box(self, Vector3(side * 7.15, 0.0, -500), Vector3(0.18, 0.08, 1200), Color(0.92, 0.82, 0.52), false)

func _build_city() -> void:
    _add_box(self, Vector3(0, 0.02, -500), Vector3(0.14, 0.03, 1200), Color(0.95, 0.76, 0.28), false)
    for z in range(-1090, 90, 12):
        _add_box(self, Vector3(-3.2, 0.02, z), Vector3(0.12, 0.03, 5), Color(0.85, 0.85, 0.8), false)
        _add_box(self, Vector3(3.2, 0.02, z), Vector3(0.12, 0.03, 5), Color(0.85, 0.85, 0.8), false)
    for x in [-22, -15, 15, 22]:
        for z in range(-1080, 80, 40):
            var h := randf_range(9.0, 23.0)
            var w := randf_range(7.0, 10.0)
            var d := randf_range(10.0, 15.0)
            var tint := Color(randf_range(0.12, 0.24), randf_range(0.16, 0.28), randf_range(0.22, 0.36))
            _add_box(self, Vector3(x, h * 0.5 - 0.1, z), Vector3(w, h, d), tint, true)
            var face_x: float = x + (w * 0.5 + 0.035) if x < 0 else x - (w * 0.5 + 0.035)
            for floor_index in range(1, int(h / 3.2)):
                for window_index in range(3):
                    var wz := z - d * 0.32 + float(window_index) * d * 0.32
                    var window_color := Color(0.18, 0.58, 0.78) if randf() > 0.22 else Color(0.95, 0.68, 0.28)
                    _add_box(self, Vector3(face_x, float(floor_index) * 3.0, wz), Vector3(0.045, 1.15, 1.35), window_color, false)
            _add_box(self, Vector3(x, h - 0.05, z), Vector3(w + 0.35, 0.18, d + 0.35), Color(0.28, 0.32, 0.38), false)
    for z in range(-1060, 70, 56):
        for side in [-1.0, 1.0]:
            var lamp_x: float = side * 7.8
            _add_box(self, Vector3(lamp_x, 2.8, z), Vector3(0.12, 5.6, 0.12), Color(0.12, 0.14, 0.17), false)
            _add_box(self, Vector3(lamp_x - side * 0.65, 5.55, z), Vector3(1.35, 0.12, 0.12), Color(0.12, 0.14, 0.17), false)
            _add_box(self, Vector3(lamp_x - side * 1.2, 5.48, z), Vector3(0.38, 0.16, 0.34), Color(1.0, 0.82, 0.52), false)

func _build_traffic() -> void:
    var lanes := [-2.5, 2.5]
    var positions := [-48.0, -72.0, -98.0, -125.0, -154.0, -184.0, 32.0, 58.0, 86.0, 116.0, 148.0, 180.0]
    var traffic_colors := [Color(0.82, 0.18, 0.12), Color(0.9, 0.72, 0.12), Color(0.12, 0.62, 0.38), Color(0.65, 0.68, 0.72), Color(0.45, 0.25, 0.72), Color(0.12, 0.55, 0.72)]
    for i in range(positions.size()):
        var lane_x: float = lanes[i % lanes.size()]
        var traffic_car := _build_car(Vector3(lane_x, 0.55, positions[i]), traffic_colors[i % traffic_colors.size()], false)
        traffic_car.name = "TrafficCar_%02d" % i
        traffic_car.add_to_group("traffic")
        traffic_car.set_script(load("res://scripts/traffic_car.gd"))

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, collision: bool) -> Node3D:
    var node: Node3D
    if collision:
        var body := StaticBody3D.new()
        var collider := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        collider.shape = shape
        body.add_child(collider)
        node = body
    else:
        node = Node3D.new()
    var mesh_instance := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mesh_instance.mesh = mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.9
    mesh_instance.material_override = material
    node.add_child(mesh_instance)
    node.position = pos
    parent.add_child(node)
    return node

func _build_car(pos: Vector3, color: Color, is_police: bool) -> CharacterBody3D:
    var car := CharacterBody3D.new()
    car.position = pos
    var collider := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(1.8, 0.9, 3.6)
    collider.shape = shape
    car.add_child(collider)
    _add_box(car, Vector3(0, 0.05, 0), Vector3(1.8, 0.65, 3.6), color, false)
    _add_box(car, Vector3(0, 0.52, -0.25), Vector3(1.38, 0.68, 1.72), Color(0.045, 0.09, 0.14), false)
    _add_box(car, Vector3(0, 0.9, -0.25), Vector3(1.42, 0.08, 1.78), color.darkened(0.22), false)
    _add_box(car, Vector3(0, 0.12, -1.84), Vector3(1.65, 0.22, 0.08), Color(0.92, 0.9, 0.72), false)
    _add_box(car, Vector3(0, 0.12, 1.84), Vector3(1.65, 0.22, 0.08), Color(0.85, 0.035, 0.025), false)
    for x in [-0.98, 0.98]:
        for z in [-1.15, 1.15]:
            var wheel := MeshInstance3D.new()
            var cylinder := CylinderMesh.new()
            cylinder.top_radius = 0.36
            cylinder.bottom_radius = 0.36
            cylinder.height = 0.24
            wheel.mesh = cylinder
            wheel.rotation_degrees.z = 90
            var wheel_mat := StandardMaterial3D.new()
            wheel_mat.albedo_color = Color(0.018, 0.02, 0.025)
            wheel_mat.roughness = 0.98
            wheel.material_override = wheel_mat
            wheel.position = Vector3(x, -0.22, z)
            car.add_child(wheel)
            _add_box(car, Vector3(x * 1.015, -0.22, z), Vector3(0.055, 0.32, 0.32), Color(0.42, 0.46, 0.5), false)
    if is_police:
        _add_box(car, Vector3(0, 0.94, -0.25), Vector3(1.0, 0.12, 0.28), Color(0.08, 0.08, 0.1), false)
        var blue_mat := StandardMaterial3D.new()
        blue_mat.albedo_color = Color(0.04, 0.18, 1.0)
        blue_mat.emission_enabled = true
        blue_mat.emission = Color(0.04, 0.18, 1.0)
        var red_mat := StandardMaterial3D.new()
        red_mat.albedo_color = Color(1.0, 0.025, 0.015)
        red_mat.emission_enabled = true
        red_mat.emission = Color(1.0, 0.025, 0.015)
        _add_material_box(car, Vector3(-0.34, 1.03, -0.25), Vector3(0.34, 0.16, 0.34), blue_mat)
        _add_material_box(car, Vector3(0.34, 1.03, -0.25), Vector3(0.34, 0.16, 0.34), red_mat)
    add_child(car)
    return car

func _add_material_box(parent: Node3D, pos: Vector3, size: Vector3, material: Material) -> void:
    var instance := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    instance.mesh = mesh
    instance.material_override = material
    instance.position = pos
    parent.add_child(instance)

func _build_camera() -> void:
    var camera := Camera3D.new()
    camera.position = Vector3(0, 7, 15)
    camera.rotation_degrees = Vector3(-18, 0, 0)
    camera.current = true
    add_child(camera)
    var follower := Node.new()
    follower.set_script(load("res://scripts/camera_follow.gd"))
    follower.set("target", player)
    follower.set("camera", camera)
    add_child(follower)

func _build_hud() -> void:
    var layer := CanvasLayer.new()
    layer.name = "HUD"
    add_child(layer)
    var panel := ColorRect.new()
    panel.color = Color(0.02, 0.03, 0.05, 0.72)
    panel.position = Vector2(12, 12)
    panel.size = Vector2(480, 126)
    layer.add_child(panel)
    speed_label = Label.new()
    speed_label.position = Vector2(12, 8)
    speed_label.add_theme_font_size_override("font_size", 21)
    panel.add_child(speed_label)
    distance_label = Label.new()
    distance_label.position = Vector2(12, 38)
    distance_label.add_theme_font_size_override("font_size", 15)
    panel.add_child(distance_label)
    mission_label = Label.new()
    mission_label.position = Vector2(12, 59)
    mission_label.add_theme_font_size_override("font_size", 12)
    panel.add_child(mission_label)
    nitro_label = Label.new()
    nitro_label.position = Vector2(12, 80)
    nitro_label.add_theme_font_size_override("font_size", 12)
    panel.add_child(nitro_label)
    health_label = Label.new()
    health_label.position = Vector2(190, 80)
    health_label.add_theme_font_size_override("font_size", 12)
    panel.add_child(health_label)
    var pause_button := Button.new()
    pause_button.text = "Ⅱ"
    pause_button.position = Vector2(850, 14)
    pause_button.size = Vector2(92, 54)
    pause_button.add_theme_font_size_override("font_size", 24)
    layer.add_child(pause_button)
    pause_button.pressed.connect(_toggle_pause)
    _touch_button(layer, "◀", Vector2(24, -105), "steer_left", false)
    _touch_button(layer, "▶", Vector2(112, -105), "steer_right", false)
    _touch_button(layer, "▲", Vector2(-105, -105), "accelerate", true)
    _touch_button(layer, "▼", Vector2(-105, -35), "brake", true)
    _touch_button(layer, "N₂O", Vector2(-105, -175), "nitro", true)

func _touch_button(layer: CanvasLayer, caption: String, offset: Vector2, action: String, right_side: bool) -> void:
    var button := Button.new()
    button.text = caption
    button.size = Vector2(76, 62)
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    if right_side:
        button.anchor_left = 1.0
        button.anchor_right = 1.0
        button.position = offset
    else:
        button.position = Vector2(24, 0) + offset
    button.add_theme_font_size_override("font_size", 27)
    layer.add_child(button)
    button.button_down.connect(func(): Input.action_press(action))
    button.button_up.connect(func(): Input.action_release(action))


func _build_game_overlay() -> void:
    var layer := get_node("HUD") as CanvasLayer
    overlay = ColorRect.new()
    overlay.color = Color(0.015, 0.025, 0.045, 0.92)
    overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    overlay.visible = false
    layer.add_child(overlay)
    var center := VBoxContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    center.position = Vector2(-210, -125)
    center.size = Vector2(420, 250)
    center.add_theme_constant_override("separation", 18)
    overlay.add_child(center)
    overlay_title = Label.new()
    overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    overlay_title.add_theme_font_size_override("font_size", 34)
    center.add_child(overlay_title)
    overlay_message = Label.new()
    overlay_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    overlay_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    overlay_message.add_theme_font_size_override("font_size", 18)
    center.add_child(overlay_message)
    resume_button = Button.new()
    resume_button.text = "START PURSUIT"
    resume_button.custom_minimum_size = Vector2(0, 54)
    center.add_child(resume_button)
    resume_button.pressed.connect(_resume_game)
    var restart_button := Button.new()
    restart_button.text = "RESTART RACE"
    restart_button.custom_minimum_size = Vector2(0, 54)
    center.add_child(restart_button)
    restart_button.pressed.connect(_restart_game)

func _toggle_pause() -> void:
    if game_state == "playing":
        game_state = "paused"
        _set_world_running(false)
        overlay_title.text = "PAUSED"
        overlay_message.text = "Take a breath. The police are still after you."
        resume_button.text = "CONTINUE"
        overlay.visible = true
    elif game_state == "paused":
        _resume_game()

func _resume_game() -> void:
    if game_state != "paused" and game_state != "ready":
        return
    game_state = "playing"
    resume_button.text = "CONTINUE"
    overlay.visible = false
    _set_world_running(true)

func _finish_game(escaped: bool) -> void:
    game_state = "won" if escaped else "lost"
    _set_world_running(false)
    overlay_title.text = "YOU ESCAPED!" if escaped else "BUSTED!"
    if escaped:
        overlay_message.text = "You survived the pursuit. Time: %02d:%02d" % [int(elapsed_time / 60.0), int(elapsed_time) % 60]
    else:
        overlay_message.text = "The police caught your car. Try steering earlier and keep your distance."
    overlay.visible = true
    for child in overlay.get_children():
        if child is VBoxContainer:
            child.get_child(2).visible = false

func _restart_game() -> void:
    get_tree().reload_current_scene()

func _set_world_running(running: bool) -> void:
    if is_instance_valid(player):
        player.set_physics_process(running)
    if is_instance_valid(police):
        police.set_physics_process(running)
    for node in get_tree().get_nodes_in_group("traffic"):
        node.set_physics_process(running)
