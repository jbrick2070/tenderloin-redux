extends Control
## The group photo as a real picture: the neighbors who said yes, and you, in front of the mural as it
## was painted that day. It is drawn from the saved photo record, so a reload shows the same picture and
## the save holds nothing new. Rook stays out of it, as he asked.
const SIZE := Vector2i(640, 480)
const SHOW_S := 7.0
const READABLE := 250.0 # Narrower than this, nobody can be recognized.
const MARKS := ["GroundRing", "ContactShadow"]
var game: Node
var stage: SubViewport
var people: Node3D
var key := ""
var card: PanelContainer
var picture: TextureRect
var caption: Label
var left := 0.0

func setup(owner_game: Node) -> void:
	game = owner_game
	name = "KeepsakePicture"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage = SubViewport.new()
	stage.name = "KeepsakeStage"
	stage.size = SIZE
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	card = PanelContainer.new()
	card.name = "KeepsakePrint"
	card.z_index = 20 # In front of the panel it was asked for from. A tap on it only puts it away.
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("fbf6ea")
	paper.set_content_margin_all(10)
	paper.shadow_color = Color(0, 0, 0, 0.35)
	paper.shadow_size = 10
	card.add_theme_stylebox_override("panel", paper)
	card.gui_input.connect(func(event: InputEvent):
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
			card.accept_event()
			dismiss())
	add_child(card)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	picture = TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	box.add_child(picture)
	caption = Label.new()
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_color_override("font_color", Color("35413f"))
	caption.add_theme_font_size_override("font_size", 16)
	box.add_child(caption)
	card.hide()
	update_world()

func taken() -> bool:
	return game.block_opened and String(game.keepsake_photo.get("status", "")) == "taken"

## Called with the rest of the gathering. Draws once for each new record.
func update_world() -> void:
	if not taken():
		key = ""
		dismiss()
		return
	var now := JSON.stringify(game.keepsake_photo)
	if now != key:
		key = now
		pose()
	var print_material: StandardMaterial3D = game.mural_material(Color.WHITE)
	print_material.albedo_texture = stage.get_texture()
	print_material.uv1_scale = Vector3(3, 2, 1) # BoxMesh keeps a 3x2 atlas; show the whole print on each face.
	print_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	print_material.emission_enabled = false
	game.keepsake_canvas_mesh.material_override = print_material

func pose() -> void:
	if people == null: build_stage()
	for old in people.get_children(): old.free()
	var record: Dictionary = game.keepsake_photo
	var mural: Node3D = game.mural_node.duplicate()
	for body in mural.find_children("*", "CollisionObject3D", true, false): body.free()
	mural.position = Vector3(0, 0.42, -1.25)
	mural.rotation = Vector3.ZERO
	for motif in game.MURAL_MOTIFS:
		var art := mural.get_node_or_null(NodePath("Motif" + String(motif).capitalize())) as Node3D
		if art == null: continue
		var cell: Variant = (record.get("mural", {}) as Dictionary).get(motif)
		art.visible = cell is Dictionary
		if cell is Dictionary: art.position = Vector3(-1.28 + float(cell.get("col", 0)) * 0.51, 1.98 - float(cell.get("row", 0)) * 0.43, 0.11)
	people.add_child(mural)
	var row: Array[Node3D] = []
	for id in record.get("participants", []):
		var index: int = game.neighbor_index_for_id(String(id))
		if index >= 0: row.append(game.neighbor_nodes[index].duplicate())
	row.insert(row.size() / 2, game.player_visual.duplicate())
	for i in range(row.size()):
		var person := row[i]
		for mark in person.find_children("*", "", true, false):
			if is_instance_valid(mark) and (mark is Label3D or mark.name in MARKS): mark.free() # Map marks, not part of anyone.
		person.visible = true
		person.scale = Vector3.ONE
		var along := float(i) - float(row.size() - 1) * 0.5
		person.position = Vector3(along * 0.74, 0, 0.16 * absf(along))
		person.rotation = Vector3(0, -along * 0.13, 0)
		people.add_child(person)
		game.animate_person_node(person, 1.1 + float(i) * 1.7, 0.0, 0.9 if i % 2 == 1 else 0.25)
	stage.render_target_update_mode = SubViewport.UPDATE_ONCE

func build_stage() -> void:
	var air := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("e9b98a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffeeda")
	env.ambient_light_energy = 0.75
	air.environment = env
	stage.add_child(air)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 28, 0)
	sun.light_color = Color("ffe3bd")
	sun.light_energy = 1.05
	stage.add_child(sun)
	var parts := SurfaceTool.new()
	parts.begin(Mesh.PRIMITIVE_TRIANGLES)
	parts.set_smooth_group(-1)
	game.colored_box(parts, Vector3(0, -0.05, 0), Vector3(9, 0.05, 6), Vector2.RIGHT, Color("8d9a92"), Color("8d9a92"))
	game.colored_box(parts, Vector3(0, 2.4, -2.6), Vector3(9, 2.6, 0.1), Vector2.RIGHT, Color("c98465"), Color("c98465"))
	for i in range(4): game.colored_box(parts, Vector3(-4.2 + float(i) * 2.8, 2.5, -2.48), Vector3(0.62, 0.85, 0.04), Vector2.RIGHT, Color("f8dc9a"), Color("f8dc9a"))
	parts.generate_normals()
	var street := MeshInstance3D.new()
	street.mesh = parts.commit()
	street.material_override = game.vertex_color_material()
	stage.add_child(street)
	for i in range(13):
		var bulb := MeshInstance3D.new()
		var glass := SphereMesh.new()
		glass.radius = 0.05
		glass.height = 0.1
		glass.radial_segments = 10
		glass.rings = 5
		bulb.mesh = glass
		var x := -2.4 + float(i) * 0.4
		bulb.position = Vector3(x, 2.56 - 0.16 * cos(x * 1.31), 0.75)
		bulb.material_override = game.mural_material(Color("fff0b8"))
		stage.add_child(bulb)
	people = Node3D.new()
	stage.add_child(people)
	var lens := Camera3D.new()
	lens.fov = 37.0
	lens.position = Vector3(0, 1.5, 5.0)
	lens.rotation_degrees = Vector3(-2.5, 0, 0)
	stage.add_child(lens)

## The moment of taking it: the print is held up, then goes to the easel.
func present() -> void:
	if not taken(): return
	picture.texture = stage.get_texture()
	caption.text = "Stories around the Long Table" if String(game.keepsake_photo.get("layout", "table")) == "table" else "A little room on the Open Floor"
	left = SHOW_S
	tick(0.0)

func width_in(area: Rect2) -> float:
	return clampf(minf(area.size.x - 44.0, (area.size.y - 62.0) * 4.0 / 3.0), 120.0, 430.0)

func dismiss() -> void:
	left = 0.0
	if card != null: card.hide()

func tick(delta: float) -> void:
	if left <= 0.0: return
	# A chapter card or an activity comes first; the print waits for it.
	var free: bool = not game.is_story_card_visible() and not game.is_focused_activity_visible() and not game.menu_open and not game.in_overview and not game.in_wide_overview
	card.visible = free
	if not free: return
	left -= delta
	if left <= 0.0:
		dismiss()
		return
	var area: Rect2 = game.play_area_rect()
	var width := width_in(area)
	if width < READABLE: # A phone's panel leaves a stamp-sized scene, so the print is held up in front of the panel.
		var top: float = game.header_panel.get_global_rect().end.y
		var view: Vector2 = game.bubble_viewport_size()
		var whole := Rect2(0.0, top, view.x, (game.controls.get_global_rect().position.y if game.controls.is_visible_in_tree() else view.y) - top)
		if width_in(whole) > width:
			area = whole
			width = width_in(whole)
	picture.custom_minimum_size = Vector2(width, width * 0.75)
	caption.visible = width >= READABLE
	card.size = Vector2.ZERO
	card.size = card.get_combined_minimum_size()
	card.position = area.get_center() - card.size * 0.5
	var age := SHOW_S - left
	card.modulate.a = clampf(minf(age / 0.25, left / 0.4), 0.0, 1.0)
	card.pivot_offset = card.size * 0.5
	card.rotation = 0.0 if game.reduced_motion_on() else deg_to_rad(-1.6) * clampf(age / 0.35, 0.0, 1.0)

func snapshot() -> Dictionary:
	return {"taken": taken(), "people": people.get_child_count() - 1 if people != null and taken() else 0, "showing": card.visible, "card": game.control_snapshot(card)}
