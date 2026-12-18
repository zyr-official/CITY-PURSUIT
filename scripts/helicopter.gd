extends Node3D

var target: Node3D
var orbit_angle := 0.0
var rotor: Node3D
var tail_rotor: Node3D
var search_light: SpotLight3D

func _ready() -> void:
    _make_body()
    set_physics_process(true)

func _make_body() -> void:
    var body := MeshInstance3D.new()
    var body_mesh := SphereMesh.new()
    body_mesh.radius = 1.25
    body_mesh.height = 1.15
    body_mesh.radial_segments = 10
    body_mesh.rings = 6
    body.mesh = body_mesh
    body.scale = Vector3(1.0,0.72,1.65)
    body.material_override = _mat(Color(0.13,0.18,0.21))
    add_child(body)
    var cockpit := MeshInstance3D.new()
    var cockpit_mesh := SphereMesh.new()
    cockpit_mesh.radius = 0.78
    cockpit_mesh.height = 0.9
    cockpit_mesh.radial_segments = 10
    cockpit_mesh.rings = 5
    cockpit.mesh = cockpit_mesh
    cockpit.position = Vector3(0,0.18,-0.75)
    cockpit.scale = Vector3(1.0,0.72,0.8)
    cockpit.material_override = _mat(Color(0.12,0.42,0.52,0.88),0.25)
    add_child(cockpit)
    var tail := MeshInstance3D.new()
    var tail_mesh := BoxMesh.new()
    tail_mesh.size = Vector3(0.28,0.3,3.2)
    tail.mesh = tail_mesh
    tail.position = Vector3(0,0.08,2.1)
    tail.material_override = _mat(Color(0.12,0.16,0.19))
    add_child(tail)
    for x in [-0.8,0.8]:
        var skid := MeshInstance3D.new()
        var skid_mesh := CylinderMesh.new()
        skid_mesh.top_radius = 0.07
        skid_mesh.bottom_radius = 0.07
        skid_mesh.height = 3.2
        skid.mesh = skid_mesh
        skid.position = Vector3(x,-0.85,0.0)
        skid.rotation.z = PI/2.0
        skid.material_override = _mat(Color(0.08,0.1,0.12))
        add_child(skid)
    rotor = Node3D.new()
    rotor.position.y = 0.8
    add_child(rotor)
    for i in range(4):
        var blade := MeshInstance3D.new()
        var blade_mesh := BoxMesh.new()
        blade_mesh.size = Vector3(0.22,0.055,7.2)
        blade.mesh = blade_mesh
        blade.rotation.y = float(i)*PI/2.0
        blade.material_override = _mat(Color(0.08,0.1,0.12))
        rotor.add_child(blade)
    tail_rotor = Node3D.new()
    tail_rotor.position = Vector3(0,0.22,3.6)
    add_child(tail_rotor)
    for i in range(3):
        var blade := MeshInstance3D.new()
        var blade_mesh := BoxMesh.new()
        blade_mesh.size = Vector3(0.12,1.3,0.08)
        blade.mesh = blade_mesh
        blade.rotation.z = float(i)*TAU/3.0
        blade.material_override = _mat(Color(0.08,0.1,0.12))
        tail_rotor.add_child(blade)
    search_light = SpotLight3D.new()
    search_light.position = Vector3(0,-0.35,-0.2)
    search_light.rotation.x = PI/2.0
    search_light.light_color = Color(0.82,0.9,1.0)
    search_light.light_energy = 2.2
    search_light.spot_range = 38.0
    search_light.spot_angle = 35.0
    search_light.shadow_enabled = false
    add_child(search_light)

func _physics_process(delta: float) -> void:
    if not is_instance_valid(target):
        return
    orbit_angle += delta * 0.34
    var offset := Vector3(cos(orbit_angle)*23.0, 23.0 + sin(orbit_angle*2.0)*2.0, sin(orbit_angle)*23.0)
    var desired := target.global_position + offset
    global_position = global_position.lerp(desired, clampf(delta*1.6,0.0,1.0))
    var look_target := target.global_position + Vector3.UP*2.0
    look_at(look_target, Vector3.UP)
    if is_instance_valid(rotor):
        rotor.rotate_y(delta*26.0)
    if is_instance_valid(tail_rotor):
        tail_rotor.rotate_z(delta*31.0)

func _mat(color: Color, roughness: float = 0.78) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    return material
