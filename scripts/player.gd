extends CharacterBody3D

var is_local_player := true
var speed := 4.2
var sensitivity := 0.0025
var head: Node3D
var camera: Camera3D
var pitch := 0.0
var touch_id := -1
var last_touch := Vector2.ZERO
var move_axis := Vector2.ZERO
var remote_position := Vector3.ZERO
var remote_yaw := 0.0
var sync_time := 0.0

func _ready() -> void:
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.7
    collision.shape = capsule
    collision.position.y = 0.85
    add_child(collision)
    head = Node3D.new()
    head.position.y = 1.55
    add_child(head)
    camera = Camera3D.new()
    camera.fov = 82
    head.add_child(camera)
    camera.current = is_local_player
    if is_local_player:
        _make_touch_ui()
        if not OS.has_feature("mobile"):
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _make_touch_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var stick := TouchStick.new()
    stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    stick.position = Vector2(28, -178)
    stick.size = Vector2(150, 150)
    stick.axis_changed.connect(func(v): move_axis = v)
    layer.add_child(stick)
    var label := Label.new()
    label.text = "Свайп справа — обзор"
    label.anchor_left = 1.0
    label.anchor_top = 1.0
    label.position = Vector2(-225, -38)
    label.size = Vector2(210, 28)
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    layer.add_child(label)

func _unhandled_input(event: InputEvent) -> void:
    if not is_local_player:
        return
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _look(event.relative)
    elif event is InputEventScreenTouch:
        if event.pressed and event.position.x > get_viewport().size.x * 0.38:
            touch_id = event.index
            last_touch = event.position
        elif not event.pressed and event.index == touch_id:
            touch_id = -1
    elif event is InputEventScreenDrag and event.index == touch_id:
        var delta: Vector2 = event.position - last_touch
        last_touch = event.position
        _look(delta * 1.1)
    elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _look(delta: Vector2) -> void:
    rotate_y(-delta.x * sensitivity)
    pitch = clamp(pitch - delta.y * sensitivity, deg_to_rad(-78), deg_to_rad(78))
    head.rotation.x = pitch

func _physics_process(delta: float) -> void:
    if is_local_player:
        var axis := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
        if move_axis.length() > 0.08:
            axis = move_axis
        var dir := (transform.basis * Vector3(axis.x, 0, axis.y)).normalized()
        velocity.x = dir.x * speed
        velocity.z = dir.z * speed
        if not is_on_floor():
            velocity.y -= 9.8 * delta
        else:
            velocity.y = 0.0
        move_and_slide()
        sync_time += delta
        if sync_time > 0.05 and multiplayer.multiplayer_peer != null:
            sync_time = 0.0
            _sync.rpc(global_position, rotation.y)
    else:
        global_position = global_position.lerp(remote_position, delta * 10.0)
        rotation.y = lerp_angle(rotation.y, remote_yaw, delta * 10.0)

func try_interact() -> void:
    var start := camera.global_position
    var finish := start + -camera.global_transform.basis.z * 3.0
    var query := PhysicsRayQueryParameters3D.create(start, finish)
    query.exclude = [self]
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit and hit.collider and str(hit.collider.name).begins_with("Door_"):
        var number: int = hit.collider.get_meta("door_number", 1)
        if multiplayer.multiplayer_peer != null:
            _door_opened.rpc(number)
        else:
            hit.collider.queue_free()
        var root := get_tree().current_scene
        if root.has_method("_status"):
            root._status("ДВЕРЬ %03d ОТКРЫТА" % number)

@rpc("any_peer", "call_remote", "unreliable")
func _sync(pos: Vector3, yaw: float) -> void:
    if not is_local_player:
        remote_position = pos
        remote_yaw = yaw

@rpc("any_peer", "call_remote", "reliable")
func _door_opened(number: int) -> void:
    var door := get_tree().current_scene.find_child("Door_%03d" % number, true, false)
    if door:
        door.queue_free()

class TouchStick:
    extends Control
    signal axis_changed(value: Vector2)
    var finger := -1
    var axis := Vector2.ZERO
    func _draw() -> void:
        var c := size * 0.5
        draw_circle(c, 65, Color(0.12, 0.13, 0.16, 0.45))
        draw_arc(c, 65, 0, TAU, 64, Color(0.75, 0.68, 0.55, 0.55), 3)
        draw_circle(c + axis * 38, 27, Color(0.75, 0.65, 0.48, 0.75))
    func _gui_input(event: InputEvent) -> void:
        if event is InputEventScreenTouch:
            if event.pressed and finger == -1:
                finger = event.index
                _set_axis(event.position)
            elif not event.pressed and event.index == finger:
                finger = -1
                axis = Vector2.ZERO
                axis_changed.emit(axis)
                queue_redraw()
        elif event is InputEventScreenDrag and event.index == finger:
            _set_axis(event.position)
    func _set_axis(point: Vector2) -> void:
        axis = ((point - size * 0.5) / 54.0).limit_length(1.0)
        axis_changed.emit(axis)
        queue_redraw()
