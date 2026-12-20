extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ROOM_LENGTH := 18.0
const ROOM_WIDTH := 12.0
const ROOM_COUNT := 12

var players: Dictionary = {}
var status_label: Label
var lobby: PanelContainer
var rush_timer: Timer

func _ready() -> void:
    _build_environment()
    for i in range(ROOM_COUNT):
        _make_room(i)
    _build_hud()
    _build_lobby()
    _spawn_player(multiplayer.get_unique_id(), true)
    _start_rush_timer()
    multiplayer.peer_connected.connect(_peer_connected)
    multiplayer.peer_disconnected.connect(_peer_disconnected)

func _build_environment() -> void:
    var we := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.012, 0.016, 0.025)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.28, 0.30, 0.38)
    env.ambient_light_energy = 0.55
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    we.environment = env
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-35, -25, 0)
    sun.light_energy = 0.18
    add_child(sun)

func _material(c: Color, rough := 0.9) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    m.roughness = rough
    return m

func _box(n: String, size: Vector3, pos: Vector3, mat: Material) -> void:
    var body := StaticBody3D.new()
    body.name = n
    body.position = pos
    var mesh := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mesh.mesh = bm
    mesh.material_override = mat
    body.add_child(mesh)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collision.shape = shape
    body.add_child(collision)
    add_child(body)

func _make_room(i: int) -> void:
    var z := -float(i) * ROOM_LENGTH
    var wall := _material(Color(0.17, 0.15, 0.13))
    _box("Floor_%d" % i, Vector3(ROOM_WIDTH, 0.35, ROOM_LENGTH), Vector3(0, -0.25, z), _material(Color(0.10, 0.085, 0.07)))
    _box("Ceiling_%d" % i, Vector3(ROOM_WIDTH, 0.3, ROOM_LENGTH), Vector3(0, 5.2, z), wall)
    _box("Left_%d" % i, Vector3(0.35, 5.4, ROOM_LENGTH), Vector3(-6, 2.45, z), wall)
    _box("Right_%d" % i, Vector3(0.35, 5.4, ROOM_LENGTH), Vector3(6, 2.45, z), wall)
    _box("Back_%d" % i, Vector3(ROOM_WIDTH, 5.4, 0.35), Vector3(0, 2.45, z + 9), wall)
    _box("Front_%d" % i, Vector3(ROOM_WIDTH, 5.4, 0.35), Vector3(0, 2.45, z - 9), wall)
    _box("Carpet_%d" % i, Vector3(3.4, 0.03, 17), Vector3(0, -0.06, z), _material(Color(0.22, 0.055, 0.045)))
    for side in [-1, 1]:
        var light := OmniLight3D.new()
        light.position = Vector3(side * 4.5, 3.8, z)
        light.light_color = Color(1.0, 0.72, 0.42)
        light.light_energy = 0.75
        light.omni_range = 9.0
        add_child(light)
    _make_door(i + 1, z - 7.9)

func _make_door(number: int, z: float) -> void:
    var door := StaticBody3D.new()
    door.name = "Door_%03d" % number
    door.position = Vector3(0, 1.55, z)
    door.set_meta("door_number", number)
    var mesh := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(2.0, 3.1, 0.18)
    mesh.mesh = bm
    mesh.material_override = _material(Color(0.24, 0.12, 0.065), 0.55)
    door.add_child(mesh)
    var cs := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = bm.size
    cs.shape = shape
    door.add_child(cs)
    var label := Label3D.new()
    label.text = "%03d" % number
    label.position = Vector3(0, 0.45, -0.12)
    label.font_size = 64
    label.modulate = Color(0.9, 0.78, 0.55)
    door.add_child(label)
    add_child(door)

func _build_hud() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    status_label = Label.new()
    status_label.position = Vector2(20, 18)
    status_label.text = "ДВЕРЬ 001  •  Найдите выход"
    status_label.add_theme_font_size_override("font_size", 22)
    status_label.add_theme_color_override("font_color", Color(0.94, 0.88, 0.74))
    layer.add_child(status_label)
    var interact := Button.new()
    interact.text = "ОТКРЫТЬ"
    interact.anchor_left = 1.0
    interact.anchor_top = 1.0
    interact.anchor_right = 1.0
    interact.anchor_bottom = 1.0
    interact.position = Vector2(-160, -120)
    interact.size = Vector2(130, 64)
    interact.pressed.connect(_interact)
    layer.add_child(interact)

func _build_lobby() -> void:
    lobby = PanelContainer.new()
    lobby.set_anchors_preset(Control.PRESET_CENTER)
    lobby.position = Vector2(-185, -145)
    lobby.size = Vector2(370, 290)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 10)
    lobby.add_child(col)
    var title := Label.new()
    title.text = "DOORS  •  HOTEL"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 26)
    col.add_child(title)
    var host := Button.new()
    host.text = "Создать комнату"
    host.pressed.connect(_host)
    col.add_child(host)
    var ip := LineEdit.new()
    ip.placeholder_text = "IP хоста"
    ip.text = "127.0.0.1"
    col.add_child(ip)
    var join := Button.new()
    join.text = "Подключиться"
    join.pressed.connect(func(): _join(ip.text))
    col.add_child(join)
    var solo := Button.new()
    solo.text = "Играть одному"
    solo.pressed.connect(func(): lobby.hide())
    col.add_child(solo)
    add_child(lobby)

func _spawn_player(id: int, local: bool) -> void:
    if players.has(id):
        return
    var p := CharacterBody3D.new()
    p.name = "Player_%d" % id
    p.set_script(PLAYER_SCRIPT)
    p.set_multiplayer_authority(id)
    p.set("is_local_player", local)
    p.position = Vector3(0, 0.1, 6.0 - players.size() * 1.3)
    add_child(p)
    players[id] = p

func _host() -> void:
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_server(2456, 4)
    if err != OK:
        _status("Ошибка сервера: " + error_string(err))
        return
    multiplayer.multiplayer_peer = peer
    lobby.hide()
    _status("Комната создана • порт 2456")

func _join(address: String) -> void:
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_client(address.strip_edges(), 2456)
    if err != OK:
        _status("Ошибка подключения: " + error_string(err))
        return
    multiplayer.multiplayer_peer = peer
    lobby.hide()
    _status("Подключение к " + address)

func _peer_connected(id: int) -> void:
    if multiplayer.is_server():
        _spawn_player(id, false)
        _spawn_remote.rpc(id)

@rpc("authority", "call_local", "reliable")
func _spawn_remote(id: int) -> void:
    _spawn_player(id, id == multiplayer.get_unique_id())

func _peer_disconnected(id: int) -> void:
    if players.has(id):
        players[id].queue_free()
        players.erase(id)

func _interact() -> void:
    var p = players.get(multiplayer.get_unique_id())
    if p:
        p.try_interact()

func _status(message: String) -> void:
    if is_instance_valid(status_label):
        status_label.text = message

func _start_rush_timer() -> void:
    rush_timer = Timer.new()
    rush_timer.wait_time = 65.0
    rush_timer.one_shot = true
    rush_timer.timeout.connect(_rush)
    add_child(rush_timer)
    rush_timer.start()

func _rush() -> void:
    _status("⚠ ШУМ В КОРИДОРЕ. ПРЯЧЬТЕСЬ!")
    var rush := MeshInstance3D.new()
    var sphere := SphereMesh.new()
    sphere.radius = 0.9
    sphere.height = 1.8
    rush.mesh = sphere
    var mat := _material(Color(0.025, 0.008, 0.012))
    mat.emission_enabled = true
    mat.emission = Color(0.8, 0.02, 0.025)
    mat.emission_energy_multiplier = 2.0
    rush.material_override = mat
    rush.position = Vector3(0, 2, -ROOM_LENGTH * 5)
    add_child(rush)
    var tw := create_tween()
    tw.tween_property(rush, "position:z", 10.0, 4.5)
    tw.tween_callback(func():
        rush.queue_free()
        _status("Путь снова безопасен")
        rush_timer.start()
    )
