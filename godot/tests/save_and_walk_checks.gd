extends RefCounted
# Progress is never written over a newer or an unreadable save, a planned walk always ends, and held keys walk cheaply.
# Uses the suite's own isolated save path; the caller's file, path and scene state are put back.
const COPIES := [".unread", ".unread2", ".unread3", ".unread4", ".unread5"]

static func put(path: String, raw: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(raw)
	file.close()

static func drop(path: String) -> void:
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

static func text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

static func older_tab(suite: SceneTree, game: Node, save: String) -> void:
	drop(save)
	game.load_godot_state()
	game.visited_neighbors = {"bea": true}
	suite.require(game.save_godot_state(), "the first tab saves one neighbor")
	var other: Node = load("res://main.tscn").instantiate()
	suite.root.add_child(other)
	for frame in range(3): await suite.process_frame
	suite.require(other.save_path == save and other.visited_neighbors.has("bea"), "a second tab opens the same save")
	game.visited_neighbors = {"bea": true, "celeste": true, "dez": true}
	suite.require(game.save_godot_state(), "the first tab saves three neighbors")
	var newer := text(save)
	other.district_boundary_visible = not other.district_boundary_visible
	suite.require(not other.save_godot_state() and text(save) == newer, "an older tab never writes over newer progress")
	other.announce_a11y_status("Boundary changed.")
	suite.require(other.progress_label.text.contains("Visit-only") and other.last_a11y_announcement.contains("Please reload"), "the older tab says it is not saving, and what to do")
	suite.require(other.load_godot_state() and other.visited_neighbors.size() == 3 and other.save_godot_state() and other.save_notice.is_empty(), "a reload brings the newer progress and saves again")
	other.queue_free()
	await suite.process_frame
	drop(save)
	suite.require(game.save_godot_state(), "a cleared save can be written again")

static func unreadable(suite: SceneTree, game: Node, full: String, save: String) -> void:
	var newer: Dictionary = JSON.parse_string(full)
	newer.version = 2
	var stranger: Dictionary = JSON.parse_string(full)
	stranger.visited_neighbors.append("someone-new")
	var raws: Array[String] = [JSON.stringify(newer), JSON.stringify(stranger), "{half a sa", "{a fourth"]
	for i in range(raws.size()):
		put(save, raws[i])
		suite.require(not game.load_godot_state() and game.save_load_status == "recovered" and text(save) == raws[i], "an unreadable save starts fresh and stays stored")
		game.show_story_card(game.current_chapter(), true)
		suite.require(game.story_body_label.text.begins_with(game.UNREAD_SAVE_NOTICE) and game.last_a11y_announcement.contains(game.UNREAD_SAVE_NOTICE), "the first card says so, in text and speech")
		game.hide_story_card()
		suite.require(game.save_godot_state() and text(save + COPIES[i]) == raws[i], "the first write keeps an exact copy first")
		for earlier in range(i): suite.require(text(save + COPIES[earlier]) == raws[earlier], "an earlier copy is never replaced")
	# A folder in the next copy's place: the copy cannot be stored.
	var taken := ProjectSettings.globalize_path(save + COPIES[4])
	DirAccess.make_dir_absolute(taken)
	put(save, "{a fifth")
	suite.require(not game.load_godot_state() and not game.save_godot_state() and text(save) == "{a fifth", "when a copy cannot be stored, the stored save is left alone")
	DirAccess.remove_absolute(taken)
	suite.require(game.save_godot_state() and text(save + COPIES[4]) == "{a fifth", "and it is copied as soon as it can be")
	put(save, raws[0])
	suite.require(not game.load_godot_state() and game.save_godot_state() and text(save + COPIES[1]) == raws[1], "a copy already kept is enough")
	put(save, full)
	suite.require(game.load_godot_state(), "a readable save still loads")
	game.show_story_card(game.current_chapter(), true)
	suite.require(not game.story_body_label.text.contains(game.UNREAD_SAVE_NOTICE), "a readable save has no notice")
	game.hide_story_card()
	for suffix in COPIES: drop(save + suffix)
	# A wrong type in any field either loads or resets: a script error would leave the status untouched.
	for key in (JSON.parse_string(full) as Dictionary).keys():
		for wrong in [null, 7, "x", [], {}, [null], true]:
			var env: Dictionary = JSON.parse_string(full)
			env[key] = wrong
			game.save_load_status = "unfinished"
			game.apply_save_envelope(JSON.stringify(env))
			suite.require(game.save_load_status in ["restored", "recovered"], "a wrong %s (%s) is handled to the end" % [key, JSON.stringify(wrong)])

static func arrives(game: Node, from: Vector2, destination: String) -> bool:
	game.stop_walking()
	game.selected_neighbor = -1
	game.arrived_neighbor = -1
	game.arrived_mural = false
	game.arrived_speaker = false
	game.player.position = Vector3(from.x, 0.0, from.y)
	var index := -1
	for i in range(game.neighbors.size()):
		if String(game.neighbors[i].id) == destination: index = i
	var started: bool = game.walk_to_neighbor(index) if index >= 0 else (game.walk_to_mural() if destination == "mural" else game.walk_to_speaker())
	var ticks := 0
	while started and not game.current_path.is_empty() and ticks < 2600:
		game.advance_walk(0.035)
		ticks += 1
		if game.building_containing_point(game.player_xz()) != "": return false
	return ticks < 2600 and (game.arrived_neighbor == index if index >= 0 else (game.arrived_mural if destination == "mural" else game.arrived_speaker))

static func walks(suite: SceneTree, game: Node) -> void:
	# Each of these stood still for good: at Rook's speaker, beside the easel, and in a sliver past the street's edge.
	for route in [[Vector2(125.8904, -25.97312), "rook"], [Vector2(-593.0, -10.0), "bea"], [Vector2(-593.0, -10.0), "celeste"], [Vector2(-593.0, -10.0), "speaker"], [Vector2(-593.0, -10.0), "mural"]]:
		suite.require(arrives(game, route[0], route[1]), "a walk from %s reaches %s" % [route[0], route[1]])
	# A step that stays blocked ends the walk with a message.
	game.player.position = game.PLAYER_START
	suite.require(game.walk_to_neighbor(game.celeste_index), "the blocked fixture starts a walk")
	var bounds: Rect2 = game.walk_bounds
	game.walk_bounds = Rect2(-9000.0, -9000.0, 1.0, 1.0)
	for tick in range(5): game.advance_walk(0.035)
	game.walk_bounds = bounds
	suite.require(game.current_path.is_empty() and game.selected_neighbor == -1 and game.last_a11y_announcement.begins_with("Route blocked"), "a blocked route says so and stops")

static func key_walk(suite: SceneTree, game: Node) -> void:
	game.player.position = game.PLAYER_START
	var way := 1.0
	for show_panel in [game.show_mural_panel, game.show_music_panel, game.show_block_panel]:
		show_panel.call(true)
		way = -way
		suite.require(game.walk_step(Vector2(way, 0.0), 0.035), "a step with a panel open walks")
		suite.require(not game.mural_panel.visible and not game.music_panel.visible and not game.block_panel.visible, "the first step closes the open panel")
		suite.require(game.following_player and game.target == Vector3(game.player.position.x, 1.0, game.player.position.z), "the camera follows the step")
	# A font size only the HUD's layout sets shows whether a step laid it out.
	var size: int = game.block_label.get_theme_font_size("font_size")
	game.block_label.add_theme_font_size_override("font_size", size + 50)
	for tick in range(6): game.walk_step(Vector2(1.0, 0.0), 0.0167)
	suite.require(game.block_label.get_theme_font_size("font_size") == size + 50, "held keys do not lay out the panels that are already hidden")
	game.show_block_panel(true)
	game.block_label.add_theme_font_size_override("font_size", size + 50)
	game.walk_step(Vector2(-1.0, 0.0), 0.0167)
	suite.require(game.block_label.get_theme_font_size("font_size") == size, "a step that closes a panel does")

static func verify(suite: SceneTree, game: Node, full: String, formal := false) -> void:
	var save: String = game.save_path
	suite.require(game.is_test_suite_mode() and save.begins_with("user://godot_block_save_test_"), "save checks need the suite's own isolated path")
	var before := text(save)
	await older_tab(suite, game, save)
	unreadable(suite, game, full, save)
	suite.require(game.apply_save_envelope(full), "the walking checks start from earned progress")
	game.hide_story_card()
	game.startup_story_pending = false
	walks(suite, game)
	key_walk(suite, game)
	drop(save)
	if not before.is_empty(): put(save, before)
	game.load_godot_state()
	suite.require(game.apply_save_envelope(full), "the caller gets its earned progress back")
	game.hide_story_card()
	game.startup_story_pending = false
	game.last_story_chapter = int(game.current_chapter().num)
	game.player.position = game.PLAYER_START
	for frame in range(4): await suite.process_frame
	print("SAVE_AND_WALK_PASS:", "FORMAL" if formal else "PRIVATE", ":older-tab:unread-copy:wrong-types:walks-end:key-walk")
