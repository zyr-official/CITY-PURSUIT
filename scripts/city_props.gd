extends Node3D

# Modular, lightweight low-poly street props inspired by the supplied turnaround sheet.
# All pieces are real 3D meshes; solid props receive simple collision bodies.

func build(world: Node3D) -> void:
    _traffic_light(world, Vector3(-83.0, 0.0, -9.0), false)
    _traffic_light(world, Vector3(83.0, 0.0, 131.0), true)
    _shelter(world, Vector3(-82.0, 0.0, 18.0), 0.0)
    _billboard(world, Vector3(151.0, 0.0, -12.0), PI)
    _billboard(world, Vector3(-151.0, 0.0, 132.0), 0.0)
    _dumpster(world, Vector3(91.0, 0.0, 91.0), false)
    _dumpster(world, Vector3(-91.0, 0.0, -91.0), true)
    _barrier(world, Vector3(69.0, 0.0, 11.0), 0.0)
    _barrier(world, Vector3(75.0, 0.0, 11.0), 0.0)
    _street_lamp(world, Vector3(-12.0, 0.0, 14.0))
    _street_lamp(world, Vector3(152.0, 0.0, 74.0))
    _hydrant(world, Vector3(-14.0, 0.0, 15.8))
    _hydrant(world, Vector3(154.0, 0.0, 75.8))
    # Repeated street furniture gives the sidewalks a lived-in scale.
    for bx in range(-2, 3, 2):
        for bz in range(-2, 3, 2):
            var cx := float(bx) * 70.0 + 35.0
            var cz := float(bz) * 70.0 + 35.0
            _bench(world, Vector3(cx - 5.0, 0.0, cz - 18.0), 0.0)
            _street_bin(world, Vector3(cx + 6.0, 0.0, cz - 18.0), (bx + bz) % 4 == 0)
            _utility_cabinet(world, Vector3(cx - 7.0, 0.0, cz + 18.0))
            _bollards(world, Vector3(cx + 8.0, 0.0, cz + 18.0))

func _mat(color: Color, roughness: float = 0.82, metallic: float = 0.0, emission: Color = Color.BLACK) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    m.metallic = metallic
    if emission != Color.BLACK:
        m.emission_enabled = true
        m.emission = emission
    return m

func _mesh_box(root: Node3D, p: Vector3, size: Vector3, color: Color, solid: bool = false) -> Node3D:
    var holder: Node3D
    if solid:
        var body := StaticBody3D.new()
        var shape := CollisionShape3D.new()
        var box_shape := BoxShape3D.new()
        box_shape.size = size
        shape.shape = box_shape
        body.add_child(shape)
        holder = body
    else:
        holder = Node3D.new()
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mi.mesh = mesh
    mi.material_override = _mat(color)
    holder.add_child(mi)
    holder.position = p
    root.add_child(holder)
    return holder

func _mesh_cylinder(root: Node3D, p: Vector3, top: float, bottom: float, height: float, color: Color, sides: int = 8) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = top
    mesh.bottom_radius = bottom
    mesh.height = height
    mesh.radial_segments = sides
    mi.mesh = mesh
    mi.position = p
    mi.material_override = _mat(color, 0.7, 0.12)
    root.add_child(mi)
    return mi

func _traffic_light(world: Node3D, p: Vector3, horizontal: bool) -> void:
    var root := Node3D.new()
    root.position = p
    if horizontal:
        root.rotation.y = PI
    world.add_child(root)
    var dark := Color(0.055, 0.07, 0.075)
    _mesh_cylinder(root, Vector3(0, 2.8, 0), 0.075, 0.12, 5.6, dark, 7)
    _mesh_box(root, Vector3(0.0, 5.35, -0.75), Vector3(2.2, 0.13, 0.13), dark)
    _mesh_box(root, Vector3(0.95, 4.65, -0.75), Vector3(0.42, 1.65, 0.42), dark)
    _mesh_box(root, Vector3(0.95, 4.65, -0.51), Vector3(0.32, 1.48, 0.06), Color(0.025,0.03,0.035))
    var colors := [Color(0.95,0.045,0.025), Color(1.0,0.62,0.035), Color(0.03,0.78,0.18)]
    var emissions := [Color(0.9,0.015,0.005), Color(0.9,0.38,0.005), Color(0.005,0.65,0.08)]
    for i in range(3):
        var lens := MeshInstance3D.new()
        var sphere := SphereMesh.new()
        sphere.radius = 0.115
        sphere.height = 0.23
        sphere.radial_segments = 8
        sphere.rings = 4
        lens.mesh = sphere
        lens.position = Vector3(0.95, 5.12 - float(i)*0.46, -0.465)
        lens.material_override = _mat(colors[i], 0.25, 0.0, emissions[i] * 0.32)
        root.add_child(lens)
    _mesh_box(root, Vector3(0.95,5.55,-0.75), Vector3(0.6,0.12,0.52), Color(0.07,0.08,0.08))

func _shelter(world: Node3D, p: Vector3, angle: float) -> void:
    var root := Node3D.new()
    root.position = p
    root.rotation.y = angle
    world.add_child(root)
    var frame := Color(0.08,0.29,0.32)
    var glass := _mat(Color(0.43,0.72,0.76,0.38), 0.22, 0.08)
    for x in [-2.15, 2.15]:
        _mesh_box(root, Vector3(x,1.35,-0.72), Vector3(0.14,2.7,0.14), frame)
        _mesh_box(root, Vector3(x,1.35,0.72), Vector3(0.14,2.7,0.14), frame)
        _mesh_box(root, Vector3(x,2.58,0), Vector3(0.16,0.14,1.55), frame)
    _mesh_box(root, Vector3(0,2.58,-0.72), Vector3(4.35,0.14,0.14), frame)
    _mesh_box(root, Vector3(0,2.58,0.72), Vector3(4.35,0.14,0.14), frame)
    _mesh_box(root, Vector3(0,2.66,0), Vector3(4.55,0.13,1.75), Color(0.12,0.23,0.25))
    # Segmented transparent canopy creates a shallow curved roof silhouette.
    for i in range(5):
        var panel := _mesh_box(root, Vector3(-1.72 + float(i)*0.86,2.78,0), Vector3(0.82,0.08,1.55), Color(0.42,0.67,0.7))
        panel.rotation.x = deg_to_rad(-5.0 + float(i)*2.5)
    var back := MeshInstance3D.new()
    var back_mesh := BoxMesh.new()
    back_mesh.size = Vector3(4.0,1.55,0.055)
    back.mesh = back_mesh
    back.position = Vector3(0,1.48,-0.67)
    back.material_override = glass
    root.add_child(back)
    _mesh_box(root, Vector3(0,0.63,0.28), Vector3(3.15,0.16,0.72), Color(0.42,0.22,0.11))
    _mesh_box(root, Vector3(0,0.94,-0.02), Vector3(3.15,0.72,0.12), Color(0.45,0.24,0.12))
    _mesh_box(root, Vector3(-1.62,1.75,0.79), Vector3(0.52,0.95,0.09), Color(0.92,0.88,0.72))
    _mesh_box(root, Vector3(-1.62,1.75,0.85), Vector3(0.39,0.76,0.035), Color(0.13,0.36,0.43))

func _billboard(world: Node3D, p: Vector3, angle: float) -> void:
    var root := Node3D.new()
    root.position = p
    root.rotation.y = angle
    world.add_child(root)
    var steel := Color(0.17,0.2,0.22)
    for x in [-2.25,2.25]:
        _mesh_box(root, Vector3(x,2.35,0), Vector3(0.18,4.7,0.18), steel, true)
        _mesh_box(root, Vector3(x,0.18,0), Vector3(0.72,0.22,0.72), Color(0.22,0.24,0.24))
    _mesh_box(root, Vector3(0,4.5,0), Vector3(5.1,2.65,0.28), Color(0.12,0.14,0.16), true)
    _mesh_box(root, Vector3(0,4.5,0.17), Vector3(4.78,2.32,0.06), Color(0.18,0.54,0.65))
    # Faceted color blocks make the sign face read as a printed advert.
    var swatches := [Color(0.98,0.37,0.12),Color(1.0,0.72,0.18),Color(0.15,0.63,0.78),Color(0.35,0.42,0.78)]
    for i in range(4):
        _mesh_box(root, Vector3(-1.75 + float(i)*1.15,4.5,0.215), Vector3(1.0,1.65,0.025), swatches[i])
    _mesh_box(root, Vector3(0,3.05,0), Vector3(5.2,0.18,0.38), steel)
    _mesh_box(root, Vector3(0,5.92,0), Vector3(5.2,0.18,0.38), steel)
    _mesh_box(root, Vector3(0,4.5,-0.28), Vector3(4.6,0.12,0.12), steel)
    _mesh_box(root, Vector3(-1.4,4.5,-0.32), Vector3(0.12,2.1,0.12), steel)
    _mesh_box(root, Vector3(1.4,4.5,-0.32), Vector3(0.12,2.1,0.12), steel)

func _dumpster(world: Node3D, p: Vector3, recycle: bool) -> void:
    var root := Node3D.new()
    root.position = p
    world.add_child(root)
    var green := Color(0.035,0.32,0.22) if recycle else Color(0.12,0.25,0.23)
    _mesh_box(root, Vector3(0,0.72,0), Vector3(1.65,1.25,1.05), green, true)
    _mesh_box(root, Vector3(0,1.38,0), Vector3(1.78,0.16,1.12), Color(0.055,0.09,0.085))
    _mesh_box(root, Vector3(0,1.48,-0.05), Vector3(1.7,0.08,0.95), Color(0.075,0.12,0.11))
    for x in [-0.62,0.62]:
        for z in [-0.43,0.43]:
            var wheel := _mesh_cylinder(root, Vector3(x,0.16,z), 0.13,0.13,0.11,Color(0.035,0.04,0.045),10)
            wheel.rotation.z = PI*0.5
    for x in [-0.48,0.48]:
        _mesh_box(root, Vector3(x,0.72,0.54), Vector3(0.07,0.86,0.035), Color(0.2,0.39,0.31))
    if recycle:
        _mesh_box(root, Vector3(0,0.78,0.57), Vector3(0.55,0.42,0.035), Color(0.1,0.55,0.28))

func _barrier(world: Node3D, p: Vector3, angle: float) -> void:
    var root := Node3D.new()
    root.position = p
    root.rotation.y = angle
    world.add_child(root)
    var orange := Color(0.96,0.28,0.045)
    _mesh_box(root, Vector3(0,0.92,0), Vector3(3.8,0.88,0.28), Color(0.92,0.9,0.79), true)
    for i in range(5):
        var stripe := _mesh_box(root, Vector3(-1.48 + float(i)*0.74,0.92,0.16), Vector3(0.38,0.92,0.045), orange)
        stripe.rotation.z = deg_to_rad(28.0)
    for x in [-1.62,1.62]:
        _mesh_box(root, Vector3(x,0.24,0), Vector3(0.22,0.48,0.42), Color(0.15,0.17,0.17))
        _mesh_cylinder(root, Vector3(x,1.52,0), 0.13,0.13,0.12,Color(1.0,0.65,0.12),8)

func _street_lamp(world: Node3D, p: Vector3) -> void:
    var root := Node3D.new()
    root.position = p
    world.add_child(root)
    var iron := Color(0.09,0.105,0.12)
    _mesh_cylinder(root, Vector3(0,2.5,0), 0.07,0.16,5.0,iron,7)
    _mesh_cylinder(root, Vector3(0,0.22,0), 0.24,0.28,0.42,iron,8)
    _mesh_box(root, Vector3(0,4.95,-0.34), Vector3(0.12,0.12,0.75), iron)
    _mesh_box(root, Vector3(0,4.72,-0.68), Vector3(0.52,0.16,0.58), iron)
    var lantern := MeshInstance3D.new()
    var lantern_mesh := PrismMesh.new()
    lantern_mesh.size = Vector3(0.44,0.52,0.44)
    lantern.mesh = lantern_mesh
    lantern.position = Vector3(0,4.39,-0.68)
    lantern.material_override = _mat(Color(1.0,0.73,0.32),0.28,0.0,Color(1.0,0.48,0.12)*0.35)
    root.add_child(lantern)
    var glow := OmniLight3D.new()
    glow.position = Vector3(0,4.25,-0.68)
    glow.light_color = Color(1.0,0.68,0.34)
    glow.light_energy = 0.42
    glow.omni_range = 8.0
    glow.shadow_enabled = false
    root.add_child(glow)

func _hydrant(world: Node3D, p: Vector3) -> void:
    var root := Node3D.new()
    root.position = p
    world.add_child(root)
    var red := Color(0.78,0.035,0.025)
    _mesh_cylinder(root, Vector3(0,0.46,0), 0.22,0.29,0.72,red,8)
    _mesh_cylinder(root, Vector3(0,0.88,0), 0.27,0.27,0.18,red,8)
    _mesh_cylinder(root, Vector3(0,1.08,0), 0.16,0.16,0.25,red,8)
    for side in [-1.0,1.0]:
        _mesh_cylinder(root, Vector3(side*0.29,0.62,0), 0.12,0.15,0.24,red,8).rotation.z = PI*0.5
    _mesh_cylinder(root, Vector3(0,0.08,0), 0.34,0.34,0.16,Color(0.16,0.17,0.17),8)

func _bench(world: Node3D, p: Vector3, angle: float) -> void:
    var root := Node3D.new()
    root.position = p
    root.rotation.y = angle
    world.add_child(root)
    var wood := Color(0.48, 0.25, 0.12)
    var metal := Color(0.12, 0.15, 0.17)
    _mesh_box(root, Vector3(0,0.58,0), Vector3(2.15,0.13,0.62), wood)
    for i in range(3):
        _mesh_box(root, Vector3(0,0.98,-0.23+float(i)*0.23), Vector3(2.15,0.13,0.12), wood)
    for x in [-0.82,0.82]:
        _mesh_box(root, Vector3(x,0.32,0), Vector3(0.12,0.58,0.55), metal)
        _mesh_box(root, Vector3(x,0.82,-0.22), Vector3(0.12,0.9,0.12), metal)

func _street_bin(world: Node3D, p: Vector3, recycling: bool) -> void:
    var root := Node3D.new()
    root.position = p
    world.add_child(root)
    var body_color := Color(0.04,0.36,0.23) if recycling else Color(0.16,0.2,0.22)
    _mesh_cylinder(root, Vector3(0,0.58,0), 0.42,0.48,1.12,body_color,10)
    _mesh_cylinder(root, Vector3(0,1.17,0), 0.49,0.49,0.12,Color(0.07,0.09,0.1),10)
    _mesh_box(root, Vector3(0,1.25,0), Vector3(0.38,0.05,0.24), Color(0.025,0.03,0.035))
    if recycling:
        _mesh_box(root, Vector3(0,0.62,0.47), Vector3(0.42,0.28,0.035), Color(0.12,0.72,0.34))

func _utility_cabinet(world: Node3D, p: Vector3) -> void:
    var root := Node3D.new()
    root.position = p
    world.add_child(root)
    _mesh_box(root, Vector3(0,0.72,0), Vector3(0.9,1.42,0.55), Color(0.34,0.43,0.43), true)
    _mesh_box(root, Vector3(0,0.74,0.29), Vector3(0.68,1.12,0.035), Color(0.23,0.31,0.32))
    for y in [0.35,0.55,0.77,0.99]:
        _mesh_box(root, Vector3(-0.2,y,0.32), Vector3(0.25,0.035,0.025), Color(0.68,0.73,0.68))
    _mesh_cylinder(root, Vector3(0.3,1.23,0.32), 0.045,0.045,0.08,Color(0.95,0.58,0.08),8)

func _bollards(world: Node3D, p: Vector3) -> void:
    for i in range(3):
        var x := p.x + float(i) * 0.8
        _mesh_cylinder(world, Vector3(x,0.48,p.z), 0.13,0.16,0.96,Color(0.88,0.48,0.08),8)
        _mesh_cylinder(world, Vector3(x,0.88,p.z), 0.14,0.14,0.12,Color(0.96,0.9,0.68),8)
