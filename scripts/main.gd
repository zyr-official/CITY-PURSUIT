extends Node3D
const BLOCK := 40.0
const RADIUS := 5
const ROAD := 12.0
const WORLD_SIZE := 400.0
var rng := RandomNumberGenerator.new()
var player
var police
var police_spawner: Node3D
var speed_label: Label
var police_label: Label
var info_label: Label
var health_label: Label
var nitro_label: Label
var fuel_label: Label
var overlay: ColorRect
var title_label: Label
var message_label: Label
var start_button: Button
var state := "ready"
var clock := 0.0
var objective_label: Label
var cash_label: Label
var service_label: Label
var service_cooldown := 0.0
var cash := 0
var mission_index := 0
var mission_elapsed := 0.0
var mission_points: Array[Vector3] = [Vector3(0,0,-70), Vector3(70,0,-70), Vector3(140,0,0), Vector3(70,0,140), Vector3(-70,0,140), Vector3(-140,0,0)]
var checkpoint_marker: MeshInstance3D
var progression: Node
var backup_police: PoliceVehicle
var special_police: PoliceVehicle
var police_helicopter: Node3D
var roadblock_cooldown := 0.0
var mission_titles: Array[String] = ["FIRST RUN","DOWNTOWN DELIVERY","POLICE ROADBLOCK","NIGHT SHIFT","HIGHWAY ESCAPE","FINAL GETAWAY"]
var sky_material: ProceduralSkyMaterial
var sun_light: DirectionalLight3D
var world_environment: WorldEnvironment
var graphics_high := true
var graphics_button: Button
var asphalt_material: ShaderMaterial
var static_world_body: StaticBody3D
var _box_mesh_cache: Dictionary = {}
var _box_material_cache: Dictionary = {}
var _box_shape_cache: Dictionary = {}
var _flat_material_cache: Dictionary = {}
var _tree_sphere_mesh: SphereMesh
var _tree_trunk_mesh: CylinderMesh
var _tree_branch_mesh: CylinderMesh
var _tree_fir_meshes: Array[Mesh] = []
var day_clock := 0.0
var escape_timer := 0.0
var wanted_heat := 0.0
var run_started := false
var run_start_cash := 0
var run_distance := 0.0
var run_peak_speed := 0.0
var run_peak_wanted := 0
var run_checkpoints := 0
var run_collisions := 0
var last_run_position := Vector3.ZERO
var last_damage_level := 0
var fps_sample_time := 0.0
var fps_sample_total := 0.0
var fps_sample_frames := 0
var auto_quality := true
var garage_menu_button: Button
var quality_menu_button: Button

func _ready() -> void:
    rng.randomize()
    # One shared static body keeps hundreds of city collision shapes out of
    # hundreds of separate physics bodies on mobile devices.
    static_world_body = StaticBody3D.new()
    static_world_body.name = "WorldStaticCollision"
    add_child(static_world_body)
    _input_setup()
    _environment()
    await get_tree().process_frame
    _make_asphalt_material()
    _city()
    await get_tree().process_frame
    _street_details()
    _road_signs_and_signals()
    await get_tree().process_frame
    _toy_landmarks()
    await get_tree().process_frame
    # Populate sidewalks with the dedicated 3D street-prop library.
    var street_props := Node3D.new()
    street_props.name = "StreetProps"
    street_props.set_script(load("res://scripts/city_props.gd"))
    add_child(street_props)
    street_props.call("build", self)
    await get_tree().process_frame
    _apply_mobile_visibility_budget()
    _vehicles()
    _mission_setup()
    _camera()
    _hud()
    progression = Node.new()
    progression.set_script(load("res://scripts/progression.gd"))
    add_child(progression)
    progression.setup(self, player, get_node("HUD"))
    var pickups := Node3D.new()
    pickups.name = "WorldPickups"
    pickups.add_to_group("world_pickups")
    pickups.set_script(load("res://scripts/pickups.gd"))
    add_child(pickups)
    pickups.call("setup", self, player)
    _menu()
    _pause_world(true)
    # Start on the highest complete preset on every device. The adaptive
    # monitor can step down only when sustained frame rate requires it.
    graphics_high = true
    _apply_graphics_quality()
    title_label.text = "CITY PURSUIT"
    message_label.text = "OPEN WORLD  •  HIGH-SPEED CHASES\nBuild your garage. Escape the patrol. Own the streets."
    start_button.text = "START CHASE"
    if is_instance_valid(garage_menu_button):
        garage_menu_button.text = "VEHICLE COLLECTION"
    overlay.visible = true


func _apply_mobile_visibility_budget() -> void:
    if not OS.has_feature("mobile"):
        return
    # Keep the road network and large building silhouettes visible, but stop
    # drawing tiny street clutter once it is outside the useful chase-camera range.
    var hidden_meshes := 0
    for node in find_children("*", "MeshInstance3D", true, false):
        var mesh_instance := node as MeshInstance3D
        if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null:
            continue
        var bounds := mesh_instance.mesh.get_aabb()
        var largest_axis := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
        if largest_axis <= 12.0:
            # Small street props stay shadow-free to protect mobile frame time,
            # while the high preset keeps them visible farther into the city.
            mesh_instance.visibility_range_end = 220.0 if graphics_high else 145.0
            mesh_instance.visibility_range_end_margin = 14.0 if graphics_high else 10.0
            mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            hidden_meshes += 1
    print("Mobile visibility budget applied to ", hidden_meshes, " small meshes.")

func _process(delta: float) -> void:
    _quality_monitor(delta)
    if state != "playing": return
    clock += delta
    _day_night(delta)
    var current_pos: Vector3 = player.global_position
    var dx := absf(current_pos.x - last_run_position.x)
    var dz := absf(current_pos.z - last_run_position.z)
    dx = minf(dx, WORLD_SIZE - minf(dx, WORLD_SIZE))
    dz = minf(dz, WORLD_SIZE - minf(dz, WORLD_SIZE))
    run_distance += Vector2(dx, dz).length()
    last_run_position = current_pos
    run_peak_speed = maxf(run_peak_speed, absf(player.current_speed) * 3.6)
    if player.damage_level > last_damage_level:
        run_collisions += player.damage_level - last_damage_level
        last_damage_level = player.damage_level
    speed_label.text = "%03d KM/H" % int(player.current_speed * 3.6)
    health_label.text = "CAR %d%%" % int(player.health)
    nitro_label.text = "NITRO %d%%" % int(player.nitro)
    fuel_label.text = "FUEL %d%%" % int(player.fuel)
    _mission_tick()
    # Distance must respect the wrapped world seam, otherwise the HUD and
    # escape logic think a nearby police car is 560m away after a wrap.
    var d: float = _wrapped_distance(player.global_position, police.global_position)
    if d > 160.0:
        escape_timer += delta
        if escape_timer >= 8.0:
            police.target = null
    elif d < 125.0:
        escape_timer = 0.0
        police.target = player
    police_label.text = "POLICE %dm" % int(d)
    # Heat rises during close pursuit, especially at high speed, and fades
    # gradually after the player creates distance instead of instantly resetting.
    if d < 120.0:
        wanted_heat = minf(100.0, wanted_heat + delta * (0.9 + maxf(player.current_speed, 0.0) * 0.045))
    else:
        wanted_heat = maxf(0.0, wanted_heat - delta * 0.32)
    if player.health < 55.0 and d < 170.0:
        wanted_heat = minf(100.0, wanted_heat + delta * 0.25)
    var stars := 0
    if wanted_heat > 1.0 or d < 150.0: stars = 1
    if wanted_heat > 13.0 or d < 65.0: stars = 2
    if wanted_heat > 30.0 or d < 28.0: stars = 3
    if wanted_heat > 62.0: stars = 4
    run_peak_wanted = maxi(run_peak_wanted, stars)
    info_label.text = ("POLICE LOST" if stars == 0 else "WANTED " + "★".repeat(stars)) + "   %02d:%02d" % [int(clock / 60.0), int(clock) % 60]
    _update_backup_police(stars)
    _update_helicopter(stars, delta)
    _update_roadblock(stars, delta)
    cash_label.text = "$ %d" % cash
    _service_station_tick(delta)
    if d < 3.4 or player.health <= 0.0:
        state = "busted"
        _pause_world(true)
        _show_chase_results("BUSTED")

func _update_backup_police(stars: int) -> void:
    # Police units are acquired/released through the shared bounded pool.
    if stars < 2:
        if is_instance_valid(backup_police):
            police_spawner.call("despawn_vehicle", backup_police)
            backup_police = null
        if is_instance_valid(special_police):
            police_spawner.call("despawn_vehicle", special_police)
            special_police = null
        return

    if not is_instance_valid(backup_police) and is_instance_valid(player):
        var forward: Vector3 = -player.global_transform.basis.z
        var side: Vector3 = player.global_transform.basis.x
        var spawn: Vector3 = player.global_position + forward * 52.0 + side * 9.0
        spawn.y = 0.03
        spawn.x = wrapf(spawn.x + WORLD_SIZE * 0.5, 0.0, WORLD_SIZE) - WORLD_SIZE * 0.5
        spawn.z = wrapf(spawn.z + WORLD_SIZE * 0.5, 0.0, WORLD_SIZE) - WORLD_SIZE * 0.5
        backup_police = police_spawner.call("spawn_vehicle", spawn, player, "flanker") as PoliceVehicle
        if is_instance_valid(backup_police):
            backup_police.name = "BackupPolice"
    elif is_instance_valid(backup_police):
        backup_police.set_target(player)
        backup_police.max_speed = 32.0 if stars >= 3 else 27.0
        backup_police.set_pursuit_mode("flanker")

    if stars >= 3 and not is_instance_valid(special_police):
        var forward: Vector3 = -player.global_transform.basis.z
        var spawn: Vector3 = player.global_position - forward * 42.0
        spawn.y = 0.03
        spawn.x = wrapf(spawn.x + WORLD_SIZE * 0.5, 0.0, WORLD_SIZE) - WORLD_SIZE * 0.5
        spawn.z = wrapf(spawn.z + WORLD_SIZE * 0.5, 0.0, WORLD_SIZE) - WORLD_SIZE * 0.5
        special_police = police_spawner.call("spawn_vehicle", spawn, player, "blocker") as PoliceVehicle
        if is_instance_valid(special_police):
            special_police.scale = Vector3(1.12, 1.06, 1.12)
            special_police.name = "HeavyPoliceUnit"
            special_police.max_speed = 25.0
    elif stars < 3 and is_instance_valid(special_police):
        police_spawner.call("despawn_vehicle", special_police)
        special_police = null

func _update_helicopter(stars: int, delta: float) -> void:
    if stars >= 3 and not is_instance_valid(police_helicopter):
        police_helicopter = Node3D.new()
        police_helicopter.name = "PoliceHelicopter"
        police_helicopter.set_script(load("res://scripts/helicopter.gd"))
        add_child(police_helicopter)
        police_helicopter.set("target", player)
    elif stars < 3 and is_instance_valid(police_helicopter):
        police_helicopter.queue_free()
        police_helicopter = null

func _update_roadblock(stars: int, delta: float) -> void:
    roadblock_cooldown = maxf(0.0, roadblock_cooldown - delta)
    if stars < 3 or roadblock_cooldown > 0.0 or not is_instance_valid(player):
        return
    roadblock_cooldown = 28.0
    var forward: Vector3 = -player.global_transform.basis.z
    var side: Vector3 = player.global_transform.basis.x
    var center: Vector3 = player.global_position + forward * 48.0
    center.y = 0.0
    var root := Node3D.new()
    root.name = "TemporaryPoliceRoadblock"
    root.position = center
    root.rotation.y = player.rotation.y
    add_child(root)
    for i in range(3):
        var barrier := StaticBody3D.new()
        barrier.position = side * (float(i)-1.0) * 5.2
        var shape_node := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = Vector3(4.5, 1.15, 0.55)
        shape_node.shape = shape
        shape_node.position.y = 0.75
        barrier.add_child(shape_node)
        var mesh_node := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = shape.size
        mesh_node.mesh = mesh
        var material := StandardMaterial3D.new()
        material.albedo_color = Color(0.95,0.28,0.035) if i != 1 else Color(0.12,0.18,0.22)
        mesh_node.material_override = material
        mesh_node.position.y = 0.75
        barrier.add_child(mesh_node)
        root.add_child(barrier)
    var cleanup := Timer.new()
    cleanup.one_shot = true
    cleanup.wait_time = 14.0
    cleanup.timeout.connect(root.queue_free)
    root.add_child(cleanup)
    cleanup.start()


func _wrapped_distance(a: Vector3, b: Vector3) -> float:
    var dx := absf(a.x - b.x)
    var dz := absf(a.z - b.z)
    dx = minf(dx, WORLD_SIZE - minf(dx, WORLD_SIZE))
    dz = minf(dz, WORLD_SIZE - minf(dz, WORLD_SIZE))
    return Vector2(dx, dz).length()


func _input_setup() -> void:
    _key("accelerate", KEY_W); _key("accelerate", KEY_UP)
    _key("brake", KEY_S); _key("brake", KEY_DOWN)
    _key("steer_left", KEY_A); _key("steer_left", KEY_LEFT)
    _key("steer_right", KEY_D); _key("steer_right", KEY_RIGHT)
    _key("nitro", KEY_SHIFT); _key("handbrake", KEY_SPACE); _key("jump", KEY_E); _key("service", KEY_R)

func _key(action: String, key: Key) -> void:
    if not InputMap.has_action(action): InputMap.add_action(action)
    var e := InputEventKey.new()
    e.physical_keycode = key
    InputMap.action_add_event(action, e)

func _environment() -> void:
    var we := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sm := ProceduralSkyMaterial.new()
    sky_material = sm
    sm.sky_top_color = Color("#7EC8EA")
    sm.sky_horizon_color = Color("#9FD4F2")
    sm.ground_bottom_color = Color("#9FD4F2")
    sm.ground_horizon_color = Color("#9FD4F2")
    sky.sky_material = sm
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#C5D3E2")
    env.ambient_light_energy = 0.92
    # A filmic response gives the pastel city clearer highlights without
    # pushing the toy-like palette into a dark or photoreal look.
    env.tonemap_mode = Environment.TONE_MAPPER_ACES
    env.glow_enabled = false
    env.ssr_enabled = false
    env.fog_enabled = false
    env.adjustment_enabled = true
    env.adjustment_brightness = 1.015
    env.adjustment_contrast = 1.07
    env.adjustment_saturation = 1.08
    we.environment = env
    world_environment = we
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun_light = sun
    sun.rotation_degrees = Vector3(-50.0,50.0,0.0)
    sun.light_energy = 1.12
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 72.0
    sun.shadow_bias = 0.06
    sun.shadow_normal_bias = 1.0
    add_child(sun)
    _box(self,Vector3(0,-0.8,0),Vector3(400,0.8,400),Color("#8FBF56"),true)


func _make_asphalt_material() -> void:
    asphalt_material = null


func _road_box(p: Vector3, s: Vector3) -> void:
    _box(self,p,s,Color("#3A4150"),true)


func _city() -> void:
    var palette: Array[Color] = [Color("#C4554A"),Color("#E6D5C3"),Color("#6E8CA0"),Color("#F3E6D4"),Color("#3E6E73")]
    for i in range(-RADIUS,RADIUS+1):
        var road_at := float(i)*BLOCK
        _road_box(Vector3(road_at,-0.12,0),Vector3(ROAD,0.22,400))
        _road_box(Vector3(0,-0.12,road_at),Vector3(400,0.22,ROAD))
        for side in [-1.0,1.0]:
            _box(self,Vector3(road_at+side*7.6,0.02,0),Vector3(3.2,0.18,400),Color("#8E95A3"),false)
            _box(self,Vector3(0,0.02,road_at+side*7.6),Vector3(400,0.18,3.2),Color("#8E95A3"),false)
            _box(self,Vector3(road_at+side*5.95,0.12,0),Vector3(0.16,0.16,400),Color("#B7BBC3"),false)
            _box(self,Vector3(0,0.12,road_at+side*5.95),Vector3(400,0.16,0.16),Color("#B7BBC3"),false)
        for seg in range(-8,9):
            var along := float(seg)*24.0+12.0
            _box(self,Vector3(road_at,0.025,along),Vector3(0.18,0.035,9.0),Color("#F4F4EF"),false)
            _box(self,Vector3(along,0.025,road_at),Vector3(9.0,0.035,0.18),Color("#F4F4EF"),false)
        for side in [-1.0,1.0]:
            for bar in range(5):
                var off := -4.4 + float(bar) * 2.2
                # Zebra crossings sit inside the asphalt at each approach,
                # not on the sidewalk beyond the curb.
                _box(self,Vector3(road_at+off,0.045,road_at+side*4.55),Vector3(1.45,0.05,0.42),Color("#F4F4EF"),false)
                _box(self,Vector3(road_at+side*4.55,0.045,road_at+off),Vector3(0.42,0.05,1.45),Color("#F4F4EF"),false)
            _box(self,Vector3(road_at,0.052,road_at+side*5.45),Vector3(10.2,0.055,0.22),Color("#F2C14E"),false)
            _box(self,Vector3(road_at+side*5.45,0.052,road_at),Vector3(0.22,0.055,10.2),Color("#F2C14E"),false)
    for bx in range(-RADIUS,RADIUS):
        for bz in range(-RADIUS,RADIUS):
            var cx := float(bx)*BLOCK+20.0
            var cz := float(bz)*BLOCK+20.0
            # Give each neighborhood a distinct but cohesive toy-city palette.
            var suburban_block: bool = abs(bx) >= 3 or abs(bz) >= 3
            var district_palette: Array[Color]
            if suburban_block:
                district_palette = [Color("#E8D8BD"), Color("#C97861"), Color("#9BB9A4"), Color("#E6C98F"), Color("#8FA7B8")]
            elif abs(bx) <= 1 and abs(bz) <= 1:
                district_palette = [Color("#6E8CA0"), Color("#3E6E73"), Color("#C4554A"), Color("#D9B58B"), Color("#F3E6D4")]
            else:
                district_palette = [Color("#C7B7A2"), Color("#7F9AA8"), Color("#B96C5C"), Color("#D9D0BE"), Color("#6F8880")]
            # Several outer blocks become pocket parks instead of repeating
            # the same four-building pattern across the entire suburb.
            var park_block: bool = suburban_block and posmod(bx * 3 + bz * 5, 7) == 0
            if park_block:
                _box(self,Vector3(cx,0.045,cz),Vector3(26.0,0.09,26.0),Color("#78A96A"),false)
                _box(self,Vector3(cx,0.10,cz),Vector3(2.2,0.06,25.0),Color("#D7C8A7"),false)
                _box(self,Vector3(cx,0.10,cz),Vector3(25.0,0.06,2.2),Color("#D7C8A7"),false)
                _box(self,Vector3(cx-7.5,0.16,cz-7.5),Vector3(3.2,0.32,1.1),Color("#8B6242"),false)
                _box(self,Vector3(cx+7.5,0.16,cz+7.5),Vector3(3.2,0.32,1.1),Color("#8B6242"),false)
                var fountain := MeshInstance3D.new()
                var fountain_mesh := CylinderMesh.new()
                fountain_mesh.top_radius = 1.15
                fountain_mesh.bottom_radius = 1.45
                fountain_mesh.height = 0.65
                fountain_mesh.radial_segments = 10
                fountain.mesh = fountain_mesh
                fountain.position = Vector3(cx,0.38,cz)
                fountain.material_override = _flat_material(Color("#8EABB4"))
                add_child(fountain)
                for park_tree in [Vector3(-10,0,-10),Vector3(10,0,-10),Vector3(-10,0,10),Vector3(10,0,10)]:
                    _tree(Vector3(cx+park_tree.x,0,cz+park_tree.z))
                continue
            for sx in [-1.0,1.0]:
                for sz in [-1.0,1.0]:
                    var w := rng.randf_range(8.5,10.0)
                    var d := rng.randf_range(10.0,13.0)
                    var floors := rng.randi_range(1,3) if suburban_block else rng.randi_range(3,5)
                    if not suburban_block and rng.randf() > 0.96:
                        floors = 6
                    var h := float(floors)*3.1
                    var pos := Vector3(cx+sx*14.0,h*0.5,cz+sz*14.0)
                    _stylized_building(pos,Vector3(w,h,d),district_palette[rng.randi_range(0,district_palette.size()-1)])
            if (bx+bz)%3==0:
                _box(self,Vector3(cx,0.02,cz),Vector3(8.0,0.06,22.0),Color("#343B49"),false)
            for side in [-1.0,1.0]:
                _tree(Vector3(cx+side*10.5,0,cz-12.0))
                _tree(Vector3(cx+side*15.0,0,cz+12.0))
    for axis in range(-RADIUS,RADIUS+1):
        var street := float(axis)*BLOCK
        for k in range(-8,9,2):
            var along := float(k)*12.0
            _lamp(Vector3(street+8.8,0,along))
            _lamp(Vector3(along,0,street-8.8))


func _street_details() -> void:
    for ix in range(-RADIUS,RADIUS+1):
        for iz in range(-RADIUS,RADIUS+1):
            var cx := float(ix)*BLOCK
            var cz := float(iz)*BLOCK
            for side in [-1.0,1.0]:
                _box(self,Vector3(cx+side*8.9,0.19,cz),Vector3(0.22,0.12,12.0),Color("#B7BBC3"),false)
                _box(self,Vector3(cx,0.19,cz+side*8.9),Vector3(12.0,0.12,0.22),Color("#B7BBC3"),false)


func _road_signs_and_signals() -> void:
    # Add a restrained set of readable street furniture at alternating
    # intersections so the city feels navigable without overwhelming mobile GPUs.
    var pole_mat := Color("#303846")
    var housing_mat := Color("#202A35")
    var red_mat := Color("#E94B45")
    var amber_mat := Color("#F2C14E")
    var green_mat := Color("#69B96B")
    for ix in range(-RADIUS, RADIUS + 1, 2):
        for iz in range(-RADIUS, RADIUS + 1, 2):
            var cx := float(ix) * BLOCK
            var cz := float(iz) * BLOCK
            var pole_x := cx + 8.45
            var pole_z := cz + 8.45
            _box(self, Vector3(pole_x, 2.25, pole_z), Vector3(0.16, 4.5, 0.16), pole_mat, false)
            _box(self, Vector3(pole_x - 1.0, 4.35, pole_z), Vector3(2.0, 0.14, 0.14), pole_mat, false)
            _box(self, Vector3(pole_x - 1.72, 4.0, pole_z), Vector3(0.48, 1.05, 0.38), housing_mat, false)
            _box(self, Vector3(pole_x - 1.72, 4.32, pole_z + 0.205), Vector3(0.22, 0.22, 0.045), red_mat, false)
            _box(self, Vector3(pole_x - 1.72, 4.0, pole_z + 0.205), Vector3(0.22, 0.22, 0.045), amber_mat, false)
            _box(self, Vector3(pole_x - 1.72, 3.68, pole_z + 0.205), Vector3(0.22, 0.22, 0.045), green_mat, false)
            # A blue street-name blade on the same corner post.
            _box(self, Vector3(pole_x + 0.52, 2.95, pole_z), Vector3(1.35, 0.34, 0.12), Color("#477FA8"), false)
            _box(self, Vector3(pole_x + 0.52, 2.95, pole_z + 0.075), Vector3(0.82, 0.045, 0.025), Color("#F4F4EF"), false)
    # A few speed-limit signs along the outer avenues.
    for axis in range(-RADIUS, RADIUS + 1, 2):
        var along := float(axis) * BLOCK + 12.0
        var sx := float(axis) * BLOCK - 8.7
        _box(self, Vector3(sx, 1.45, along), Vector3(0.12, 2.9, 0.12), pole_mat, false)
        _box(self, Vector3(sx, 2.65, along), Vector3(0.78, 0.78, 0.12), Color("#F4F4EF"), false)
        _box(self, Vector3(sx, 2.65, along + 0.075), Vector3(0.58, 0.58, 0.025), Color("#C4554A"), false)


func _building_box(p: Vector3, size: Vector3, tint: Color) -> void:
    _box(self,p,size,tint,true)

func _stylized_building(p: Vector3, s: Vector3, tint: Color) -> void:
    # Each block gets a different architectural silhouette rather than a row
    # of identical cubes: pitched roofs, corner turrets, balconies and shops.
    _building_box(p,s,tint)
    var variant := rng.randi_range(0,4)
    var roof := tint.darkened(0.16)
    var top := p.y + s.y * 0.5
    var front := p.z + s.z * 0.5
    var side := p.x + s.x * 0.5
    var floors := maxi(1,roundi(s.y/3.1))

    if variant == 0:
        var gable := MeshInstance3D.new()
        var gable_mesh := PrismMesh.new()
        gable_mesh.size = Vector3(s.x + 1.0, 2.2, s.z + 1.0)
        gable.mesh = gable_mesh
        gable.position = p + Vector3(0, s.y * 0.5 + 1.05, 0)
        gable.material_override = _flat_material(roof)
        add_child(gable)
        # Small detached-home details: porch canopy, supports and chimney.
        if s.y <= 9.5:
            _box(self,p+Vector3(0,-s.y*0.5+1.95,front+1.05),Vector3(s.x*0.82,0.16,1.9),roof,false)
            for porch_x in [-s.x*0.34,s.x*0.34]:
                _box(self,p+Vector3(porch_x,-s.y*0.5+1.0,front+1.72),Vector3(0.13,2.0,0.13),Color("#E6D5C3"),false)
            _box(self,p+Vector3(s.x*0.28,s.y*0.5+1.45,-s.z*0.18),Vector3(0.65,2.9,0.65),Color("#A96B50"),false)
    elif variant == 1:
        var tower := MeshInstance3D.new()
        var tower_mesh := CylinderMesh.new()
        tower_mesh.top_radius = 1.55
        tower_mesh.bottom_radius = 1.8
        tower_mesh.height = s.y + 1.7
        tower_mesh.radial_segments = 10
        tower.mesh = tower_mesh
        tower.position = p + Vector3(-s.x * 0.38, 0.0, -s.z * 0.34)
        tower.material_override = _flat_material(tint.lightened(0.08))
        add_child(tower)
        var cap := MeshInstance3D.new()
        var cap_mesh := CylinderMesh.new()
        cap_mesh.top_radius = 0.0
        cap_mesh.bottom_radius = 2.0
        cap_mesh.height = 1.35
        cap_mesh.radial_segments = 10
        cap.mesh = cap_mesh
        cap.position = p + Vector3(-s.x * 0.38, s.y * 0.5 + 2.15, -s.z * 0.34)
        cap.material_override = _flat_material(roof)
        add_child(cap)
    else:
        _box(self,p+Vector3(0,top+0.18,0),Vector3(s.x+0.5,0.36,s.z+0.5),roof,false)
        for edge in [-1.0,1.0]:
            _box(self,p+Vector3(edge*(s.x*0.5+0.12),top+0.48,0),Vector3(0.18,0.6,s.z+0.55),roof,false)
        _box(self,p+Vector3(0,top+0.48,-s.z*0.5-0.12),Vector3(s.x+0.55,0.6,0.18),roof,false)

    # Recessed-looking window bays, lintels and occasional balconies.
    for floor in range(floors):
        var wy := p.y - s.y * 0.5 + 1.9 + float(floor) * 3.1
        for column in range(2):
            var wx := -s.x * 0.27 + float(column) * s.x * 0.54
            var glass := Color("#B9D9E7") if (floor + column + variant) % 3 != 0 else Color("#526D7B")
            _box(self,p+Vector3(wx,wy,front+0.045),Vector3(1.3,1.18,0.075),glass,false)
            _box(self,p+Vector3(wx,wy+0.67,front+0.09),Vector3(1.42,0.09,0.12),roof.lightened(0.12),false)
            _box(self,p+Vector3(side+0.045,wy,wx),Vector3(0.075,1.18,1.3),glass,false)
        if variant == 2 and floor > 0 and floor % 2 == 1:
            var balcony_z := front + 0.72
            _box(self,p+Vector3(0,wy-0.72,balcony_z),Vector3(s.x*0.72,0.14,1.1),roof,false)
            _box(self,p+Vector3(0,wy-0.18,balcony_z+0.48),Vector3(s.x*0.72,0.12,0.1),Color("#D7E0E2"),false)
            for rail_x in [-s.x*0.32,-s.x*0.16,0.0,s.x*0.16,s.x*0.32]:
                _box(self,p+Vector3(rail_x,wy-0.45,balcony_z+0.48),Vector3(0.055,0.55,0.055),Color("#D7E0E2"),false)

    # Ground-floor shopfront with display glazing and a legible sign.
    var ground_y := p.y - s.y * 0.5 + 1.45
    if variant == 3 or rng.randf() > 0.48:
        _box(self,p+Vector3(0,ground_y,front+0.07),Vector3(s.x*0.68,1.85,0.09),Color("#315363"),false)
        _box(self,p+Vector3(-s.x*0.19,ground_y,front+0.13),Vector3(s.x*0.27,1.58,0.035),Color("#9BC8D1"),false)
        _box(self,p+Vector3(s.x*0.19,ground_y,front+0.13),Vector3(s.x*0.27,1.58,0.035),Color("#9BC8D1"),false)
        var awning_color: Color = [Color("#F2C14E"),Color("#C4554A"),Color("#3E6E73"),Color("#E6D5C3")][rng.randi_range(0,3)]
        _box(self,p+Vector3(0,ground_y+1.18,front+0.52),Vector3(s.x*0.9,0.18,1.0),awning_color,false)
        for stripe in range(5):
            var stripe_x := -s.x*0.38 + float(stripe)*s.x*0.19
            _box(self,p+Vector3(stripe_x,ground_y+1.18,front+0.55),Vector3(0.09,0.2,1.02),Color("#F4E9D7"),false)
        var sign := Label3D.new()
        var shop_names := ["MARKET","GARAGE","CAFE","PIZZA","AUTO"]
        sign.text = shop_names[rng.randi_range(0,shop_names.size()-1)]
        sign.font_size = 30
        sign.pixel_size = 0.012
        sign.position = p + Vector3(0,ground_y+2.25,front+0.18)
        sign.modulate = Color("#FFF4D8")
        sign.outline_size = 5
        add_child(sign)
    else:
        _box(self,p+Vector3(-s.x*0.22,ground_y,front+0.08),Vector3(1.15,2.1,0.1),tint.darkened(0.38),false)
        _box(self,p+Vector3(s.x*0.25,ground_y+0.15,front+0.08),Vector3(1.05,1.65,0.1),Color("#8FB7C5"),false)

    # Roof equipment and external details break the skyline and silhouette.
    if variant == 4:
        for unit in range(2):
            _box(self,p+Vector3(-s.x*0.22+float(unit)*s.x*0.44,top+0.78,-s.z*0.18),Vector3(1.6,1.1,1.45),Color("#AEB8BA"),false)
            _box(self,p+Vector3(-s.x*0.22+float(unit)*s.x*0.44,top+1.36,-s.z*0.18),Vector3(1.72,0.08,1.55),Color("#66747A"),false)
    if variant == 1:
        var balcony_ring := MeshInstance3D.new()
        var ring_mesh := TorusMesh.new()
        ring_mesh.inner_radius = 1.72
        ring_mesh.outer_radius = 1.9
        ring_mesh.rings = 8
        ring_mesh.ring_segments = 18
        balcony_ring.mesh = ring_mesh
        balcony_ring.position = p + Vector3(-s.x*0.38,0.2,-s.z*0.34)
        balcony_ring.material_override = _flat_material(Color("#D7E0E2"))
        add_child(balcony_ring)


func _tree(p: Vector3) -> void:
    if _tree_trunk_mesh == null:
        _tree_trunk_mesh = CylinderMesh.new()
        _tree_trunk_mesh.top_radius = 0.16
        _tree_trunk_mesh.bottom_radius = 0.24
        _tree_trunk_mesh.height = 1.45
        _tree_trunk_mesh.radial_segments = 6
    if _tree_sphere_mesh == null:
        _tree_sphere_mesh = SphereMesh.new()
        _tree_sphere_mesh.radial_segments = 7
        _tree_sphere_mesh.rings = 4
    if _tree_branch_mesh == null:
        _tree_branch_mesh = CylinderMesh.new()
        _tree_branch_mesh.top_radius = 0.07
        _tree_branch_mesh.bottom_radius = 0.12
        _tree_branch_mesh.height = 2.0
        _tree_branch_mesh.radial_segments = 5
    if _tree_fir_meshes.is_empty():
        for layer in range(3):
            var fir := CylinderMesh.new()
            fir.top_radius = 0.0
            fir.bottom_radius = 1.25 - float(layer) * 0.2
            fir.height = 2.15
            fir.radial_segments = 7
            _tree_fir_meshes.append(fir)
    var trunk := MeshInstance3D.new()
    trunk.mesh = _tree_trunk_mesh
    trunk.position = p + Vector3(0,0.72,0)
    trunk.material_override = _flat_material(Color("#8B6242"))
    add_child(trunk)

    var kind := rng.randi_range(0,2)
    if kind == 0:
        # Compact fir trees with layered, offset crowns.
        for layer in range(3):
            var crown := MeshInstance3D.new()
            crown.mesh = _tree_fir_meshes[layer]
            crown.position = p + Vector3(0,1.9 + float(layer)*1.0,0)
            crown.material_override = _flat_material(Color("#6FA84A") if layer % 2 == 0 else Color("#8FBF56"))
            add_child(crown)
    elif kind == 1:
        # Broad-leaf trees use clustered crowns instead of a single cone.
        var greens := [Color("#4F8B3E"),Color("#6FA84A"),Color("#8FBF56")]
        for i in range(4):
            var angle := TAU * float(i) / 4.0
            var crown := MeshInstance3D.new()
            crown.mesh = _tree_sphere_mesh
            crown.position = p + Vector3(cos(angle)*0.62,3.35 + (0.18 if i%2==0 else 0.0),sin(angle)*0.62)
            crown.scale = Vector3(0.9,0.88,0.9)
            crown.material_override = _flat_material(greens[i%greens.size()])
            add_child(crown)
        var center_crown := MeshInstance3D.new()
        center_crown.mesh = _tree_sphere_mesh
        center_crown.position = p + Vector3(0,3.8,0)
        center_crown.scale = Vector3(0.95,0.9,0.95)
        center_crown.material_override = _flat_material(Color("#6FA84A"))
        add_child(center_crown)
    else:
        # A low umbrella canopy gives residential streets a third silhouette.
        var branch_mat := _flat_material(Color("#8B6242"))
        for i in range(3):
            var branch := MeshInstance3D.new()
            branch.mesh = _tree_branch_mesh
            var angle := TAU * float(i) / 3.0
            branch.position = p + Vector3(cos(angle)*0.55,2.25,sin(angle)*0.55)
            branch.rotation.z = cos(angle)*deg_to_rad(28.0)
            branch.rotation.x = sin(angle)*deg_to_rad(28.0)
            branch.material_override = branch_mat
            add_child(branch)
        for i in range(3):
            var crown := MeshInstance3D.new()
            crown.mesh = _tree_sphere_mesh
            var angle := TAU * float(i) / 3.0
            crown.position = p + Vector3(cos(angle)*1.05,3.35,sin(angle)*1.05)
            crown.scale = Vector3(0.9,0.72,0.9)
            crown.material_override = _flat_material(Color("#75A94C") if i%2==0 else Color("#8FBF56"))
            add_child(crown)


func _lamp(p: Vector3) -> void:
    _box(self,p+Vector3(0,2.25,0),Vector3(0.12,4.5,0.12),Color("#303846"),false)
    _box(self,p+Vector3(0.55,4.35,0),Vector3(1.15,0.10,0.12),Color("#303846"),false)
    var bulb := StandardMaterial3D.new()
    bulb.albedo_color=Color.WHITE
    bulb.emission_enabled=true
    bulb.emission=Color.WHITE*0.65
    _box_mat(self,p+Vector3(1.02,4.25,0),Vector3(0.38,0.18,0.32),bulb)


func _toy_landmarks() -> void:
    var deck := Color("#596273")
    var rail := Color("#AAB4C2")
    for item in [[Vector3(0,6,-120),Vector3(240,0.8,10)],[Vector3(0,6,120),Vector3(240,0.8,10)],[Vector3(-120,6,0),Vector3(10,0.8,240)],[Vector3(120,6,0),Vector3(10,0.8,240)]]:
        _box(self,item[0],item[1],deck,true)
    for side in [-1.0,1.0]:
        for z in [-120.0,120.0]: _box(self,Vector3(0,6.85,z+side*4.8),Vector3(240,0.9,0.35),rail,true)
        for x in [-120.0,120.0]: _box(self,Vector3(x+side*4.8,6.85,0),Vector3(0.35,0.9,240),rail,true)
    for x in range(-120,121,40):
        for z in [-120.0,120.0]: _box(self,Vector3(float(x),2.8,z),Vector3(1.6,5.6,1.6),Color("#8994A4"),true)
    for z in range(-80,81,40):
        for x in [-120.0,120.0]: _box(self,Vector3(x,2.8,float(z)),Vector3(1.6,5.6,1.6),Color("#8994A4"),true)
    var ramp_a := _box(self,Vector3(-120,3,-18),Vector3(10,0.7,34),deck,true)
    ramp_a.rotation.x=deg_to_rad(-10)
    var ramp_b := _box(self,Vector3(120,3,18),Vector3(10,0.7,34),deck,true)
    ramp_b.rotation.x=deg_to_rad(10)
    for center in [Vector3(-60,0,60),Vector3(60,0,-60)]:
        var plaza := MeshInstance3D.new()
        var disc := CylinderMesh.new()
        disc.top_radius=18
        disc.bottom_radius=18
        disc.height=0.12
        disc.radial_segments=24
        plaza.mesh=disc
        plaza.position=center+Vector3(0,0.08,0)
        plaza.material_override=_flat_material(Color("#3A4150"))
        add_child(plaza)
        for radius in [3.2,2.2,1.2]:
            var tier := MeshInstance3D.new()
            var cyl := CylinderMesh.new()
            cyl.top_radius=radius
            cyl.bottom_radius=radius+0.35
            cyl.height=0.55
            cyl.radial_segments=10
            tier.mesh=cyl
            tier.position=center+Vector3(0,0.35+radius*0.25,0)
            tier.material_override=_flat_material(Color("#8E95A3"))
            add_child(tier)
    _box(self,Vector3(158,0.08,158),Vector3(30,0.16,24),Color("#596273"),true)
    for i in range(6): _box(self,Vector3(146+float(i)*4.8,0.18,158),Vector3(0.14,0.04,19),Color("#F4F4EF"),false)
    # Repair and refuel bay retained at the service location.
    _box(self,Vector3(-185,0.08,175),Vector3(25,0.16,20),Color("#8E95A3"),true)
    _box(self,Vector3(-185,3.8,179),Vector3(25,0.35,9),Color("#3E6E73"),false)
    for x in [-195.0,-185.0,-175.0]:
        _box(self,Vector3(x,1.9,179),Vector3(0.35,3.8,0.35),Color("#596273"),true)
    _box(self,Vector3(-185,4.05,179),Vector3(21,0.12,6),Color("#F2C14E"),false)

func _vehicles() -> void:
    player=_car(Vector3(-4.2,0.03,24),Color(0.025,0.28,0.9),false,"rally_hatchback_caldeira.glb","res://scripts/car.gd")
    player.name="PlayerCar"
    player.add_to_group("player_vehicle")
    player.call("enable_player_effects")
    player.set("handling_profile", "sport")
    var engine_audio := AudioStreamPlayer3D.new()
    engine_audio.name = "EngineAudio"
    engine_audio.set_script(load("res://scripts/engine_audio.gd"))
    engine_audio.set("target", player)
    player.add_child(engine_audio)
    _add_player_headlights(player)
    # Dedicated imported police scene; the spawner owns a bounded ObjectPool.
    police_spawner = Node3D.new()
    police_spawner.name = "PoliceSpawner"
    police_spawner.set_script(load("res://scripts/police/police_spawner.gd"))
    add_child(police_spawner)
    police = police_spawner.call("spawn_vehicle", Vector3(4.2, 0.03, 48.0), player, "interceptor") as PoliceVehicle
    if is_instance_valid(police):
        police.name = "PoliceCar"
    var colors: Array[Color]=[Color(0.7,0.12,0.08),Color(0.85,0.65,0.1),Color(0.1,0.45,0.3),Color(0.65,0.68,0.72),Color(0.3,0.2,0.5),Color(0.08,0.1,0.12),Color(0.9,0.88,0.78),Color(0.12,0.32,0.68)]
    var traffic_count := 8 if OS.has_feature("mobile") else 16
    for i in range(traffic_count):
        var horizontal:=i%2==0
        var road:=float(rng.randi_range(-RADIUS,RADIUS))*BLOCK
        var lane:=rng.randf_range(-3.2,3.2)
        var pos: Vector3
        var dir: Vector3
        if horizontal:
            pos=Vector3(rng.randf_range(-190,190),0.03,road+lane)
            dir=Vector3.RIGHT if i%4==0 else Vector3.LEFT
        else:
            pos=Vector3(road+lane,0.03,rng.randf_range(-190,190))
            dir=Vector3.FORWARD if i%4==1 else Vector3.BACK
        # Reuse the six detailed glTF vehicle assets for moving traffic instead of box-built placeholders.
        var model_names: Array[String] = [
            "rally_coupe_brasa.glb",
            "rally_hatchback_caldeira.glb",
            "rally_hatchback_faisca.glb",
            "rally_sedan_candeia.glb",
            "street_coupe_dengo.glb",
            "street_hatchback_bombom.glb"
        ]
        var traffic_model: String = model_names[rng.randi_range(0,model_names.size()-1)]
        var t:=_car(pos,colors[i%colors.size()],false,traffic_model,"res://scripts/traffic_car.gd")
        t.add_to_group("traffic")
        t.travel_direction=dir
        t.cruise_speed=rng.randf_range(8,14)

    # Parked vehicles make the sidewalks and curb lanes feel inhabited.
    # Keep a deliberately small fixed set so low-end Android devices stay smooth.
    var parked_slots: Array[Vector3] = [
        Vector3(-9.8,0.03,-185.0),
        Vector3(9.8,0.03,-145.0),
        Vector3(-9.8,0.03,145.0),
        Vector3(9.8,0.03,185.0),
        Vector3(-185.0,0.03,-9.8),
        Vector3(-145.0,0.03,9.8),
        Vector3(145.0,0.03,-9.8),
        Vector3(185.0,0.03,9.8)
    ]
    var parked_colors: Array[Color] = [
        Color(0.82,0.12,0.07), Color(0.08,0.12,0.16),
        Color(0.76,0.72,0.59), Color(0.12,0.34,0.24),
        Color(0.72,0.73,0.76), Color(0.88,0.57,0.08),
        Color(0.16,0.22,0.58), Color(0.32,0.30,0.28)
    ]
    var parked_models: Array[String] = [
        "street_hatchback_bombom.glb","rally_sedan_candeia.glb",
        "rally_coupe_brasa.glb","street_coupe_dengo.glb",
        "rally_hatchback_faisca.glb","rally_hatchback_caldeira.glb",
        "street_hatchback_bombom.glb","rally_coupe_brasa.glb"
    ]
    for i in range(parked_slots.size()):
        var parked := _car(parked_slots[i],parked_colors[i],false,parked_models[i],"res://scripts/car.gd")
        parked.name = "ParkedVehicle_%02d" % i
        parked.rotation.y = PI/2.0 if i >= 4 else 0.0
        parked.set_physics_process(false)
        parked.set_process(false)

func _car(pos: Vector3, col: Color, cop: bool, model_file: String, behavior_script: String = "") -> CharacterBody3D:
    var c := CharacterBody3D.new()
    c.position = pos
    # Soft, simple contact shadow keeps the vehicle readable without cast-shadow noise.
    var shadow_node := MeshInstance3D.new()
    var shadow_mesh := SphereMesh.new()
    shadow_mesh.radial_segments = 10
    shadow_mesh.rings = 4
    shadow_node.mesh = shadow_mesh
    shadow_node.position = Vector3(0,0.035,0)
    shadow_node.scale = Vector3(1.45,0.018,2.65)
    var shadow_mat := StandardMaterial3D.new()
    shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    shadow_mat.albedo_color = Color(0.055,0.075,0.11,0.24)
    shadow_node.material_override = shadow_mat
    shadow_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    c.add_child(shadow_node)
    var cs := CollisionShape3D.new()
    var sh := BoxShape3D.new()
    sh.size = Vector3(2.0, 1.35, 4.7)
    cs.shape = sh
    cs.position.y = 0.72
    c.add_child(cs)

    # Real textured glTF vehicle model (CC0 asset pack).
    var model_path := "res://assets/cars/" + model_file
    var packed: PackedScene = null
    if not model_file.begins_with("variant_"):
        packed = load(model_path) as PackedScene
    if model_file.begins_with("variant_"):
        _make_lowpoly_vehicle(c, model_file.trim_prefix("variant_"), col)
    elif packed != null:
        var model := packed.instantiate() as Node3D
        model.name = "VehicleVisual"
        model.rotation.y = PI
        c.add_child(model)
    else:
        # Keep a visible fallback if an asset fails to import.
        _make_lowpoly_vehicle(c, "hatch", col)

    var headlamp_mat := StandardMaterial3D.new()
    headlamp_mat.albedo_color = Color(0.92,0.96,1.0)
    headlamp_mat.emission_enabled = true
    headlamp_mat.emission = Color(0.75,0.86,1.0) * 1.5
    var tail_mat := StandardMaterial3D.new()
    tail_mat.albedo_color = Color(0.9,0.025,0.012)
    tail_mat.emission_enabled = true
    tail_mat.emission = Color(0.8,0.008,0.003) * 0.8
    _box_mat(c,Vector3(-0.66,0.78,-2.16),Vector3(0.38,0.16,0.08),headlamp_mat)
    _box_mat(c,Vector3(0.66,0.78,-2.16),Vector3(0.38,0.16,0.08),headlamp_mat)
    _box_mat(c,Vector3(-0.66,0.76,2.16),Vector3(0.34,0.15,0.08),tail_mat)
    _box_mat(c,Vector3(0.66,0.76,2.16),Vector3(0.34,0.15,0.08),tail_mat)

    if cop:
        # Use the same imported, fully 3D sedan asset as the escape fleet.
        # The roof lightbar and high-contrast police side stripe make it read
        # immediately as a patrol vehicle from the elevated chase camera.
        var base_mat := StandardMaterial3D.new()
        base_mat.albedo_color = Color(0.025, 0.03, 0.04)
        base_mat.roughness = 0.3
        _box_mat(c, Vector3(0, 1.48, 0.0), Vector3(1.05, 0.12, 0.34), base_mat)
        var blue_mat := StandardMaterial3D.new()
        blue_mat.albedo_color = Color(0.02, 0.18, 1.0)
        blue_mat.emission_enabled = true
        blue_mat.emission = Color(0.02, 0.12, 1.0) * 2.0
        var red_mat := StandardMaterial3D.new()
        red_mat.albedo_color = Color(1.0, 0.025, 0.015)
        red_mat.emission_enabled = true
        red_mat.emission = Color(1.0, 0.015, 0.01) * 2.0
        _box_mat(c, Vector3(-0.31, 1.56, 0.0), Vector3(0.42, 0.16, 0.34), blue_mat)
        _box_mat(c, Vector3(0.31, 1.56, 0.0), Vector3(0.42, 0.16, 0.34), red_mat)
        var stripe_mat := StandardMaterial3D.new()
        stripe_mat.albedo_color = Color(0.9, 0.92, 0.94)
        stripe_mat.metallic = 0.25
        _box_mat(c, Vector3(0, 0.55, 0.0), Vector3(2.02, 0.12, 3.1), stripe_mat)
        # Readable side livery on both doors makes the imported sedan clearly
        # identifiable as a patrol car from the elevated chase camera.
        for side in [-1.0, 1.0]:
            var door_mark := Label3D.new()
            door_mark.text = "POLICE"
            door_mark.font_size = 34
            door_mark.pixel_size = 0.009
            door_mark.position = Vector3(side * 1.035, 0.88, 0.0)
            door_mark.rotation.y = PI * 0.5 * side
            door_mark.modulate = Color("#152B43")
            door_mark.outline_size = 7
            door_mark.outline_modulate = Color("#F4F4EF")
            c.add_child(door_mark)
        var rear_number := Label3D.new()
        rear_number.text = "911"
        rear_number.font_size = 26
        rear_number.pixel_size = 0.008
        rear_number.position = Vector3(0.0, 0.88, 2.22)
        rear_number.rotation.y = PI
        rear_number.modulate = Color("#152B43")
        c.add_child(rear_number)

    if not behavior_script.is_empty():
        c.set_script(load(behavior_script))
    add_child(c)
    return c



func _make_lowpoly_vehicle(root: Node3D, kind: String, paint: Color) -> void:
    var body_len := 3.9
    var body_height := 0.58
    var cabin_len := 1.9
    var cabin_z := -0.22
    var cabin_height := 0.72
    var cabin_width := 1.58
    if kind == "pickup":
        body_len = 4.25
        cabin_len = 1.75
        cabin_z = -0.62
        cabin_width = 1.62
    elif kind == "van" or kind == "foodtruck":
        body_len = 4.25
        cabin_len = 2.55
        cabin_z = -0.05
        cabin_height = 0.92
        cabin_width = 1.72
    elif kind == "police":
        body_len = 4.25
        cabin_len = 2.15
        cabin_z = -0.15
    elif kind == "suv":
        body_len = 4.1
        cabin_len = 2.35
        cabin_height = 0.82
        cabin_width = 1.68
    elif kind == "taxi":
        cabin_len = 2.05
        cabin_z = -0.18
    var paint_mat := StandardMaterial3D.new()
    paint_mat.albedo_color = paint
    paint_mat.roughness = 0.48
    var glass_mat := StandardMaterial3D.new()
    glass_mat.albedo_color = Color(0.035,0.09,0.14)
    glass_mat.metallic = 0.18
    glass_mat.roughness = 0.22
    var trim_mat := StandardMaterial3D.new()
    trim_mat.albedo_color = Color(0.055,0.065,0.075)
    _box_mat(root, Vector3(0,0.62,0.0), Vector3(1.92,body_height,body_len), paint_mat)
    _box_mat(root, Vector3(0,1.18,cabin_z), Vector3(cabin_width,cabin_height,cabin_len), paint_mat)
    _box_mat(root, Vector3(0,1.2,cabin_z-0.04), Vector3(cabin_width+0.025,cabin_height*0.68,cabin_len*0.78), glass_mat)
    _box_mat(root, Vector3(0,1.58,cabin_z), Vector3(cabin_width+0.12,0.10,cabin_len+0.12), paint_mat)
    _box_mat(root, Vector3(0,0.38,-body_len*0.5-0.04), Vector3(1.82,0.18,0.12), trim_mat)
    _box_mat(root, Vector3(0,0.38,body_len*0.5+0.04), Vector3(1.82,0.18,0.12), trim_mat)
    for side in [-1.0,1.0]:
        _box_mat(root, Vector3(side*0.975,0.92,cabin_z), Vector3(0.055,0.48,cabin_len*0.72), glass_mat)
        for axle_z in [-body_len*0.31,body_len*0.31]:
            var wheel := MeshInstance3D.new()
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.39
            wheel_mesh.bottom_radius = 0.39
            wheel_mesh.height = 0.22
            wheel_mesh.radial_segments = 12
            wheel.mesh = wheel_mesh
            wheel.position = Vector3(side*1.0,0.42,axle_z)
            wheel.rotation.z = PI*0.5
            wheel.material_override = trim_mat
            root.add_child(wheel)
            var hub := MeshInstance3D.new()
            var hub_mesh := CylinderMesh.new()
            hub_mesh.top_radius = 0.17
            hub_mesh.bottom_radius = 0.17
            hub_mesh.height = 0.235
            hub_mesh.radial_segments = 10
            hub.mesh = hub_mesh
            hub.position = Vector3(side*1.0,0.42,axle_z)
            hub.rotation.z = PI*0.5
            var hub_mat := StandardMaterial3D.new()
            hub_mat.albedo_color = Color(0.56,0.6,0.64)
            hub.material_override = hub_mat
            root.add_child(hub)
    if kind == "police":
        var black := StandardMaterial3D.new()
        black.albedo_color = Color(0.025,0.03,0.04)
        _box_mat(root,Vector3(0,0.94,-1.45),Vector3(1.9,0.22,1.05),black)
        _box_mat(root,Vector3(0,0.94,1.45),Vector3(1.9,0.22,1.05),black)
        _box_mat(root,Vector3(0,0.72,0.0),Vector3(2.0,0.18,3.0),black)
        _box_mat(root,Vector3(0,1.82,-0.05),Vector3(1.18,0.12,0.42),black)
    elif kind == "pickup":
        _box_mat(root,Vector3(0,0.94,1.25),Vector3(1.7,0.55,1.1),trim_mat)
        _box_mat(root,Vector3(0,1.2,1.25),Vector3(1.5,0.08,0.9),trim_mat)
        _box_mat(root,Vector3(0,1.68,-0.65),Vector3(1.25,0.08,0.08),trim_mat)
    elif kind == "taxi":
        _box_mat(root,Vector3(0,1.78,-0.15),Vector3(0.48,0.15,0.32),paint_mat)
        var checker := StandardMaterial3D.new()
        checker.albedo_color = Color(0.04,0.04,0.04)
        for i in range(5):
            _box_mat(root,Vector3(-0.72+float(i)*0.36,1.2,0.78),Vector3(0.22,0.09,0.08),checker)
    elif kind == "foodtruck":
        _box_mat(root,Vector3(0,1.28,-1.18),Vector3(1.25,0.52,0.08),glass_mat)
        _box_mat(root,Vector3(0,1.58,-1.18),Vector3(1.42,0.12,0.22),paint_mat)
        var pink := StandardMaterial3D.new()
        pink.albedo_color = Color(1.0,0.48,0.64)
        _box_mat(root,Vector3(0,1.93,0.0),Vector3(1.92,0.12,2.2),pink)
        var cone := MeshInstance3D.new()
        var cone_mesh := CylinderMesh.new()
        cone_mesh.top_radius = 0.0
        cone_mesh.bottom_radius = 0.38
        cone_mesh.height = 0.58
        cone.mesh = cone_mesh
        cone.position = Vector3(0,2.28,0.0)
        var cream := StandardMaterial3D.new()
        cream.albedo_color = Color(1.0,0.72,0.78)
        cone.material_override = cream
        root.add_child(cone)
    elif kind == "van":
        _box_mat(root,Vector3(0,1.72,0.0),Vector3(1.45,0.08,2.9),trim_mat)
    elif kind == "suv":
        _box_mat(root,Vector3(0,1.67,0.0),Vector3(1.45,0.12,1.9),trim_mat)
        _box_mat(root,Vector3(0,1.1,2.0),Vector3(0.9,0.55,0.12),trim_mat)

func _add_player_headlights(vehicle: Node3D) -> void:
    for side in [-1.0,1.0]:
        var lamp := SpotLight3D.new()
        lamp.position = Vector3(side * 0.66,0.88,-1.85)
        lamp.rotation.x = deg_to_rad(-7.0)
        lamp.light_color = Color(0.78,0.86,1.0)
        lamp.light_energy = 1.35
        lamp.spot_range = 34.0
        lamp.spot_angle = 27.0
        lamp.shadow_enabled = false
        vehicle.add_child(lamp)

func _flat_material(color: Color) -> StandardMaterial3D:
    var key := color.to_rgba32()
    var cached := _flat_material_cache.get(key) as StandardMaterial3D
    if cached != null:
        return cached
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 1.0
    mat.metallic = 0.0
    _flat_material_cache[key] = mat
    return mat

func _box(parent: Node3D,p: Vector3,s: Vector3,col: Color,solid: bool) -> Node3D:
    # Reuse immutable geometry/material resources. This reduces resource
    # allocations and GPU state changes while keeping per-instance transforms.
    var root := Node3D.new()
    if solid:
        var shape_key := s
        var sh := _box_shape_cache.get(shape_key) as BoxShape3D
        if sh == null:
            sh = BoxShape3D.new()
            sh.size = s
            _box_shape_cache[shape_key] = sh
        var cs := CollisionShape3D.new()
        cs.shape = sh
        if parent == self and is_instance_valid(static_world_body):
            cs.position = p
            static_world_body.add_child(cs)
        else:
            var body := StaticBody3D.new()
            body.position = p
            body.add_child(cs)
            parent.add_child(body)
    var mi := MeshInstance3D.new()
    var mesh := _box_mesh_cache.get(s) as BoxMesh
    if mesh == null:
        mesh = BoxMesh.new()
        mesh.size = s
        _box_mesh_cache[s] = mesh
    mi.mesh = mesh
    var material_key := col.to_rgba32()
    var mat := _box_material_cache.get(material_key) as StandardMaterial3D
    if mat == null:
        mat = StandardMaterial3D.new()
        mat.albedo_color = col
        mat.roughness = 0.85
        _box_material_cache[material_key] = mat
    mi.material_override = mat
    if s.x * s.y * s.z < 90.0:
        mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        mi.visibility_range_end = 260.0
        mi.visibility_range_end_margin = 18.0
    root.add_child(mi)
    root.position = p
    parent.add_child(root)
    return root

func _box_mat(parent: Node3D,p: Vector3,s: Vector3,mat: Material) -> void:
    var mi:=MeshInstance3D.new()
    var mesh:=BoxMesh.new()
    mesh.size=s; mi.mesh=mesh; mi.material_override=mat
    mi.position=p; parent.add_child(mi)

func _camera() -> void:
    var cam:=Camera3D.new()
    cam.position=Vector3(0,8,15)
    cam.fov=74
    cam.current=true
    add_child(cam)
    var follow:=Node.new()
    follow.set_script(load("res://scripts/camera_follow.gd"))
    follow.target=player; follow.camera=cam
    add_child(follow)

func _hud() -> void:
    var layer:=CanvasLayer.new()
    layer.name="HUD"; add_child(layer)
    var minimap := Control.new()
    minimap.set_script(load("res://scripts/minimap.gd"))
    minimap.set("target",player)
    minimap.set("police",police)
    minimap.set("objective",checkpoint_marker)
    minimap.position = Vector2(405,14)
    minimap.size = Vector2(140,140)
    layer.add_child(minimap)
    var panel:=ColorRect.new()
    panel.color=Color(0.015,0.025,0.045,0.78)
    panel.position=Vector2(14,14); panel.size=Vector2(315,108)
    layer.add_child(panel)
    speed_label=_label(panel,Vector2(14,7),27,"000 KM/H")
    police_label=_label(panel,Vector2(14,42),16,"POLICE --m")
    info_label=_label(panel,Vector2(14,68),14,"WANTED ★")
    var rp:=ColorRect.new()
    rp.color=Color(0.015,0.025,0.045,0.78)
    rp.anchor_left=1; rp.anchor_right=1
    rp.position=Vector2(-170,14); rp.size=Vector2(156,112)
    layer.add_child(rp)
    health_label=_label(rp,Vector2(10,7),14,"CAR 100%")
    nitro_label=_label(rp,Vector2(10,32),14,"NITRO 100%")
    fuel_label=_label(rp,Vector2(10,56),14,"FUEL 100%")
    cash_label=_label(rp,Vector2(10,81),14,"$ 0")
    service_label = Label.new()
    service_label.position = Vector2(220, 205)
    service_label.text = ""
    service_label.add_theme_font_size_override("font_size", 17)
    service_label.add_theme_color_override("font_color", Color(1.0,0.88,0.35))
    layer.add_child(service_label)
    var objective_panel := ColorRect.new()
    objective_panel.color = Color(0.015,0.025,0.045,0.78)
    objective_panel.position = Vector2(14,132)
    objective_panel.size = Vector2(300,42)
    layer.add_child(objective_panel)
    objective_label = _label(objective_panel,Vector2(12,9),15,"FIRST RUN  •  CHECKPOINT 1/6")
    graphics_button = Button.new()
    graphics_button.text = "GFX: HIGH"
    graphics_button.position = Vector2(14, 180)
    graphics_button.size = Vector2(112, 40)
    layer.add_child(graphics_button)
    graphics_button.pressed.connect(_toggle_graphics_quality)
    var pause:=Button.new()
    pause.text="Ⅱ"; pause.position=Vector2(850,105); pause.size=Vector2(82,56)
    layer.add_child(pause); pause.pressed.connect(_pause)
    _touch(layer,"◀",Vector2(22,-96),"steer_left",false)
    _touch(layer,"▶",Vector2(108,-96),"steer_right",false)
    _touch(layer,"▲",Vector2(-96,-102),"accelerate",true)
    _touch(layer,"▼",Vector2(-96,-30),"brake",true)
    _touch(layer,"N₂O",Vector2(-96,-174),"nitro",true)
    _touch(layer,"DRIFT",Vector2(196,-96),"handbrake",false)
    _touch(layer,"JUMP",Vector2(196,-174),"jump",false)
    _touch(layer,"FIX",Vector2(-186,-174),"service",true)

func _label(parent: Control,p: Vector2,size: int,value: String) -> Label:
    var l:=Label.new()
    l.position=p; l.text=value
    l.add_theme_font_size_override("font_size",size)
    l.add_theme_color_override("font_color",Color(0.92,0.96,1))
    parent.add_child(l); return l

func _touch(layer: CanvasLayer,txt: String,off: Vector2,action: String,right: bool) -> void:
    var b:=Button.new()
    b.text=txt; b.size=Vector2(74,62)
    b.anchor_top=1; b.anchor_bottom=1
    if right:
        b.anchor_left=1; b.anchor_right=1; b.position=off
    else:
        b.position=Vector2(20,0)+off
    b.add_theme_font_size_override("font_size",19)
    layer.add_child(b)
    b.button_down.connect(func(): Input.action_press(action))
    b.button_up.connect(func(): Input.action_release(action))

func _menu() -> void:
    var layer:=get_node("HUD") as CanvasLayer
    overlay=ColorRect.new()
    overlay.color=Color(0.01,0.02,0.04,0.92)
    overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(overlay)
    var box:=VBoxContainer.new()
    box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    box.position=Vector2(-225,-190); box.size=Vector2(450,380)
    box.add_theme_constant_override("separation",14)
    overlay.add_child(box)
    title_label=Label.new()
    title_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    title_label.add_theme_font_size_override("font_size",34)
    box.add_child(title_label)
    message_label=Label.new()
    message_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    message_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    message_label.add_theme_font_size_override("font_size",17)
    box.add_child(message_label)
    start_button=Button.new()
    start_button.custom_minimum_size=Vector2(0,56)
    box.add_child(start_button); start_button.pressed.connect(_start)
    garage_menu_button = Button.new()
    garage_menu_button.text = "VEHICLE COLLECTION"
    garage_menu_button.custom_minimum_size = Vector2(0, 48)
    box.add_child(garage_menu_button)
    garage_menu_button.pressed.connect(_open_garage_from_menu)
    quality_menu_button = Button.new()
    quality_menu_button.text = "GRAPHICS: AUTO / LOW"
    quality_menu_button.custom_minimum_size = Vector2(0, 44)
    box.add_child(quality_menu_button)
    quality_menu_button.pressed.connect(_toggle_graphics_quality)
    var restart:=Button.new()
    restart.text="RESTART"; restart.custom_minimum_size=Vector2(0,44)
    box.add_child(restart); restart.pressed.connect(_restart)

func _mission_setup() -> void:
    checkpoint_marker = MeshInstance3D.new()
    var ring := TorusMesh.new()
    ring.inner_radius = 3.2
    ring.outer_radius = 4.0
    ring.rings = 24
    ring.ring_segments = 12
    checkpoint_marker.mesh = ring
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.08,0.9,1.0,0.9)
    mat.emission_enabled = true
    mat.emission = Color(0.02,0.65,1.0) * 2.2
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    checkpoint_marker.material_override = mat
    add_child(checkpoint_marker)
    _mission_place_marker()

func _mission_place_marker() -> void:
    if not is_instance_valid(checkpoint_marker):
        return
    var target := mission_points[mission_index]
    # Display the checkpoint on the nearest periodic copy of the world so it
    # remains visible and reachable when the player is near a map seam.
    if is_instance_valid(player):
        var dx: float = target.x - player.global_position.x
        var dz: float = target.z - player.global_position.z
        var world_half: float = WORLD_SIZE * 0.5
        if dx > world_half: target.x -= WORLD_SIZE
        elif dx < -world_half: target.x += WORLD_SIZE
        if dz > world_half: target.z -= WORLD_SIZE
        elif dz < -world_half: target.z += WORLD_SIZE
    checkpoint_marker.global_position = target + Vector3(0,1.6,0)


func _service_station_tick(delta: float) -> void:
    service_cooldown = maxf(0.0, service_cooldown - delta)
    if not is_instance_valid(player) or not is_instance_valid(service_label):
        return
    var station := Vector3(-185.0, 0.0, 175.0)
    var distance := _wrapped_distance(player.global_position, station)
    if distance > 13.0:
        service_label.text = ""
        return
    service_label.text = "SERVICE BAY  •  REPAIR + REFUEL  •  R / FIX  •  $250"
    if Input.is_action_just_pressed("service") and service_cooldown <= 0.0:
        if cash < 250:
            service_label.text = "NOT ENOUGH CASH  •  NEED $250"
            service_cooldown = 1.0
            return
        cash -= 250
        player.health = 100.0
        player.engine_health = 100.0
        player.nitro = 100.0
        player.fuel = 100.0
        for i in range(player.wheel_health.size()):
            player.wheel_health[i] = 100.0
        player.damage_level = 0
        player.rollover_timer = 0.0
        player.visual_roll = 0.0
        for panel_key in player.detachable_panels:
            var panel = player.detachable_panels[panel_key]
            if is_instance_valid(panel):
                panel.visible = true
            player.detached_parts[panel_key] = false
        if player.has_method("_update_damage_visual"):
            player.call("_update_damage_visual")
        if progression != null and progression.has_method("_save"):
            progression.call("_save")
        service_label.text = "VEHICLE REPAIRED  •  TANK FULL"
        service_cooldown = 1.4

func _mission_tick() -> void:
    if not is_instance_valid(player) or not is_instance_valid(checkpoint_marker):
        return
    var delta := get_process_delta_time()
    mission_elapsed += delta
    checkpoint_marker.rotate_y(0.85 * delta)
    var target := mission_points[mission_index]
    var at_checkpoint := _wrapped_distance(player.global_position, target) < 8.0
    var requirement := "REACH THE BLUE CHECKPOINT"
    var condition_met := at_checkpoint
    match mission_index:
        1:
            requirement = "DELIVER WITHIN %02d SECONDS" % maxi(0, ceili(60.0 - mission_elapsed))
            if mission_elapsed > 60.0:
                mission_elapsed = 0.0
                var alternate_targets: Array[Vector3] = []
                for candidate in mission_points:
                    if _wrapped_distance(player.global_position, candidate) > 70.0:
                        alternate_targets.append(candidate)
                if not alternate_targets.is_empty():
                    mission_points[mission_index] = alternate_targets[rng.randi_range(0, alternate_targets.size() - 1)]
                _mission_place_marker()
                objective_label.text = "DELIVERY FAILED  •  NEW ROUTE ASSIGNED"
                return
            condition_met = at_checkpoint
        2:
            requirement = "REACH CHECKPOINT WITH 2+ WANTED STARS"
            condition_met = at_checkpoint and wanted_heat >= 15.0
        3:
            requirement = "SURVIVE 20 SECONDS, THEN REACH CHECKPOINT"
            condition_met = at_checkpoint and mission_elapsed >= 20.0
        4:
            requirement = "REACH CHECKPOINT ABOVE 90 KM/H"
            condition_met = at_checkpoint and absf(player.current_speed) >= 25.0
        5:
            requirement = "KEEP VEHICLE HEALTH ABOVE 35%"
            condition_met = at_checkpoint and player.health >= 35.0
    objective_label.text = "%s  •  %s" % [mission_titles[mission_index], requirement]
    if not condition_met:
        return
    var completed_index := mission_index
    var reward := 250 + completed_index * 100
    cash += reward
    run_checkpoints += 1
    var unlock_message := ""
    if is_instance_valid(progression) and progression.has_method("award_checkpoint"):
        unlock_message = progression.call("award_checkpoint")
    mission_index += 1
    mission_elapsed = 0.0
    if mission_index >= mission_points.size():
        mission_index = 0
        cash += 1500
    if is_instance_valid(progression):
        progression.call("_save")
    _mission_place_marker()
    if not unlock_message.is_empty():
        objective_label.text = "UNLOCKED: " + unlock_message
    else:
        objective_label.text = "%s  •  CHECKPOINT %d/%d  •  +$%d" % [mission_titles[mission_index],mission_index+1,mission_points.size(),reward]


func _start() -> void:
    if state == "busted":
        _restart()
        return
    if not run_started:
        _begin_run()
    state = "playing"
    overlay.visible = false
    _pause_world(false)

func _begin_run() -> void:
    run_started = true
    mission_elapsed = 0.0
    run_start_cash = cash
    run_distance = 0.0
    run_peak_speed = 0.0
    run_peak_wanted = 0
    run_checkpoints = 0
    run_collisions = 0
    clock = 0.0
    last_run_position = player.global_position
    last_damage_level = player.damage_level

func _show_chase_results(result_title: String) -> void:
    title_label.text = result_title
    var earned := maxi(0, cash - run_start_cash)
    message_label.text = "CHASE REPORT\nTIME  %02d:%02d     DISTANCE  %.1f KM\nTOP SPEED  %d KM/H     MAX WANTED  %d/4\nCHECKPOINTS  %d     IMPACTS  %d\nREWARDS EARNED  $%d" % [int(clock / 60.0), int(clock) % 60, run_distance / 1000.0, int(run_peak_speed), run_peak_wanted, run_checkpoints, run_collisions, earned]
    start_button.text = "RUN AGAIN"
    overlay.visible = true
    run_started = false

func _open_garage_from_menu() -> void:
    if not is_instance_valid(progression):
        return
    if not run_started:
        _begin_run()
    state = "playing"
    overlay.visible = false
    progression.call("_open")

func _toggle_graphics_quality() -> void:
    graphics_high = not graphics_high
    auto_quality = false
    _apply_graphics_quality()

func _apply_graphics_quality() -> void:
    var mobile_device := OS.has_feature("mobile")
    # Mobile LOW is a balanced preset, not a completely unlit scene:
    # retain one short-range sun shadow and 2x MSAA for readable depth/edges.
    if is_instance_valid(world_environment) and world_environment.environment != null:
        var env := world_environment.environment
        env.glow_enabled = graphics_high
        env.glow_intensity = 0.32 if mobile_device else 0.48
        env.glow_strength = 0.55 if mobile_device else 0.72
        env.glow_bloom = 0.08
        env.ssr_enabled = false
        env.tonemap_mode = Environment.TONE_MAPPER_ACES
        env.adjustment_enabled = true
        env.adjustment_brightness = 1.015
        env.adjustment_contrast = 1.07
        env.adjustment_saturation = 1.08
    if is_instance_valid(sun_light):
        sun_light.shadow_enabled = graphics_high or mobile_device
        sun_light.directional_shadow_max_distance = 96.0 if graphics_high and not mobile_device else (82.0 if graphics_high else (52.0 if mobile_device else 38.0))
        sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if graphics_high else DirectionalLight3D.SHADOW_ORTHOGONAL
    if mobile_device:
        # 2x MSAA is the best quality/performance balance for the GLES
        # compatibility renderer on a wide range of Android GPUs.
        get_viewport().msaa_3d = Viewport.MSAA_2X if graphics_high else Viewport.MSAA_DISABLED
    else:
        get_viewport().msaa_3d = Viewport.MSAA_4X if graphics_high else Viewport.MSAA_DISABLED
    if is_instance_valid(graphics_button):
        graphics_button.text = "GFX: HIGH" if graphics_high else "GFX: PERFORMANCE"
    if is_instance_valid(quality_menu_button):
        quality_menu_button.text = "GRAPHICS: HIGH" if graphics_high else "GRAPHICS: PERFORMANCE"

func _quality_monitor(delta: float) -> void:
    if not auto_quality:
        return
    fps_sample_time += delta
    fps_sample_total += Engine.get_frames_per_second()
    fps_sample_frames += 1
    if fps_sample_time < 3.0:
        return
    var average_fps := fps_sample_total / maxf(float(fps_sample_frames), 1.0)
    if average_fps < 34.0 and graphics_high:
        graphics_high = false
        _apply_graphics_quality()
    elif average_fps > 54.0 and not graphics_high and not OS.has_feature("mobile"):
        graphics_high = true
        _apply_graphics_quality()
    fps_sample_time = 0.0
    fps_sample_total = 0.0
    fps_sample_frames = 0


func _pause() -> void:
    if state=="playing":
        state="paused"; _pause_world(true)
        title_label.text="PAUSED"; message_label.text="Take a break. The patrol is waiting."
        start_button.text="CONTINUE"; overlay.visible=true
    elif state=="paused":
        _start()

func _restart() -> void:
    get_tree().reload_current_scene()

func _pause_world(paused: bool) -> void:
    if is_instance_valid(player):
        player.set_physics_process(not paused)
    if is_instance_valid(police):
        police.call("set_active", not paused)
    for n in [backup_police, special_police]:
        if is_instance_valid(n):
            n.call("set_active", not paused)
    if is_instance_valid(police_helicopter):
        police_helicopter.set_process(not paused)
    for n in get_tree().get_nodes_in_group("traffic"):
        n.set_physics_process(not paused)
    for n in get_tree().get_nodes_in_group("world_pickups"):
        n.set_process(not paused)

func _day_night(delta: float) -> void:
    if is_instance_valid(sun_light):
        sun_light.rotation_degrees=Vector3(-50.0,50.0,0.0)
        sun_light.light_energy=1.05
    if is_instance_valid(world_environment):
        world_environment.environment.ambient_light_color=Color("#B9C6D6")
        world_environment.environment.ambient_light_energy=1.0
    if sky_material!=null:
        sky_material.sky_top_color=Color("#7EC8EA")
        sky_material.sky_horizon_color=Color("#9FD4F2")
