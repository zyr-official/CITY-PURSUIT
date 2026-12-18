extends RefCounted
class_name VehicleFactory

const PALETTES := {
    "apex_gt": {"body": Color("#E64B3C"), "accent": Color("#F7C84B"), "glass": Color("#183B50"), "type": "sport"},
    "vortex_x": {"body": Color("#2766D8"), "accent": Color("#EAF3FF"), "glass": Color("#102B42"), "type": "sport"},
    "ironclad": {"body": Color("#65717C"), "accent": Color("#F1A33C"), "glass": Color("#172A35"), "type": "muscle"},
    "trailhawk": {"body": Color("#668A4A"), "accent": Color("#E4D6B6"), "glass": Color("#1C3434"), "type": "offroad"},
    "night_runner": {"body": Color("#262D42"), "accent": Color("#45D8E8"), "glass": Color("#101D31"), "type": "sport"}
}

static func build(model_id: String) -> Node3D:
    var spec: Dictionary = PALETTES.get(model_id, PALETTES["apex_gt"])
    var root := Node3D.new()
    root.name = "VehicleVisual"
    var body_color: Color = spec["body"]
    var accent_color: Color = spec["accent"]
    var glass_color: Color = spec["glass"]
    var is_truck := model_id == "trailhawk"
    var is_muscle := model_id == "ironclad"
    var is_wide := model_id == "vortex_x" or is_muscle
    var body_mat := _material(body_color, 0.62, 0.27)
    var accent_mat := _material(accent_color, 0.38, 0.32)
    var glass_mat := _material(glass_color, 0.28, 0.16)
    var rubber_mat := _material(Color("#171B20"), 0.0, 0.82)
    var metal_mat := _material(Color("#8997A3"), 0.78, 0.24)
    var dark_mat := _material(Color("#202832"), 0.35, 0.4)
    var lamp_mat := _material(Color("#E9F5FF"), 0.15, 0.18, Color("#B9E8FF") * 0.8)
    var red_mat := _material(Color("#F04448"), 0.1, 0.24, Color("#FF2525") * 0.55)

    _box(root, "Underbody", Vector3(1.82 if not is_wide else 2.02, 0.34, 4.35 if not is_truck else 4.8), Vector3(0, 0.54, 0), dark_mat)
    _box(root, "MainBody", Vector3(1.92 if not is_wide else 2.12, 0.62, 4.25 if not is_truck else 4.55), Vector3(0, 0.83, 0.02), body_mat)
    _box(root, "FrontHood", Vector3(1.78 if not is_wide else 1.96, 0.22, 1.38), Vector3(0, 1.17, -1.34), body_mat)
    _box(root, "RearDeck", Vector3(1.82 if not is_wide else 2.0, 0.2, 0.82), Vector3(0, 1.17, 1.56), body_mat)

    var cabin_z := 0.05 if not is_truck else -0.02
    var cabin_length := 1.9 if not is_truck else 1.72
    var cabin_height := 0.88 if not is_truck else 1.08
    var cabin_width := 1.48 if not is_wide else 1.62
    _box(root, "CabinRoof", Vector3(cabin_width, 0.16, cabin_length), Vector3(0, 1.78 if not is_truck else 1.94, cabin_z), body_mat)
    _box(root, "Windshield", Vector3(cabin_width * 0.96, 0.66 if not is_truck else 0.78, 0.075), Vector3(0, 1.49 if not is_truck else 1.59, cabin_z - cabin_length * 0.48), glass_mat)
    _box(root, "RearGlass", Vector3(cabin_width * 0.94, 0.58 if not is_truck else 0.68, 0.07), Vector3(0, 1.48 if not is_truck else 1.59, cabin_z + cabin_length * 0.48), glass_mat)
    for side in [-1.0, 1.0]:
        _box(root, "SideWindow", Vector3(0.055, 0.54 if not is_truck else 0.65, cabin_length * 0.7), Vector3(side * (cabin_width * 0.51), 1.52 if not is_truck else 1.66, cabin_z), glass_mat)
        _box(root, "Mirror", Vector3(0.22, 0.13, 0.24), Vector3(side * 1.04, 1.37, -0.55), accent_mat)
        _box(root, "SideSkirt", Vector3(0.12, 0.16, 2.35), Vector3(side * 0.98, 0.57, 0.0), dark_mat)
        _box(root, "DoorHandle", Vector3(0.035, 0.045, 0.22), Vector3(side * 0.975, 1.02, 0.35), metal_mat)

    _box(root, "FrontBumper", Vector3(2.0 if not is_wide else 2.18, 0.24, 0.24), Vector3(0, 0.62, -2.18), dark_mat)
    _box(root, "RearBumper", Vector3(2.0 if not is_wide else 2.18, 0.24, 0.24), Vector3(0, 0.62, 2.16), dark_mat)
    _box(root, "FrontGrille", Vector3(0.68, 0.2, 0.045), Vector3(0, 0.91, -2.205), dark_mat)
    for side in [-1.0, 1.0]:
        _box(root, "Headlamp", Vector3(0.42, 0.14, 0.055), Vector3(side * 0.68, 1.04, -2.19), lamp_mat)
        _box(root, "TailLamp", Vector3(0.48, 0.13, 0.06), Vector3(side * 0.67, 1.05, 2.17), red_mat)
        _box(root, "FogLamp", Vector3(0.18, 0.1, 0.05), Vector3(side * 0.72, 0.69, -2.2), lamp_mat)
        _box(root, "WheelArchTrim", Vector3(0.12, 0.48, 0.94), Vector3(side * (1.0 if not is_wide else 1.1), 0.72, -1.34), dark_mat)
        _box(root, "WheelArchTrim", Vector3(0.12, 0.48, 0.94), Vector3(side * (1.0 if not is_wide else 1.1), 0.72, 1.34), dark_mat)

    for axle in [-1.0, 1.0]:
        for side in [-1.0, 1.0]:
            var wheel := Node3D.new()
            wheel.name = "Wheel_FL" if axle < 0.0 and side < 0.0 else "Wheel_FR" if axle < 0.0 else "Wheel_RL" if side < 0.0 else "Wheel_RR"
            wheel.position = Vector3(side * (0.96 if not is_wide else 1.06), 0.48, axle * 1.38)
            root.add_child(wheel)
            var tire := MeshInstance3D.new()
            var tire_mesh := CylinderMesh.new()
            tire_mesh.top_radius = 0.39 if not is_truck else 0.46
            tire_mesh.bottom_radius = tire_mesh.top_radius
            tire_mesh.height = 0.24
            tire_mesh.radial_segments = 12
            tire.mesh = tire_mesh
            tire.rotation.z = PI * 0.5
            tire.material_override = rubber_mat
            wheel.add_child(tire)
            var rim := MeshInstance3D.new()
            var rim_mesh := CylinderMesh.new()
            rim_mesh.top_radius = 0.235
            rim_mesh.bottom_radius = 0.235
            rim_mesh.height = 0.255
            rim_mesh.radial_segments = 10
            rim.mesh = rim_mesh
            rim.rotation.z = PI * 0.5
            rim.material_override = metal_mat
            wheel.add_child(rim)
            for spoke in range(5):
                var spoke_node := MeshInstance3D.new()
                var spoke_mesh := BoxMesh.new()
                spoke_mesh.size = Vector3(0.045, 0.045, 0.29)
                spoke_node.mesh = spoke_mesh
                spoke_node.position = Vector3(side * 0.132, 0.0, 0.0)
                spoke_node.rotation.x = float(spoke) * TAU / 5.0
                spoke_node.material_override = accent_mat
                wheel.add_child(spoke_node)

    # Extra body surfacing: sculpted fenders, hood shoulders, door seams,
    # glass pillars and front/rear fascia details make each silhouette read as a car.
    for side in [-1.0, 1.0]:
        for axle_z in [-1.38, 1.38]:
            var flare := MeshInstance3D.new()
            flare.name = "SculptedWheelFlare"
            var flare_mesh := SphereMesh.new()
            flare_mesh.radius = 0.53 if not is_truck else 0.61
            flare_mesh.height = 0.34
            flare_mesh.radial_segments = 12
            flare_mesh.rings = 6
            flare.mesh = flare_mesh
            flare.scale = Vector3(0.34, 1.0, 1.0)
            flare.position = Vector3(side * (0.99 if not is_wide else 1.09), 0.72, axle_z)
            flare.material_override = body_mat
            root.add_child(flare)
        _box(root, "DoorLowerSculpt", Vector3(0.045, 0.25, 1.18), Vector3(side * (0.985 if not is_wide else 1.095), 0.82, 0.32), body_mat)
        _box(root, "WindowPillarFront", Vector3(0.075, 0.72, 0.09), Vector3(side * (cabin_width * 0.49), 1.53 if not is_truck else 1.66, -0.73), dark_mat)
        _box(root, "WindowPillarRear", Vector3(0.075, 0.68, 0.09), Vector3(side * (cabin_width * 0.49), 1.52 if not is_truck else 1.65, 0.78), dark_mat)
        _box(root, "MirrorIndicator", Vector3(0.045, 0.045, 0.12), Vector3(side * 1.145, 1.39, -0.57), lamp_mat)
        _box(root, "FrontAirIntake", Vector3(0.34, 0.12, 0.055), Vector3(side * 0.72, 0.67, -2.205), dark_mat)
        _box(root, "RearReflector", Vector3(0.22, 0.045, 0.04), Vector3(side * 0.82, 0.72, 2.19), red_mat)

    _box(root, "HoodShoulderL", Vector3(0.12, 0.07, 1.18), Vector3(-0.77, 1.285, -1.32), accent_mat if is_muscle else body_mat)
    _box(root, "HoodShoulderR", Vector3(0.12, 0.07, 1.18), Vector3(0.77, 1.285, -1.32), accent_mat if is_muscle else body_mat)
    _box(root, "FrontGrilleBar", Vector3(0.72, 0.045, 0.06), Vector3(0, 0.99, -2.225), metal_mat)
    _box(root, "RearDiffuserLip", Vector3(1.48, 0.08, 0.22), Vector3(0, 0.48, 2.22), dark_mat)
    _box(root, "RoofAntenna", Vector3(0.035, 0.18, 0.035), Vector3(0.42, 1.91 if not is_truck else 2.18, 0.54), dark_mat)

    # Side skirts and lower front/rear lips are deliberately layered, not flat decals.
    _box(root, "FrontLowerLip", Vector3(1.72, 0.09, 0.18), Vector3(0, 0.49, -2.25), accent_mat)
    _box(root, "RearLowerLip", Vector3(1.62, 0.08, 0.16), Vector3(0, 0.49, 2.22), accent_mat)

    if model_id == "apex_gt":
        _box(root, "RearWing", Vector3(2.0, 0.09, 0.34), Vector3(0, 1.53, 1.85), accent_mat)
        for side in [-1.0, 1.0]:
            _box(root, "WingSupport", Vector3(0.08, 0.34, 0.08), Vector3(side * 0.58, 1.38, 1.78), dark_mat)
        _box(root, "HoodVent", Vector3(0.7, 0.035, 0.34), Vector3(0, 1.29, -1.38), dark_mat)
    elif model_id == "vortex_x":
        _box(root, "RoofStripe", Vector3(0.24, 0.025, 1.68), Vector3(0, 1.87, 0.02), accent_mat)
        _box(root, "FrontSplitter", Vector3(2.2, 0.07, 0.38), Vector3(0, 0.48, -2.24), accent_mat)
        _box(root, "RearDiffuser", Vector3(1.4, 0.14, 0.28), Vector3(0, 0.45, 2.17), dark_mat)
    elif model_id == "ironclad":
        _box(root, "Supercharger", Vector3(0.5, 0.2, 0.48), Vector3(0, 1.34, -1.28), metal_mat)
        _box(root, "MuscleStripe", Vector3(0.25, 0.025, 2.7), Vector3(0, 1.29, 0.05), accent_mat)
        for side in [-1.0, 1.0]:
            _box(root, "Exhaust", Vector3(0.16, 0.13, 0.34), Vector3(side * 0.64, 0.52, 2.25), metal_mat)
    elif model_id == "trailhawk":
        _box(root, "CargoBed", Vector3(1.58, 0.34, 1.3), Vector3(0, 1.27, 1.38), dark_mat)
        _box(root, "RoofRack", Vector3(1.45, 0.09, 1.5), Vector3(0, 2.16, 0.05), metal_mat)
        _box(root, "BullBar", Vector3(2.05, 0.36, 0.12), Vector3(0, 0.94, -2.28), metal_mat)
        for side in [-1.0, 1.0]:
            _box(root, "OffroadFlare", Vector3(0.18, 0.2, 1.08), Vector3(side * 1.08, 0.72, 0.0), body_mat)
    elif model_id == "night_runner":
        _box(root, "NeonFrontLip", Vector3(2.0, 0.06, 0.18), Vector3(0, 0.51, -2.22), accent_mat)
        _box(root, "RoofFin", Vector3(0.12, 0.32, 0.52), Vector3(0, 2.0, 0.38), accent_mat)
        _box(root, "RearLightBar", Vector3(1.35, 0.1, 0.07), Vector3(0, 1.1, 2.19), red_mat)
    return root

static func _material(color: Color, metallic: float, roughness: float, emission: Color = Color.BLACK) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.metallic = metallic
    mat.roughness = roughness
    if emission != Color.BLACK:
        mat.emission_enabled = true
        mat.emission = emission
    return mat

static func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = size
    node.mesh = mesh
    node.position = pos
    node.material_override = material
    parent.add_child(node)
    return node
