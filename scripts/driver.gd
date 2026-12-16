class_name Driver extends Node
## Drives a car round the trail: follows the racing line, brakes for bends and goes round whoever is in the way.

var race: Race
var me: Race.Racer
var car: Jimny
var pace := 1.0                       # share of the speed the trail allows
var waits := 0.0                      # how much it slows down, at most, when far ahead of you
var active := false
var voice: AudioStreamPlayer3D
var resets := 0
var _side := 0.0                      # where across the trail it is heading, metres right of the middle
var _stuck := 0.0
var _rolled := 0.0

func restart() -> void: _side = me.side; _stuck = 0.0; _rolled = 0.0

func _physics_process(dt: float) -> void:
	if not active or not race.on() or car.hold: return
	var sp := car.speed; var ahead := clampf(4.5 + sp * 0.42, 5.0, 15.0) / 2.0; var want := race.limit(me.p + sp * 0.06) * pace * _mood(); var goal := race.line(me.p + ahead)
	# ---- the other cars
	for o in race.racers:
		if o == me: continue
		var gap := (o.p - me.p) * 2.0; var closing := sp - o.car.speed
		if gap < -4.6 or gap > 9.0 + maxf(0.0, closing) * 2.2: continue
		var s := signf(me.side - o.side) if absf(me.side - o.side) > 0.5 else (-1.0 if o.side > 0.0 else 1.0)        # stay on my side of them, or take the wider one
		if absf(o.side + s * 2.15) > Race.EDGE: s = -s
		if gap > 4.6:
			if absf(goal - o.side) < 2.1: goal = o.side + s * 2.15
			if absf(me.side - o.side) < 1.75 and gap < 5.6 + maxf(0.0, closing) * 0.9: want = minf(want, o.car.speed - 0.4 + (gap - 5.2) * 0.5)      # no room yet: do not push
		elif absf(goal - o.side) < 2.1: goal = o.side + signf(me.side - o.side) * 2.15                             # side by side: leave room
	if me.time >= 0.0:                                        # finished: roll on and park at the side, the winner furthest along
		var left := (race.n + 55 - 7 * race.standings().find(me) - me.p) * 2.0; want = minf(want * 0.8, sqrt(2.0 * 2.2 * maxf(0.0, left))); goal = 2.2
		if left < 0.6: want = 0.0
	_side = move_toward(_side, clampf(goal, -Race.EDGE, Race.EDGE), dt * (1.2 + sp * 0.16))
	if absf(me.side - _side) > 3.0: want = minf(want, 8.0)
	# ---- steering wheel and pedals
	var l := car.to_local(race.spot(me.p + ahead, _side)); var turn := atan(2.0 * 2.59 * -l.x / maxf(l.x * l.x + l.z * l.z, 4.0)) if l.z < 0.0 else (1.0 if l.x < 0.0 else -1.0)
	var swing := clampf(sp * tan(clampf(turn, -0.6, 0.6)) / 2.59, -5.5 / maxf(sp, 1.0), 5.5 / maxf(sp, 1.0)) - car.angular_velocity.y      # catch the tail before it slides out
	car.steer = move_toward(car.steer, clampf((turn * 1.1 + swing * 0.16 * clampf(sp / 8.0, 0.0, 1.0)) / car.lock(), -1.0, 1.0), dt * 6.0)
	car.throttle = move_toward(car.throttle, clampf((want - sp) * 0.6, 0.0, 1.0), dt * 5.0); car.brake = move_toward(car.brake, clampf((sp - want - 0.6) * 0.30, 0.0, 0.9) if want > 0.1 else 1.0, dt * 6.0); car.handbrake = want <= 0.1 and sp < 1.0
	# ---- help when things go wrong
	_stuck = _stuck + dt if absf(sp) < 0.7 and want > 2.0 else 0.0; _rolled = _rolled + dt if car.global_transform.basis.y.y < 0.35 or me.off or absf(me.side) > 5.5 else 0.0
	if _stuck > 2.5 or _rolled > 1.5: _stuck = 0.0; _rolled = 0.0; resets += 1; race.put_back(me); restart()

func _mood() -> float:                                        # keeps the race close: eases off when far ahead of you, pushes a little when behind
	if me == race.you or race.you == null or race.state != Race.RUN: return 1.0
	var lead := (me.p - race.you.p) * 2.0
	return 1.0 - clampf((lead - 25.0) / 160.0, 0.0, 1.0) * waits if lead > 0.0 else 1.0 + clampf((-lead - 25.0) / 1000.0, 0.0, 0.04)

func _process(_dt: float) -> void:
	if voice: voice.pitch_scale = clampf(car.rpm / 1500.0, 0.4, 3.0); voice.volume_db = linear_to_db(0.25 + 0.45 * car.throttle)
