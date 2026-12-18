extends Control

var target: Node3D
var police: Node3D
var objective: Node3D
const RANGE_METERS := 150.0
var redraw_clock := 0.0

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    custom_minimum_size = Vector2(148, 148)

func _process(delta: float) -> void:
    redraw_clock += delta
    if redraw_clock >= 0.08:
        redraw_clock = 0.0
        queue_redraw()

func _world_to_map(world: Vector3, center: Vector3) -> Vector2:
    var dx := fposmod(world.x - center.x + 200.0, 400.0) - 200.0
    var dz := fposmod(world.z - center.z + 200.0, 400.0) - 200.0
    var scale := minf(size.x, size.y) / (RANGE_METERS * 2.0)
    return size * 0.5 + Vector2(dx, dz) * scale

func _draw() -> void:
    var rect := Rect2(Vector2.ZERO, size)
    var center := size * 0.5
    draw_rect(rect, Color(0.008, 0.018, 0.03, 0.94), true)
    draw_rect(rect, Color(0.10, 0.66, 0.82, 0.95), false, 2.5)
    draw_circle(center, minf(size.x, size.y) * 0.47, Color(0.06, 0.12, 0.16, 0.22), false, 1.0)
    if not is_instance_valid(target):
        return
    var player_pos := target.global_position
    var scale := minf(size.x, size.y) / (RANGE_METERS * 2.0)
    for road in range(-5, 6):
        var offset := float(road) * 40.0
        var px := center.x + (offset - player_pos.x) * scale
        var py := center.y + (offset - player_pos.z) * scale
        if px >= 0.0 and px <= size.x:
            draw_line(Vector2(px, 0), Vector2(px, size.y), Color(0.36, 0.45, 0.52, 0.62), 3.0)
        if py >= 0.0 and py <= size.y:
            draw_line(Vector2(0, py), Vector2(size.x, py), Color(0.36, 0.45, 0.52, 0.62), 3.0)
    # The target marker remains useful even when it lies outside the visible map.
    if is_instance_valid(objective):
        var objective_pos := _world_to_map(objective.global_position, player_pos)
        var clipped := _clamp_to_map(objective_pos, center, 9.0)
        var is_near := rect.grow(-8.0).has_point(objective_pos)
        if is_near:
            draw_circle(objective_pos, 5.5, Color(0.0, 0.92, 1.0))
            draw_arc(objective_pos, 9.0, 0.0, TAU, 24, Color(0.0, 0.92, 1.0), 1.8)
        else:
            _draw_direction_arrow(clipped, objective_pos, Color(0.0, 0.94, 1.0))
    if is_instance_valid(police):
        var police_pos := _world_to_map(police.global_position, player_pos)
        var clipped_police := _clamp_to_map(police_pos, center, 8.0)
        if rect.grow(-7.0).has_point(police_pos):
            draw_circle(police_pos, 4.8, Color(1.0, 0.12, 0.12))
            draw_arc(police_pos, 7.5, 0.0, TAU, 20, Color(1.0, 0.12, 0.12), 1.5)
        else:
            _draw_direction_arrow(clipped_police, police_pos, Color(1.0, 0.16, 0.12))
    var forward := -target.global_transform.basis.z
    var direction := Vector2(forward.x, forward.z).normalized()
    var right := Vector2(-direction.y, direction.x)
    var triangle := PackedVector2Array([center + direction * 10.0, center - direction * 6.5 + right * 5.5, center - direction * 6.5 - right * 5.5])
    draw_colored_polygon(triangle, Color(0.98, 1.0, 1.0))
    draw_string(ThemeDB.fallback_font, Vector2(7, 15), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.82, 0.9, 0.96))

func _clamp_to_map(point: Vector2, center: Vector2, margin: float) -> Vector2:
    var direction := point - center
    if direction.length_squared() < 0.001:
        return center
    var half := size * 0.5 - Vector2.ONE * margin
    var factor := minf(half.x / maxf(absf(direction.x), 0.001), half.y / maxf(absf(direction.y), 0.001))
    return center + direction * minf(factor, 1.0)

func _draw_direction_arrow(origin: Vector2, destination: Vector2, tint: Color) -> void:
    var direction := (destination - origin).normalized()
    var side := Vector2(-direction.y, direction.x)
    var points := PackedVector2Array([origin + direction * 6.0, origin - direction * 4.5 + side * 4.0, origin - direction * 4.5 - side * 4.0])
    draw_colored_polygon(points, tint)
