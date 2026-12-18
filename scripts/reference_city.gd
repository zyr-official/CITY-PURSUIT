extends Node3D

# Closed perimeter route and reference-sheet low-poly greenery.
# Uses original procedural meshes; no external game assets are copied.

var rng := RandomNumberGenerator.new()

func build(world: Node3D) -> void:
    rng.seed = 734921
    _build_loop_road(world)
    _build_greenery(world)

func _build_loop_road(world: Node3D) -> void:
    var asphalt := _mat(Color(0.105, 0.125, 0.15))
    var curb := _mat(Color(0.68, 0.66, 0.58))
    var lane := _mat(Color(0.93, 0.88, 0.69))
    # Four connected sides form a continuous closed route around the city.
    _box(world, Vector3(0, -0.10, -245), Vector3(490, 0.22, 17), asphalt, true)
    _box(world, Vector3(0, -0.10, 245), Vector3(490, 0.22, 17), asphalt, true)
    _box(world, Vector3(-245, -0.10, 0), Vector3(17, 0.22, 490), asphalt, true)
    _box(world, Vector3(245, -0.10, 0), Vector3(17, 0.22, 490), asphalt, true)
    for side in [-1.0, 1.0]:
        _box(world, Vector3(0, 0.015, -245 + side * 10.1), Vector3(490, 0.12, 1.1), curb, false)
        _box(world, Vector3(0, 0.015, 245 + side * 10.1), Vector3(490, 0.12, 1.1), curb, false)
        _box(world, Vector3(-245 + side * 10.1, 0.015, 0), Vector3(1.1, 0.12, 490), curb, false)
        _box(world, Vector3(245 + side * 10.1, 0.015, 0), Vector3(1.1, 0.12, 490), curb, false)
    # Broken centre markings; corners remain clear for smooth turns.
    for t in range(-22, 23):
        var a := float(t) * 10.0
        if absf(a) < 205.0:
            _box(world, Vector3(a, 0.035, -245), Vector3(4.0, 0.035, 0.16), lane, false)
            _box(world, Vector3(a, 0.035, 245), Vector3(4.0, 0.035, 0.16), lane, false)
            _box(world, Vector3(-245, 0.035, a), Vector3(0.16, 0.035, 4.0), lane, false)
            _box(world, Vector3(245, 0.035, a), Vector3(0.16, 0.035, 4.0), lane, false)

func _build_greenery(world: Node3D) -> void:
    # Four landscaped corner parks, with oak, fir and willow silhouettes.
    for corner in [Vector2(-1,-1), Vector2(1,-1), Vector2(-1,1), Vector2(1,1)]:
        var c := Vector3(corner.x * 213.0, 0.0, corner.y * 213.0)
        _box(world, c + Vector3(0,-0.025,0), Vector3(35,0.12,30), _mat(Color(0.43,0.68,0.25)), false)
        _tree(world, c + Vector3(-10,0,-6), 0)
        _tree(world, c + Vector3(0,0,7), 1)
        _tree(world, c + Vector3(10,0,-5), 2)
        _rock(world, c + Vector3(-5,0,10))
        _hedge(world, c + Vector3(8,0,10), Vector3(9,1.05,1.3))
        _flower_patch(world, c + Vector3(-12,0,9))
    # Short rows of hedges and planters soften the residential blocks.
    for x in [-175.0, -105.0, -35.0, 35.0, 105.0, 175.0]:
        _hedge(world, Vector3(x,0,-190), Vector3(8,1.0,1.25))
        _hedge(world, Vector3(x,0,190), Vector3(8,1.0,1.25))
        _planter(world, Vector3(x+12,0,-190))
        _planter(world, Vector3(x-12,0,190))

func _tree(world: Node3D, p: Vector3, kind: int) -> void:
    var root := Node3D.new()
    root.position = p
    world.add_child(root)
    _cylinder(root, Vector3(0,1.35,0), 0.22,0.34,2.7,Color(0.39,0.22,0.12),6)
    if kind == 1:
        for i in range(5):
            var radius := 1.65 - float(i) * 0.22
            _cone(root, Vector3(0,2.2 + float(i)*0.82,0), radius, 2.0, Color(0.12 + float(i)*0.018,0.34 + float(i)*0.035,0.13), 7)
    elif kind == 2:
        # Willow: layered drooping leaf clusters around an open crown.
        for i in range(7):
            var angle := TAU * float(i) / 7.0
            var x := cos(angle) * 1.1
            var z := sin(angle) * 1.1
            _sphere(root, Vector3(x,3.55,z), Vector3(0.9,0.85,0.9), Color(0.52,0.72,0.29))
            _cone(root, Vector3(x*1.35,2.65,z*1.35), 0.32, 1.8, Color(0.48,0.69,0.28), 6, PI)
        _sphere(root, Vector3(0,4.0,0), Vector3(1.15,0.9,1.15), Color(0.61,0.78,0.35))
    else:
        var greens := [Color(0.34,0.59,0.18), Color(0.46,0.69,0.22), Color(0.27,0.52,0.15), Color(0.56,0.73,0.29)]
        for i in range(9):
            var angle := TAU * float(i) / 9.0
            var radius := rng.randf_range(0.55,1.35)
            var y := rng.randf_range(3.0,4.35)
            _sphere(root, Vector3(cos(angle)*radius,y,sin(angle)*radius), Vector3(0.9,0.82,0.9), greens[i%greens.size()])
        _sphere(root, Vector3(0,4.1,0), Vector3(1.0,0.95,1.0), greens[1])

func _rock(world: Node3D, p: Vector3) -> void:
    var mi := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 1.0
    mesh.height = 1.5
    mesh.radial_segments = 5
    mesh.rings = 2
    mi.mesh = mesh
    mi.position = p + Vector3(0,0.55,0)
    mi.scale = Vector3(1.7,0.8,1.25)
    mi.material_override = _mat(Color(0.48,0.48,0.42))
    world.add_child(mi)

func _hedge(world: Node3D, p: Vector3, size: Vector3) -> void:
    _box(world, p + Vector3(0,size.y*0.5,0), size, _mat(Color(0.19,0.43,0.13)), false)
    for i in range(5):
        var x := -size.x*0.42 + float(i)*size.x*0.21
        _sphere(world, p + Vector3(x,size.y*0.78,0), Vector3(0.75,0.48,0.78), Color(0.28,0.54,0.16))

func _flower_patch(world: Node3D, p: Vector3) -> void:
    for i in range(12):
        var x := rng.randf_range(-3.5,3.5)
        var z := rng.randf_range(-2.2,2.2)
        _cylinder(world, p + Vector3(x,0.22,z), 0.025,0.035,0.42,Color(0.20,0.42,0.12),5)
        var petal: Color = [Color(1.0,0.78,0.2),Color(0.96,0.46,0.58),Color(0.95,0.91,0.75)][i%3]
        _sphere(world, p + Vector3(x,0.46,z), Vector3(0.16,0.12,0.16), petal)

func _planter(world: Node3D, p: Vector3) -> void:
    _box(world, p + Vector3(0,0.35,0), Vector3(1.55,0.7,1.25), _mat(Color(0.65,0.59,0.47)), true)
    _box(world, p + Vector3(0,0.76,0), Vector3(1.35,0.12,1.05), _mat(Color(0.22,0.48,0.15)), false)
    _sphere(world, p + Vector3(0,1.2,0), Vector3(0.48,0.68,0.48), Color(0.34,0.62,0.18))

func _box(world: Node3D, p: Vector3, size: Vector3, material: Material, solid: bool) -> void:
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
    mesh_instance.material_override = material
    holder.add_child(mesh_instance)
    holder.position = p
    world.add_child(holder)

func _cylinder(root: Node3D, p: Vector3, top: float, bottom: float, height: float, color: Color, sides: int) -> void:
    var mi := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = top
    mesh.bottom_radius = bottom
    mesh.height = height
    mesh.radial_segments = sides
    mi.mesh = mesh
    mi.position = p
    mi.material_override = _mat(color)
    root.add_child(mi)

func _cone(root: Node3D, p: Vector3, radius: float, height: float, color: Color, sides: int, rotation_x: float = 0.0) -> void:
    var mi := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = 0.0
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = sides
    mi.mesh = mesh
    mi.position = p
    mi.rotation.x = rotation_x
    mi.material_override = _mat(color)
    root.add_child(mi)

func _sphere(root: Node3D, p: Vector3, scale_value: Vector3, color: Color) -> void:
    var mi := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radial_segments = 6
    mesh.rings = 3
    mi.mesh = mesh
    mi.position = p
    mi.scale = scale_value
    mi.material_override = _mat(color)
    root.add_child(mi)

func _mat(color: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = 0.92
    return m
