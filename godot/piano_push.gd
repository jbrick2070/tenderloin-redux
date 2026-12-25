extends RefCounted
## The push: one short rule per tick, and nothing drawn. Your force, minus the hill's pull, minus drag, over the
## piano's weight. The wheels are not simulated. Distances are metres up the street, forces are newtons.
const MASS := 227.0
const PULL_G := 9.81
const DRAG := 67.0
const FRESH := 460.0
const TIRED := 200.0
const ROOK := 160.0
const BRACE := 420.0
const WALK_MAX := 1.3
const STEEP := 0.086 # 9 m of climb in 105 m.
const HALF_LENGTH := 0.78
const HALF_WIDTH := 0.42
const TOP := 58.0
const CROSSING := [30.0, 38.0]
const CURB := 38.0
const RAMP := [0.35, 1.75] # The curb cut, across the street from left to right.
const ROOK_JOINS := 9.0
const LETS_GO := -0.55 # Rolling back faster than this with no hands on it, it is gone.
const RUN := 3.6
const COUNT_S := 2.8
const COUNT_NOW := 1.0
const ON_TIME := 0.3
const SLAB_M := 1.5
const TICK := 1.0 / 120.0

var at := 1.2
var speed := 0.0
var across := 0.0
var turn := 0.0
var breath := 1.0
var hands_on := true
var runner := 0.0 # Where the player's feet are while the piano is loose.
var loose_s := 0.0
var rook := "away" # away, pushing, resting
var rook_breath := 1.0
var rook_rest := 0.0
var rook_alone := false
var count := 0.0
var heaves := 0
var home := false
var against := false # Nose on a curb or a bumper.
var effort := 0.0 # 0 to 1, for the pose and the breath sound.
var events: Array[String] = []
var time_s := 0.0
var spare := 0.0
var was_push := false
var slab := 0

func grade(where: float) -> float:
	var up := smoothstep(2.0, 5.0, where) * (1.0 - smoothstep(TOP - 4.0, TOP - 1.0, where))
	var flat := smoothstep(CROSSING[0] - 1.5, CROSSING[0] + 0.5, where) * (1.0 - smoothstep(CROSSING[1] - 0.5, CROSSING[1] + 1.5, where))
	return STEEP * up * (1.0 - flat)

## The room between what stands on the left and on the right, for the middle of the piano.
func lane(where: float) -> Vector2:
	var left := -1.9
	var right := 1.9
	if where > 16.0 and where < 22.5: left = 0.15 # A van, double parked.
	if where > 45.5 and where < 48.5: right = -0.1 # Bins, out for collection.
	return Vector2(left, right)

func advance(delta: float, push: bool, hold: bool, steer: float) -> void:
	spare += minf(delta, 0.1)
	while spare >= TICK:
		spare -= TICK
		tick(TICK, push, hold, clampf(steer, -1.0, 1.0))

func tick(dt: float, push: bool, hold: bool, steer: float) -> void:
	if home: return
	time_s += dt
	var pull := MASS * PULL_G * sin(atan(grade(at)))
	var force := 0.0
	effort = 0.0
	tick_rook(dt, push, hold, pull)
	if hands_on:
		if hold:
			breath = minf(1.0, breath + dt / 5.0)
			effort = 0.35
			speed = move_toward(speed, 0.0, maxf(0.2, (BRACE + DRAG + rook_force() - pull) / MASS) * dt)
		elif push:
			force = lerpf(TIRED, FRESH, breath) * clampf(1.0 - speed / WALK_MAX, 0.0, 1.15)
			breath = maxf(0.0, breath - dt / 15.0 * (1.0 if pull > 60.0 else 0.3))
			effort = 1.0 if pull > 60.0 else 0.5
		else: breath = minf(1.0, breath + dt / 7.0)
	else:
		breath = minf(1.0, breath + dt / 9.0)
	if not (hands_on and hold):
		force += rook_force() * clampf(1.0 - speed / WALK_MAX, 0.0, 1.0)
		roll(dt, force - pull)
	count_in(push)
	was_push = push
	steer_it(dt, push and hands_on, steer)
	move(dt, push and hands_on, steer)
	if hands_on:
		runner = at - HALF_LENGTH
		if speed < LETS_GO and not hold and not push: let_go()
	else: chase(dt, push or hold)
	if int(floor(at / SLAB_M)) != slab:
		slab = int(floor(at / SLAB_M))
		events.append("slab")
	if hands_on and at >= TOP:
		home = true
		speed = 0.0
		events.append("home")

## Still until something beats the drag; then the drag works against whichever way it rolls.
func roll(dt: float, net: float) -> void:
	if absf(speed) < 0.012 and absf(net) <= DRAG:
		speed = 0.0
		return
	var way := signf(speed) if absf(speed) >= 0.012 else signf(net)
	var next := speed + (net - DRAG * way) / MASS * dt
	if speed != 0.0 and signf(next) != signf(speed) and absf(net) <= DRAG: next = 0.0
	speed = clampf(next, -4.2, WALK_MAX)

func rook_force() -> float:
	return ROOK if rook == "pushing" and hands_near() else 0.0

func hands_near() -> bool:
	return hands_on

func tick_rook(dt: float, push: bool, hold: bool, pull: float) -> void:
	match rook:
		"away":
			if at >= ROOK_JOINS and hands_on:
				rook = "pushing"
				count = 0.0
				events.append("rook_joins")
		"pushing":
			if not hands_on: return
			# Rook can keep it from rolling alone, but not for long.
			var alone := not push and not hold and pull > 60.0
			if alone and not rook_alone: events.append("rook_alone")
			rook_alone = alone
			rook_breath -= dt / (3.0 if alone else 26.0) * (1.0 if pull > 60.0 else 0.0) * (0.35 if hold else 1.0)
			if pull <= 60.0: rook_breath = minf(1.0, rook_breath + dt / 8.0)
			if rook_breath <= 0.0:
				rook = "resting"
				rook_rest = 7.0
				events.append("rook_rests")
		"resting":
			rook_rest -= dt
			if rook_rest <= 0.0:
				rook = "pushing"
				rook_breath = 1.0
				count = 0.0
				events.append("rook_back")

## Rook counts. A fresh push on the count moves it more and costs less.
func count_in(push: bool) -> void:
	if rook != "pushing" or not hands_on: return
	var before := count
	count = fposmod(count + TICK, COUNT_S)
	if before < COUNT_NOW and count >= COUNT_NOW: events.append("count")
	if push and not was_push and absf(count - COUNT_NOW) <= ON_TIME and speed > -0.3:
		speed = minf(WALK_MAX, speed + 0.4)
		breath = minf(1.0, breath + 0.09)
		heaves += 1
		events.append("heave")

func steer_it(dt: float, pushing: bool, steer: float) -> void:
	if pushing:
		var lean := steer * 0.6 + (0.09 if rook == "pushing" else 0.0) # Rook pushes a little to one side.
		turn += lean * dt * (0.45 + minf(absf(speed), 1.0))
		if absf(steer) < 0.1: turn -= turn * 0.5 * dt
	turn = clampf(turn, -0.45, 0.45)

func move(dt: float, pushing: bool, steer: float) -> void:
	var nose := HALF_LENGTH * (1.0 if speed >= 0.0 else -1.0)
	var next_at := at + speed * cos(turn) * dt
	var next_across := across + speed * sin(turn) * dt
	var room := lane(next_at + nose)
	var here := lane(at + nose)
	against = false
	# Something square ahead: it stops, and leaning on it slides it along.
	var curb := speed > 0.0 and at + nose < CURB and next_at + nose >= CURB and not (across >= RAMP[0] and across <= RAMP[1])
	var bumper := (across < room.x and here.x < room.x) or (across > room.y and here.y > room.y)
	if curb or bumper:
		against = true
		if absf(speed) > 0.12: events.append("bump" if absf(speed) > 0.25 else "nudge")
		speed = 0.0
		if pushing and absf(steer) > 0.1:
			across += steer * 0.45 * dt
			turn = move_toward(turn, 0.0, dt * 0.5)
		return
	if next_across < room.x or next_across > room.y:
		if absf(turn) > 0.03 and absf(speed) > 0.1: events.append("scrape")
		next_across = clampf(next_across, room.x, room.y)
		turn = move_toward(turn, 0.0, 0.06)
		speed *= 0.96
	at = next_at
	across = next_across
	if at <= 0.6 and speed < 0.0:
		if speed < -0.4: events.append("bump")
		at = 0.6
		speed = 0.0

func let_go() -> void:
	hands_on = false
	loose_s = 0.0
	runner = at - HALF_LENGTH
	events.append("loose")

## It has passed you. Run down past it, get below it, and hold.
func chase(dt: float, reaching: bool) -> void:
	loose_s += dt
	var below := at - HALF_LENGTH - 0.1
	if loose_s > 0.45: runner = move_toward(runner, below, RUN * dt)
	if absf(runner - below) < 0.25 and loose_s > 0.6 and (reaching or absf(speed) < 0.05):
		hands_on = true
		was_push = true
		events.append("caught")

func take_events() -> Array[String]:
	var out := events.duplicate()
	events.clear()
	return out
