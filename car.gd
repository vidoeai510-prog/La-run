extends VehicleBody3D
# Raycast-suspension car (Godot VehicleBody3D). Front is -Z. Tune ENGINE / brake / friction on a real device.

const ENGINE := 3500.0
const MAX_STEER := 0.45
var driven := false
var throttle := 0.0
var steer := 0.0
var brake_in := 0.0
var _lights: Array[SpotLight3D] = []

func _ready() -> void:
    mass = 1200.0
    collision_layer = 4
    collision_mask = 1 | 4
    center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
    center_of_mass = Vector3(0, -0.2, 0)
    add_to_group("car")
    var cs := CollisionShape3D.new()
    var sh := BoxShape3D.new()
    sh.size = Vector3(2.0, 0.8, 4.2)
    cs.shape = sh
    cs.position.y = 0.75
    add_child(cs)
    _mesh(Vector3(2.0, 0.7, 4.2), Color(1, 0.54, 0.17), Vector3(0, 0.75, 0), false)
    _mesh(Vector3(1.7, 0.65, 2.0), Color(0.1, 0.15, 0.2), Vector3(0, 1.4, 0.2), false)
    for x in [-0.7, 0.7]:
        _mesh(Vector3(0.5, 0.2, 0.1), Color(1, 0.95, 0.7), Vector3(x, 0.8, -2.1), true)
        _mesh(Vector3(0.5, 0.2, 0.1), Color(0.7, 0.05, 0.05), Vector3(x, 0.8, 2.1), true)
        var sl := SpotLight3D.new()
        sl.position = Vector3(x, 0.8, -2.2)
        sl.spot_range = 35.0
        sl.spot_angle = 35.0
        sl.light_energy = 0.0
        add_child(sl)
        _lights.append(sl)
    for x in [-1.0, 1.0]:
        _wheel(Vector3(x, 0.55, -1.4), true)
        _wheel(Vector3(x, 0.55, 1.4), false)

func _mesh(size: Vector3, color: Color, pos: Vector3, glow: bool) -> void:
    var mi := MeshInstance3D.new()
    var b := BoxMesh.new()
    b.size = size
    mi.mesh = b
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    if glow:
        m.emission_enabled = true
        m.emission = color
    mi.material_override = m
    mi.position = pos
    add_child(mi)

func _wheel(pos: Vector3, front: bool) -> void:
    var w := VehicleWheel3D.new()
    w.position = pos
    w.use_as_steering = front
    w.use_as_traction = not front
    w.wheel_radius = 0.4
    w.suspension_travel = 0.25
    w.suspension_stiffness = 42.0
    w.suspension_max_force = 9000.0
    w.damping_compression = 1.6
    w.damping_relaxation = 1.9
    w.wheel_friction_slip = 4.5
    w.wheel_roll_influence = 0.1
    var mi := MeshInstance3D.new()
    var c := CylinderMesh.new()
    c.top_radius = 0.4
    c.bottom_radius = 0.4
    c.height = 0.3
    mi.mesh = c
    mi.rotation.z = PI / 2.0
    var m := StandardMaterial3D.new()
    m.albedo_color = Color(0.05, 0.05, 0.05)
    mi.material_override = m
    w.add_child(mi)
    add_child(w)

func set_lights(e: float) -> void:
    for l in _lights:
        l.light_energy = e
        l.visible = e > 0.05

func _physics_process(delta: float) -> void:
    if driven:
        var tgt := steer * MAX_STEER / (1.0 + linear_velocity.length() * 0.04)
        steering = move_toward(steering, tgt, delta * 2.5)
        var fwd := linear_velocity.dot(-global_transform.basis.z)
        engine_force = throttle * ENGINE
        brake = brake_in * 30.0
        if throttle * fwd < -1.0:
            engine_force = 0.0
            brake = 25.0
        if linear_velocity.length() > 32.0:
            engine_force = 0.0
    else:
        engine_force = 0.0
        steering = move_toward(steering, 0.0, delta * 2.0)
        brake = 4.0
