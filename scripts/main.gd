extends Node3D

var player
var police
var speed_label: Label
var distance_label: Label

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

func _process(_delta: float) -> void:
    if is_instance_valid(player) and speed_label:
        speed_label.text = "CITY PURSUIT  |  SPEED: %03d km/h" % int(player.current_speed * 3.2)
    if is_instance_valid(player) and is_instance_valid(police) and distance_label:
        distance_label.text = "ESCAPE THE POLICE  |  DISTANCE: %dm" % int(player.global_position.distance_to(police.global_position))

func _setup_input() -> void:
    _add_key("accelerate", KEY_W)
    _add_key("accelerate", KEY_UP)
    _add_key("brake", KEY_S)
    _add_key("brake", KEY_DOWN)
    _add_key("steer_left", KEY_A)
    _add_key("steer_left", KEY_LEFT)
    _add_key("steer_right", KEY_D)
    _add_key("steer_right", KEY_RIGHT)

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
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.62, 0.7, 0.82)
    env.ambient_light_energy = 0.8
    world.environment = env
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -30, 0)
    sun.light_energy = 1.1
    add_child(sun)
    _add_box(self, Vector3(0, -0.65, 0), Vector3(180, 1, 180), Color(0.12, 0.3, 0.15), true)

func _build_city() -> void:
    _add_box(self, Vector3(0, -0.05, 0), Vector3(13, 0.12, 180), Color(0.12, 0.13, 0.15), false)
    _add_box(self, Vector3(0, 0.02, 0), Vector3(0.14, 0.03, 180), Color(0.95, 0.82, 0.25), false)
    for z in range(-80, 90, 12):
        _add_box(self, Vector3(-3.2, 0.02, z), Vector3(0.12, 0.03, 5), Color(0.85, 0.85, 0.8), false)
        _add_box(self, Vector3(3.2, 0.02, z), Vector3(0.12, 0.03, 5), Color(0.85, 0.85, 0.8), false)
    for x in [-22, -15, 15, 22]:
        for z in range(-72, 80, 24):
            var h := randf_range(7.0, 20.0)
            var w := randf_range(7.0, 11.0)
            var d := randf_range(9.0, 15.0)
            var tint := Color(randf_range(0.22, 0.42), randf_range(0.25, 0.42), randf_range(0.32, 0.5))
            _add_box(self, Vector3(x, h * 0.5 - 0.1, z), Vector3(w, h, d), tint, true)

func _build_traffic() -> void:
    var lanes := [-2.5, 2.5]
    var positions := [-48.0, -72.0, -98.0, 32.0, 58.0]
    for i in range(positions.size()):
        var traffic_car := _build_car(Vector3(lanes[i % 2], 0.55, positions[i]), [Color(0.82, 0.18, 0.12), Color(0.9, 0.72, 0.12), Color(0.12, 0.62, 0.38), Color(0.65, 0.68, 0.72), Color(0.45, 0.25, 0.72)][i], false)
        traffic_car.name = "TrafficCar_%02d" % i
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
    _add_box(car, Vector3(0, 0.52, -0.25), Vector3(1.35, 0.62, 1.65), Color(0.12, 0.17, 0.22), false)
    for x in [-0.98, 0.98]:
        for z in [-1.15, 1.15]:
            var wheel := MeshInstance3D.new()
            var cylinder := CylinderMesh.new()
            cylinder.top_radius = 0.36
            cylinder.bottom_radius = 0.36
            cylinder.height = 0.22
            wheel.mesh = cylinder
            wheel.rotation_degrees.z = 90
            var wheel_mat := StandardMaterial3D.new()
            wheel_mat.albedo_color = Color(0.025, 0.025, 0.03)
            wheel.material_override = wheel_mat
            wheel.position = Vector3(x, -0.22, z)
            car.add_child(wheel)
    if is_police:
        _add_box(car, Vector3(-0.38, 0.9, -0.25), Vector3(0.32, 0.13, 0.3), Color(0.1, 0.25, 1.0), false)
        _add_box(car, Vector3(0.38, 0.9, -0.25), Vector3(0.32, 0.13, 0.3), Color(1.0, 0.08, 0.06), false)
    add_child(car)
    return car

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
    add_child(layer)
    var panel := ColorRect.new()
    panel.color = Color(0.02, 0.03, 0.05, 0.72)
    panel.position = Vector2(12, 12)
    panel.size = Vector2(480, 68)
    layer.add_child(panel)
    speed_label = Label.new()
    speed_label.position = Vector2(12, 8)
    speed_label.add_theme_font_size_override("font_size", 21)
    panel.add_child(speed_label)
    distance_label = Label.new()
    distance_label.position = Vector2(12, 38)
    distance_label.add_theme_font_size_override("font_size", 15)
    panel.add_child(distance_label)
    _touch_button(layer, "◀", Vector2(24, -105), "steer_left", false)
    _touch_button(layer, "▶", Vector2(112, -105), "steer_right", false)
    _touch_button(layer, "▲", Vector2(-105, -105), "accelerate", true)
    _touch_button(layer, "▼", Vector2(-105, -35), "brake", true)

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
