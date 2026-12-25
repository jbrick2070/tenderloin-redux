extends RefCounted
## The opened gathering has people at it, the photo has a group in it, and which gathering it is gets asked.

static func ready_block(study: Node) -> void:
	study.reset_mural_state_to_defaults("fresh")
	study.startup_story_pending = false
	for n in study.neighbors: study.visited_neighbors[String(n.id)] = true
	var i := 0
	for motif in study.MURAL_MOTIFS:
		study.mural_placements[motif] = {"col": i * 2, "row": i}
		i += 1
	study.rook_soundcheck_done = true
	study.update_mural_3d()
	study.last_story_chapter = int(study.current_chapter().num)
	study.hide_story_card()

static func frames(suite: SceneTree, count: int) -> void:
	for f in range(count): await suite.process_frame

## Game time without waiting for it: the party is ticked directly.
static func pass_time(study: Node, seconds: float) -> void:
	for f in range(int(seconds * 30.0)): study.party_guests.tick(1.0 / 30.0)

static func at_table(study: Node, i: int) -> bool:
	return study.neighbors[i].pos.distance_to(study.gathering_layouts_node.position) < 9.0

static func screen_box(study: Node, points: Array) -> Rect2:
	var box := Rect2(study.camera.unproject_position(points[0]), Vector2.ZERO)
	for p in points: box = box.expand(study.camera.unproject_position(p))
	return box

static func corners(mesh: MeshInstance3D) -> Array:
	var out: Array = []
	for c in range(8): out.append(mesh.to_global(mesh.get_aabb().get_endpoint(c)))
	return out

## Later in the game hosting puts things among the guests. Nobody may stand in front of them.
static func nothing_hidden(suite: SceneTree, study: Node) -> void:
	var party: Node = study.party_guests
	var turned: Array = [study.camera_yaw, study.camera_pitch_scale]
	study.camera_yaw = 0.0 # The view everyone starts with; other checks may have turned it.
	study.camera_pitch_scale = 1.0
	for li in range(2):
		for quiet in ["arc", "pairs"]:
			ready_block(study)
			study.choose_gathering_layout(["table", "floor"][li])
			study.request_block_gathering()
			party.settle()
			study.epilogue_packing = true
			study.hosting_order.assign(["stories", "pause", "beats", "art"])
			study.hosting_results.assign([{"id": "stories", "value": "memory"}, {"id": "pause", "value": quiet}])
			study.update_block_3d()
			party.frame()
			pass_time(study, 4.0)
			await frames(suite, 2)
			var place: Node3D = study.layout_table_node if li == 0 else study.layout_floor_node
			var paper: MeshInstance3D = study.bea_invitation.papers[li]
			suite.require(paper.is_visible_in_tree() and party.snapshot().guests >= 5, "the invitation is out and guests are still there")
			var film: Array = []
			for x in [-0.45, 0.45]:
				for y in [0.5, 1.95]: film.append(place.to_global(study.helper_bench.worlds[li].position + Vector3(x, y, 0.0)))
			var things: Array = [["invitation", corners(paper), 0.12], ["film display", film, 0.12]]
			for person in study.quiet_seats.guests[li]:
				var body: Array = []
				for x in [-0.22, 0.22]:
					for y in [0.3, 1.5]: body.append(place.to_global(person.position + Vector3(x, y, 0.0)))
				things.append(["quiet visitor", body, 0.12])
			for dish in study.shared_meal.dishes[li]: things.append(["shared dish", corners(dish), 0.6]) # A flat dish: boxes overlap by up to 55% on the near edge while the guest hides none of it.
			var worst := {}
			for moment in range(60): # Seated guests sway and dancers dance, so look for a while.
				party.tick(0.4)
				for guest in party.guests[li]:
					if not guest.node.visible: continue
					var near: float = study.camera.to_local(guest.node.global_position + Vector3.UP * 0.8).z
					for thing in things:
						var middle := Vector3.ZERO
						for p in thing[1]: middle += p / float(thing[1].size())
						if near < study.camera.to_local(middle).z: continue
						var box := screen_box(study, thing[1])
						var cover: float = screen_box(study, corners(guest.node)).intersection(box).get_area() / maxf(1.0, box.get_area())
						if cover > thing[2]: worst["%s hides %d%% of the %s" % [guest.node.name, int(cover * 100.0), thing[0]]] = true
			suite.require(worst.is_empty(), "guests leave what hosting put there in view: layout %d %s %s" % [li, quiet, worst.keys()])
	study.camera_yaw = turned[0]
	study.camera_pitch_scale = turned[1]
	study.update_camera()

static func verify(suite: SceneTree, study: Node, full: String) -> void:
	var party: Node = study.party_guests
	var homes: Array = party.homes.duplicate()
	var size: Vector2i = suite.root.size
	for screen in [Vector2i(1100, 760), Vector2i(390, 667)]:
		suite.root.size = screen
		for layout in ["table", "floor"]:
			var tag := "%s at %s" % [layout, str(screen)]
			ready_block(study)
			await frames(suite, 3)
			suite.require(not party.gathered() and not party.is_arriving() and party.snapshot().guests == 0, "nobody is at the gathering before it opens: " + tag)
			suite.require(not study.request_block_gathering() and not study.block_opened and study.gathering_layout == "", "opening without a layout opens nothing: " + tag)
			suite.require(study.conv_action_ids.has("layout_table") and study.conv_action_ids.has("layout_floor"), "it asks for the layout through Bea instead: " + tag)
			suite.require(study.choose_gathering_layout(layout) and study.request_block_gathering() and study.block_opened and study.gathering_layout == layout, "the chosen layout opens: " + tag)
			var opened: String = JSON.stringify(study.build_save_envelope())
			suite.require(party.gathered() and party.is_arriving(), "everybody walks in: " + tag)
			for i in range(study.neighbors.size()): suite.require(at_table(study, i), "%s has a place at the %s" % [study.neighbors[i].id, tag])
			study.update_conversation_ui(0.016)
			suite.require(not study.is_story_card_visible(), "the chapter card waits for the full table: " + tag)
			pass_time(study, party.WALK_S + party.LOOK_S + 0.5)
			study.update_conversation_ui(0.016)
			suite.require(not party.is_arriving() and study.is_story_card_visible(), "and then the chapter card comes: " + tag)
			study.hide_story_card()
			suite.require(party.snapshot().guests == party.guests[party.layout_index()].size() and party.snapshot().guests == 7, "block guests fill the rest: " + tag)
			for i in range(study.neighbors.size()): suite.require(study.neighbor_nodes[i].position.distance_to(study.neighbors[i].pos) < 0.01, "%s stands where talking to them works: %s" % [study.neighbors[i].id, tag])
			suite.require(JSON.stringify(study.build_save_envelope()) == opened, "walking in saves nothing new: " + tag)
			# The easel and the speaker still have their neighbor when the player goes to them.
			for visit in [[study.celeste_index, study.mural_stand_xz(), study.MURAL_POS], [study.rook_index, study.speaker_stand_xz(), study.ROOK_SPEAKER_POS]]:
				study.show_block_panel(false)
				study.player.position = Vector3(visit[1].x, 0.0, visit[1].y)
				suite.require(study.walk_to_mural() if visit[0] == study.celeste_index else study.walk_to_speaker(), "the player goes to the prop: " + tag)
				await frames(suite, 3)
				var i: int = visit[0]
				suite.require(study.neighbors[i].pos == homes[i] and study.neighbor_nodes[i].position == homes[i] and homes[i].distance_to(visit[2]) < 9.0, "%s comes over: %s" % [study.neighbors[i].id, tag])
				study.show_mural_panel(false)
				study.show_music_panel(false)
				study.arrived_mural = false
				study.arrived_speaker = false
				study.player.position = Vector3(30.0, 0.0, -8.4)
				pass_time(study, 0.2)
				suite.require(at_table(study, i) and study.neighbor_nodes[i].position.distance_to(study.neighbors[i].pos) < 0.01, "and %s goes back to the party: %s" % [study.neighbors[i].id, tag])
			suite.require(study.take_keepsake_photo() and study.keepsake_picture.snapshot().people == 5 and study.keepsake_picture.left > 0.0, "the photo shows the four who said yes and the player: " + tag)
			suite.require(study.keepsake_frame_node.visible and study.keepsake_canvas_mesh.material_override.albedo_texture == study.keepsake_picture.stage.get_texture(), "the same picture is on the easel: " + tag)
			study.keepsake_picture.tick(0.5)
			var print_rect: Rect2 = study.keepsake_picture.card.get_global_rect()
			suite.require(study.keepsake_picture.picture.size.x >= 250.0 and Rect2(Vector2.ZERO, Vector2(screen)).encloses(print_rect), "the photo is big enough to know who is in it: %s %s" % [tag, print_rect])
			study.keepsake_picture.dismiss()
			study.hide_story_card()
			var saved: String = JSON.stringify(study.build_save_envelope())
			suite.require(saved.to_utf8_buffer().size() <= 4096, "the save keeps its bound: " + tag)
			suite.require(study.apply_save_envelope(saved), "an open party loads: " + tag)
			study.hide_story_card()
			study.startup_story_pending = false
			suite.require(party.gathered() and not party.is_arriving() and party.snapshot().guests == 7 and study.keepsake_picture.snapshot().people == 5, "a loaded party is already full, with its photo: " + tag)
			study.start_packing_epilogue()
			pass_time(study, party.WALK_S + 0.5)
			for i in range(study.neighbors.size()): suite.require(study.neighbors[i].pos == homes[i] and study.neighbor_nodes[i].position == homes[i], "%s is home once packing starts: %s" % [study.neighbors[i].id, tag])
			suite.require(is_equal_approx(study.player_visual.scale.y, study.CHARACTER_VISUAL_SCALE), "the player is their own size again: " + tag)
	await nothing_hidden(suite, study)
	# A reset in the middle of walking in must not leave anything waiting.
	ready_block(study)
	study.choose_gathering_layout("table")
	study.request_block_gathering()
	study.reset_mural_state_to_defaults("fresh")
	suite.require(not party.is_arriving() and party.moving == 0.0 and party.look == 0.0, "a reset ends the walk")
	for i in range(study.neighbors.size()): suite.require(study.neighbors[i].pos == homes[i], "a reset sends %s home" % study.neighbors[i].id)
	# Quiet seats keeps the stools it moves.
	suite.require(study.apply_save_envelope(full), "party checks restore the caller's game")
	for guest in party.guests[party.layout_index()]: suite.require(not (guest.node.visible and guest.seat in party.quiet_stools()), "guests leave quiet seats alone")
	suite.root.size = size
	study.hide_story_card()
	study.startup_story_pending = false
	study.last_story_chapter = int(study.current_chapter().num)
	await frames(suite, 3)
	print("PARTY_PASS:2layouts x2sizes/asked/arrive/card-waits/full/photo5/easel/load/home/nothing-hidden/reset/quiet/save")
