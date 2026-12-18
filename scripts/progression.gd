extends Node

const SAVE_PATH := "user://city_pursuit_save.cfg"
const VEHICLES := [
    {"name":"CALDEIRA SPORT","file":"rally_hatchback_caldeira.glb","price":0,"description":"Balanced street performance"},
    {"name":"BRASA COUPE","file":"rally_coupe_brasa.glb","price":1200,"description":"Lightweight coupe"},
    {"name":"FAISCA RALLY","file":"rally_hatchback_faisca.glb","price":1800,"description":"Fast rally hatchback"},
    {"name":"CANDEIA SEDAN","file":"rally_sedan_candeia.glb","price":2400,"description":"Stable high-speed sedan"},
    {"name":"DENGO STREET","file":"street_coupe_dengo.glb","price":3000,"description":"Street-tuned coupe"},
    {"name":"BOMBOM GT","file":"street_hatchback_bombom.glb","price":3600,"description":"Aggressive GT hatchback"},
    {"name":"APEX GT-R","file":"procedural:apex_gt","price":4800,"description":"Original aero-focused supercar • twin exhaust • rear wing"},
    {"name":"VORTEX X","file":"procedural:vortex_x","price":5600,"description":"Wide-body track coupe • splitter • diffuser"},
    {"name":"IRONCLAD V8","file":"procedural:ironclad","price":6200,"description":"Heavy muscle coupe • supercharger • dual exhaust"},
    {"name":"TRAILHAWK 4X4","file":"procedural:trailhawk","price":6900,"description":"Off-road pickup • bull bar • roof rack"},
    {"name":"NIGHT RUNNER","file":"procedural:night_runner","price":7600,"description":"Street interceptor • cyan aero trim • LED light bar"}
]

var game: Variant
var player: CharacterBody3D
var owned: Array[int] = [0]
var selected := 0
var speed_level := 0
var accel_level := 0
var panel: PanelContainer
var vehicle_label: Label
var detail_label: Label
var balance_label: Label
var upgrade_label: Label
var previous_button: Button
var next_button: Button
var buy_button: Button
var speed_button: Button
var accel_button: Button
var total_checkpoints := 0
var unlock_notice := ""
const UNLOCK_CHECKPOINTS := [0, 2, 4, 7, 10, 14, 18, 22, 27, 32, 38]

func setup(game_node: Node, player_node: CharacterBody3D, hud: CanvasLayer) -> void:
    game = game_node
    player = player_node
    _load_save()
    game.cash = maxi(game.cash, int(_config_value("profile", "cash", 0)))
    game.mission_index = clampi(int(_config_value("progress", "mission_index", 0)), 0, 5)
    selected = clampi(selected, 0, VEHICLES.size() - 1)
    if not owned.has(selected):
        selected = 0
    _apply_upgrades()
    _build_garage(hud)
    _apply_vehicle()

func _build_garage(hud: CanvasLayer) -> void:
    var open_button := Button.new()
    open_button.text = "GARAGE"
    open_button.position = Vector2(14, 184)
    open_button.size = Vector2(112, 42)
    hud.add_child(open_button)
    open_button.pressed.connect(_open)

    panel = PanelContainer.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    panel.position = Vector2(-205, -170)
    panel.size = Vector2(410, 340)
    panel.size = Vector2(410, 340)
    panel.visible = false
    hud.add_child(panel)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 10)
    panel.add_child(column)

    var heading := Label.new()
    heading.text = "CITY GARAGE"
    heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    heading.add_theme_font_size_override("font_size", 25)
    column.add_child(heading)

    vehicle_label = Label.new()
    vehicle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    vehicle_label.add_theme_font_size_override("font_size", 20)
    column.add_child(vehicle_label)

    detail_label = Label.new()
    detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(detail_label)

    balance_label = Label.new()
    balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(balance_label)

    var nav := HBoxContainer.new()
    column.add_child(nav)
    previous_button = Button.new()
    previous_button.text = "◀"
    previous_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    nav.add_child(previous_button)
    previous_button.pressed.connect(_previous)
    next_button = Button.new()
    next_button.text = "▶"
    next_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    nav.add_child(next_button)
    next_button.pressed.connect(_next)

    buy_button = Button.new()
    buy_button.custom_minimum_size = Vector2(0, 42)
    column.add_child(buy_button)
    buy_button.pressed.connect(_buy_or_select)

    upgrade_label = Label.new()
    upgrade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(upgrade_label)

    speed_button = Button.new()
    speed_button.text = "UPGRADE TOP SPEED  •  $500"
    column.add_child(speed_button)
    speed_button.pressed.connect(_upgrade_speed)

    accel_button = Button.new()
    accel_button.text = "UPGRADE ACCELERATION  •  $500"
    column.add_child(accel_button)
    accel_button.pressed.connect(_upgrade_acceleration)

    var close_button := Button.new()
    close_button.text = "BACK TO CITY"
    close_button.custom_minimum_size = Vector2(0, 40)
    column.add_child(close_button)
    close_button.pressed.connect(_close)
    _refresh_ui()

func _open() -> void:
    if game.state != "playing":
        return
    game.state = "paused"
    game._pause_world(true)
    panel.visible = true
    _refresh_ui()

func _close() -> void:
    if not is_instance_valid(panel):
        return
    panel.visible = false
    if game.state == "paused":
        game.state = "playing"
        game._pause_world(false)

func _previous() -> void:
    selected = posmod(selected - 1, VEHICLES.size())
    _refresh_ui()

func _next() -> void:
    selected = (selected + 1) % VEHICLES.size()
    _refresh_ui()

func _buy_or_select() -> void:
    var price: int = int(VEHICLES[selected]["price"])
    if owned.has(selected):
        _apply_vehicle()
        _refresh_ui()
        return
    if game.cash < price:
        detail_label.text = "NOT ENOUGH CASH  •  NEED $%d" % price
        return
    game.cash -= price
    owned.append(selected)
    _apply_vehicle()
    _save()
    _refresh_ui()

func _upgrade_speed() -> void:
    if speed_level >= 5:
        return
    if game.cash < 500:
        detail_label.text = "NOT ENOUGH CASH FOR UPGRADE"
        return
    game.cash -= 500
    speed_level += 1
    _apply_upgrades()
    _save()
    _refresh_ui()

func _upgrade_acceleration() -> void:
    if accel_level >= 5:
        return
    if game.cash < 500:
        detail_label.text = "NOT ENOUGH CASH FOR UPGRADE"
        return
    game.cash -= 500
    accel_level += 1
    _apply_upgrades()
    _save()
    _refresh_ui()

func _apply_vehicle() -> void:
    if not is_instance_valid(player):
        return
    var old_visual := player.get_node_or_null("VehicleVisual")
    if old_visual != null:
        player.remove_child(old_visual)
        old_visual.queue_free()
    var vehicle_file := str(VEHICLES[selected]["file"])
    if vehicle_file.begins_with("procedural:"):
        var factory := load("res://scripts/vehicle_factory.gd")
        if factory != null:
            var visual: Node3D = factory.build(vehicle_file.trim_prefix("procedural:"))
            visual.name = "VehicleVisual"
            visual.rotation.y = PI
            player.add_child(visual)
    else:
        var model_path := "res://assets/cars/" + vehicle_file
        var packed := load(model_path) as PackedScene
        if packed != null:
            var visual := packed.instantiate() as Node3D
            visual.name = "VehicleVisual"
            visual.rotation.y = PI
            player.add_child(visual)
    if player.has_method("_refresh_vehicle_visual"):
        player.call("_refresh_vehicle_visual")
    var profiles: Array[String] = ["sport", "sport", "offroad", "muscle", "muscle", "sport", "sport", "sport", "muscle", "offroad", "sport"]
    player.set("handling_profile", profiles[selected])
    player.set_meta("selected_vehicle", selected)
    _save()

func _apply_upgrades() -> void:
    if not is_instance_valid(player):
        return
    player.set("max_speed_bonus", float(speed_level) * 2.0)
    player.set("acceleration_bonus", float(accel_level) * 1.5)

func _refresh_ui() -> void:
    if not is_instance_valid(panel):
        return
    var vehicle: Dictionary = VEHICLES[selected]
    var price: int = int(vehicle["price"])
    vehicle_label.text = str(vehicle["name"])
    detail_label.text = str(vehicle["description"])
    balance_label.text = "CASH  $%d" % int(game.cash)
    if owned.has(selected):
        buy_button.text = "SELECT VEHICLE" if selected != int(player.get_meta("selected_vehicle", 0)) else "CURRENT VEHICLE"
        buy_button.disabled = selected == int(player.get_meta("selected_vehicle", 0))
    else:
        buy_button.text = "BUY VEHICLE  •  $%d" % price
        buy_button.disabled = false
    upgrade_label.text = "TOP SPEED LV.%d/5   •   ACCEL LV.%d/5" % [speed_level, accel_level]
    speed_button.disabled = speed_level >= 5
    accel_button.disabled = accel_level >= 5

func _load_save() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(SAVE_PATH) != OK:
        return
    game.cash = maxi(int(game.cash), int(cfg.get_value("profile", "cash", 0)))
    owned.clear()
    for item in cfg.get_value("garage", "owned", [0]):
        owned.append(int(item))
    if not owned.has(0):
        owned.append(0)
    selected = int(cfg.get_value("garage", "selected", 0))
    speed_level = clampi(int(cfg.get_value("upgrades", "speed", 0)), 0, 5)
    accel_level = clampi(int(cfg.get_value("upgrades", "acceleration", 0)), 0, 5)
    total_checkpoints = maxi(0, int(cfg.get_value("progress", "total_checkpoints", 0)))

func award_checkpoint() -> String:
    total_checkpoints += 1
    var unlocked_name := ""
    for index in range(1, VEHICLES.size()):
        if total_checkpoints >= int(UNLOCK_CHECKPOINTS[index]) and not owned.has(index):
            owned.append(index)
            unlocked_name = str(VEHICLES[index]["name"])
            break
    _save()
    if not unlocked_name.is_empty():
        unlock_notice = "NEW VEHICLE UNLOCKED  •  " + unlocked_name
        return unlock_notice
    return ""

func _config_value(section: String, key: String, fallback: Variant) -> Variant:
    var cfg := ConfigFile.new()
    if cfg.load(SAVE_PATH) == OK:
        return cfg.get_value(section, key, fallback)
    return fallback

func _save() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("profile", "cash", int(game.cash))
    cfg.set_value("garage", "owned", owned)
    cfg.set_value("garage", "selected", selected)
    cfg.set_value("upgrades", "speed", speed_level)
    cfg.set_value("upgrades", "acceleration", accel_level)
    cfg.set_value("progress", "mission_index", int(game.mission_index))
    cfg.set_value("progress", "total_checkpoints", total_checkpoints)
    cfg.save(SAVE_PATH)
