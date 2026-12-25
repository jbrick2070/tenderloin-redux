extends RefCounted
## The 3/4 view stays clear: nothing see-through hangs over the street, and wires, poles and captions keep off people.

static func verify(suite: SceneTree, study: Node) -> void:
	for code in [study.cutaway_material.shader.code, study.person_edge_material.shader.code]:
		suite.require(not code.contains("ALPHA"), "a lowered building and a person's edge are both solid, so neither tints what is behind")
	suite.require(study.cutaway_material.shader.code.contains("KERB"), "a building in front of someone is lowered to its footprint")
	for node in study.neighbor_nodes + [study.player_visual]:
		for part in ["Torso", "Head", "HairCap", "LeftArm", "RightLeg"]:
			suite.require(node.get_node(part).material_override.next_pass == study.person_edge_material, "%s has a pale edge around the %s" % [node.name, part])
	for guest in study.party_guests.guests[0] + study.party_guests.guests[1]:
		suite.require(guest.node.material_override.next_pass == study.person_edge_material, "party guests have the same edge")
	var people: Array[Vector2] = study.people_ground_points()
	var crossed := 0
	for i in range(0, study.trolley_pole_points.size(), 2):
		if study.poles_cross_people(study.trolley_pole_points[i], study.trolley_pole_points[i + 1], people): crossed += 1
	suite.require(crossed == 0, "no pole or span wire crosses a neighbor or the gathering (%d do)" % crossed)
	await captions(suite, study)

## Beside Celeste and Rook, the easel's and the speaker's names stay readable without covering either of you.
static func captions(suite: SceneTree, study: Node) -> void:
	var kept := {"at": study.player.position, "size": study.view_size, "yaw": study.camera_yaw, "pitch": study.camera_pitch_scale}
	study.camera_yaw = 0.0
	study.camera_pitch_scale = 1.0
	for place in [[study.celeste_index, "MuralBoardLabel"], [study.rook_index, "RookSpeakerLabel"]]:
		var who: Vector2 = study.neighbor_xz(place[0])
		study.player.position = Vector3(who.x + 1.6, study.player.position.y, who.y + 0.8)
		study.view_size = 45.0
		study.follow_player()
		study.hide_story_card()
		await suite.process_frame
		study.update_talk_prompt()
		study.update_readable_scene_labels()
		suite.require(study.talk_prompt_neighbor == place[0], "standing beside %s offers the talk" % study.neighbors[place[0]].name)
		var bodies: Rect2 = study.player_overlay_rect().merge(study.person_screen_rect(study.neighbor_nodes[place[0]], 1.70))
		for caption in study.visible_scene_captions:
			if String(caption.id).ends_with(place[1]):
				suite.require(not bodies.intersects(caption.rect), "%s keeps off the two people talking" % place[1])
	study.player.position = kept.at
	study.view_size = kept.size
	study.camera_yaw = kept.yaw
	study.camera_pitch_scale = kept.pitch
	study.follow_player()
	study.update_talk_prompt()
	study.update_readable_scene_labels()
