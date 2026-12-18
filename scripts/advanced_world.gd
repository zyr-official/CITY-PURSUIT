extends Node3D

# Additional traversable landmarks and district identity. Geometry is deliberately
# modular and uses simple collision primitives for stable Android performance.
func build(world: Node3D) -> void:
    _district_sign(world, Vector3(-205, 0, -235), "OLD TOWN", Color(0.82,0.42,0.18))
    _district_sign(world, Vector3(205, 0, -235), "DOWNTOWN", Color(0.16,0.52,0.72))
    _district_sign(world, Vector3(-205, 0, 235), "SUBURBS", Color(0.24,0.58,0.27))
    _district_sign(world, Vector3(205, 0, 235), "INDUSTRIAL", Color(0.62,0.38,0.22))
    _bridge(world)
    _tunnel(world)
    _dirt_route(world)
    _parking_lot(world, Vector3(185,0,175))
    _service_plaza(world, Vector3(-185,0,175))

func _mat(color: Color, roughness: float = 0.9) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    return material

func _box(root: Node3D, p: Vector3, size: Vector3, color: Color, solid: bool = false, rotation: Vector3 = Vector3.ZERO) -> Node3D:
    var holder: Node3D
    if solid:
        var body := StaticBody3D.new()
        var collision := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        collision.shape = shape
        body.add_child(collision)
        holder = body
    else:
        holder = Node3D.new()
    var mesh_instance := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mesh_instance.mesh = mesh
    mesh_instance.material_override = _mat(color)
    holder.add_child(mesh_instance)
    holder.position = p
    holder.rotation = rotation
    root.add_child(holder)
    return holder

func _district_sign(world: Node3D, p: Vector3, label: String, tint: Color) -> void:
    _box(world, p + Vector3(0,2.1,0), Vector3(0.22,4.2,0.22), Color(0.12,0.15,0.17), true)
    _box(world, p + Vector3(0,4.1,0), Vector3(9.0,1.9,0.42), tint, true)
    var text := Label3D.new()
    text.text = label
    text.font_size = 56
    text.pixel_size = 0.012
    text.position = p + Vector3(0,4.1,0.25)
    text.modulate = Color(1,1,1)
    text.outline_size = 10
    world.add_child(text)

func _bridge(world: Node3D) -> void:
    # Elevated cross-town bridge with solid ramps, guard rails and supports.
    _box(world, Vector3(0,3.2,210), Vector3(112,0.9,13), Color(0.22,0.25,0.27), true)
    for side in [-1.0,1.0]:
        _box(world, Vector3(0,4.0,210 + side*6.4), Vector3(112,1.1,0.38), Color(0.55,0.59,0.59), true)
        for x in range(-48,49,12):
            _box(world, Vector3(float(x),1.55,210+side*4.8), Vector3(1.0,3.1,1.0), Color(0.48,0.49,0.46), true)
    _box(world, Vector3(-66,1.55,210), Vector3(22,0.8,13), Color(0.22,0.25,0.27), true, Vector3(0,0,deg_to_rad(7.5)))
    _box(world, Vector3(66,1.55,210), Vector3(22,0.8,13), Color(0.22,0.25,0.27), true, Vector3(0,0,deg_to_rad(-7.5)))
    for x in [-78.0,78.0]:
        _box(world, Vector3(x,0.8,210), Vector3(1.0,1.6,15), Color(0.5,0.52,0.5), true)

func _tunnel(world: Node3D) -> void:
    # Open-ended underpass around the existing east-west road.
    for side in [-1.0,1.0]:
        _box(world, Vector3(0,3.0,side*8.0), Vector3(92,6.0,1.0), Color(0.34,0.37,0.39), true)
    _box(world, Vector3(0,6.1,0), Vector3(92,0.8,17), Color(0.25,0.28,0.3), true)
    for x in range(-42,43,14):
        _box(world, Vector3(float(x),5.65,0), Vector3(0.18,0.18,15), Color(0.8,0.76,0.62), false)
    for x in [-45.0,45.0]:
        _box(world, Vector3(x,3.0,0), Vector3(1.0,6.0,17), Color(0.42,0.45,0.45), true)

func _dirt_route(world: Node3D) -> void:
    var dirt := _mat(Color(0.42,0.31,0.19))
    for segment in range(18):
        var z := -220.0 + float(segment)*24.0
        var patch := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = Vector3(8.5,0.12,24.0)
        patch.mesh = mesh
        patch.position = Vector3(258,0.035,z)
        patch.material_override = dirt
        world.add_child(patch)
        for side in [-1.0,1.0]:
            _box(world, Vector3(258+side*4.7,0.12,z), Vector3(0.32,0.22,24), Color(0.36,0.34,0.27), false)
        for rut in [-1.8,1.8]:
            _box(world, Vector3(258+rut,0.105,z), Vector3(0.16,0.035,23), Color(0.25,0.2,0.14), false)

func _parking_lot(world: Node3D, origin: Vector3) -> void:
    _box(world, origin + Vector3(0,0.04,0), Vector3(34,0.12,26), Color(0.16,0.18,0.19), true)
    for i in range(7):
        var x := -14.0 + float(i)*4.6
        _box(world, origin + Vector3(x,0.12,0), Vector3(0.12,0.025,21), Color(0.9,0.88,0.76), false)
    _box(world, origin + Vector3(0,0.16,-12.5), Vector3(34,0.22,0.35), Color(0.95,0.83,0.18), false)
    for x in [-13.0,13.0]:
        _box(world, origin + Vector3(x,2.0,-15.0), Vector3(0.25,4.0,0.25), Color(0.12,0.14,0.15), true)
    _box(world, origin + Vector3(0,4.0,-15.0), Vector3(27,0.25,0.25), Color(0.12,0.14,0.15), false)

func _service_plaza(world: Node3D, origin: Vector3) -> void:
    _box(world, origin + Vector3(0,0.08,0), Vector3(28,0.18,22), Color(0.34,0.36,0.34), true)
    # Branded service canopy, illuminated sign and three repair/refuel bays.
    _box(world, origin + Vector3(0,4.0,3.8), Vector3(30,0.35,12), Color(0.13,0.17,0.2), true)
    _box(world, origin + Vector3(0,4.25,3.8), Vector3(25,0.18,7.5), Color(0.92,0.16,0.045), false)
    var sign := Label3D.new()
    sign.text = "PIT STOP  •  REPAIR"
    sign.font_size = 48
    sign.pixel_size = 0.012
    sign.position = origin + Vector3(0,5.0,7.8)
    sign.modulate = Color(1.0,0.9,0.55)
    sign.outline_size = 8
    world.add_child(sign)
    for x in [-12.0,0.0,12.0]:
        _box(world, origin + Vector3(x,2.0,8.0), Vector3(0.35,4.0,0.35), Color(0.18,0.2,0.22), true)
    for i in range(3):
        var x := -8.0 + float(i)*8.0
        _box(world, origin + Vector3(x,1.0,-2.0), Vector3(2.2,1.8,1.7), Color(0.88,0.83,0.68), true)
        _box(world, origin + Vector3(x,1.95,-2.0), Vector3(2.4,0.16,1.9), Color(0.9,0.18,0.06), false)
        _box(world, origin + Vector3(x,1.0,-1.1), Vector3(1.1,0.75,0.08), Color(0.05,0.14,0.18), false)
        _box(world, origin + Vector3(x+1.25,0.9,-1.2), Vector3(0.12,1.1,0.12), Color(0.08,0.09,0.1), false)
