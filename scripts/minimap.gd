extends Control

var target: Node3D
var police: Node3D
var objective: Node3D
const RANGE_METERS := 125.0

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
    queue_redraw()

func _world_to_map(world: Vector3, center: Vector3) -> Vector2:
    var dx := world.x - center.x
    var dz := world.z - center.z
    dx = fposmod(dx + 280.0, 560.0) - 280.0
    dz = fposmod(dz + 280.0, 560.0) - 280.0
    var scale := size.x / (RANGE_METERS * 2.0)
    return size * 0.5 + Vector2(dx, dz) * scale

func _draw() -> void:
    var rect := Rect2(Vector2.ZERO,size)
    draw_rect(rect,Color(0.012,0.025,0.04,0.86),true)
    draw_rect(rect,Color(0.28,0.82,0.94,0.9),false,2.0)
    if not is_instance_valid(target):
        return
    var center := target.global_position
    var scale := size.x / (RANGE_METERS * 2.0)
    for road in range(-4,5):
        var offset := float(road) * 70.0
        var px := size.x*0.5 + (offset-center.x)*scale
        var py := size.y*0.5 + (offset-center.z)*scale
        if px >= 0.0 and px <= size.x:
            draw_line(Vector2(px,0),Vector2(px,size.y),Color(0.55,0.62,0.68,0.65),3.0)
        if py >= 0.0 and py <= size.y:
            draw_line(Vector2(0,py),Vector2(size.x,py),Color(0.55,0.62,0.68,0.65),3.0)
    if is_instance_valid(objective):
        var op := _world_to_map(objective.global_position,center)
        if rect.has_point(op):
            draw_circle(op,5.0,Color(0.0,0.95,1.0))
            draw_arc(op,8.0,0.0,TAU,24,Color(0.0,0.95,1.0),1.5)
    if is_instance_valid(police):
        var pp := _world_to_map(police.global_position,center)
        if rect.has_point(pp):
            draw_circle(pp,4.5,Color(1.0,0.12,0.1))
            draw_arc(pp,7.0,0.0,TAU,20,Color(1.0,0.12,0.1),1.2)
    var forward := -target.global_transform.basis.z
    var direction := Vector2(forward.x,forward.z).normalized()
    var right := Vector2(-direction.y,direction.x)
    var p := size*0.5
    var triangle := PackedVector2Array([p+direction*9.0,p-direction*6.0+right*5.0,p-direction*6.0-right*5.0])
    draw_colored_polygon(triangle,Color(0.95,0.98,1.0))
