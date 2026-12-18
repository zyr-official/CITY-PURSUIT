extends Node3D

var game: Node
var player: CharacterBody3D
var rng := RandomNumberGenerator.new()
var pickup_nodes: Array[Node3D] = []
var respawn_timers: Array[float] = []

const SPAWN_POINTS: Array[Vector3] = [
    Vector3(-160.0, 0.9, -120.0),
    Vector3(-80.0, 0.9, -40.0),
    Vector3(40.0, 0.9, -160.0),
    Vector3(120.0, 0.9, -80.0),
    Vector3(160.0, 0.9, 40.0),
    Vector3(80.0, 0.9, 160.0),
    Vector3(-40.0, 0.9, 120.0),
    Vector3(-120.0, 0.9, 80.0),
    Vector3(0.0, 0.9, -120.0),
    Vector3(120.0, 0.9, 120.0),
    Vector3(-160.0, 0.9, 0.0),
    Vector3(40.0, 0.9, 40.0),
    Vector3(-80.0, 0.9, 160.0),
    Vector3(160.0, 0.9, -160.0),
    Vector3(0.0, 0.9, 160.0),
    Vector3(-160.0, 0.9, 160.0)
]

func setup(game_node: Node, player_node: CharacterBody3D) -> void:
    game = game_node
    player = player_node
    rng.randomize()
    for i in range(8):
        var pickup := _make_pickup()
        add_child(pickup)
        pickup.global_position = SPAWN_POINTS[i * 2]
        pickup_nodes.append(pickup)
        respawn_timers.append(0.0)

func _process(delta: float) -> void:
    if not is_instance_valid(player) or not is_instance_valid(game):
        return
    for i in range(pickup_nodes.size()):
        var pickup := pickup_nodes[i]
        if not is_instance_valid(pickup):
            continue
        if respawn_timers[i] > 0.0:
            respawn_timers[i] = maxf(0.0, respawn_timers[i] - delta)
            if respawn_timers[i] <= 0.0:
                pickup.global_position = SPAWN_POINTS[rng.randi_range(0, SPAWN_POINTS.size() - 1)]
                pickup.visible = true
            continue
        pickup.rotate_y(delta * 1.8)
        var dx := absf(player.global_position.x - pickup.global_position.x)
        var dz := absf(player.global_position.z - pickup.global_position.z)
        dx = minf(dx, 400.0 - minf(dx, 400.0))
        dz = minf(dz, 400.0 - minf(dz, 400.0))
        if Vector2(dx, dz).length() <= 3.2:
            game.cash += 100
            player.nitro = minf(100.0, player.nitro + 28.0)
            player.fuel = minf(100.0, player.fuel + 5.0)
            if is_instance_valid(game.progression) and game.progression.has_method("_save"):
                game.progression.call("_save")
            pickup.visible = false
            respawn_timers[i] = 9.0

func _make_pickup() -> Node3D:
    var root := Node3D.new()
    root.name = "CashNitroPickup"
    var ring := MeshInstance3D.new()
    var ring_mesh := TorusMesh.new()
    ring_mesh.inner_radius = 0.42
    ring_mesh.outer_radius = 0.58
    ring_mesh.ring_segments = 12
    ring_mesh.rings = 8
    ring.mesh = ring_mesh
    ring.rotation.x = PI * 0.5
    var gold := StandardMaterial3D.new()
    gold.albedo_color = Color("#FFD45A")
    gold.emission_enabled = true
    gold.emission = Color("#F5A623") * 0.7
    gold.roughness = 0.35
    ring.material_override = gold
    root.add_child(ring)
    var core := MeshInstance3D.new()
    var orb := SphereMesh.new()
    orb.radius = 0.28
    orb.height = 0.56
    orb.radial_segments = 10
    orb.rings = 6
    core.mesh = orb
    var cyan := StandardMaterial3D.new()
    cyan.albedo_color = Color("#75E7F5")
    cyan.emission_enabled = true
    cyan.emission = Color("#35CDE5") * 1.1
    core.material_override = cyan
    root.add_child(core)
    var glow := OmniLight3D.new()
    glow.light_color = Color("#65DFF0")
    glow.light_energy = 0.65
    glow.omni_range = 3.5
    glow.shadow_enabled = false
    root.add_child(glow)
    return root
