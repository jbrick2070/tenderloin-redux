extends RefCounted
## The hill the piano goes home on: an invented block and a half, not a surveyed street. Uphill is -Z, so a
## place `at` metres up the street is at z = -at; `across` is x. Everything solid is baked into a few meshes.
const PUSH := preload("res://piano_push.gd")
const ROUND := preload("res://round_mesh.gd")
const KERB := 0.14
const FRONT_X := 2.45 # Building fronts on the right.
const EDGE_X := -2.4 # The kerb on the left.
const ROAD_X := -11.6
const DOOR := [57.05, 58.95]
const RAMP_X := [-0.07, 2.17] # The painted ramp: the lane the push allows, plus half a piano each side.
const STEP := 0.5
const FROM := -14.0
const TO := 84.0
const WALLS := ["c98465", "d8c7a3", "8fa39a", "b9786a", "c9b48c", "7f8fa3", "d9a27a", "a8a08e"]
var game: Node
var rise := PackedFloat32Array()
var sun: DirectionalLight3D
var env: Environment
var sky: StandardMaterial3D
var glow: StandardMaterial3D
var home_window: StandardMaterial3D
var home_lamp: OmniLight3D

func _init(owner_game: Node) -> void:
	game = owner_game
	var push := PUSH.new()
	var y := 0.0
	var at := FROM
	while at <= TO + STEP:
		rise.append(y)
		y += push.grade(at + STEP * 0.5) * STEP
		at += STEP

func base(at: float) -> float:
	var f := clampf((at - FROM) / STEP, 0.0, float(rise.size() - 2))
	return lerpf(rise[int(f)], rise[int(f) + 1], f - floorf(f))

## What wheels and feet stand on: sidewalk, crossing, or the ramp back up.
func ground(at: float, across := 0.0) -> float:
	var lift := 1.0
	if at >= PUSH.CROSSING[0] - 1.0 and at < PUSH.CURB: lift = clampf(PUSH.CROSSING[0] - at, 0.0, 1.0)
	elif at >= PUSH.CURB and across >= RAMP_X[0] and across <= RAMP_X[1]: lift = clampf((at - PUSH.CURB) / 1.0, 0.0, 1.0)
	return base(at) + KERB * lift

func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	return st

func finish(st: SurfaceTool, parent: Node3D, node_name: String, look: Material = null) -> MeshInstance3D:
	st.generate_normals()
	var body := MeshInstance3D.new()
	body.name = node_name
	body.mesh = st.commit()
	body.material_override = look if look != null else game.vertex_color_material()
	parent.add_child(body)
	return body

func box(st: SurfaceTool, center: Vector3, half: Vector3, col: Color, top := Color(0, 0, 0, 0)) -> void:
	game.colored_box(st, center, half, Vector2.RIGHT, col, top if top.a > 0.0 else col.lightened(0.06))

## A strip that follows the hill between two sides of the street.
func strip(st: SurfaceTool, from: float, to: float, x0: float, x1: float, lift: float, col: Color) -> void:
	var at := from
	while at < to - 0.001:
		var next := minf(to, at + STEP)
		var y0 := base(at) + lift
		var y1 := base(next) + lift
		game.colored_quad(st, Vector3(x0, y1, -next), Vector3(x1, y1, -next), Vector3(x1, y0, -at), Vector3(x0, y0, -at), col)
		at = next

func build(stage: Node) -> void:
	var root := Node3D.new()
	root.name = "PianoStreet"
	stage.add_child(root)
	var air := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 26.0
	env.fog_depth_end = 105.0
	env.fog_sky_affect = 0.0
	air.environment = env
	root.add_child(air)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -58, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 26.0
	root.add_child(sun)
	build_ground(root)
	build_fronts(root)
	build_things(root)
	build_sky(root)
	set_hour(0.0)

func build_ground(root: Node3D) -> void:
	var st := begin()
	var walk := Color("aeb1a6")
	var road := Color("4b5557")
	var cross0: float = PUSH.CROSSING[0]
	strip(st, FROM, TO, ROAD_X, EDGE_X, 0.0, road)
	strip(st, cross0 - 1.0, PUSH.CURB + 0.02, EDGE_X, FRONT_X, 0.0, road)
	# The side street runs off flat both ways.
	for side in [[-60.0, ROAD_X], [FRONT_X, 60.0]]:
		game.colored_quad(st, Vector3(side[0], base(PUSH.CURB), -PUSH.CURB), Vector3(side[1], base(PUSH.CURB), -PUSH.CURB), Vector3(side[1], base(cross0), -cross0), Vector3(side[0], base(cross0), -cross0), road)
	strip(st, FROM, cross0 - 1.0, EDGE_X, FRONT_X, KERB, walk)
	strip(st, PUSH.CURB, TO, EDGE_X, RAMP_X[0], KERB, walk)
	strip(st, PUSH.CURB, TO, RAMP_X[1], FRONT_X, KERB, walk)
	strip(st, PUSH.CURB + 1.0, TO, RAMP_X[0], RAMP_X[1], KERB, walk)
	strip(st, FROM, cross0, ROAD_X - 4.0, ROAD_X, KERB, walk)
	strip(st, PUSH.CURB, TO, ROAD_X - 4.0, ROAD_X, KERB, walk)
	# Down off the first block, and up onto the second by the yellow ramp.
	var low := base(cross0)
	game.colored_quad(st, Vector3(EDGE_X, low + 0.004, -cross0), Vector3(FRONT_X, low + 0.004, -cross0), Vector3(FRONT_X, base(cross0 - 1.0) + KERB, -cross0 + 1.0), Vector3(EDGE_X, base(cross0 - 1.0) + KERB, -cross0 + 1.0), Color("bfc1b4"))
	var foot := base(PUSH.CURB)
	game.colored_quad(st, Vector3(RAMP_X[0], base(PUSH.CURB + 1.0) + KERB, -PUSH.CURB - 1.0), Vector3(RAMP_X[1], base(PUSH.CURB + 1.0) + KERB, -PUSH.CURB - 1.0), Vector3(RAMP_X[1], foot + 0.004, -PUSH.CURB), Vector3(RAMP_X[0], foot + 0.004, -PUSH.CURB), Color("e9bd3f"))
	for piece in [[EDGE_X, RAMP_X[0]], [RAMP_X[1], FRONT_X]]:
		box(st, Vector3((piece[0] + piece[1]) * 0.5, foot + KERB * 0.5, -PUSH.CURB - 0.08), Vector3((piece[1] - piece[0]) * 0.5, KERB * 0.5 + 0.004, 0.09), Color("dcdccf"), Color("eceadb"))
	# Kerb edges and slab joints: the joints are what clicks under the wheels.
	for piece in [[FROM, cross0 - 1.0], [PUSH.CURB, TO]]:
		strip(st, piece[0], piece[1], EDGE_X - 0.13, EDGE_X + 0.02, KERB + 0.012, Color("cfd0c3"))
		var up: float = piece[0]
		while up < piece[1] - 0.001:
			var on := minf(piece[1], up + STEP)
			game.colored_quad(st, Vector3(EDGE_X - 0.13, base(up), -up), Vector3(EDGE_X - 0.13, base(on), -on), Vector3(EDGE_X - 0.13, base(on) + KERB + 0.012, -on), Vector3(EDGE_X - 0.13, base(up) + KERB + 0.012, -up), Color("a9aa9f"))
			up = on
	var at := FROM
	for i in range(int(FROM / PUSH.SLAB_M), int(TO / PUSH.SLAB_M)):
		var line := float(i) * PUSH.SLAB_M
		if line > cross0 - 1.2 and line < PUSH.CURB + 1.2: continue
		strip(st, line - 0.02, line + 0.02, EDGE_X + 0.05, FRONT_X, KERB + 0.006, Color("7f857d"))
	strip(st, FROM, cross0 - 1.2, 0.0, 0.03, KERB + 0.005, Color("8d938a"))
	strip(st, PUSH.CURB + 1.2, TO, 0.0, 0.03, KERB + 0.005, Color("8d938a"))
	for i in range(7):
		var bar := cross0 + 0.7 + float(i) * 1.1
		strip(st, bar, bar + 0.5, EDGE_X + 0.2, FRONT_X - 0.2, 0.008, Color("e6e6da"))
	while at < TO - 2.0:
		if at + 2.0 < cross0 or at > PUSH.CURB: strip(st, at, at + 1.7, -7.05, -6.93, 0.01, Color("d9b956"))
		at += 4.0
	finish(st, root, "Ground")

func build_fronts(root: Node3D) -> void:
	var st := begin()
	var lit := begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var n := 0
	# [from, to, floors] along the right side; the third from the end is where the piano lives.
	for lot in [[-14.0, -6.5, 3], [-6.5, 1.0, 5], [1.0, 9.5, 4], [9.5, 17.0, 6], [17.0, 23.0, 3], [23.0, 29.6, 5], [38.6, 46.5, 5], [46.5, 53.0, 4], [53.0, 61.0, 4], [61.0, 68.5, 6], [68.5, 84.0, 4]]:
		front(st, lit, rng, lot[0], lot[1], lot[2], 1.0, Color(WALLS[n % WALLS.size()]), lot[0] == 53.0)
		n += 1
	for lot in [[-14.0, -3.0, 4], [-3.0, 8.0, 5], [8.0, 18.0, 3], [18.0, 29.6, 6], [38.6, 50.0, 4], [50.0, 62.0, 6], [62.0, 84.0, 4]]:
		front(st, lit, rng, lot[0], lot[1], lot[2], -1.0, Color(WALLS[(n * 3) % WALLS.size()]).darkened(0.08), false)
		n += 1
	finish(st, root, "Fronts")
	glow = StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	finish(lit, root, "LitWindows", glow).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The window over the door. It stays dark the whole way up.
	var pane := begin()
	for side in [-0.31, 0.31]: box(pane, Vector3(FRONT_X - 0.06, base(58.0) + 4.75, -58.0 + side), Vector3(0.04, 0.80, 0.27), Color.WHITE, Color.WHITE)
	home_window = StandardMaterial3D.new()
	home_window.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish(pane, root, "HomeWindow", home_window)
	home_lamp = OmniLight3D.new()
	home_lamp.position = Vector3(FRONT_X - 0.9, base(58.0) + 4.4, -58.0)
	home_lamp.light_color = Color("ffcf85")
	home_lamp.omni_range = 9.0
	root.add_child(home_lamp)
	set_home_light(0.0)

func front(st: SurfaceTool, lit: SurfaceTool, rng: RandomNumberGenerator, from: float, to: float, floors: int, side: float, wall: Color, home: bool) -> void:
	var face := FRONT_X if side > 0.0 else ROAD_X - 4.0
	var mid := (from + to) * 0.5
	var foot := base(from) - 0.4
	var level := base(mid) + KERB # Floors are level; the street is not. That is what makes it a hill.
	var top := level + 3.3 + float(floors - 1) * 2.9
	var half := (to - from) * 0.5
	var deep := 3.0
	if home:
		var head := base(58.0) + KERB + 2.5
		for part in [[from, DOOR[0]], [DOOR[1], to]]:
			box(st, Vector3(face + deep, (foot + head) * 0.5, -(part[0] + part[1]) * 0.5), Vector3(deep, (head - foot) * 0.5, (part[1] - part[0]) * 0.5), wall)
		box(st, Vector3(face + deep, (head + top) * 0.5, -mid), Vector3(deep, (top - head) * 0.5, half), wall)
		var hall := Color("3a2c26")
		box(st, Vector3(face + 5.4, base(58.0) + 1.3, -58.0), Vector3(0.1, 1.5, 0.95), hall)
		box(st, Vector3(face + 2.7, base(58.0) + KERB - 0.05, -58.0), Vector3(2.7, 0.05, 0.95), Color("6a5140"))
		for jamb in DOOR: box(st, Vector3(face - 0.05, base(58.0) + KERB + 1.25, -jamb), Vector3(0.09, 1.3, 0.08), Color("f0e4cb"))
		box(st, Vector3(face - 0.05, base(58.0) + KERB + 2.58, -58.0), Vector3(0.09, 0.09, 1.04), Color("f0e4cb"))
		box(st, Vector3(face - 0.02, base(58.0) + 4.75, -58.0), Vector3(0.05, 0.92, 0.70), Color("f0e4cb"))
		box(st, Vector3(face - 0.10, base(58.0) + 3.80, -58.0), Vector3(0.14, 0.05, 0.78), Color("f0e4cb"))
	else:
		box(st, Vector3(face + deep * side, (foot + top) * 0.5, -mid), Vector3(deep, (top - foot) * 0.5, half), wall)
	box(st, Vector3(face - 0.10 * side, top - 0.12, -mid), Vector3(0.26, 0.16, half), wall.darkened(0.22))
	box(st, Vector3(face - 0.03 * side, level + 3.05, -mid), Vector3(0.09, 0.10, half), wall.lightened(0.22))
	var bays := maxi(2, int(floorf((to - from) / 2.1)))
	for f in range(floors):
		for b in range(bays):
			var at := from + (float(b) + 0.5) * (to - from) / float(bays)
			if f == 0:
				if home: continue
				# Street level: roller doors and shop glass, sitting on the slope.
				var sill := base(at) + KERB
				var shop := b % 2 == 0
				box(st, Vector3(face - 0.02 * side, sill + 1.2, -at), Vector3(0.04, 1.15, 0.82), Color("33474d") if shop else Color("7b6f60"))
				if shop: box(st, Vector3(face - 0.32 * side, sill + 2.55, -at), Vector3(0.32, 0.05, 0.95), Color(WALLS[(b + int(from)) % WALLS.size()]).darkened(0.15))
				continue
			var y := level + 3.3 + float(f - 1) * 2.9 + 1.25
			if home and f == 1 and absf(at - 58.0) < 1.6: continue
			box(st, Vector3(face - 0.02 * side, y, -at), Vector3(0.05, 0.86, 0.56), wall.lightened(0.28))
			var warm := rng.randf() < 0.34 and not home # Everyone in this one is out, or asleep.
			box(lit if warm else st, Vector3(face - 0.05 * side, y, -at), Vector3(0.04, 0.76, 0.46), Color("ffd691") if warm else Color("3c5560"))
	# A fire escape on every other tall front.
	if side > 0.0 and floors >= 5:
		for f in range(1, floors):
			var y := level + 3.3 + float(f - 1) * 2.9 + 0.2
			box(st, Vector3(face - 0.5, y, -mid), Vector3(0.5, 0.03, 1.5), Color("2f3634"))
			game.colored_beam(st, Vector3(face - 0.97, y + 0.9, -mid - 1.5), Vector3(face - 0.97, y + 0.9, -mid + 1.5), 0.05, Color("2f3634"))
			for k in range(5): game.colored_beam(st, Vector3(face - 0.97, y, -mid - 1.5 + float(k) * 0.75), Vector3(face - 0.97, y + 0.9, -mid - 1.5 + float(k) * 0.75), 0.04, Color("2f3634"))
			if f < floors - 1: game.colored_beam(st, Vector3(face - 0.75, y, -mid - 1.2), Vector3(face - 0.75, y + 2.9, -mid + 1.0), 0.09, Color("2f3634"))

func build_things(root: Node3D) -> void:
	var st := begin()
	# A van backed over the sidewalk, unloading. It takes the left half.
	var vy := base(19.0) + KERB
	box(st, Vector3(-1.36, vy + 1.32, -19.6), Vector3(0.98, 0.92, 2.15), Color("e7e2d2"))
	box(st, Vector3(-1.36, vy + 0.98, -17.0), Vector3(0.96, 0.6, 0.55), Color("e7e2d2"))
	box(st, Vector3(-1.36, vy + 1.62, -17.1), Vector3(0.86, 0.3, 0.42), Color("38505a"))
	box(st, Vector3(-1.36, vy + 1.1, -19.6), Vector3(0.995, 0.12, 2.16), Color("d9775f"))
	for wx in [-2.02, -0.70]: box(st, Vector3(wx, vy + 0.82, -16.44), Vector3(0.16, 0.10, 0.02), Color("fff1c4"))
	box(st, Vector3(-1.36, vy + 0.80, -16.44), Vector3(0.40, 0.09, 0.015), Color("4a5254"))
	box(st, Vector3(-1.36, vy + 0.50, -16.42), Vector3(0.98, 0.10, 0.06), Color("3a4143"))
	for wx in [-2.2, -0.52]:
		for wz in [-17.5, -20.9]: box(st, Vector3(wx, vy + 0.34, wz), Vector3(0.13, 0.32, 0.34), Color("26292a"))
	# Bins, out for collection, against the right-hand wall.
	for i in range(3):
		var at := 46.1 + float(i) * 0.95
		var y := ground(at)
		var col: Color = [Color("3f7a66"), Color("3b6a94"), Color("50585a")][i]
		box(st, Vector3(1.15 + 0.12 * float(i % 2), y + 0.52, -at), Vector3(0.36, 0.5, 0.34), col)
		box(st, Vector3(1.13 + 0.12 * float(i % 2), y + 1.06, -at), Vector3(0.4, 0.05, 0.38), col.darkened(0.2))
	# Parked cars nose to tail down the kerb, and three street trees.
	var paint := [Color("9c4a43"), Color("d7d3c6"), Color("41677c"), Color("5d6a5c"), Color("c8963e")]
	var n := 0
	for at in [-9.0, -3.2, 3.0, 9.0, 24.8, 43.4, 49.6, 62.0, 68.5]:
		car(st, Vector3(-3.55, base(at), -at), paint[n % paint.size()], atan2(base(at + 1.5) - base(at - 1.5), 3.0))
		car(st, Vector3(-10.4, base(at + 2.0), -at - 2.0), paint[(n + 2) % paint.size()], atan2(base(at + 3.5) - base(at + 0.5), 3.0))
		n += 1
	for at in [6.0, 27.6, 66.0]:
		var y := ground(at)
		game.colored_prism(st, Vector3(-2.1, y, -at), 0.07, 0.05, 3.3, 6, Color("5d4a3a"), Color(0, 0, 0, 0))
		game.colored_prism(st, Vector3(-2.1, y + 3.0, -at), 0.5, 0.95, 0.8, 8, Color("5f8a5b"), Color("6d9a66"))
		game.colored_prism(st, Vector3(-2.1, y + 3.8, -at), 0.95, 0.3, 1.0, 8, Color("6d9a66"), Color("7dab74"))
	finish(st, root, "Things")

func car(st: SurfaceTool, at: Vector3, col: Color, tilt: float) -> void:
	var part := begin()
	box(part, Vector3(0, 0.55, 0), Vector3(0.85, 0.3, 2.05), col)
	box(part, Vector3(0, 1.06, 0.15), Vector3(0.74, 0.26, 1.1), Color("2f444c"), col.lightened(0.08))
	for wx in [-0.8, 0.8]:
		for wz in [-1.3, 1.3]: box(part, Vector3(wx, 0.3, wz), Vector3(0.1, 0.3, 0.32), Color("232627"))
	st.append_from(part.commit(), 0, Transform3D(Basis(Vector3.RIGHT, tilt), at))

func build_sky(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bands := [[-30.0, Color("f7c58a")], [12.0, Color("f7c58a")], [24.0, Color("f0a98a")], [44.0, Color("a992b4")], [90.0, Color("5f7fb0")]]
	for i in range(bands.size() - 1):
		var a: Array = bands[i]
		var b: Array = bands[i + 1]
		for corner in [[-200.0, a], [200.0, a], [200.0, b], [-200.0, a], [200.0, b], [-200.0, b]]:
			st.set_color(corner[1][1])
			st.add_vertex(Vector3(corner[0], corner[1][0], -150.0))
	sky = StandardMaterial3D.new()
	sky.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sky.vertex_color_use_as_albedo = true
	sky.cull_mode = BaseMaterial3D.CULL_DISABLED
	sky.disable_fog = true
	var body := MeshInstance3D.new()
	body.name = "Sky"
	body.mesh = st.commit()
	body.material_override = sky
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)

## The party ended at sundown. By the top it is nearly dark.
func set_hour(t: float) -> void:
	t = clampf(t, 0.0, 1.0)
	env.background_color = Color("5f7fb0").lerp(Color("1c2540"), t)
	env.ambient_light_color = Color("ffe9d2").lerp(Color("8fa0cf"), t)
	env.ambient_light_energy = lerpf(0.66, 0.62, t)
	env.fog_light_color = Color("f0bd92").lerp(Color("4a4a6c"), t)
	env.fog_light_energy = 1.0
	sun.light_color = Color("ffd9a6").lerp(Color("c58fa6"), t)
	sun.light_energy = lerpf(0.72, 0.24, t)
	sky.albedo_color = Color.WHITE.lerp(Color("5a5a86"), t)
	glow.albedo_color = Color("c9a878").lerp(Color.WHITE, minf(1.0, t * 1.4))

func set_home_light(on: float) -> void:
	home_window.albedo_color = Color("2a3b45").lerp(Color("ffdf9c"), on)
	home_lamp.light_energy = 1.1 * on
	home_lamp.visible = on > 0.0

## An upright on a dolly, end on, wrapped in a moving blanket. Its keys are on the left.
func piano(blanket := true) -> Node3D:
	var root := Node3D.new()
	root.name = "Piano"
	var st := begin()
	var wood := Color("6b3f2a")
	box(st, Vector3(0, 0.17, 0), Vector3(0.36, 0.045, 0.62), Color("8a7a5c"))
	for wx in [-0.28, 0.28]:
		for wz in [-0.5, 0.5]: box(st, Vector3(wx, 0.07, wz), Vector3(0.035, 0.065, 0.065), Color("24282a"))
	box(st, Vector3(0.08, 0.79, 0), Vector3(0.24, 0.57, 0.74), wood)
	box(st, Vector3(0.06, 1.385, 0), Vector3(0.29, 0.03, 0.78), wood.lightened(0.12), wood.lightened(0.2))
	box(st, Vector3(-0.27, 0.80, 0), Vector3(0.15, 0.05, 0.72), wood.lightened(0.05))
	box(st, Vector3(-0.31, 0.862, 0), Vector3(0.09, 0.014, 0.64), Color("f3ecda"), Color("fbf6ea"))
	for i in range(18):
		if i % 7 in [2, 6]: continue
		box(st, Vector3(-0.275, 0.885, -0.6 + float(i) * 0.0705), Vector3(0.055, 0.012, 0.016), Color("1f1d1e"))
	box(st, Vector3(-0.165, 1.1, 0), Vector3(0.012, 0.13, 0.5), wood.lightened(0.16))
	for wz in [-0.66, 0.66]: box(st, Vector3(-0.34, 0.49, wz), Vector3(0.04, 0.28, 0.045), wood.darkened(0.1))
	if blanket:
		var quilt := Color("50708c")
		box(st, Vector3(0.075, 1.17, 0.24), Vector3(0.262, 0.265, 0.30), quilt, quilt.lightened(0.05))
		for i in range(3): box(st, Vector3(0.075, 1.0 + float(i) * 0.16, 0.24), Vector3(0.266, 0.008, 0.304), quilt.lightened(0.18))
		for wz in [-0.36, 0.5]: box(st, Vector3(0.075, 0.80, wz), Vector3(0.272, 0.625, 0.026), Color("e3a93c"))
	finish(st, root, "PianoBody")
	return root
