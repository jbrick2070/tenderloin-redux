extends Node
## Who is at the gathering. The five neighbors come to it when it opens and go home when the packing
## starts, because their loans go back to them there. Fictional block guests take the free stools.
## Nothing is saved: the saved gathering decides who is where.
const QUIET := preload("res://quiet_seats.gd")
const MAP_SCALE := 1.45 # Near the furniture's own size; the walking map draws people at 2.15.
const GUEST_SCALE := 1.12
const WALK_S := 3.0
const WALK_FROM_M := 9.0
const LOOK_S := 2.5 # The full table is seen before the next chapter card covers it.
const HOST_SPOT := Vector3(-7.2, 0.0, 1.0) # The player's place: the open end, where they hide nobody.
## Local x, y, z and facing in degrees; 0 faces the open street side.
const SPOTS := {
	"table": {"bea": [-5.35, 0.0, -0.15, 90.0], "celeste": [-2.2, 0.0, -1.65, 8.0], "thanh": [0.0, 0.0, -1.65, 0.0], "dez": [2.2, 0.0, -1.65, -12.0], "rook": [5.3, 0.0, -0.35, -82.0]},
	"floor": {"bea": [-2.7, 0.0, -1.75, 20.0], "celeste": [-4.55, 0.0, -0.75, 62.0], "thanh": [0.0, 0.0, -1.75, 0.0], "dez": [4.35, 0.3, 0.1, -62.0], "rook": [2.6, 0.0, -1.75, -28.0]}
}
## Stools that block guests take: table back row, table street row, Open Floor. Quiet seats has first call on its own.
const BACK_SEATS := [0, 3, 5, 7]
const FRONT_SEATS := [0, 4, 6] # The second stool would hide Bea's invitation.
const FLOOR_SEATS := [0, 2]
const DANCERS := [Vector3(-0.2, 0.05, 0.85), Vector3(0.95, 0.05, 0.4), Vector3(2.0, 0.05, 0.8), Vector3(1.6, 0.05, -0.35), Vector3(-3.9, 0.05, 0.35)]
## Hosting puts Bea's invitation, the film display and the shared dishes on the floor, and quiet seats behind it.
## The dancers step to its two ends then, so nobody dances in front of something the player made.
const ASIDE := [Vector3(-4.75, 0.05, 0.9), Vector3(-3.85, 0.05, 0.7), Vector3(1.95, 0.05, 0.95), Vector3(2.0, 0.05, 0.15), Vector3(-4.7, 0.05, -0.1)]
const COATS := [Color("d9775f"), Color("4f8f9a"), Color("e0b04f"), Color("8c79b5"), Color("6fa676"), Color("c9688a"), Color("4d6f9e")]
const SKINS := [Color("6f4a36"), Color("c89472"), Color("9a6748"), Color("e0b48f"), Color("7d5440"), Color("b57d58"), Color("543a2c")]
const HAIRS := [Color("2a2523"), Color("cfc8b8"), Color("4b3527"), Color("231f22"), Color("8c5a34"), Color("39302b"), Color("1d1b1d")]
const BEAT_S := 0.75 # 80 BPM, the block's groove.
var game: Node
var homes: Array[Vector3] = []
var here := false # The five neighbors stand at the gathering.
var moving := 0.0 # Seconds left of a walk in or a walk home.
var moving_in := true
var look := 0.0
var called := {} # Celeste at her easel or Rook at his speaker, because the player went there.
var spot_yaw: Array[float] = []
var guests: Array = [[], []] # Per layout: {node, seat, dancer, base, yaw}
var clock := 0.0
var pop := 1.0

func setup(owner_game: Node) -> void:
	game = owner_game
	for n in game.neighbors:
		homes.append(n.pos)
		spot_yaw.append(0.0)
	var stools: Array = [[], []]
	for i in range(8):
		stools[0].append(game.layout_table_node.get_node("TableStool%d_Back" % i))
		stools[1].append(game.layout_table_node.get_node("TableStool%d_Front" % i))
	var who := 0
	for row in range(2):
		for i in (BACK_SEATS if row == 0 else FRONT_SEATS):
			add_guest(0, who, stools[row][i], PI if row == 1 else 0.0, Vector3.ZERO)
			who += 1
	for i in FLOOR_SEATS:
		add_guest(1, who, game.floor_quiet_seats[i], 0.0, Vector3.ZERO)
		who += 1
	for i in range(DANCERS.size()):
		add_guest(1, who, null, float(i) * 1.9, DANCERS[i])
		guests[1][-1].aside = ASIDE[i]
		who += 1
	update_world()

func add_guest(layout: int, who: int, seat: Node3D, yaw: float, at: Vector3) -> void:
	var person: Node3D = game.make_person_node("BlockGuestSource", COATS[who % COATS.size()], SKINS[(who * 3) % SKINS.size()], HAIRS[(who * 2) % HAIRS.size()], 1.55, false)
	if seat != null: QUIET.sit(game, person)
	var body := MeshInstance3D.new()
	body.name = "BlockGuest%d" % who
	body.mesh = bake(person)
	body.material_override = game.vertex_color_material()
	body.material_override.next_pass = game.person_edge_material
	person.free()
	(game.layout_table_node if layout == 0 else game.layout_floor_node).add_child(body)
	guests[layout].append({"node": body, "seat": seat, "yaw": yaw, "at": at, "dances": at, "aside": at, "phase": float(who) * 1.37})

## One mesh per guest, so a full table costs a handful of draw calls instead of twenty for each person.
func bake(person: Node3D) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	bake_part(surface, person, Transform3D.IDENTITY)
	return surface.commit()

func bake_part(surface: SurfaceTool, node: Node, at: Transform3D) -> void:
	for part in node.get_children():
		if not part is Node3D or part.name == "GroundRing": continue
		var place: Transform3D = at * part.transform
		if part is MeshInstance3D:
			var arrays: Array = part.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var turn := place.basis.inverse().transposed()
			surface.set_color((part.material_override as StandardMaterial3D).albedo_color.lightened(0.08))
			for i in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
				surface.set_normal((turn * normals[i]).normalized())
				surface.add_vertex(place * points[i])
		bake_part(surface, part, place)

func layout_index() -> int:
	return 1 if game.gathering_layout == "floor" else 0

func gathered() -> bool:
	return game.block_opened and not game.epilogue_packing and game.gathering_layout in game.GATHERING_LAYOUTS

func spot(i: int) -> Vector3:
	var s: Array = SPOTS["floor" if layout_index() == 1 else "table"][String(game.neighbors[i].id)]
	return game.gathering_layouts_node.to_global(Vector3(s[0], s[1], s[2]))

func spot_facing(i: int) -> float:
	return game.gathering_layouts_node.rotation.y + deg_to_rad(SPOTS["floor" if layout_index() == 1 else "table"][String(game.neighbors[i].id)][3])

## Where a neighbor is belongs to the saved gathering, so a loaded party is already full.
func update_world() -> void:
	if homes.is_empty(): return
	var now := gathered()
	if not game.block_opened: # A reset or a load ends any walk, so nothing keeps waiting for it.
		moving = 0.0
		look = 0.0
		pop = 1.0
	if not now: called.clear()
	if now or here:
		for i in range(homes.size()):
			var at := spot(i) if now and not called.has(i) else homes[i]
			game.neighbors[i].pos = at
			if moving <= 0.0: settle_one(i)
	here = now
	if not here and game.player_visual != null: game.player_visual.scale = Vector3.ONE * game.CHARACTER_VISUAL_SCALE
	var open: bool = game.block_opened and game.active_story_episode() == null
	var taken := quiet_stools()
	for layout in range(2):
		for guest in guests[layout]:
			guest.node.visible = open and not guest.seat in taken

## Quiet seats moves stools and seats its own two visitors, so guests leave those free.
func quiet_stools() -> Array:
	var qs: Node = game.quiet_seats
	if qs == null or qs.choice().is_empty(): return []
	if layout_index() == 1: return qs.floor_seats
	var out: Array = []
	for i in ([3, 4, 5] if qs.choice() == "arc" else [0, 1, 7]): out.append(qs.table_seats[i])
	return out

func settle_one(i: int) -> void:
	var node: Node3D = game.neighbor_nodes[i]
	node.position = game.neighbors[i].pos
	if at_party(i): node.rotation.y = spot_facing(i)
	if not game.street_view_active(): node.scale = Vector3.ONE * (MAP_SCALE if at_party(i) else game.CHARACTER_VISUAL_SCALE)

func at_party(i: int) -> bool:
	return gathered() and not called.has(i)

## The easel and the speaker are down the street. Whoever goes to one finds its neighbor there, and they
## go back to the party afterwards. Talking to them at the table keeps them at the table.
func call_over(i: int) -> void:
	if not at_party(i) or game.arrived_neighbor == i: return
	called[i] = true
	place(i)

func place(i: int) -> void:
	game.neighbors[i].pos = spot(i) if at_party(i) else homes[i]
	settle_one(i)

func busy(i: int) -> bool:
	var panel: Control = game.mural_panel if i == game.celeste_index else game.music_panel
	return panel.visible or (game.arrived_mural or game.walking_to_mural if i == game.celeste_index else game.arrived_speaker or game.walking_to_speaker) or game.is_mural_workshop_visible() or game.player.position.distance_to(homes[i]) < 14.0

## A real opening or packing is seen; a load is not. Places are already final, only the figures walk.
func walk(coming: bool) -> void:
	moving_in = coming
	pop = 0.0 if coming else 1.0
	if game.reduced_motion_on():
		settle()
		return
	moving = WALK_S
	look = WALK_S + LOOK_S if coming else 0.0
	if coming: invite_player()
	tick(0.0)

func settle() -> void:
	look = 0.0
	finish_walk()

func finish_walk() -> void:
	moving = 0.0
	pop = 1.0
	for i in range(homes.size()): settle_one(i)
	for layout in guests:
		for guest in layout: place_guest(guest)

## Whoever opened the party should be at it. Anyone far off keeps their place and can walk over.
func invite_player() -> void:
	if game.street_view_active(): return
	var at: Vector3 = game.gathering_layouts_node.to_global(HOST_SPOT)
	var goal: Vector2 = game.nearest_walkable_point(Vector2(at.x, at.z))
	if game.player_xz().distance_to(goal) > 45.0: return
	game.selected_neighbor = -1
	game.current_path = game.find_path(game.player_xz(), goal)

func is_arriving() -> bool:
	return gathered() and ((moving > 0.0 and moving_in) or look > 0.0)

func tick(delta: float) -> void:
	if homes.is_empty() or not game.block_opened: return
	clock = wrapf(clock + delta, 0.0, 3600.0)
	var still: bool = game.reduced_motion_on()
	if moving > 0.0:
		moving = maxf(0.0, moving - delta)
		if moving <= 0.0: finish_walk()
	look = maxf(0.0, look - delta)
	if here and moving <= 0.0 and game.player.position.distance_to(game.gathering_layouts_node.position) > 14.0:
		if game.walking_to_mural: call_over(game.celeste_index)
		if game.walking_to_speaker: call_over(game.rook_index)
	for i in called.keys():
		if busy(i): continue
		called.erase(i)
		place(i)
	size_player(delta)
	if pop < 1.0: pop = minf(1.0, pop + delta / 1.6)
	if here or moving > 0.0:
		for i in range(homes.size()): tick_neighbor(i, delta, still)
	if game.gathering_layouts_node.position.distance_to(game.target) > 90.0: return
	var busy_floor := floor_in_use()
	for guest in guests[layout_index()]:
		if not guest.node.visible: continue
		var goal: Vector3 = guest.aside if busy_floor else guest.dances
		guest.at = goal if still else (guest.at as Vector3).move_toward(goal, delta * 2.2)
		place_guest(guest, still)

func floor_in_use() -> bool:
	if game.quiet_seats != null and not game.quiet_seats.choice().is_empty(): return true
	for part in [game.bea_invitation, game.helper_bench, game.shared_meal]:
		if part != null and part.worlds[1].visible: return true
	return false

## At the table the player is one of the group, not a giant beside it.
func size_player(delta: float) -> void:
	if not here: return
	var near: bool = game.player.position.distance_to(game.gathering_layouts_node.position) < 14.0
	var size: float = MAP_SCALE if near else game.CHARACTER_VISUAL_SCALE
	game.player_visual.scale = Vector3.ONE * move_toward(game.player_visual.scale.y, size, delta * 1.6)

func tick_neighbor(i: int, delta: float, still: bool) -> void:
	var node: Node3D = game.neighbor_nodes[i]
	var eye: bool = game.street_view_active()
	if called.has(i):
		node.scale = Vector3.ONE * (1.0 if eye else game.CHARACTER_VISUAL_SCALE)
		return
	node.scale = Vector3.ONE * (1.0 if eye else (MAP_SCALE if here or moving > 0.0 else game.CHARACTER_VISUAL_SCALE))
	if moving > 0.0:
		var place := spot(i)
		# Each comes from, and leaves toward, the side of the street they live on.
		var way: float = signf(game.gathering_layouts_node.to_local(homes[i]).x)
		var outside: Vector3 = game.gathering_layouts_node.to_global(Vector3(way * (6.0 + WALK_FROM_M * 0.5), 0.0, -2.6 - 0.35 * float(i)))
		var t := clampf((WALK_S - moving) / (WALK_S - 0.25 * float(i)), 0.0, 1.0)
		var from := outside if moving_in else place
		var to := place if moving_in else outside
		node.position = from.lerp(to, t)
		var step := to - from
		if t < 1.0:
			node.rotation.y = atan2(step.x, step.z)
			game.animate_person_node(node, clock * 9.5 + float(i), 1.0, 0.0)
		elif moving_in: node.rotation.y = lerp_angle(node.rotation.y, spot_facing(i), clampf(delta * 6.5, 0.0, 1.0))
		return
	if game.arrived_neighbor == i or game.selected_neighbor == i: return # They turn to whoever talks to them.
	var sway := 0.0 if still else sin(clock * 0.55 + float(i) * 1.9) * 0.22
	node.rotation.y = lerp_angle(node.rotation.y, spot_facing(i) + sway, clampf(delta * 4.0, 0.0, 1.0))
	if not still: game.animate_person_node(node, clock * 3.2 + float(i) * 1.3, 0.0, 0.62 + 0.3 * sin(clock * 0.4 + float(i) * 2.1))

func place_guest(guest: Dictionary, still := false) -> void:
	var node: Node3D = guest.node
	var beat := 0.0 if still else (clock + float(guest.phase) * 0.02) / BEAT_S * PI
	var size := GUEST_SCALE * clampf(pop * 2.6 - fposmod(float(guest.phase), 1.6), 0.02, 1.0) if pop < 1.0 else GUEST_SCALE
	node.scale = Vector3.ONE * size
	if guest.seat != null:
		node.position = guest.seat.position
		node.rotation = Vector3(0.0 if still else sin(clock * 0.8 + float(guest.phase)) * 0.045, float(guest.yaw) + (0.0 if still else sin(clock * 0.45 + float(guest.phase) * 2.3) * 0.38), 0.0)
	else:
		node.position = guest.at + Vector3(0.0, absf(sin(beat)) * 0.07, 0.0)
		node.rotation = Vector3(0.0, float(guest.yaw) + (0.0 if still else sin(beat * 0.5 + float(guest.phase)) * 0.55), 0.0 if still else sin(beat) * 0.07)

func centre() -> Vector3:
	return game.gathering_layouts_node.to_global(Vector3(-0.8, 0.9, 0.0))

## The whole gathering in the free part of the screen, above whatever panel is open.
func frame() -> void:
	game.target = centre()
	game.update_camera()
	game.layout_walking_controls_and_hub()
	var area: Rect2 = game.play_area_rect()
	var view: Vector2 = game.bubble_viewport_size()
	game.view_size = clampf(view.y / minf(area.size.x / 13.5, area.size.y / 9.0), 17.0, 45.0)
	game.update_camera()
	game.pan_camera_by_screen_delta(area.get_center() - game.camera.unproject_position(centre()))
	game.update_occlusion(true)

func snapshot() -> Dictionary:
	var shown := 0
	for guest in guests[layout_index()]:
		if guest.node.is_visible_in_tree(): shown += 1
	var at: Array = []
	for i in range(homes.size()):
		var p: Vector3 = game.gathering_layouts_node.to_local(game.neighbors[i].pos)
		at.append({"id": game.neighbors[i].id, "local_x": p.x, "local_z": p.z})
	return {"gathered": here, "arriving": is_arriving(), "guests": shown, "neighbors": at}
