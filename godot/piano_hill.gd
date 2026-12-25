extends Control
## The piano was borrowed for the party and has to go home, up the hill. Optional, this visit only, nothing
## saved. piano_push.gd decides how it moves, piano_street.gd draws the hill, piano_sound.gd is the noise.
const PUSH := preload("res://piano_push.gd")
const STREET := preload("res://piano_street.gd")
const SOUND := preload("res://piano_sound.gd")
const STANDS := Vector3(7.7, 0.0, -0.9) # Beside the party, past the barricade.
const SHOULDER := 0.27 # Two people behind one piano.
const KEYS := {
	KEY_W: "push", KEY_UP: "push", KEY_S: "hold", KEY_DOWN: "hold", KEY_SPACE: "hold",
	KEY_A: "left", KEY_LEFT: "left", KEY_D: "right", KEY_RIGHT: "right"
}
const PADS := {"left": "Left", "right": "Right", "hold": "Hold", "push": "Push"}
const WINDOW_S := 4.4
const CHORD_AT := 5.2
const WALK_S := 7.4
var game: Node
var push: RefCounted
var street: RefCounted
var sound: Node
var view: SubViewportContainer
var stage: SubViewport
var lens: Camera3D
var piano: Node3D
var you: Node3D
var rook: Node3D
var pads: Dictionary = {}
var words: PanelContainer
var line: Label
var leave: Button
var down: Button
var taps: Button
var breath_bar: ColorRect
var breath_fill: ColorRect
var entry: Button
var row: Button
var here: Node3D # The piano as it stands beside the party.
var saved_visibility: Dictionary = {}
var return_focus: Control
var held: Dictionary = {}
var fingers: Dictionary = {}
var tap_mode := false
var tap_push := false
var parked := true # Nobody has touched it yet, so it waits.
var delivered := false
var told: Dictionary = {}
var line_s := 0.0
var beat := -1
var now_s := 0.0
var knocks := 0
var home_s := -1.0
var home_from := Vector3.ZERO
var stalled_s := 0.0
var eye := 0.0
var eye_side := -1.5
var lean := 0.0
var steps := 0.0
var you_x := 0.0
var you_at := 0.0
var rook_x := 1.75
var rook_at := 10.6
var rattle := 0.0
var snapshot_clock := 0.0

func setup(owner_game: Node) -> void:
	game = owner_game
	name = "PianoHill"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 108
	view = SubViewportContainer.new()
	view.stretch = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(view)
	stage = SubViewport.new()
	stage.own_world_3d = true
	stage.gui_disable_input = true
	stage.handle_input_locally = false
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	view.add_child(stage)
	sound = SOUND.new()
	add_child(sound)
	sound.setup(game)
	words = PanelContainer.new()
	words.add_theme_stylebox_override("panel", game.panel_bg_style)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(words)
	line = Label.new()
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size", 18)
	words.add_child(line)
	for id in PADS:
		var pad := make_button(PADS[id], Callable())
		pad.add_theme_font_size_override("font_size", 20 if id == "push" else 16)
		pad.button_down.connect(func(): press(id, "focus"))
		pad.button_up.connect(func(): release("focus"))
		pads[id] = pad
	breath_bar = ColorRect.new()
	breath_bar.color = Color(0.02, 0.06, 0.09, 0.75)
	breath_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(breath_bar)
	breath_fill = ColorRect.new()
	breath_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	breath_bar.add_child(breath_fill)
	leave = make_button("Leave it here", close_hill)
	taps = make_button("Tap, don't hold: Off", func(): set_tap_mode(not tap_mode))
	taps.tooltip_text = "One tap keeps pushing until you tap Hold."
	down = make_button("Walk back down", close_hill)
	hide()
	resized.connect(func():
		if visible: fit_layout())
	entry = Button.new()
	entry.name = "PianoEntry"
	entry.text = "Take the\npiano home"
	entry.accessibility_name = "Take the piano home, up the hill"
	entry.tooltip_text = entry.accessibility_name
	entry.focus_mode = Control.FOCUS_ALL
	game.style_game_button(entry)
	entry.add_theme_font_size_override("font_size", 14)
	entry.pressed.connect(open_hill)
	entry.hide()
	get_parent().add_child(entry)

## The menu is built after the activities, so its row comes later.
func add_menu_row() -> void:
	row = game.menu_row("Take the piano home", func():
		game.set_menu_open(false)
		open_hill()
	)
	row.name = "MenuPiano"
	row.tooltip_text = "The party's borrowed piano goes back up the hill. Optional, and this visit only."
	row.hide()

func make_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.accessibility_name = text
	b.custom_minimum_size = Vector2(44, 44)
	b.focus_mode = Control.FOCUS_ALL
	game.style_game_button(b)
	b.add_theme_font_size_override("font_size", 14)
	if action.is_valid(): b.pressed.connect(action)
	add_child(b)
	return b

## ---- At the party ----

func available() -> bool:
	return game.block_opened and game.epilogue_packing and game.gathering_layout in game.GATHERING_LAYOUTS and not delivered

func update_world() -> void:
	if game.gathering_layouts_node == null: return
	var stands: bool = game.block_opened and not delivered
	if stands and here == null:
		here = STREET.new(game).piano()
		here.name = "BorrowedPiano"
		here.position = STANDS
		here.rotation.y = PI * 0.5 # Keys to the street.
		here.scale = Vector3.ONE * 1.2
		game.gathering_layouts_node.add_child(here)
	if here != null: here.visible = stands
	if row != null: row.visible = available()

func layout_entry() -> void:
	if not available() or here == null or visible or game.menu_open or game.is_focused_activity_visible() or game.is_story_card_visible() or game.in_overview or game.in_wide_overview or game.active_story_episode() != null:
		entry.hide()
		return
	var at := here.global_position + Vector3.UP * 1.9
	var area: Rect2 = game.play_area_rect()
	if game.camera.is_position_behind(at) or game.player.position.distance_to(here.global_position) > 26.0:
		entry.hide()
		return
	var spot: Vector2 = game.camera.unproject_position(at)
	var box := Vector2(104, 50)
	if not area.grow(20.0).has_point(spot):
		entry.hide()
		return
	var taken: Array[Rect2] = [game.player_overlay_rect().grow(4.0)]
	for other in [game.reward_banner, game.mural_compose_btn]:
		if other != null and other.visible: taken.append(other.get_global_rect())
	for shift in [Vector2(0, -box.y * 0.5), Vector2(box.x * 0.6, 0), Vector2(-box.x * 0.6, 0), Vector2(0, box.y), Vector2(0, -box.y * 1.6)]:
		var rect := Rect2(spot + shift - box * 0.5, box)
		rect.position = rect.position.clamp(area.position, (area.end - box).max(area.position))
		if area.encloses(rect) and not taken.any(func(r): return rect.intersects(r)):
			entry.position = rect.position
			entry.size = box
			entry.show()
			return
	entry.hide()

## ---- Opening and closing ----

func open_hill() -> bool:
	if visible: return true
	if not available(): return refuse("The piano goes home after the party, once packing up has started.")
	if game.active_story_episode() != null: return refuse("Pause your story visit first: Other stories, then Keep exploring.")
	if game.startup_story_pending or game.is_story_card_visible() or game.is_focused_activity_visible(): return refuse("Close the current card or activity first, then take the piano.")
	game.stop_walking()
	return_focus = get_viewport().gui_get_focus_owner()
	saved_visibility.clear()
	for c in get_parent().get_children():
		if c is Control and c != self: saved_visibility[c] = c.visible
	game.cancel_map_pinch()
	game.close_phone_disclosure()
	game.pointer_active = false
	game.orbit_dragging = false
	show()
	for c in saved_visibility: c.visible = false
	get_viewport().gui_release_focus()
	get_viewport().disable_3d = true # The map waits; only the hill is drawn.
	if push == null: start()
	let_everything_go()
	sound.prepare()
	fit_layout()
	draw_all(0.0)
	if told.is_empty(): tell("start", "The piano was only borrowed. Hold Push to move it. Steer with Left and Right." if game.touch_ui() else "The piano was only borrowed. Hold W to push it home. Steer with A and D.", 9.0)
	else: say("Still where you left it.", 3.0)
	return true

func refuse(text: String) -> bool:
	game.announce_a11y_status(text)
	return false

func start() -> void:
	push = PUSH.new()
	told.clear()
	knocks = 0
	home_s = -1.0
	beat = -1
	eye = push.at
	eye_side = -1.5
	rook_at = PUSH.ROOK_JOINS + 1.6
	rook_x = 1.75
	you_at = push.at - 1.3
	you_x = 0.0
	if stage.get_child_count() > 0: return
	street = STREET.new(game)
	street.build(stage)
	piano = street.piano()
	stage.add_child(piano)
	you = figure(game.player_visual)
	rook = figure(game.neighbor_nodes[game.neighbor_index_for_id(game.ROOK_ID)])
	lens = Camera3D.new()
	lens.far = 400.0
	stage.add_child(lens)

func figure(from: Node3D) -> Node3D:
	var person: Node3D = from.duplicate()
	for mark in person.find_children("*", "", true, false):
		if is_instance_valid(mark) and (mark is Label3D or mark is CollisionObject3D or mark.name in ["GroundRing", "ContactShadow", "NeighborProp"]): mark.free()
	person.visible = true
	person.scale = Vector3.ONE
	person.position = Vector3.ZERO
	person.rotation = Vector3.ZERO
	stage.add_child(person)
	return person

func close_hill() -> void:
	if not visible: return
	hide()
	sound.hush()
	let_everything_go()
	get_viewport().disable_3d = false
	for c in saved_visibility:
		if is_instance_valid(c): c.visible = saved_visibility[c]
	saved_visibility.clear()
	if push != null and push.home:
		delivered = true
		drop_stage()
	update_world()
	game.update_block_ui()
	game.layout_walking_controls_and_hub()
	if is_instance_valid(return_focus) and return_focus.is_visible_in_tree(): return_focus.grab_focus()
	if game.camera != null: game.update_occlusion(true)
	game.announce_a11y_status("The piano is home. Back at the party." if delivered else "The piano waits on the hill, held. Take the piano home continues from there this visit.")

func drop_stage() -> void:
	push = null
	street = null
	for c in stage.get_children(): c.queue_free()
	piano = null
	you = null
	rook = null
	lens = null

func reset_visit() -> void:
	close_hill()
	if push != null: drop_stage()
	delivered = false
	told.clear()
	update_world()

## ---- Hands ----

func let_everything_go() -> void:
	held.clear()
	fingers.clear()
	tap_push = false
	parked = true

func press(id: String, by: Variant) -> void:
	if not visible or push == null or push.home: return
	parked = false
	fingers[by] = id
	if tap_mode and id in ["push", "hold"]:
		if id == "push" and tap_push: push.was_push = false # Tapping again on the count is a fresh push.
		tap_push = id == "push"

func release(by: Variant) -> void:
	fingers.erase(by)

func doing(id: String) -> bool:
	if tap_mode and id == "push": return tap_push
	if tap_mode and id == "hold": return not tap_push
	return fingers.values().has(id)

func set_tap_mode(on: bool) -> void:
	tap_mode = on
	tap_push = false
	fingers.clear()
	parked = true
	taps.text = "Tap, don't hold: %s" % ("On" if on else "Off")
	taps.accessibility_name = taps.text
	say("One tap keeps pushing. Tap Hold to stop." if on else "Hold Push down to push.", 4.0)

func pad_at(point: Vector2) -> String:
	for id in pads:
		if pads[id].visible and pads[id].get_global_rect().grow(6.0).has_point(point): return id
	return ""

## Pads take two thumbs at once, which ordinary buttons do not.
func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventKey:
		if event.keycode == KEY_ESCAPE:
			if event.pressed and not event.echo: close_hill()
			get_viewport().set_input_as_handled()
			return
		if not event.keycode in KEYS: return
		if event.keycode == KEY_SPACE and get_viewport().gui_get_focus_owner() != null: return # Space works the focused button.
		if event.pressed and not event.echo: press(KEYS[event.keycode], "key%d" % event.keycode)
		elif not event.pressed: release("key%d" % event.keycode)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		touch("finger%d" % event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		slide("finger%d" % event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		touch("mouse", event.position, event.pressed)
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and not pad_at(event.position).is_empty():
		get_viewport().set_input_as_handled() # The finger itself has already been counted.

func touch(by: String, point: Vector2, pressed: bool) -> void:
	if not pressed:
		if fingers.has(by): get_viewport().set_input_as_handled()
		release(by)
		return
	var id := pad_at(point)
	if id.is_empty(): return
	press(id, by)
	get_viewport().set_input_as_handled()

func slide(by: String, point: Vector2) -> void:
	if not fingers.has(by): return
	var id := pad_at(point)
	if not id.is_empty() and id != fingers[by]: press(id, by)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if visible: let_everything_go() # Looking away is not letting go.

## ---- Every frame ----

func tick(delta: float) -> void:
	if not visible:
		layout_entry()
		return
	for c in saved_visibility:
		if is_instance_valid(c): c.visible = false
	if push == null: return
	delta = minf(delta, 0.1)
	var steer := (1.0 if doing("right") else 0.0) - (1.0 if doing("left") else 0.0)
	push.advance(delta, not parked and doing("push"), parked or doing("hold"), steer)
	for event in push.take_events(): heard(event)
	count_out()
	coach(delta)
	sound.roll_at(push.speed)
	if push.home: go_in(delta)
	draw_all(delta)
	line_s -= delta
	if line_s <= 0.0: words.hide()
	else: fit_words()
	snapshot_clock += delta
	if snapshot_clock >= 0.2:
		snapshot_clock = 0.0
		game.sync_web_a11y_status()

func heard(event: String) -> void:
	match event:
		"slab":
			sound.slab(push.speed)
			rattle = 1.0
		"bump":
			knocks += 1
			sound.bump(true)
			rattle = 2.4
		"nudge", "scrape":
			sound.bump(false)
			rattle = 1.4
		"rook_joins": say("Rook: \"You started without me? Move over.\"", 4.5)
		"rook_alone": say("Rook: \"I can't hold this on my own!\"", 2.4)
		"rook_rests": say("Rook: \"Keep going. I need a minute.\"", 3.5)
		"rook_back": say("Rook: \"Okay. I'm back.\"", 2.5)
		"heave":
			now_s = 0.0
			rattle = 1.2
			if push.heaves == 1: say("Rook: \"That's it. Together.\"", 2.5)
			elif push.heaves == 9: say("Rook: \"You've got the beat.\"", 2.5)
		"loose": say("It's going! Get below it." if push.rook == "away" else "Rook: \"It's going! Get below it!\"", 3.0)
		"caught":
			if push.rook != "away": say("Rook: \"Nobody saw that.\"", 3.0)
			elif game.touch_ui(): say("Got it. Hold keeps it still while you rest.", 4.0)
			else: say("Got it. Space or S keeps it still while you rest.", 4.0)
		"home":
			home_s = 0.0
			home_from = Vector3(push.at, push.across, push.turn)
			tap_push = false
			fingers.clear()
			sound.write_chord(knocks)
			words.hide()

## Two soft knocks and a clear one: ease off, then push on the clear one.
func count_out() -> void:
	if push.rook != "pushing" or not push.hands_on or push.home or parked: return
	var at := 0 if push.count < 0.5 else (1 if push.count < PUSH.COUNT_NOW else 2)
	if at == beat: return
	beat = at
	if not told.has("count") and at == 0 and push.at > PUSH.ROOK_JOINS + 3.0: tell("count", "Rook: \"On my count. Ease off, then push when I knock.\"", 5.0)
	if not told.has("count"): return
	sound.beat(at == 2)
	if at == 2: now_s = 0.34

func coach(delta: float) -> void:
	now_s = maxf(0.0, now_s - delta)
	if push.home: return
	var pushing: bool = not parked and doing("push")
	stalled_s = stalled_s + delta if pushing and absf(push.speed) < 0.03 else 0.0
	if push.breath < 0.34 and push.hands_on: tell("rest", "You're out of breath. Hold it still a moment." if game.touch_ui() else "You're out of breath. Hold S or Space to keep it still a moment.", 5.0)
	if push.at > 13.2: tell("van", "The van has the left side. Steer right.", 4.0)
	if push.at > 28.6: tell("flat", "Rook: \"Flat. Somebody was kind once.\"", 4.0)
	if push.at > 33.4: tell("ramp", "Rook: \"There's a curb ahead. Yellow ramp, on the right.\"", 5.0)
	if push.at > 42.2: tell("bins", "Rook: \"Bins on the right. Go left.\"", 4.0)
	if push.at > 51.0: tell("door", "Rook: \"That's the door. Nobody's waiting up.\"", 4.5)
	if stalled_s > 1.4:
		stalled_s = -6.0
		if push.against: say("It's up against something. Keep pushing and steer round it.", 4.0)
		elif push.breath < 0.2: say("You've nothing left. Hold it still and breathe.", 4.0)

func tell(id: String, text: String, seconds: float) -> void:
	if told.has(id): return
	told[id] = true
	say(text, seconds)

func say(text: String, seconds: float) -> void:
	line.text = text
	line_s = seconds
	words.show()
	game.announce_a11y_status(text)

## In at the door, and then somebody upstairs.
func go_in(delta: float) -> void:
	var before := home_s
	home_s += delta
	if before < WINDOW_S and home_s >= WINDOW_S: game.announce_a11y_status("A light goes on upstairs.")
	if before < CHORD_AT and home_s >= CHORD_AT and not sound.chord_ready(): home_s = before # A slow phone finishes tuning first.
	elif before < CHORD_AT and home_s >= CHORD_AT:
		sound.chord()
		say("(Upstairs, one chord.)", 3.0)
	if before < WALK_S and home_s >= WALK_S:
		say("Rook: \"%s\"" % ("Still in tune." if knocks < 3 else ("Nearly in tune." if knocks < 8 else "They'll want a tuner.")), 6.0)
		down.grab_focus()

## ---- Drawing ----

func draw_all(delta: float) -> void:
	var still: bool = game.reduced_motion_on()
	place_piano(delta, still)
	place_people(delta, still)
	place_camera(delta)
	street.set_hour(push.at / PUSH.TOP)
	street.set_home_light(0.0 if home_s < WINDOW_S else clampf((home_s - WINDOW_S) / 0.5, 0.0, 1.0))
	var over: bool = push.home
	for id in pads:
		pads[id].visible = not over
		pads[id].modulate = Color("ffe898") if doing(id) and not (parked and id == "hold") else Color.WHITE
	pads.push.text = "Now!" if now_s > 0.0 else "Push"
	if now_s > 0.0: pads.push.modulate = Color("ffd34d")
	breath_bar.visible = not over
	breath_fill.size = Vector2(breath_bar.size.x * push.breath, breath_bar.size.y)
	breath_fill.color = Color("e2725b").lerp(Color("8ccfa0"), clampf(push.breath * 1.6 - 0.2, 0.0, 1.0))
	taps.visible = not over
	leave.visible = not over
	down.visible = over and home_s >= WALK_S

func place_piano(delta: float, still: bool) -> void:
	var at: float = push.at
	var across: float = push.across
	var turn: float = push.turn
	if push.home:
		var t := 1.0 if still else clampf(home_s / 1.5, 0.0, 1.0)
		var u := 1.0 if still else clampf((home_s - 1.5) / 2.0, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		at = lerpf(home_from.x, 58.0, t)
		across = lerpf(lerpf(home_from.y, 0.9, t), 4.4, u * u * (3.0 - 2.0 * u))
		turn = lerpf(home_from.z, PI * 0.5, t)
	var nose: float = street.ground(at + PUSH.HALF_LENGTH * cos(turn), across)
	var tail: float = street.ground(at - PUSH.HALF_LENGTH * cos(turn), across)
	rattle = move_toward(rattle, 0.0, delta * 9.0)
	var shake := 0.0 if still else sin(push.time_s * 95.0) * 0.006 * rattle
	piano.position = Vector3(across, (nose + tail) * 0.5 + absf(shake), -at)
	piano.basis = Basis(Vector3.UP, -turn) * Basis(Vector3.RIGHT, atan2(nose - tail, PUSH.HALF_LENGTH * 2.0) + shake) * Basis(Vector3.BACK, shake)

func place_people(delta: float, still: bool) -> void:
	var helping: bool = push.rook == "pushing"
	var working: float = push.effort if push.hands_on else 0.0
	lean = move_toward(lean, 0.10 + 0.34 * working, delta * 1.6)
	var reach_back: float = 1.28 * sin(lean) + 0.36
	var tail: float = push.at - PUSH.HALF_LENGTH * cos(push.turn)
	var tail_x: float = push.across - PUSH.HALF_LENGTH * sin(push.turn)
	# You.
	var goal := Vector2(tail_x - (SHOULDER if helping else 0.0), tail - reach_back)
	var pace := 3.0
	if push.home: goal = Vector2(-0.5, 56.2)
	elif not push.hands_on:
		pace = 5.0
		var side := -1.05 if push.across > -0.3 else 1.05
		var below: bool = push.runner < push.at - PUSH.HALF_LENGTH + 0.05
		goal = Vector2(tail_x if below and push.loose_s > 0.6 else push.across + side, push.runner - 0.3)
	var was := Vector2(you_x, you_at)
	you_x = move_toward(you_x, goal.x, delta * pace)
	you_at = goal.y if push.hands_on and not push.home and absf(goal.y - you_at) < 0.4 else move_toward(you_at, goal.y, delta * (PUSH.RUN + 1.0 if not push.hands_on else 2.2))
	pose(you, Vector2(you_x, you_at), Vector2(you_x, you_at) - was, delta, not push.hands_on or push.home, lean, working, 0.0)
	# Rook.
	var rook_goal := Vector2(1.75, PUSH.ROOK_JOINS + 1.6)
	var rook_pace := 2.6
	if push.home: rook_goal = Vector2(-1.4, 56.6)
	elif push.rook == "resting": rook_goal = Vector2(clampf(rook_x, 0.9, 1.7), rook_at)
	elif helping and not push.hands_on:
		rook_goal = Vector2(1.6, push.runner + 0.9)
		rook_pace = 3.4
	elif helping: rook_goal = Vector2(tail_x + SHOULDER, tail - reach_back - 0.02)
	was = Vector2(rook_x, rook_at)
	var next := was.move_toward(rook_goal, delta * rook_pace)
	rook_x = next.x
	rook_at = next.y
	var close: bool = helping and push.hands_on and was.distance_to(rook_goal) < 0.35
	var nod := 0.0 if still or not close or beat < 0 else 0.07 * maxf(0.0, 1.0 - absf(push.count - PUSH.COUNT_NOW) * 5.0)
	pose(rook, next, next - was, delta, not close, lean if close else 0.0, 0.8 if close else 0.0, nod)
	if push.rook == "resting" and not still: rook.rotation.x = 0.22 + 0.05 * sin(push.time_s * 5.0) # Hands on knees.

## Someone on foot, or someone with both hands on a piano.
func pose(person: Node3D, at: Vector2, moved: Vector2, delta: float, free: bool, tilt: float, work: float, dip: float) -> void:
	var speed := moved.length() / delta if delta > 0.0 else 0.0
	person.position = Vector3(at.x, street.ground(at.y, at.x) - dip, -at.y)
	steps = wrapf(steps + minf(speed, 4.0) * delta * 2.6, 0.0, TAU * 50.0)
	var stride := clampf(speed / 1.1, 0.0, 1.3)
	if work > 0.3: stride = maxf(stride, 0.55) # Feet set wide against the hill.
	var beat_of := steps + (0.7 if person == rook else 0.0)
	game.animate_person_node(person, beat_of if speed > 0.02 else (PI * 0.5 if work > 0.3 else push.time_s * 2.0), stride if speed > 0.02 or work > 0.3 else 0.0, 0.0)
	var facing: float = PI - push.turn
	if free:
		tilt = 0.12 * clampf(speed / 3.0, 0.0, 1.0)
		if speed > 0.15: facing = atan2(moved.x, -moved.y)
		elif push.home: facing = PI * 0.75
		else: facing = PI * 1.25 if person == rook else person.rotation.y
	person.rotation = Vector3(tilt, lerp_angle(person.rotation.y, facing, clampf(delta * 9.0, 0.0, 1.0) if delta > 0.0 else 1.0), 0.0)
	if not free: hands_out(person, -1.32 + tilt * 0.5)

func hands_out(person: Node3D, angle: float) -> void:
	var tall := float(person.get_meta("total_height", 1.70))
	var reach := tall * 0.36 * 0.80
	var shoulder := tall * 0.78 - 0.03
	for side in ["Left", "Right"]:
		var x := -0.19 if side == "Left" else 0.19
		var arm := person.get_node_or_null(side + "Arm") as Node3D
		var hand := person.get_node_or_null(side + "Hand") as Node3D
		if arm == null or hand == null: continue
		arm.rotation = Vector3(angle, 0.0, 0.0)
		arm.position = Vector3(x, shoulder - cos(angle) * reach * 0.5, -sin(angle) * reach * 0.5)
		hand.position = Vector3(x, shoulder - cos(angle) * (reach + 0.02), -sin(angle) * (reach + 0.02))

func place_camera(delta: float) -> void:
	var screen: Vector2 = game.bubble_viewport_size()
	var tall := clampf(1.25 - screen.x / maxf(screen.y, 1.0), 0.0, 0.75) / 0.75 # 0 on a desk, 1 on a phone held upright.
	var ease_in := 1.0 if delta <= 0.0 else 1.0 - exp(-delta * 5.0)
	eye = lerpf(eye, push.at, ease_in)
	var back := lerpf(4.8, 6.6, tall)
	# Over the street side, except where the van would be in the way.
	var side := lerpf(-1.75, -0.95, tall)
	if eye - back > 13.0 and eye - back < 22.5: side = 1.15
	eye_side = lerpf(eye_side, side, 1.0 if delta <= 0.0 else 1.0 - exp(-delta * 1.6))
	var from := Vector3(push.across * 0.35 + eye_side, street.base(eye) + lerpf(2.35, 3.3, tall), -(eye - back))
	from.y = maxf(from.y, street.ground(eye - back) + 1.9)
	var to := Vector3(push.across * 0.6 + 0.15, street.base(eye + 2.0) + lerpf(0.95, 0.7, tall), -(eye + 2.0))
	if push.home:
		var t := clampf(home_s / 2.6, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		var up := clampf((home_s - 3.4) / 1.6, 0.0, 1.0)
		up = up * up * (3.0 - 2.0 * up)
		from = from.lerp(Vector3(lerpf(-5.2, -7.6, tall), street.base(58.0) + 2.1, -53.4 + tall), t)
		to = to.lerp(Vector3(2.45, street.base(58.0) + lerpf(1.7, 3.5, up), -58.0), t)
	lens.position = from
	lens.look_at(to)
	lens.fov = lerpf(50.0, 60.0, tall)

func fit_layout() -> void:
	var screen: Vector2 = game.bubble_viewport_size()
	var gap := 12.0
	var wide := screen.x >= 560.0
	var small := Vector2(76, 76) if wide else Vector2(68, 72)
	var big := Vector2(112, 88) if wide else Vector2(92, 84)
	if screen.x < 360.0:
		small.x = 56.0
		big.x = 84.0
	if screen.y < 420.0:
		small.y = 60.0
		big.y = 68.0
	set_box(pads.left, Vector2(gap, screen.y - gap - small.y), small)
	set_box(pads.right, Vector2(gap + small.x + 8.0, screen.y - gap - small.y), small)
	set_box(pads.push, screen - big - Vector2(gap, gap), big)
	set_box(pads.hold, Vector2(screen.x - gap - big.x - 8.0 - small.x, screen.y - gap - small.y), small)
	breath_bar.size = Vector2(big.x, 8)
	breath_bar.position = pads.push.position - Vector2(0, 14)
	var out := 108.0 if screen.x < 360.0 else 128.0
	set_box(leave, Vector2(screen.x - gap - out, gap), Vector2(out, 44))
	set_box(taps, Vector2(gap, gap), Vector2(172, 44))
	set_box(down, Vector2(screen.x * 0.5 - 100.0, screen.y - gap - 56.0), Vector2(200, 56))
	fit_words()

func set_box(b: Control, at: Vector2, box: Vector2) -> void:
	b.position = at
	b.size = box

func fit_words() -> void:
	var screen: Vector2 = game.bubble_viewport_size()
	var width := minf(520.0, screen.x - 24.0)
	line.add_theme_font_size_override("font_size", 18 if screen.x >= 480.0 else 16)
	line.custom_minimum_size.x = width - words.get_theme_stylebox("panel").get_minimum_size().x # Wrap to the real width, not to nothing.
	words.size = Vector2(width, 0)
	words.size = Vector2(width, words.get_combined_minimum_size().y)
	words.position = Vector2((screen.x - width) * 0.5, 66.0)

func snapshot() -> Dictionary:
	var out := {"visible": visible, "available": available(), "delivered": delivered, "entry": game.control_snapshot(entry), "row": game.control_snapshot(row), "stands": here != null and here.is_visible_in_tree()}
	if not visible or push == null: return out
	var controls := {}
	for id in pads: controls[id] = game.control_snapshot(pads[id])
	return out.merged({"at": push.at, "speed": push.speed, "across": push.across, "turn": push.turn, "breath": push.breath, "hands_on": push.hands_on, "rook": push.rook, "heaves": push.heaves, "home": push.home, "home_s": home_s,
		"line": line.text if words.visible else "", "pads": controls, "tap_mode": tap_mode, "doing": KEYS.values().filter(func(id: String) -> bool: return doing(id)), "leave": game.control_snapshot(leave), "taps": game.control_snapshot(taps), "down": game.control_snapshot(down)})
