extends CharacterBody3D
# Player or pedestrian. Procedural humanoid (swap for a rigged model + AnimationTree later).

var is_player := false
var shirt := Color.RED
var pants := Color.BLUE
var move_input := Vector2.ZERO
var cam_yaw := 0.0
var jump_req := false
var sprint := false
var _limbs := {}
var _visual: Node3D
var _t := 0.0
var _wander_t := 0.0
var _wdir := Vector3.ZERO
var _wspd := 0.0
var _dir := Vector3.ZERO
var _speed := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
    _rng.randomize()
    collision_layer = 2 if is_player else 8
    collision_mask = 1 | 4
    var cs := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.35
    cap.height = 1.8
    cs.shape = cap
    cs.position.y = 0.9
    add_child(cs)
    _visual = Node3D.new()
    add_child(_visual)
    var skin := Color(0.88, 0.69, 0.54)
    _part(Vector3(0.7, 0.9, 0.4), shirt, Vector3(0, 1.5, 0), _visual)
    _part(Vector3(0.38, 0.4, 0.38), skin, Vector3(0, 2.2, 0), _visual)
    _part(Vector3(0.4, 0.1, 0.1), Color.BLACK, Vector3(0, 2.25, -0.2), _visual)
    _limb("ll", Vector3(0.28, 1.05, 0.28), pants, Vector3(-0.18, 1.05, 0))
    _limb("lr", Vector3(0.28, 1.05, 0.28), pants, Vector3(0.18, 1.05, 0))
    _limb("al", Vector3(0.22, 0.85, 0.22), shirt, Vector3(-0.48, 1.9, 0))
    _limb("ar", Vector3(0.22, 0.85, 0.22), shirt, Vector3(0.48, 1.9, 0))

func _part(size: Vector3, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var b := BoxMesh.new()
    b.size = size
    mi.mesh = b
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    mi.material_override = m
    mi.position = pos
    parent.add_child(mi)
    return mi

func _limb(key: String, size: Vector3, color: Color, pivot: Vector3) -> void:
    var p := Node3D.new()
    p.position = pivot
    _visual.add_child(p)
    _part(size, color, Vector3(0, -size.y / 2.0, 0), p)
    _limbs[key] = p

func set_active(on: bool) -> void:
    visible = on
    set_physics_process(on)
    collision_layer = (2 if is_player else 8) if on else 0
    collision_mask = (1 | 4) if on else 0
    velocity = Vector3.ZERO

func _physics_process(delta: float) -> void:
    _t += delta
    var dir := Vector3.ZERO
    var spd := 0.0
    if is_player:
        var mag := minf(move_input.length(), 1.0)
        if mag > 0.1:
            dir = Vector3(move_input.x, 0, move_input.y).rotated(Vector3.UP, cam_yaw).normalized()
            spd = 8.0 if sprint else (6.0 if mag > 0.8 else 2.6)
    else:
        _wander_t -= delta
        if _wander_t <= 0.0 or is_on_wall():
            _wander_t = _rng.randf_range(2.0, 6.0)
            if _rng.randf() < 0.3:
                _wspd = 0.0
            else:
                var a := _rng.randf_range(0.0, TAU)
                _wdir = Vector3(sin(a), 0, cos(a))
                _wspd = 1.5
        dir = _wdir
        spd = _wspd
        var c = get_tree().get_first_node_in_group("car")
        if c:
            var off: Vector3 = global_position - c.global_position
            off.y = 0
            if off.length() < 7.0 and c.linear_velocity.length() > 3.0:
                dir = off.normalized()
                spd = 5.5
    _speed = move_toward(_speed, spd, 25.0 * delta)
    if dir != Vector3.ZERO:
        _dir = dir
        _visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-delta * 12.0))
    if not is_on_floor():
        velocity.y -= 22.0 * delta
    elif jump_req and is_player:
        velocity.y = 7.5
    jump_req = false
    velocity.x = _dir.x * _speed
    velocity.z = _dir.z * _speed
    move_and_slide()
    # animation
    var sp := Vector2(velocity.x, velocity.z).length()
    var ph := _t * (6.0 + sp * 1.4)
    var amp := clampf(sp / 6.0, 0.0, 1.0) * 0.9
    var s := sin(ph) * amp
    if not is_on_floor():
        _limbs["ll"].rotation.x = -0.6
        _limbs["lr"].rotation.x = 0.3
        _limbs["al"].rotation.x = -2.4
        _limbs["ar"].rotation.x = -2.4
    else:
        _limbs["ll"].rotation.x = s
        _limbs["lr"].rotation.x = -s
        _limbs["al"].rotation.x = -s
        _limbs["ar"].rotation.x = s
    _visual.position.y = absf(cos(ph)) * 0.05 * amp
