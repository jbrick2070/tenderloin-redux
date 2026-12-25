extends RefCounted
## The push is played through by simulated hands, then the same hill is worked with real keys and touches.
const PUSH := preload("res://piano_push.gd")
const PARTY := preload("res://tests/party_checks.gd")

## Steers for the middle of what is open just ahead, and for the ramp at the curb.
static func steer(p: RefCounted) -> float:
	var near: Vector2 = p.lane(p.at + 1.0)
	var far: Vector2 = p.lane(p.at + 3.0)
	var goal := clampf(0.0, maxf(near.x, far.x) + 0.25, minf(near.y, far.y) - 0.25)
	if p.at > 26.0 and p.at < 39.0: goal = 1.05
	return clampf((clampf((goal - p.across) * 0.5, -0.3, 0.3) - p.turn) * 6.0, -1.0, 1.0)

## One run. brain(p) returns [push, hold, steer]; returns what happened.
static func play(brain: Callable, limit := 400.0, from := 1.2) -> Dictionary:
	var p := PUSH.new()
	p.at = from
	var seen := {}
	while not p.home and p.time_s < limit:
		var hands: Array = brain.call(p)
		p.advance(1.0 / 60.0, hands[0], hands[1], hands[2])
		for event in p.take_events(): seen[event] = int(seen.get(event, 0)) + 1
	return {"push": p, "seen": seen}

static func rules(suite: SceneTree) -> void:
	var rest := {"on": false}
	var pace := func(p: RefCounted, floor_at: float) -> bool:
		if p.breath < floor_at: rest.on = true
		if p.breath > 0.9: rest.on = false
		return rest.on
	var careful := play(func(p): var r: bool = pace.call(p, 0.28); return [not r, r, steer(p)])
	suite.require(careful.push.home and careful.push.time_s > 75.0 and careful.push.time_s < 200.0, "someone who rests gets it home in a couple of minutes, not %.0f s" % careful.push.time_s)
	suite.require(not careful.seen.has("loose") and not careful.seen.has("bump"), "and never loses it or hits anything")
	rest.on = false
	var together := play(func(p):
		var r: bool = pace.call(p, 0.25)
		return [not r and not (p.rook == "pushing" and p.count > 0.78 and p.count < 0.97), r, steer(p)])
	suite.require(together.push.home and together.push.heaves >= 10 and together.push.time_s < careful.push.time_s - 8.0, "pushing on Rook's count is really quicker: %.0f s against %.0f s" % [together.push.time_s, careful.push.time_s])
	rest.on = false
	var straight := play(func(p): var r: bool = pace.call(p, 0.28); return [not r, r, 0.0], 240.0)
	suite.require(not straight.push.home and straight.push.at < PUSH.CURB, "without steering it stops at the van or the curb")
	var stubborn := play(func(p): return [true, false, steer(p)], 120.0)
	suite.require(not stubborn.push.home and stubborn.push.breath < 0.05, "nobody pushes it all the way without resting")
	var idle := play(func(_p): return [false, false, 0.0], 20.0)
	suite.require(idle.push.at == 1.2 and idle.seen.is_empty(), "left alone on the flat it stays put")
	var gone := play(func(_p): return [false, false, 0.0], 40.0, 27.0)
	suite.require(gone.seen.get("rook_alone", 0) == 1 and gone.seen.get("loose", 0) == 1 and gone.push.at < 24.0, "let go on the hill and it leaves, after Rook has tried")
	suite.require(gone.push.hands_on, "and it can always be caught again")
	var braced := play(func(_p): return [false, true, 0.0], 60.0, 27.0)
	suite.require(absf(braced.push.at - 27.0) < 0.05 and braced.push.breath == 1.0, "holding keeps it exactly where it is while breath comes back")
	var p := PUSH.new()
	p.at = 8.0
	p.advance(0.05, true, false, 0.0)
	suite.require(p.speed > 0.0, "it answers a push within 50 ms")

static func key(suite: SceneTree, code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	await suite.process_frame

static func finger(suite: SceneTree, index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	Input.parse_input_event(event)
	await suite.process_frame

static func run_for(hill: Node, seconds: float) -> void:
	for f in range(int(seconds * 60.0)): hill.tick(1.0 / 60.0)

static func middle(pad: Control) -> Vector2:
	return pad.get_global_rect().get_center()

static func verify(suite: SceneTree, study: Node, full: String) -> void:
	rules(suite)
	var hill: Node = study.piano_hill
	var size: Vector2i = suite.root.size
	var touch_before: int = study.touch_ui_override
	suite.root.size = Vector2i(1100, 760)
	PARTY.ready_block(study)
	await PARTY.frames(suite, 3)
	suite.require(not hill.snapshot().stands and not hill.row.visible and not hill.open_hill(), "there is no piano before there is a party")
	study.choose_gathering_layout("table")
	study.request_block_gathering()
	study.take_keepsake_photo()
	study.keepsake_picture.dismiss()
	suite.require(hill.here != null and hill.here.visible and not hill.available() and not hill.open_hill(), "during the party the piano is simply there")
	study.start_packing_epilogue()
	PARTY.pass_time(study, 4.0)
	study.last_story_chapter = int(study.current_chapter().num)
	study.hide_story_card()
	study.show_block_panel(false)
	study.player.position = Vector3(40.0, 0.0, -8.4)
	await PARTY.frames(suite, 6)
	suite.require(hill.available() and hill.row.visible, "packing up offers to take it home")
	var saved: String = JSON.stringify(study.build_save_envelope())
	suite.require(hill.open_hill() and hill.visible and study.is_focused_activity_visible() and suite.root.disable_3d, "the hill opens and the map stops drawing")
	suite.require(hill.saved_visibility.keys().all(func(c): return not c.visible), "nothing of the street's interface is left on top")
	# Keys.
	study.touch_ui_override = 0
	var from: float = hill.push.at
	run_for(hill, 1.0)
	suite.require(hill.push.at == from and hill.parked, "it waits for the first touch")
	await key(suite, KEY_W, true)
	run_for(hill, 3.0)
	suite.require(hill.push.at > from + 0.8 and hill.doing("push"), "W pushes it up the street")
	await key(suite, KEY_D, true)
	run_for(hill, 0.6)
	suite.require(hill.push.turn > 0.02, "D turns it right while W is down")
	await key(suite, KEY_D, false)
	await key(suite, KEY_W, false)
	await key(suite, KEY_SPACE, true)
	run_for(hill, 1.5)
	var kept: float = hill.push.at
	run_for(hill, 2.0)
	suite.require(absf(hill.push.at - kept) < 0.01, "Space holds it still")
	await key(suite, KEY_SPACE, false)
	await key(suite, KEY_G, true)
	await key(suite, KEY_G, false)
	suite.require(not study.block_panel.visible, "other shortcuts do nothing on the hill")
	# Looking away is not letting go.
	hill.push.at = 12.0
	hill.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	run_for(hill, 4.0)
	suite.require(hill.parked and absf(hill.push.at - 12.0) < 0.02 and hill.push.hands_on, "losing the window holds the piano")
	# Two thumbs at once, and a thumb sliding from Push to Hold.
	study.touch_ui_override = 1
	await finger(suite, 0, middle(hill.pads.push), true)
	await finger(suite, 1, middle(hill.pads.left), true)
	suite.require(hill.doing("push") and hill.doing("left") and not hill.doing("right"), "two thumbs push and steer together")
	hill.slide("finger0", middle(hill.pads.hold))
	suite.require(hill.doing("hold") and not hill.doing("push") and hill.doing("left"), "a thumb can slide from Push to Hold")
	await finger(suite, 1, middle(hill.pads.left), false)
	await finger(suite, 0, middle(hill.pads.hold), false)
	suite.require(hill.fingers.is_empty(), "lifting both lets both go")
	# One tap instead of holding.
	hill.set_tap_mode(true)
	run_for(hill, 0.5)
	suite.require(hill.doing("hold"), "tap mode starts by holding")
	await finger(suite, 0, middle(hill.pads.push), true)
	await finger(suite, 0, middle(hill.pads.push), false)
	from = hill.push.at
	run_for(hill, 1.5)
	suite.require(hill.push.at > from + 0.2, "one tap keeps pushing")
	await finger(suite, 0, middle(hill.pads.hold), true)
	await finger(suite, 0, middle(hill.pads.hold), false)
	run_for(hill, 3.0)
	suite.require(absf(hill.push.speed) < 0.01 and hill.push.hands_on, "and one tap holds it")
	hill.set_tap_mode(false)
	# Everything fits, and a phone is never told about keys.
	hill.told.clear()
	for screen in [Vector2i(1440, 900), Vector2i(1100, 760), Vector2i(844, 390), Vector2i(667, 375), Vector2i(390, 667), Vector2i(320, 568)]:
		suite.root.size = screen
		await PARTY.frames(suite, 4)
		hill.say("It was only borrowed for the party. Hold Push to get it moving; steer with Left and Right.", 5.0)
		hill.tick(0.016)
		await PARTY.frames(suite, 2)
		var area := Rect2(Vector2.ZERO, study.bubble_viewport_size())
		var boxes: Array[Rect2] = []
		for control in [hill.leave, hill.taps, hill.words] + hill.pads.values():
			var rect: Rect2 = control.get_global_rect()
			suite.require(area.encloses(rect), "%s fits %s" % [control.name if control == hill.words else control.text, str(screen)])
			if control is Button: suite.require(rect.size.x >= 44.0 and rect.size.y >= 44.0, "%s is big enough to press at %s" % [control.text, str(screen)])
			for other in boxes: suite.require(not rect.intersects(other), "the hill's controls keep apart at %s" % str(screen))
			boxes.append(rect)
	suite.root.size = Vector2i(390, 667)
	await PARTY.frames(suite, 3)
	for at in [1.2, 14.0, 29.0, 34.0, 43.0, 52.0]:
		hill.push.at = at
		hill.push.breath = 0.2
		hill.push.hands_on = true
		hill.coach(0.016)
		suite.require(not RegEx.create_from_string("\\b(W|S|A|D|Space|key)\\b").search(hill.line.text), "a phone is not told about keys: " + hill.line.text)
	# Leaving keeps your place.
	hill.push.at = 20.0
	hill.push.across = 1.0
	hill.push.speed = 0.0
	await key(suite, KEY_ESCAPE, true)
	await key(suite, KEY_ESCAPE, false)
	suite.require(not hill.visible and not suite.root.disable_3d and study.controls.visible, "Escape goes back to the street")
	suite.require(JSON.stringify(study.build_save_envelope()) == saved, "and nothing was saved")
	suite.require(hill.available() and hill.open_hill() and absf(hill.push.at - 20.0) < 0.05, "it is still where you left it this visit")
	# In at the door.
	hill.push.at = PUSH.TOP - 0.02
	hill.push.across = 0.0
	hill.push.speed = 0.6
	hill.press("push", "test")
	run_for(hill, 0.5)
	suite.require(hill.push.home and hill.home_s >= 0.0 and not hill.pads.push.visible and not hill.down.visible, "at the door your hands are finished")
	suite.require(not hill.street.home_lamp.visible, "the window is still dark")
	for f in range(24): hill.sound._process(0.016)
	run_for(hill, hill.CHORD_AT + 0.2)
	suite.require(hill.street.home_lamp.visible and hill.sound.played.back() == "chord", "a light goes on and somebody plays one chord")
	run_for(hill, 3.0)
	suite.require(hill.down.visible and hill.line.text.begins_with("Rook:"), "then you can walk back down")
	hill.down.pressed.emit()
	await PARTY.frames(suite, 3)
	suite.require(not hill.visible and hill.delivered and not hill.here.visible and not hill.row.visible and not hill.entry.visible, "and the piano is gone from the party")
	suite.require(hill.stage.get_child_count() == 0 and hill.push == null, "the hill is put away")
	suite.require(JSON.stringify(study.build_save_envelope()) == saved, "the whole story saves nothing")
	hill.reset_visit()
	suite.require(hill.available() and hill.here.visible, "a fresh visit has the piano back")
	study.touch_ui_override = touch_before
	suite.root.size = size
	suite.require(study.apply_save_envelope(full), "piano checks restore the caller's game")
	study.hide_story_card()
	study.startup_story_pending = false
	study.last_story_chapter = int(study.current_chapter().num)
	await PARTY.frames(suite, 3)
	print("PIANO_PASS:rules/6players/keys/2thumbs/slide/tap/focus/6sizes/phone-words/leave/resume/home/chord/nosave")
