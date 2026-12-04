extends Node3D
# Stage 1 prototype: city, character, car, pedestrians, day/night, minimap, touch controls.

const HumanS = preload("res://human.gd")
const CarS = preload("res://car.gd")
const QUALITY := 1                 # 0 = low, 1 = medium, 2 = high
const PED_COUNT := [8, 14, 22]
const CELL := 40.0
const N := 6
const HALF := CELL * N * 0.5

var player
var car
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var cam_rig: Node3D
var spring: SpringArm3D
var cam: Camera3D
var mm_cam: Camera3D
var mm_vp: SubViewport
var mm_marker: MeshInstance3D
var driving := false
var tod := 0.18
var cam_yaw := 0.0
var cam_pitch := -0.25
var cam_touch_time := 10.0
var window_mats: Array[StandardMaterial3D] = []
var rng := RandomNumberGenerator.new()
var joy_idx := -1
var cam_idx := -1
var joy_center := Vector2.ZERO
var joy_vec := Vector2.ZERO
var joy_base: Panel
var joy_knob: Panel
var btns := {}
var btn_touch := {}

func _ready() -> void:
    rng.seed = 7
    _setup_env()
    _build_city()
    _spawn_actors()
    _setup_camera()
    _setup_ui()
    _apply_quality()

# ---------- world ----------
func _setup_env() -> void:
    var we := WorldEnvironment.new()
    env = Environment.new()
    sky_mat = ProceduralSkyMaterial.new()
    var sky := Sky.new()
    sky.sky_material = sky_mat
    env.background_mode = Environment.BG_SKY
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.fog_enabled = true
    env.fog_density = 0.002
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    we.environment = env
    add_child(we)
    sun = DirectionalLight3D.new()
    sun.shadow_enabled = true
    add_child(sun)

func _mat(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    return m

func _box(size: Vector3, pos: Vector3, mat: Material, collide := true) -> Node3D:
    var root: Node3D = StaticBody3D.new() if collide else Node3D.new()
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    mi.material_override = mat
    root.add_child(mi)
    if collide:
        var cs := CollisionShape3D.new()
        var sh := BoxShape3D.new()
        sh.size = size
        cs.shape = sh
        root.add_child(cs)
    root.position = pos
    add_child(root)
    return root

func _facade_mat(col: Color, h: float) -> StandardMaterial3D:
    var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
    var em := Image.create(128, 128, true, Image.FORMAT_RGBA8)
    img.fill(col)
    em.fill(Color.BLACK)
    for i in 4:
        for j in 4:
            var lit := rng.randf() < 0.3
            var r := Rect2i(4 + i * 32, 6 + j * 32, 22, 20)
            img.fill_rect(r, Color(1, 0.9, 0.6) if lit else Color(0.17, 0.23, 0.3))
            if lit:
                em.fill_rect(r, Color(1, 0.8, 0.4))
    img.generate_mipmaps()
    em.generate_mipmaps()
    var m := StandardMaterial3D.new()
    m.albedo_texture = ImageTexture.create_from_image(img)
    m.emission_enabled = true
    m.emission_texture = ImageTexture.create_from_image(em)
    m.emission_energy_multiplier = 0.0
    m.uv1_scale = Vector3(1, h / 10.0, 1)
    window_mats.append(m)
    return m

func _palm(tr: Array[Transform3D], cr: Array[Transform3D], x: float, z: float) -> void:
    var s := rng.randf_range(0.9, 1.3)
    tr.append(Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(x, 3.0 * s, z)))
    cr.append(Transform3D(Basis().scaled(Vector3(s, s * 0.45, s)), Vector3(x, 6.2 * s, z)))

func _multi(mesh: Mesh, mat: Material, xf: Array[Transform3D]) -> void:
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.mesh = mesh
    mm.instance_count = xf.size()
    for i in xf.size():
        mm.set_instance_transform(i, xf[i])
    var inst := MultiMeshInstance3D.new()
    inst.multimesh = mm
    inst.material_override = mat
    add_child(inst)

func _build_city() -> void:
    _box(Vector3(HALF * 2.0 + 300.0, 1.0, HALF * 2.0 + 300.0), Vector3(0, -0.5, 0), _mat(Color(0.2, 0.21, 0.23)))
    var cols := [Color("#c9b79c"), Color("#9fb3c8"), Color("#d8a7a0"), Color("#8d9a8b"), Color("#e0d4b8"), Color("#7e8fa8")]
    var awn := [Color("#d94f4f"), Color("#3f8fd9"), Color("#e0a82e"), Color("#3fb37a")]
    var cache := {}
    var trunks: Array[Transform3D] = []
    var crowns: Array[Transform3D] = []
    for i in N:
        for j in N:
            var cx := -HALF + CELL * (i + 0.5)
            var cz := -HALF + CELL * (j + 0.5)
            _box(Vector3(28, 0.04, 28), Vector3(cx, 0.02, cz), _mat(Color(0.72, 0.70, 0.65)), false)
            for sx in [-1.0, 1.0]:
                for sz in [-1.0, 1.0]:
                    var x: float = cx + sx * 7.0
                    var z: float = cz + sz * 7.0
                    if rng.randf() < 0.14:
                        for o in [Vector2(-1.5, 0), Vector2(1.5, 1), Vector2(0, -1.8)]:
                            _palm(trunks, crowns, x + o.x, z + o.y)
                        continue
                    var ci := rng.randi() % cols.size()
                    var h := 10.0 * (1 + rng.randi() % 4)
                    var key := "%d_%d" % [ci, int(h)]
                    if not cache.has(key):
                        cache[key] = _facade_mat(cols[ci], h)
                    _box(Vector3(10, h, 10), Vector3(x, h / 2.0, z), cache[key])
                    if rng.randf() < 0.5:
                        var ac: Color = awn[rng.randi() % awn.size()]
                        var am := _mat(ac)
                        am.emission_enabled = true
                        am.emission = ac
                        am.emission_energy_multiplier = 0.4
                        _box(Vector3(7, 0.5, 1.8), Vector3(x, 3.5, z + 5.8), am, false)
            for p in [Vector2(13, 7), Vector2(13, -7), Vector2(-13, 7), Vector2(-13, -7)]:
                _palm(trunks, crowns, cx + p.x, cz + p.y)
    var tm := CylinderMesh.new()
    tm.top_radius = 0.2
    tm.bottom_radius = 0.35
    tm.height = 6.0
    tm.radial_segments = 6
    var cm := SphereMesh.new()
    cm.radius = 2.2
    cm.height = 4.4
    cm.radial_segments = 8
    cm.rings = 4
    _multi(tm, _mat(Color(0.42, 0.29, 0.17)), trunks)
    _multi(cm, _mat(Color(0.18, 0.56, 0.25)), crowns)

func _sidewalk_point() -> Vector3:
    var cx := -HALF + CELL * (rng.randi_range(0, N - 1) + 0.5)
    var cz := -HALF + CELL * (rng.randi_range(0, N - 1) + 0.5)
    var s := 13.0 if rng.randf() < 0.5 else -13.0
    if rng.randf() < 0.5:
        return Vector3(cx + s, 0.5, cz + rng.randf_range(-13, 13))
    return Vector3(cx + rng.randf_range(-13, 13), 0.5, cz + s)

func _spawn_actors() -> void:
    player = HumanS.new()
    player.is_player = true
    player.shirt = Color(0.11, 0.11, 0.14)
    player.pants = Color(0.16, 0.25, 0.42)
    add_child(player)
    player.position = Vector3(3, 1, 6)
    car = CarS.new()
    add_child(car)
    car.position = Vector3(-3, 1, 12)
    for i in PED_COUNT[QUALITY]:
        var p = HumanS.new()
        p.shirt = Color.from_hsv(rng.randf(), 0.6, 0.8)
        p.pants = Color.from_hsv(rng.randf(), 0.3, 0.4)
        add_child(p)
        p.position = _sidewalk_point()

# ---------- camera + minimap ----------
func _setup_camera() -> void:
    cam_rig = Node3D.new()
    add_child(cam_rig)
    spring = SpringArm3D.new()
    spring.spring_length = 3.6
    spring.collision_mask = 1
    spring.margin = 0.2
    cam_rig.add_child(spring)
    cam = Camera3D.new()
    cam.cull_mask = 1
    cam.fov = 70.0
    cam.far = 400.0
    spring.add_child(cam)
    cam.current = true
    mm_vp = SubViewport.new()
    mm_vp.size = Vector2i(220, 220)
    mm_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    mm_cam = Camera3D.new()
    mm_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
    mm_cam.size = 110.0
    mm_cam.cull_mask = 3
    mm_vp.add_child(mm_cam)
    add_child(mm_vp)
    mm_marker = MeshInstance3D.new()
    var sm := SphereMesh.new()
    sm.radius = 3.0
    sm.height = 6.0
    mm_marker.mesh = sm
    var mk := StandardMaterial3D.new()
    mk.albedo_color = Color.RED
    mk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mm_marker.material_override = mk
    mm_marker.layers = 2
    add_child(mm_marker)

func _update_camera(delta: float) -> void:
    var target: Node3D = car if driving else player
    var tpos: Vector3 = target.global_position + Vector3(0, 1.4 if driving else 1.7, 0)
    cam_rig.global_position = cam_rig.global_position.lerp(tpos, 1.0 - exp(-delta * 10.0))
    cam_touch_time += delta
    if driving and cam_touch_time > 2.0 and car.linear_velocity.length() > 3.0:
        cam_yaw = lerp_angle(cam_yaw, car.rotation.y, 1.0 - exp(-delta * 1.5))
    cam_rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
    spring.spring_length = lerpf(spring.spring_length, 7.5 if driving else 3.6, 1.0 - exp(-delta * 3.0))
    var fov_t := 70.0
    if driving:
        fov_t += clampf(car.linear_velocity.length() / 25.0, 0.0, 1.0) * 18.0
    cam.fov = lerpf(cam.fov, fov_t, 1.0 - exp(-delta * 4.0))
    mm_cam.global_transform = Transform3D(Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, -PI / 2.0), Vector3(tpos.x, 120, tpos.z))
    mm_marker.global_position = Vector3(tpos.x, 60, tpos.z)

# ---------- day / night ----------
func _update_time(delta: float) -> void:
    tod = fmod(tod + delta / 240.0, 1.0)      # one full day = 4 minutes
    var elev := sin(tod * TAU)
    var day := clampf(elev * 2.5 + 0.35, 0.0, 1.0)
    sun.rotation_degrees = Vector3(-elev * 70.0, 40.0, 0)
    sun.light_energy = clampf(elev * 2.0, 0.0, 1.1)
    sun.light_color = Color(1, 0.7, 0.45).lerp(Color(1, 0.96, 0.9), clampf(elev * 2.0, 0.0, 1.0))
    var top := Color(0.02, 0.03, 0.08).lerp(Color(0.25, 0.45, 0.8), day)
    var hor := Color(0.05, 0.05, 0.1).lerp(Color(0.85, 0.75, 0.65), day)
    sky_mat.sky_top_color = top
    sky_mat.sky_horizon_color = hor
    sky_mat.ground_horizon_color = hor
    sky_mat.ground_bottom_color = top
    env.fog_light_color = hor
    env.ambient_light_energy = lerpf(0.3, 1.0, day)
    env.background_energy_multiplier = lerpf(0.4, 1.0, day)
    for m in window_mats:
        m.emission_energy_multiplier = (1.0 - day) * 2.5
    car.set_lights((1.0 - day) * 4.0)

func _apply_quality() -> void:
    var vp := get_viewport()
    match QUALITY:
        0:
            sun.shadow_enabled = false
            vp.scaling_3d_scale = 0.7
            vp.msaa_3d = Viewport.MSAA_DISABLED
        1:
            sun.directional_shadow_max_distance = 60.0
            vp.scaling_3d_scale = 0.85
            vp.msaa_3d = Viewport.MSAA_DISABLED
        2:
            sun.directional_shadow_max_distance = 120.0
            vp.scaling_3d_scale = 1.0
            vp.msaa_3d = Viewport.MSAA_2X

# ---------- touch UI ----------
func _disc(parent: Node, pos: Vector2, d: float, color: Color) -> Panel:
    var p := Panel.new()
    var sb := StyleBoxFlat.new()
    sb.bg_color = color
    sb.set_corner_radius_all(int(d / 2.0))
    p.add_theme_stylebox_override("panel", sb)
    p.position = pos
    p.size = Vector2(d, d)
    p.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(p)
    return p

func _btn(parent: Node, key: String, text: String, center: Vector2, d: float) -> void:
    var p := _disc(parent, center - Vector2(d, d) / 2.0, d, Color(1, 0.54, 0.17, 0.75))
    var l := Label.new()
    l.text = text
    l.size = p.size
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    l.add_theme_font_size_override("font_size", 20)
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    p.add_child(l)
    btns[key] = p

func _setup_ui() -> void:
    var ui := CanvasLayer.new()
    add_child(ui)
    var vs := get_viewport().get_visible_rect().size
    var tr := TextureRect.new()
    tr.texture = mm_vp.get_texture()
    tr.position = Vector2(20, 20)
    tr.size = Vector2(200, 200)
    tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
    ui.add_child(tr)
    var bd := Panel.new()
    var sb := StyleBoxFlat.new()
    sb.draw_center = false
    sb.set_border_width_all(3)
    sb.border_color = Color.WHITE
    bd.add_theme_stylebox_override("panel", sb)
    bd.position = tr.position
    bd.size = tr.size
    bd.mouse_filter = Control.MOUSE_FILTER_IGNORE
    ui.add_child(bd)
    joy_base = _disc(ui, Vector2(60, vs.y - 240), 180, Color(1, 1, 1, 0.15))
    joy_knob = _disc(ui, joy_base.position + Vector2(50, 50), 80, Color(1, 0.54, 0.17, 0.6))
    _btn(ui, "act", "ENTER\nEXIT", Vector2(vs.x - 110, vs.y - 110), 120)
    _btn(ui, "jump", "JUMP", Vector2(vs.x - 260, vs.y - 90), 100)
    _btn(ui, "run", "RUN", Vector2(vs.x - 260, vs.y - 210), 90)
    _btn(ui, "brake", "BRAKE", Vector2(vs.x - 100, vs.y - 250), 100)
    var hint := Label.new()
    hint.text = "Left: move  |  Drag right side: camera  |  Walk to the orange car, tap ENTER"
    hint.position = Vector2(240, 24)
    ui.add_child(hint)
    get_tree().create_timer(10.0).timeout.connect(func(): hint.visible = false)

func _joy_update(pos: Vector2) -> void:
    var v := pos - joy_center
    if v.length() > 90.0:
        v = v.normalized() * 90.0
    joy_vec = v / 90.0
    joy_knob.position = joy_center + v - joy_knob.size / 2.0

func _btn_down(key: String) -> void:
    match key:
        "jump":
            if not driving:
                player.jump_req = true
        "act":
            _toggle_vehicle()
        "run":
            player.sprint = not player.sprint

func _toggle_vehicle() -> void:
    if driving:
        driving = false
        car.driven = false
        var side: Vector3 = -car.global_transform.basis.x * 2.4
        player.global_position = car.global_position + side + Vector3(0, 1, 0)
        player.set_active(true)
    elif player.global_position.distance_to(car.global_position) < 4.5:
        driving = true
        car.driven = true
        player.set_active(false)

func _input(e: InputEvent) -> void:
    if e is InputEventScreenTouch:
        var pos: Vector2 = e.position
        if e.pressed:
            for k in btns:
                if btns[k].get_global_rect().has_point(pos):
                    btn_touch[k] = e.index
                    _btn_down(k)
                    return
            if pos.x < get_viewport().get_visible_rect().size.x * 0.5:
                if joy_idx == -1:
                    joy_idx = e.index
                    joy_center = pos
                    joy_base.position = pos - joy_base.size / 2.0
                    _joy_update(pos)
            elif cam_idx == -1:
                cam_idx = e.index
        else:
            for k in btn_touch.keys():
                if btn_touch[k] == e.index:
                    btn_touch.erase(k)
            if e.index == joy_idx:
                joy_idx = -1
                joy_vec = Vector2.ZERO
                joy_knob.position = joy_base.position + (joy_base.size - joy_knob.size) / 2.0
            if e.index == cam_idx:
                cam_idx = -1
    elif e is InputEventScreenDrag:
        if e.index == joy_idx:
            _joy_update(e.position)
        elif e.index == cam_idx:
            cam_yaw -= e.relative.x * 0.005
            cam_pitch = clampf(cam_pitch - e.relative.y * 0.004, -1.0, 0.3)
            cam_touch_time = 0.0
    elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_E:
        _toggle_vehicle()

func _process(delta: float) -> void:
    _update_time(delta)
    var mv := joy_vec
    if joy_idx == -1:
        mv = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
    if driving:
        car.throttle = -mv.y
        car.steer = -mv.x
        car.brake_in = 1.0 if (btn_touch.has("brake") or Input.is_key_pressed(KEY_SPACE)) else 0.0
    else:
        player.move_input = mv
        player.cam_yaw = cam_yaw
        if Input.is_action_just_pressed("ui_accept"):
            player.jump_req = true
    _update_camera(delta)
