extends Node2D

const W := 540.0
const H := 960.0
const FLOOR_Y := 790.0
const HEIGHT_SCALE := 0.22
const LEVELS := [
	{"name": "First Ascent", "height": 3200.0},
	{"name": "Glacier", "height": 4000.0},
	{"name": "Highland Birds", "height": 4800.0},
	{"name": "Strong Winds", "height": 5600.0},
	{"name": "Cracking Rock", "height": 6400.0},
	{"name": "Wild Summit", "height": 8000.0}
]
const GRAVITY := 720.0 / HEIGHT_SCALE
const RISE_GAIN := 3.6 / HEIGHT_SCALE
const SIDE_GAIN := 2.5
const MAX_PULL := 210.0
const INK := Color("#192b3c")
const CREAM := Color("#fff0d2")
const MINT := Color("#78ebbc")
const ORANGE := Color("#fa8051")
const SKY := Color("#91cbd1")

const ROW_STEP := 400.0
const ICE_ACCEL := 1600.0
const ICE_MAX_SPEED := 900.0
const ICE := Color("#76cce8")
const STUN_DURATION := 1.5
const BIRD_HIT_RADIUS := 27.0
const BIRD_DETECT := 165.0
const BIRD_WINDUP := 0.65
const BIRD_DASH_TIME := 0.65
const BIRD_DASH_SPEED := 470.0
const STAMINA_MAX := 3
const STAMINA_REGEN_SECONDS := 1.2
const STAMINA_DELAY := 0.35
const CHARGE_SECONDS := 0.85
const PERFECT_START := 0.68
const PERFECT_END := 0.86
const PERFECT_BOOST := 1.20
const PARRY_WINDOW := 0.30
const PARRY_TRIGGER_RADIUS := 95.0
const PARRY_BLOCK_RADIUS := 43.0
const FLAG_HEIGHT := 62.0
const FLAG_TOUCH_RADIUS := 17.0
const WIND_COLOR := Color("#d3f3ee")
const WIND_MAX_SPEED := 1050.0
const WIND_STRENGTH_MIN := 420.0
const WIND_STRENGTH_MAX := 580.0
const PICKUP_RADIUS := 25.0
const PICKUP_COLOR := Color("#ffd166")
const BRITTLE_HOLD := 1.5
const BRITTLE_COLOR := Color("#b59a83")
const SNOW_BRITTLE := Color("#e7f2fa")
const BEST_TIME_PATH := "user://best_time.cfg"
const ROCK_WARNING := 1.25
const ROCK_GRAVITY := 250.0
const ROCK_INITIAL_SPEED := 35.0
const ROCK_SPAWN_Y := -100.0
var ridges: Array = []
var face_colors: Array = []
var seams: Array = []
var ice_zones: Array[PackedVector2Array] = []
var birds: Array[Dictionary] = []
var wind_zones: Array[Dictionary] = []
var pickups: Array[Dictionary] = []
var pickup_flash := 0.0
var brittle_zones: Array[Dictionary] = []
var brittle_pressure := 0.0
var rockfalls: Array[Dictionary] = []
var wind_force := 0.0
var level_seed := 0
var level_index := 0
const MAX_LIVES := 3
var lives := MAX_LIVES
var run_time := 0.0
var timer_started := false
var best_time := -1.0
var new_high_score := false
var summit: float:
	get:
		return float(LEVELS[level_index].height)

var altitude := 0.0
var side := 270.0
var rise_speed := 0.0
var side_speed := 0.0
var camera_offset := 0.0
var held := false
var gripping := false
var resting := true
var pointer_id := -1
var pull_start := Vector2.ZERO
var pull_now := Vector2.ZERO
var highest := 0.0
var won := false
var lost := false
var sliding := false
var ice_speed := 0.0
var stun_left := 0.0
var immunity_left := 0.0
var stamina := STAMINA_MAX
var regen_delay := 0.0
var regen_progress := 0.0
var tired_flash := 0.0
var charge := 0.0
var perfect_fx := 0.0
var parry_left := 0.0
var parry_fx := 0.0
var parry_stock := 0
var parry_pickup: Dictionary = {}
var parry_notice := 0.0
var time := 0.0
var flash := 0.0
var font: Font
var sounds: Dictionary = {}
var voices: Array[AudioStreamPlayer] = []
var slide_audio: AudioStreamPlayer
var wind_audio: AudioStreamPlayer
var final_jingle: AudioStreamPlayer
var next_voice := 0

func _ready() -> void:
	font = ThemeDB.fallback_font
	setup_audio()
	load_best_time()
	reset_run()

func load_best_time() -> void:
	var config := ConfigFile.new()
	if config.load(BEST_TIME_PATH) == OK:
		var saved := float(config.get_value("records", "best_seconds", -1.0))
		if saved > 0:
			best_time = saved

func save_run_record() -> void:
	new_high_score = best_time < 0 or run_time < best_time
	if not new_high_score:
		return
	best_time = run_time
	var config := ConfigFile.new()
	config.set_value("records", "best_seconds", best_time)
	if config.save(BEST_TIME_PATH) != OK:
		push_warning("Could not save the best time.")

func format_time(seconds: float) -> String:
	var millis := maxi(0, int(seconds * 1000))
	return "%02d:%02d.%03d" % [int(millis / 60000), int(millis / 1000) % 60, millis % 1000]

func setup_audio() -> void:
	# Temporary synthesized effects. No external audio assets are required.
	for kind in ["launch", "perfect", "parry", "parry_hit", "grip", "land", "ice", "wind", "crack", "rumble", "stun", "alert", "dash", "tired", "pickup", "lose", "win"]:
		var duration := 0.24
		match kind:
			"launch": duration = 0.32
			"perfect": duration = 0.45
			"parry": duration = 0.18
			"parry_hit": duration = 0.4
			"ice": duration = 0.45
			"wind": duration = 1.0
			"crack": duration = 0.42
			"rumble": duration = 0.8
			"stun": duration = 0.38
			"alert": duration = 0.30
			"dash": duration = 0.28
			"tired": duration = 0.20
			"pickup": duration = 0.38
			"lose": duration = 0.65
			"win": duration = 0.75
		sounds[kind] = synthesize(kind, duration)
	for i in 4:
		var voice := AudioStreamPlayer.new()
		voice.volume_db = -12
		add_child(voice)
		voices.append(voice)
	slide_audio = AudioStreamPlayer.new()
	slide_audio.stream = sounds["ice"]
	slide_audio.volume_db = -18
	add_child(slide_audio)
	wind_audio = AudioStreamPlayer.new()
	wind_audio.stream = sounds["wind"]
	wind_audio.volume_db = -30
	add_child(wind_audio)
	final_jingle = AudioStreamPlayer.new()
	final_jingle.stream = make_final_jingle()
	final_jingle.volume_db = -9
	add_child(final_jingle)

func make_final_jingle() -> AudioStreamWAV:
	# Original two-bar victory fanfare, synthesized locally.
	var rate := 22050
	var beat := 0.4
	var seconds := 8.6 * beat
	var count := int(seconds * rate)
	var mix := PackedFloat32Array()
	mix.resize(count)
	var notes := [
		[0.0, 67, 0.42, 0.32], [0.5, 71, 0.42, 0.32],
		[1.0, 74, 0.42, 0.34], [1.5, 69, 0.42, 0.30],
		[2.0, 76, 0.65, 0.34], [2.75, 74, 0.62, 0.30],
		[3.5, 71, 0.42, 0.29], [4.0, 72, 0.42, 0.32],
		[4.5, 76, 0.42, 0.33], [5.0, 79, 0.65, 0.35],
		[5.75, 78, 0.23, 0.28], [6.0, 79, 2.4, 0.36]
	]
	# Bass and chord tones support the melody.
	for chord in [[0.0, 43, 55, 59, 62], [2.0, 40, 52, 55, 59],
			[4.0, 36, 48, 52, 55], [6.0, 43, 55, 59, 62]]:
		notes.append([chord[0], chord[1], 1.8, 0.20])
		for i in range(2, 5):
			notes.append([chord[0], chord[i], 1.8, 0.075])
	for note in notes:
		var start := int(float(note[0]) * beat * rate)
		var length := int(float(note[2]) * beat * rate)
		var frequency := 440.0 * pow(2.0, (float(note[1]) - 69.0) / 12.0)
		var gain := float(note[3])
		for i in range(mini(length, count - start)):
			var t := float(i) / rate
			var remaining := float(length - i) / rate
			var envelope := minf(1, t * 120) * minf(1, remaining * 22) * exp(-t * 1.8)
			var phase := TAU * frequency * t
			mix[start + i] += gain * envelope * (sin(phase) + 0.24 * sin(phase * 2) + 0.08 * sin(phase * 3))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		data.encode_s16(i * 2, int(clampf(mix[i], -1, 1) * 29000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream

func synthesize(kind: String, duration: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(duration * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 47
	var phase := 0.0
	var noise_state := 0.0
	for i in range(count):
		var t := float(i) / rate
		var u := float(i) / count
		var frequency := 200.0
		var envelope := minf(1, t * 90) * minf(1, (duration - t) * 18)
		var sample := 0.0
		noise_state = lerpf(noise_state, rng.randf_range(-1, 1), 0.18)
		match kind:
			"launch":
				frequency = lerpf(220, 760, u)
				sample = sin(phase) * 0.55 + noise_state * 0.32
			"perfect":
				frequency = 660 if u < 0.28 else (880 if u < 0.57 else 1174.66)
				sample = sin(phase) * 0.5 + sin(phase * 2) * 0.15
			"parry":
				frequency = lerpf(380, 820, u)
				sample = sin(phase) * 0.45
			"parry_hit":
				frequency = lerpf(880, 1320, u)
				sample = sin(phase) * 0.48 + sin(phase * 2) * 0.16 + noise_state * 0.2
			"grip":
				frequency = lerpf(440, 265, u)
				sample = sin(phase) * 0.48 * exp(-u * 3)
			"land":
				frequency = lerpf(145, 65, u)
				sample = (sin(phase) * 0.6 + noise_state * 0.5) * exp(-u * 4)
			"ice":
				frequency = 390 + sin(u * TAU * 3) * 35
				envelope = minf(1, t * 45) * minf(1, (duration - t) * 45)
				sample = sin(phase) * 0.13 + noise_state * 0.55
			"wind":
				# A soft looping gust, filtered from noise.
				frequency = 90
				envelope = minf(1, t * 20) * minf(1, (duration - t) * 20)
				sample = noise_state * (0.5 + 0.2 * sin(u * TAU * 2))
			"crack":
				frequency = lerpf(180, 65, u)
				sample = (noise_state * 1.2 + sin(phase) * 0.35) * exp(-u * 3)
			"rumble":
				frequency = lerpf(95, 45, u)
				sample = (noise_state * 0.9 + sin(phase) * 0.32) * minf(1, u * 9)
			"stun":
				frequency = lerpf(720, 210, u) + sin(u * TAU * 5) * 65
				sample = sin(phase) * 0.48 + sin(phase * 2) * 0.18
			"alert":
				frequency = 620 if u < 0.45 else 830
				sample = sin(phase) * 0.48 * (0.7 + 0.3 * sin(u * TAU * 4))
			"dash":
				frequency = lerpf(800, 180, u)
				sample = sin(phase) * 0.34 + noise_state * 0.6
			"tired":
				frequency = lerpf(180, 95, u)
				sample = sin(phase) * 0.48 * exp(-u * 2)
			"pickup":
				frequency = 520 if u < 0.35 else (660 if u < 0.7 else 880)
				sample = sin(phase) * 0.48 + sin(phase * 2) * 0.12
			"lose":
				frequency = lerpf(390, 115, u)
				sample = sin(phase) * 0.55 + sin(phase * 0.5) * 0.15
			"win":
				var notes := [523.25, 659.25, 783.99, 1046.5]
				frequency = notes[mini(3, int(u * 4))]
				sample = sin(phase) * 0.5 + sin(phase * 2) * 0.15
		phase += TAU * frequency / rate
		data.encode_s16(i * 2, int(clampf(sample * envelope, -1, 1) * 28000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	if kind == "ice" or kind == "wind":
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = count
	return stream

func play_effect(kind: String, pitch := 1.0) -> void:
	if voices.is_empty() or not sounds.has(kind):
		return
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = sounds[kind]
	voice.pitch_scale = pitch
	voice.play()

func reset_run(new_layout := false) -> void:
	for voice in voices:
		voice.stop()
	if slide_audio != null:
		slide_audio.stop()
	if wind_audio != null:
		wind_audio.stop()
	if final_jingle != null:
		final_jingle.stop()
	if new_layout or level_seed == 0:
		level_seed = randi()
	generate_mountain(level_seed)
	altitude = 0
	side = 270
	rise_speed = 0
	side_speed = 0
	camera_offset = 0
	held = false
	gripping = false
	resting = true
	pointer_id = -1
	highest = 0
	won = false
	lost = false
	sliding = false
	ice_speed = 0
	stun_left = 0
	immunity_left = 0
	stamina = STAMINA_MAX
	regen_delay = 0
	regen_progress = 0
	tired_flash = 0
	charge = 0
	perfect_fx = 0
	parry_left = 0
	parry_fx = 0
	parry_stock = 0
	parry_notice = 0
	pickup_flash = 0
	brittle_pressure = 0
	wind_force = 0
	time = 0
	flash = 0
	queue_redraw()

func advance_level() -> void:
	if level_index == LEVELS.size() - 1:
		start_over()
	else:
		level_index += 1
		reset_run(true)

func start_over() -> void:
	level_index = 0
	lives = MAX_LIVES
	run_time = 0
	timer_started = false
	new_high_score = false
	reset_run(true)

func generate_mountain(seed_value: int) -> void:
	# Generate the whole mountain once. It stays unchanged during the climb.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	ridges.clear()
	face_colors.clear()
	seams.clear()
	ice_zones.clear()
	birds.clear()
	wind_zones.clear()
	pickups.clear()
	brittle_zones.clear()
	rockfalls.clear()
	parry_pickup.clear()
	var center := 270.0
	var width := 255.0
	var palette := [Color("#80564e"), Color("#b47a5d"), Color("#c88d6b"), Color("#8e5d50")]
	if level_index >= 3:
		palette = [Color("#a5b9c9"), Color("#d6e4ed"), Color("#f5fbff"), Color("#b8cddd")]
	var count := int(summit / ROW_STEP)
	for row in range(count + 1):
		var h := minf(summit, row * ROW_STEP)
		var t := h / summit
		if row > 0:
			center = clampf(center + rng.randf_range(-20, 20), 230, 310)
		if t > 0.88:
			center = lerpf(center, 270, smoothstep(0.88, 1.0, t))
		width = (255.0 - 65.0 * t + rng.randf_range(-12, 12)) * (1.0 - smoothstep(0.89, 1.0, t))
		if row == 0:
			width = 255
		if row == count:
			width = 0
			center = 270
		var y := h * HEIGHT_SCALE
		var jitter := 0.0 if row == 0 or row == count else 1.0
		var points: Array[Vector2] = []
		for col in range(5):
			var fraction := float(col) / 4.0
			var x := center + lerpf(-width, width, fraction)
			var py := y
			if col > 0 and col < 4:
				x += rng.randf_range(-0.08, 0.08) * width
				py += rng.randf_range(-11, 11) * jitter
			points.append(Vector2(x, py))
		ridges.append(points)
		if row > 0:
			var colors: Array[Color] = []
			for col in range(4):
				var color: Color = palette[col]
				color = color.lightened(rng.randf_range(0, 0.12))
				color = color.lerp(Color("#ffffff") if level_index >= 3 else Color("#f2dfc6"), smoothstep(0.80, 0.98, t) * 0.95)
				colors.append(color)
			face_colors.append(colors)
	# Place seams within the generated faces, once per run.
	for row in range(count):
		for col in range(4):
			if rng.randf() < 0.43:
				var a: Vector2 = ridges[row][col]
				var b: Vector2 = ridges[row][col + 1]
				var c: Vector2 = ridges[row + 1][col + 1]
				var start := a.lerp(c, rng.randf_range(0.25, 0.45))
				var middle := b.lerp(c, rng.randf_range(0.35, 0.55))
				var end := b.lerp(c, rng.randf_range(0.65, 0.8))
				seams.append([start, middle, end])
	if level_index >= 1:
		# Ice patches are fixed to the generated rock face for this run.
		for row in range(2, count - 2):
			if rng.randf() > 0.56 and not ice_zones.is_empty():
				continue
			var low := row * ROW_STEP
			var high := minf(summit - 700, low + rng.randf_range(380, 650))
			if high <= low:
				continue
			var bounds := mountain_bounds((low + high) * 0.5)
			var half := minf(rng.randf_range(60, 100), (bounds.y - bounds.x) * 0.32)
			var mid := rng.randf_range(bounds.x + half, bounds.y - half)
			var y0 := low * HEIGHT_SCALE
			var y1 := high * HEIGHT_SCALE
			var span := y1 - y0
			var patch := PackedVector2Array([
				Vector2(mid - half * 0.65, y0 + span * 0.12),
				Vector2(mid + half * 0.45, y0),
				Vector2(mid + half, y0 + span * 0.54),
				Vector2(mid + half * 0.5, y1),
				Vector2(mid - half * 0.45, y1 - span * 0.08),
				Vector2(mid - half, y0 + span * 0.5)
			])
			for i in range(patch.size()):
				var v := patch[i]
				var edge := mountain_bounds(v.y / HEIGHT_SCALE)
				v.x = clampf(v.x, edge.x + 3, edge.y - 3)
				patch[i] = v
			ice_zones.append(patch)
	if level_index >= 2:
		# Birds patrol fixed altitude bands. Their motion is evaluated at runtime.
		var bird_height := 1100.0
		while bird_height < summit - 700:
			birds.append({
				"height": bird_height,
				"phase": rng.randf_range(0, TAU),
				"speed": rng.randf_range(1.0, 1.7),
				"flap": rng.randf_range(0, TAU),
				"hunter": birds.size() % 3 == 1,
				"state": "patrol",
				"timer": 0.0,
				"pos": Vector2.ZERO,
				"velocity": Vector2.ZERO,
				"banished_until": 0.0
			})
			bird_height += rng.randf_range(1100, 1600)
	if level_index >= 3:
		# Broad bands of wind leave calm stretches between them.
		var wind_height := 1700.0
		while wind_height < summit - 1000:
			wind_zones.append({
				"low": wind_height,
				"high": minf(summit - 700, wind_height + rng.randf_range(550, 900)),
				"direction": -1.0 if rng.randf() < 0.5 else 1.0,
				"phase": rng.randf_range(0, TAU),
				"strength": rng.randf_range(WIND_STRENGTH_MIN, WIND_STRENGTH_MAX)
			})
			wind_height += rng.randf_range(1500, 2000)
	# Energy bars are placed once on the generated face.
	var pickup_height := 700.0
	while pickup_height < summit - 700:
		var bounds := mountain_bounds(pickup_height)
		var margin := minf(45, (bounds.y - bounds.x) * 0.2)
		var x := rng.randf_range(bounds.x + margin, bounds.y - margin)
		var p := Vector2(x, pickup_height * HEIGHT_SCALE)
		var icy := false
		for zone in ice_zones:
			if Geometry2D.is_point_in_polygon(p, zone):
				icy = true
				break
		if not icy:
			pickups.append({"pos": p, "phase": rng.randf_range(0, TAU), "taken": false})
		pickup_height += rng.randf_range(1050, 1450)
	if level_index >= 4:
		# Cracked patches are separate from ice and energy bars.
		var brittle_height := 1350.0
		while brittle_height < summit - 900:
			var bounds := mountain_bounds(brittle_height)
			var mid := rng.randf_range(bounds.x + 75, bounds.y - 75)
			var placed := false
			for dy in [0, 260, -260]:
				for dx in [0, -80, 80, -140, 140]:
					var h: float = brittle_height + dy
					var edge := mountain_bounds(h)
					var x := clampf(mid + dx, edge.x + 30, edge.y - 30)
					var patch := make_brittle_patch(x, h)
					if not brittle_overlaps(patch):
						brittle_zones.append({"polygon": patch, "held": 0.0, "broken": false, "broken_at": -100.0})
						placed = true
						break
				if placed:
					break
			brittle_height += rng.randf_range(1450, 1900)
	if level_index >= 5:
		# Sparse rockfall zones. Each rock is spawned above the current view.
		var fall_height := 2600.0
		while fall_height < summit - 1000:
			var bounds := mountain_bounds(fall_height)
			rockfalls.append({
				"height": fall_height,
				"x": rng.randf_range(bounds.x + 35, bounds.y - 35),
				"radius": rng.randf_range(28, 38),
				"cooldown": rng.randf_range(1.5, 3.5),
				"state": "idle",
				"elapsed": 0.0,
				"source": Vector2.ZERO,
				"drift": rng.randf_range(-10, 10)
			})
			fall_height += rng.randf_range(2600, 3200)
	if level_index >= 2:
		# Exactly one parry token per mountain, placed on usable rock.
		parry_pickup.clear()
		for h in range(1800, int(summit - 700), 100):
			var bounds := mountain_bounds(h)
			var x := rng.randf_range(maxf(35, bounds.x + 35), minf(W - 35, bounds.y - 35))
			var p := Vector2(x, h * HEIGHT_SCALE)
			var blocked := false
			for ice in ice_zones:
				if Geometry2D.is_point_in_polygon(p, ice):
					blocked = true
			for zone in brittle_zones:
				if Geometry2D.is_point_in_polygon(p, zone.polygon):
					blocked = true
			for item in pickups:
				if Vector2(item.pos).distance_to(p) < 45:
					blocked = true
			if not blocked:
				parry_pickup = {"pos": p, "phase": rng.randf_range(0, TAU), "taken": false}
				break
		if parry_pickup.is_empty():
			# Guaranteed fallback on the lower face.
			parry_pickup = {"pos": Vector2(270, 900 * HEIGHT_SCALE), "phase": 0.0, "taken": false}

func make_brittle_patch(mid: float, h: float) -> PackedVector2Array:
	var y := h * HEIGHT_SCALE
	var patch := PackedVector2Array([
		Vector2(mid - 95, y - 46), Vector2(mid + 51, y - 60),
		Vector2(mid + 110, y + 8), Vector2(mid + 72, y + 62),
		Vector2(mid - 58, y + 52), Vector2(mid - 108, y + 4)
	])
	for i in range(patch.size()):
		var v := patch[i]
		var edge := mountain_bounds(v.y / HEIGHT_SCALE)
		v.x = clampf(v.x, edge.x + 3, edge.y - 3)
		patch[i] = v
	return patch

func brittle_overlaps(patch: PackedVector2Array) -> bool:
	for ice in ice_zones:
		if not Geometry2D.intersect_polygons(patch, ice).is_empty():
			return true
	for item in pickups:
		if Geometry2D.is_point_in_polygon(Vector2(item.pos), patch):
			return true
	for zone in brittle_zones:
		if not Geometry2D.intersect_polygons(patch, zone.polygon).is_empty():
			return true
	return false

func pull() -> Vector2:
	return (pull_now - pull_start).limit_length(MAX_PULL)

func perfect_window() -> bool:
	return charge >= PERFECT_START and charge <= PERFECT_END

func mountain_bounds(h: float) -> Vector2:
	for i in range(ridges.size() - 1):
		var lower: Array = ridges[i]
		var upper: Array = ridges[i + 1]
		var a: Vector2 = lower[0]
		var b: Vector2 = upper[0]
		var visual_h := clampf(h * HEIGHT_SCALE, 0, summit * HEIGHT_SCALE)
		if visual_h <= b.y:
			var t := clampf((visual_h - a.y) / maxf(1, b.y - a.y), 0, 1)
			var left := lerpf(a.x, b.x, t)
			var c: Vector2 = lower[4]
			var d: Vector2 = upper[4]
			return Vector2(left, lerpf(c.x, d.x, t))
	return Vector2(270, 270)

func on_rock() -> bool:
	var index := brittle_index()
	if index >= 0 and brittle_zones[index].broken:
		return false
	var bounds := mountain_bounds(altitude)
	return altitude <= 20 or (side >= bounds.x + 8 and side <= bounds.y - 8)

func brittle_index() -> int:
	var p := Vector2(side, altitude * HEIGHT_SCALE)
	for i in range(brittle_zones.size()):
		if Geometry2D.is_point_in_polygon(p, brittle_zones[i].polygon):
			return i
	return -1

func update_brittle(delta: float) -> void:
	brittle_pressure = 0
	for zone in brittle_zones:
		zone.shaking = false
	var index := brittle_index()
	if index < 0:
		return
	var zone: Dictionary = brittle_zones[index]
	if zone.broken:
		return
	if held and stun_left <= 0:
		zone.shaking = true
		zone.held = float(zone.held) + delta
		brittle_pressure = clampf(float(zone.held) / BRITTLE_HOLD, 0, 1)
		if zone.held >= BRITTLE_HOLD:
			zone.broken = true
			zone.broken_at = time
			play_effect("crack")

func begin_hold(p: Vector2, id: int) -> void:
	if won or lost:
		if Rect2(112, 525, 316, 72).has_point(p):
			if won:
				advance_level()
			elif lives <= 0:
				start_over()
			else:
				reset_run()
		return
	if stun_left > 0:
		return
	if held:
		return
	timer_started = true
	held = true
	charge = 0
	resting = false
	pointer_id = id
	pull_start = p
	pull_now = p

func end_hold(p: Vector2, id: int) -> void:
	if not held or id != pointer_id:
		return
	pull_now = p
	var d := pull()
	var can_launch := gripping or on_rock()
	var perfect := perfect_window()
	held = false
	gripping = false
	charge = 0
	pointer_id = -1
	if can_launch and d.y >= 18:
		if stamina <= 0:
			tired_flash = 0.8
			play_effect("tired")
			return
		stamina -= 1
		regen_delay = STAMINA_DELAY
		# The token is spent only when attempting a parry near a hazard.
		var parry_attempt := parry_stock > 0 and nearby_threat()
		if parry_attempt:
			parry_stock = 0
			parry_left = PARRY_WINDOW
		side_speed = -d.x * SIDE_GAIN
		rise_speed = d.y * RISE_GAIN
		if perfect:
			side_speed *= PERFECT_BOOST
			rise_speed *= PERFECT_BOOST
			perfect_fx = 0.7
			play_effect("perfect")
		else:
			if parry_attempt:
				play_effect("parry")
			else:
				play_effect("launch", lerpf(0.88, 1.18, clampf(d.y / MAX_PULL, 0, 1)))

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			begin_hold(event.position, event.index)
		else:
			end_hold(event.position, event.index)
	elif event is InputEventScreenDrag:
		if held and event.index == pointer_id:
			pull_now = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == -1:
			return
		if event.pressed:
			begin_hold(event.position, -2)
		else:
			end_hold(event.position, -2)
	elif event is InputEventMouseMotion and held and pointer_id == -2:
		pull_now = event.position
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		start_over()

func on_ice() -> bool:
	var p := Vector2(side, altitude * HEIGHT_SCALE)
	for zone in ice_zones:
		if Geometry2D.is_point_in_polygon(p, zone):
			return true
	return false

func wind_at(h: float) -> float:
	for zone in wind_zones:
		if h < float(zone.low) or h > float(zone.high):
			continue
		var t := (h - float(zone.low)) / (float(zone.high) - float(zone.low))
		var edge := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.82, 1.0, t))
		var gust := 0.65 + 0.35 * sin(time * 2.1 + float(zone.phase))
		return float(zone.direction) * float(zone.strength) * edge * gust
	return 0.0

func update_wind_audio() -> void:
	if absf(wind_force) > 12 and not won and not lost:
		wind_audio.volume_db = lerpf(-35, -19, clampf(absf(wind_force) / WIND_STRENGTH_MAX, 0, 1))
		if not wind_audio.playing:
			wind_audio.play()
	elif wind_audio.playing:
		wind_audio.stop()

func lose_run() -> void:
	if lost or won:
		return
	lives = maxi(0, lives - 1)
	lost = true
	rise_speed = 0
	side_speed = 0
	held = false
	gripping = false
	sliding = false
	pointer_id = -1
	slide_audio.stop()
	wind_audio.stop()
	play_effect("lose")

func bird_position(bird: Dictionary) -> Vector2:
	# Mountain coordinates, with height measured upward in painted pixels.
	if bird.hunter and bird.state != "patrol":
		return bird.pos
	var h: float = bird.height + sin(time * 1.6 + float(bird.phase)) * 55
	var bounds := mountain_bounds(h)
	var middle := (bounds.x + bounds.y) * 0.5
	var reach := (bounds.y - bounds.x) * 0.42
	var x := middle + sin(time * float(bird.speed) + float(bird.phase)) * reach
	return Vector2(x, h * HEIGHT_SCALE)

func update_hunters(delta: float) -> void:
	var target := Vector2(side, altitude * HEIGHT_SCALE + 24)
	for bird in birds:
		if float(bird.banished_until) > time:
			continue
		if not bird.hunter:
			continue
		match bird.state:
			"patrol":
				var p := bird_position(bird)
				if immunity_left <= 0 and stun_left <= 0 and p.distance_to(target) < BIRD_DETECT:
					bird.pos = p
					bird.state = "windup"
					bird.timer = BIRD_WINDUP
					play_effect("alert")
			"windup":
				bird.timer = float(bird.timer) - delta
				if bird.timer <= 0:
					var direction: Vector2 = (target - Vector2(bird.pos)).normalized()
					if direction == Vector2.ZERO:
						direction = Vector2.RIGHT
					bird.velocity = direction * BIRD_DASH_SPEED
					bird.state = "dash"
					bird.timer = BIRD_DASH_TIME
					play_effect("dash")
			"dash":
				bird.pos = Vector2(bird.pos) + Vector2(bird.velocity) * delta
				bird.timer = float(bird.timer) - delta
				if bird.timer <= 0:
					bird.state = "recover"
					bird.timer = 1.2
			"recover":
				# Rejoin the patrol path before the next attack.
				bird.state = "patrol"
				var home := bird_position(bird)
				bird.state = "recover"
				bird.pos = Vector2(bird.pos).move_toward(home, 230 * delta)
				bird.timer = float(bird.timer) - delta
				if bird.timer <= 0 and Vector2(bird.pos).distance_to(home) < 12:
					bird.state = "patrol"

func stun_player() -> void:
	stun_left = STUN_DURATION
	immunity_left = STUN_DURATION + 0.8
	held = false
	gripping = false
	sliding = false
	pointer_id = -1
	resting = false
	slide_audio.stop()
	play_effect("stun")

func check_bird_contacts() -> void:
	if immunity_left > 0 or stun_left > 0:
		return
	var player_center := Vector2(side, altitude * HEIGHT_SCALE + 24)
	for bird in birds:
		if float(bird.banished_until) > time:
			continue
		var distance := player_center.distance_to(bird_position(bird))
		if parry_left > 0 and distance < PARRY_BLOCK_RADIUS:
			bird.banished_until = time + 3.0
			bird.state = "patrol"
			parry_success()
			return
		if distance < BIRD_HIT_RADIUS:
			stun_player()
			return

func nearby_threat() -> bool:
	var center := Vector2(side, altitude * HEIGHT_SCALE + 24)
	for bird in birds:
		if float(bird.banished_until) <= time and center.distance_to(bird_position(bird)) < PARRY_TRIGGER_RADIUS:
			return true
	for rock in rockfalls:
		if rock.state == "falling" and center.distance_to(rock_position(rock)) < PARRY_TRIGGER_RADIUS + float(rock.radius):
			return true
	return false

func parry_success() -> void:
	parry_left = 0
	parry_fx = 0.65
	held = false
	gripping = false
	sliding = false
	resting = false
	rise_speed = maxf(rise_speed + 75 / HEIGHT_SCALE, 170 / HEIGHT_SCALE)
	immunity_left = 0.55
	play_effect("parry_hit")

func pickup_position(item: Dictionary) -> Vector2:
	return Vector2(item.pos) + Vector2(0, sin(time * 3 + float(item.phase)) * 3)

func check_pickups() -> void:
	if stamina >= STAMINA_MAX:
		return
	var center := Vector2(side, altitude * HEIGHT_SCALE + 24)
	for item in pickups:
		if item.taken:
			continue
		if center.distance_to(pickup_position(item)) <= PICKUP_RADIUS:
			item.taken = true
			stamina = mini(STAMINA_MAX, stamina + 1)
			if stamina == STAMINA_MAX:
				regen_progress = 0
			pickup_flash = 1.0
			play_effect("pickup")
			if stamina >= STAMINA_MAX:
				return

func check_parry_pickup() -> void:
	if parry_pickup.is_empty() or parry_pickup.taken:
		return
	var center := Vector2(side, altitude * HEIGHT_SCALE + 24)
	if center.distance_to(pickup_position(parry_pickup)) <= PICKUP_RADIUS:
		parry_pickup.taken = true
		parry_stock = 1
		parry_notice = 1.4
		play_effect("pickup")

func rock_position(rock: Dictionary) -> Vector2:
	var elapsed := float(rock.elapsed)
	var source: Vector2 = rock.source
	var drift := float(rock.drift) * elapsed
	return source + Vector2(drift, -ROCK_INITIAL_SPEED * elapsed - 0.5 * ROCK_GRAVITY * elapsed * elapsed)

func update_rockfalls(delta: float) -> void:
	for rock in rockfalls:
		match rock.state:
			"idle":
				if absf(altitude - float(rock.height)) < 1000:
					rock.cooldown = float(rock.cooldown) - delta
					if rock.cooldown <= 0:
						rock.state = "warning"
						rock.elapsed = 0.0
						if absf(side - float(rock.x)) < 110:
							play_effect("rumble")
			"warning":
				rock.elapsed = float(rock.elapsed) + delta
				if rock.elapsed >= ROCK_WARNING:
					rock.state = "falling"
					rock.elapsed = 0.0
					# The entire boulder starts above the visible screen.
					rock.source = Vector2(float(rock.x), FLOOR_Y + camera_offset - ROCK_SPAWN_Y)
			"falling":
				rock.elapsed = float(rock.elapsed) + delta
				var screen_y := paint_point(rock_position(rock)).y
				if screen_y > H + float(rock.radius) or rock.elapsed > 6:
					rock.state = "idle"
					rock.elapsed = 0.0
					rock.cooldown = 6.0

func check_rockfalls() -> void:
	var center := Vector2(side, altitude * HEIGHT_SCALE + 24)
	for rock in rockfalls:
		if rock.state == "falling" and stun_left <= 0 and immunity_left <= 0:
			var distance := center.distance_to(rock_position(rock))
			if parry_left > 0 and distance < float(rock.radius) + PARRY_BLOCK_RADIUS - 15:
				rock.state = "idle"
				rock.cooldown = 6.0
				parry_success()
				return
			if distance < float(rock.radius) + 15:
				stun_player()
				rise_speed = minf(rise_speed, -900)
				return

func _physics_process(delta: float) -> void:
	time += delta
	flash = maxf(0, flash - delta)
	if not won and not lost:
		if timer_started:
			run_time += delta
		parry_left = maxf(0, parry_left - delta)
		parry_fx = maxf(0, parry_fx - delta)
		perfect_fx = maxf(0, perfect_fx - delta)
		pickup_flash = maxf(0, pickup_flash - delta)
		parry_notice = maxf(0, parry_notice - delta)
		wind_force = wind_at(altitude)
		update_wind_audio()
		regen_delay = maxf(0, regen_delay - delta)
		tired_flash = maxf(0, tired_flash - delta)
		stun_left = maxf(0, stun_left - delta)
		immunity_left = maxf(0, immunity_left - delta)
		update_brittle(delta)
		var was_gripping := gripping
		sliding = stun_left <= 0 and held and on_rock() and on_ice()
		gripping = stun_left <= 0 and held and on_rock() and not sliding
		if held and stun_left <= 0 and on_rock() and pull().y >= 18:
			charge = minf(1.0, charge + delta / CHARGE_SECONDS)
		else:
			charge = 0
		if stamina < STAMINA_MAX and regen_delay <= 0 and stun_left <= 0 and not sliding and (gripping or resting or altitude <= 0):
			var recovery_time := STAMINA_REGEN_SECONDS * (0.65 if altitude <= 0 else 1.0)
			regen_progress += delta / recovery_time
			if regen_progress >= 1.0:
				stamina += 1
				regen_progress = 0
		if gripping and not was_gripping:
			play_effect("grip")
		if sliding and not slide_audio.playing:
			slide_audio.play()
		elif not sliding and slide_audio.playing:
			slide_audio.stop()
		if not sliding:
			ice_speed = 0
		if gripping or resting:
			rise_speed = 0
			side_speed = 0
		elif sliding:
			ice_speed = minf(ICE_MAX_SPEED, ice_speed + ICE_ACCEL * delta)
			rise_speed = -ice_speed
			side_speed = 0
			altitude = maxf(0, altitude + rise_speed * delta)
		else:
			rise_speed -= GRAVITY * delta
			side_speed = move_toward(side_speed, 0, 35 * delta)
			if altitude > 0 and not sliding:
				side_speed = clampf(side_speed + wind_force * delta, -WIND_MAX_SPEED, WIND_MAX_SPEED)
			altitude += rise_speed * delta
			side += side_speed * delta
			if altitude <= 0:
				if rise_speed < -250:
					play_effect("land")
				altitude = 0
				rise_speed = 0
				side_speed = 0
				resting = true
				side = clampf(side, 18, W - 18)
		highest = maxf(highest, altitude)
		check_pickups()
		check_parry_pickup()
		update_hunters(delta)
		check_bird_contacts()
		update_rockfalls(delta)
		check_rockfalls()
		if touches_flag():
			won = true
			if level_index == LEVELS.size() - 1:
				save_run_record()
			held = false
			rise_speed = 0
			side_speed = 0
			slide_audio.stop()
			wind_audio.stop()
			if level_index == LEVELS.size() - 1:
				final_jingle.play()
			else:
				play_effect("win")
		side = clampf(side, 18, W - 18)
		var target_offset := maxf(0, altitude * HEIGHT_SCALE - 300)
		# The camera only climbs. Falling moves the climber down the screen.
		if resting and altitude <= 0:
			camera_offset = lerpf(camera_offset, 0, 1 - exp(-7 * delta))
		else:
			camera_offset = maxf(camera_offset, lerpf(camera_offset, target_offset, 1 - exp(-7 * delta)))
		var ground_screen_y := FLOOR_Y + camera_offset
		var feet_screen_y := ground_screen_y - altitude * HEIGHT_SCALE
		if ground_screen_y >= H and feet_screen_y >= H:
			lose_run()
	queue_redraw()

func paint_point(p: Vector2) -> Vector2:
	return Vector2(p.x, FLOOR_Y + camera_offset - p.y)

func player_point() -> Vector2:
	return Vector2(side, FLOOR_Y + camera_offset - altitude * HEIGHT_SCALE - 24)

func flag_base() -> Vector2:
	# Mountain coordinates use height measured upward from the ground.
	return Vector2(ridges[ridges.size() - 1][0])

func touches_flag() -> bool:
	var center := Vector2(side, altitude * HEIGHT_SCALE + 24)
	var base := flag_base()
	var closest := Geometry2D.get_closest_point_to_segment(center, base, base + Vector2(0, FLAG_HEIGHT))
	var cloth := Rect2(base.x, base.y + 34, 40, 27).grow(10)
	return center.distance_to(closest) <= FLAG_TOUCH_RADIUS or cloth.has_point(center)

func text_at(p: Vector2, s: String, size: int, color: Color) -> void:
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func centered(y: float, s: String, size: int, color: Color) -> void:
	draw_string(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, W, size, color)

func draw_sky() -> void:
	draw_rect(Rect2(0, 0, W, H), SKY)
	draw_circle(Vector2(432, 195), 42, Color("#f8d59b"))
	draw_colored_polygon(PackedVector2Array([Vector2(0,530), Vector2(75,400), Vector2(151,492), Vector2(251,362), Vector2(390,500), Vector2(495,412), Vector2(540,455), Vector2(540,800), Vector2(0,800)]), Color("#77a6b0"))
	for p in [Vector2(35,170), Vector2(185,240), Vector2(390,300)]:
		draw_line(p, p + Vector2(66,0), Color("#b9dcd7"), 4, true)
		draw_line(p + Vector2(14,-8), p + Vector2(45,-8), Color("#b9dcd7"), 3, true)

func draw_mountain() -> void:
	for row in range(ridges.size() - 1):
		var lower: Array = ridges[row]
		var upper: Array = ridges[row + 1]
		var bottom_y := paint_point(lower[0]).y
		var top_y := paint_point(upper[0]).y
		if bottom_y < -40 or top_y > H + 40:
			continue
		for col in range(4):
			var a := paint_point(lower[col])
			var b := paint_point(lower[col + 1])
			var c := paint_point(upper[col + 1])
			var d := paint_point(upper[col])
			var color: Color = face_colors[row][col]
			draw_colored_polygon(PackedVector2Array([a, b, c]), color)
			if d.distance_to(c) > 0.1:
				draw_colored_polygon(PackedVector2Array([a, c, d]), color.darkened(0.055))
		var l0 := paint_point(lower[0])
		var l1 := paint_point(upper[0])
		var r0 := paint_point(lower[4])
		var r1 := paint_point(upper[4])
		draw_line(l0, l1, Color("#e6f4ff") if level_index >= 3 else Color("#d5a381"), 3, true)
		draw_line(r0, r1, Color("#8da8bc") if level_index >= 3 else Color("#76554f"), 3, true)
	for seam in seams:
		var p := paint_point(seam[0])
		if p.y < -80 or p.y > H + 80:
			continue
		for i in range(seam.size() - 1):
			draw_line(paint_point(seam[i]), paint_point(seam[i + 1]), Color("#9bb5c9") if level_index >= 3 else Color("#795347"), 3, true)

func draw_ice() -> void:
	for zone in ice_zones:
		var points := PackedVector2Array()
		for v in zone:
			points.append(paint_point(v))
		if points[0].y < -120 or points[0].y > H + 120:
			continue
		draw_colored_polygon(points, Color("#5caecb"))
		draw_colored_polygon(PackedVector2Array([points[0], points[1], points[2], points[5]]), Color("#8fd6e7"))
		draw_colored_polygon(PackedVector2Array([points[2], points[3], points[4], points[5]]), Color("#70bfd9"))
		for i in range(points.size()):
			draw_line(points[i], points[(i + 1) % points.size()], Color("#a9e4ed"), 2, true)
		var a := points[5].lerp(points[2], 0.35)
		var b := points[4].lerp(points[3], 0.65)
		draw_line(a, b, Color("#bcebf2"), 3, true)

func draw_brittle() -> void:
	for zone in brittle_zones:
		var snow := level_index >= 3
		var rock_color := SNOW_BRITTLE if snow else BRITTLE_COLOR
		var crack_color := Color("#708ba1") if snow else Color("#60493f")
		var edge_color := Color("#91a9bc") if snow else Color("#70564a")
		var poly: PackedVector2Array = zone.polygon
		var points := PackedVector2Array()
		var center := Vector2.ZERO
		var shake := Vector2.ZERO
		if zone.get("shaking", false) and not zone.broken:
			var intensity := 1.0 + 5.0 * clampf(float(zone.held) / BRITTLE_HOLD, 0, 1)
			shake = Vector2(sin(time * 83) * intensity, cos(time * 107) * intensity * 0.65)
		for v in poly:
			var p := paint_point(v) + shake
			points.append(p)
			center += p
		center /= poly.size()
		if center.y < -90 or center.y > H + 90:
			continue
		draw_colored_polygon(points, (Color("#7891a6") if snow else Color("#513f3d")) if zone.broken else rock_color)
		for i in range(points.size()):
			draw_line(points[i], points[(i + 1) % points.size()], edge_color, 3, true)
		if not zone.broken:
			for i in range(points.size()):
				var mid := center.lerp(points[i], 0.52) + Vector2(3 if i % 2 == 0 else -3, -3)
				draw_line(center, mid, crack_color, 3, true)
				draw_line(mid, points[i], crack_color, 2, true)
			if float(zone.held) > 0:
				draw_circle(center, 4 + 5 * float(zone.held) / BRITTLE_HOLD, crack_color)
		else:
			var age := time - float(zone.broken_at)
			if age < 0.85:
				for i in range(8):
					var offset := Vector2((i - 3.5) * age * 15, age * age * 150)
					var p := center.lerp(points[i % points.size()], 0.65) + offset
					draw_colored_polygon(PackedVector2Array([p + Vector2(-5,-4), p + Vector2(6,-2), p + Vector2(1,6)]), rock_color)

func draw_wind() -> void:
	for zone in wind_zones:
		var low := float(zone.low)
		var high := float(zone.high)
		var bottom := paint_point(Vector2(0, low * HEIGHT_SCALE)).y
		var top := paint_point(Vector2(0, high * HEIGHT_SCALE)).y
		if bottom < -30 or top > H + 30:
			continue
		var direction := float(zone.direction)
		var phase := float(zone.phase)
		var strength := 0.65 + 0.35 * sin(time * 2.1 + phase)
		for i in range(10):
			var f := (float(i) + 0.5) / 10.0
			var y := lerpf(bottom, top, f) + sin(time * 2 + i) * 3
			var x := fposmod(i * 137 + time * (190 + strength * 130) * direction + phase * 40, W + 200) - 100
			var length := 44.0 + strength * 50 + float(i % 3) * 10
			var col := Color(WIND_COLOR, 0.30 + strength * 0.30)
			var end := Vector2(x, y)
			var start := end - Vector2(direction * length, 0)
			draw_polyline(PackedVector2Array([start, start.lerp(end, 0.45) + Vector2(0, -4), end]), col, 2, true)
			draw_line(end, end + Vector2(-direction * 7, -4), col, 2, true)

func draw_pickups() -> void:
	for item in pickups:
		if item.taken:
			continue
		var p := paint_point(pickup_position(item))
		if p.y < -30 or p.y > H + 30:
			continue
		draw_circle(p, 23, Color(1, 0.82, 0.35, 0.13))
		draw_set_transform(p, -0.12, Vector2.ONE)
		# Foil wrapper, crimped ends and a lightning symbol.
		draw_colored_polygon(PackedVector2Array([
			Vector2(-24,-10), Vector2(-20,-8), Vector2(-16,-10),
			Vector2(17,-10), Vector2(21,-8), Vector2(24,-10),
			Vector2(24,10), Vector2(20,8), Vector2(16,10),
			Vector2(-17,10), Vector2(-21,8), Vector2(-24,10)
		]), PICKUP_COLOR)
		draw_rect(Rect2(-16,-8,32,16), Color("#d48639"))
		draw_rect(Rect2(-13,-7,26,14), Color("#3c827d"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(2,-7), Vector2(-6,1), Vector2(-1,1),
			Vector2(-3,7), Vector2(6,-2), Vector2(1,-2)
		]), CREAM)
		draw_line(Vector2(-21,-6), Vector2(-21,6), CREAM, 2)
		draw_line(Vector2(21,-6), Vector2(21,6), CREAM, 2)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func draw_parry_pickup() -> void:
	if parry_pickup.is_empty() or parry_pickup.taken:
		return
	var p := paint_point(pickup_position(parry_pickup))
	if p.y < -35 or p.y > H + 35:
		return
	draw_circle(p, 25, Color(MINT, 0.18))
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(0,-22), p + Vector2(19,0), p + Vector2(0,22), p + Vector2(-19,0)
	]), INK)
	draw_polyline(PackedVector2Array([
		p + Vector2(0,-19), p + Vector2(16,0), p + Vector2(0,19), p + Vector2(-16,0), p + Vector2(0,-19)
	]), MINT, 3, true)
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-8,-8), p + Vector2(8,-8), p + Vector2(7,3),
		p + Vector2(0,10), p + Vector2(-7,3)
	]), MINT)

func draw_rockfalls() -> void:
	for rock in rockfalls:
		if rock.state == "warning":
			var progress := float(rock.elapsed) / ROCK_WARNING
			var x := float(rock.x)
			var warning := Color(1, 0.63, 0.31, 0.15 + progress * 0.32)
			for y in range(26, 900, 38):
				draw_line(Vector2(x, y), Vector2(x, y + 13), warning, 3, true)
			draw_colored_polygon(PackedVector2Array([
				Vector2(x - 18, 5), Vector2(x + 18, 5), Vector2(x, 25)
			]), ORANGE)
		elif rock.state == "falling":
			var p := paint_point(rock_position(rock))
			var radius := float(rock.radius)
			if p.y < -radius * 2 or p.y > H + radius * 2:
				continue
			draw_set_transform(p, float(rock.elapsed) * 1.1 + float(rock.x) * 0.03, Vector2.ONE)
			var shape := PackedVector2Array([
				Vector2(-0.8, -0.55) * radius, Vector2(0.05, -1.0) * radius,
				Vector2(0.9, -0.4) * radius, Vector2(0.75, 0.7) * radius,
				Vector2(-0.2, 0.95) * radius, Vector2(-1, 0.2) * radius
			])
			draw_colored_polygon(shape, Color("#59443e"))
			draw_colored_polygon(PackedVector2Array([shape[0], shape[1], shape[2], Vector2.ZERO]), Color("#aa8067"))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			for i in range(4):
				var shard := p + Vector2(sin(i * 4 + float(rock.x)) * (radius + i * 4), -radius - i * 9)
				draw_circle(shard, 3 - i * 0.4, Color("#b99578"))

func draw_flag() -> void:
	var base := paint_point(flag_base())
	if base.y < -10 or base.y > H + FLAG_HEIGHT:
		return
	var tip := base - Vector2(0, FLAG_HEIGHT)
	draw_line(base, tip, INK, 6, true)
	draw_line(base, tip, CREAM, 3, true)
	draw_circle(tip, 4, CREAM)
	var wave := sin(time * 5) * 3
	draw_colored_polygon(PackedVector2Array([
		tip + Vector2(2, 4), tip + Vector2(19, 3 + wave),
		tip + Vector2(40, 7 - wave), tip + Vector2(35, 19 - wave),
		tip + Vector2(40, 28 - wave), tip + Vector2(18, 24 + wave),
		tip + Vector2(2, 27)
	]), ORANGE)
	draw_line(tip + Vector2(3, 5), tip + Vector2(3, 26), CREAM, 2, true)

func draw_birds() -> void:
	for bird in birds:
		if float(bird.banished_until) > time:
			continue
		var p := paint_point(bird_position(bird))
		if p.y < -40 or p.y > H + 40:
			continue
		var flap := sin(time * 10 + float(bird.flap)) * 15
		var dark := Color("#572d3d") if bird.hunter else Color("#26334b")
		var feather := Color("#a34a45") if bird.hunter else Color("#46546c")
		if bird.hunter and bird.state == "windup":
			var progress := 1.0 - float(bird.timer) / BIRD_WINDUP
			draw_arc(p, lerpf(54, 29, progress), 0, TAU, 40, ORANGE, 3, true)
			draw_string(font, p + Vector2(-8, -43), "!", HORIZONTAL_ALIGNMENT_CENTER, 16, 22, ORANGE)
		elif bird.hunter and bird.state == "dash":
			var v := Vector2(bird.velocity)
			var direction := Vector2(v.x, -v.y).normalized()
			for i in range(3):
				var tail := p - direction * (20 + i * 11)
				var offset := direction.orthogonal() * (i - 1) * 5
				draw_line(tail + offset, tail + offset - direction * 18, Color(1, 0.52, 0.33, 0.7), 3, true)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-4,-2), p + Vector2(-18,-8 + flap * 0.5),
			p + Vector2(-34,-5 + flap), p + Vector2(-23,3 + flap * 0.5),
			p + Vector2(-8,8)
		]), dark)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(4,-2), p + Vector2(18,-8 + flap * 0.5),
			p + Vector2(34,-5 + flap), p + Vector2(23,3 + flap * 0.5),
			p + Vector2(8,8)
		]), feather)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-6,5), p + Vector2(-11,16), p + Vector2(3,11)]), dark)
		draw_circle(p, 9, dark)
		draw_circle(p + Vector2(0,-5), 6, feather)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-4,-4), p + Vector2(4,-4), p + Vector2(0,2)]), ORANGE)
		draw_circle(p + Vector2(3,-7), 2.2, ORANGE if bird.hunter else CREAM)

func draw_stun_effect(p: Vector2) -> void:
	for i in range(3):
		var a := time * 5 + i * TAU / 3
		var star := p + Vector2(cos(a) * 24, -43 + sin(a) * 5)
		draw_line(star - Vector2(5,0), star + Vector2(5,0), CREAM, 2, true)
		draw_line(star - Vector2(0,5), star + Vector2(0,5), CREAM, 2, true)

func draw_charge_meter(p: Vector2) -> void:
	var x := p.x + 39 if p.x < W - 100 else p.x - 58
	var y := clampf(p.y - 78, 150, H - 110)
	var track := Rect2(x, y, 16, 72)
	draw_rect(track.grow(3), INK)
	draw_rect(track, Color("#415267"))
	var green_top := y + 72 * (1 - PERFECT_END)
	var green_height := 72 * (PERFECT_END - PERFECT_START)
	draw_rect(Rect2(x, green_top, 16, green_height), MINT)
	var marker_y := y + 72 * (1 - charge)
	draw_line(Vector2(x - 4, marker_y), Vector2(x + 20, marker_y), CREAM, 3)
	if perfect_window():
		draw_string(font, Vector2(x - 39, y - 9), "PERFECT", HORIZONTAL_ALIGNMENT_CENTER, 94, 14, MINT)

func draw_perfect_trail(p: Vector2) -> void:
	var alpha := clampf(perfect_fx / 0.7, 0, 1)
	var col := Color(MINT, alpha * 0.8)
	for i in range(4):
		var x := -15 + i * 10
		var start := p + Vector2(x, 24 + i * 3)
		draw_line(start, start + Vector2(-side_speed * 0.025, 15 + alpha * 28), col, 3, true)

func draw_parry(p: Vector2) -> void:
	if parry_left > 0 and nearby_threat():
		var t := parry_left / PARRY_WINDOW
		draw_arc(p, 35 + (1 - t) * 12, 0, TAU, 48, MINT, 4, true)
		draw_arc(p, 30, 0, TAU, 48, Color(MINT, 0.5), 2, true)
	elif parry_fx > 0:
		var t := parry_fx / 0.65
		draw_arc(p, 40 + (1 - t) * 52, 0, TAU, 48, Color(MINT, t), 4, true)
	elif not held and stun_left <= 0 and immunity_left <= 0 and parry_stock > 0 and stamina > 0 and nearby_threat():
		draw_string(font, p + Vector2(-75, -53), "JUMP NOW!", HORIZONTAL_ALIGNMENT_CENTER, 150, 15, PICKUP_COLOR)

func draw_ground() -> void:
	var y := FLOOR_Y + camera_offset
	var snowy := level_index >= 3
	draw_rect(Rect2(0, y, W, maxf(0, H - y)), Color("#c2d5e3") if snowy else Color("#725345"))
	draw_rect(Rect2(0, y, W, 8), Color("#f5fbff") if snowy else Color("#739b64"))
	draw_line(Vector2(0,y), Vector2(W,y), Color("#e2f1fa") if snowy else Color("#b3ca85"), 3, true)
	if snowy:
		return
	for x in [24, 52, 102, 158, 385, 426, 483, 516]:
		draw_line(Vector2(x,y), Vector2(x-4,y-9), Color("#719c60"), 3, true)
		draw_line(Vector2(x,y), Vector2(x+5,y-7), Color("#8cb675"), 3, true)

func draw_climber(p: Vector2) -> void:
	var reach := sin(time * 12) * 3 if not gripping and not held and not resting else 0.0
	draw_circle(p + Vector2(0, 24), 16, Color(0.1,0.12,0.17,0.22))
	# Boots, arms, helmet and backpack seen from behind.
	draw_line(p + Vector2(-7,5), p + Vector2(-12,23+reach), INK, 9, true)
	draw_line(p + Vector2(7,5), p + Vector2(12,23-reach), INK, 9, true)
	draw_line(p + Vector2(-15,23+reach), p + Vector2(-5,23+reach), Color("#503837"), 7, true)
	draw_line(p + Vector2(5,23-reach), p + Vector2(15,23-reach), Color("#503837"), 7, true)
	draw_line(p + Vector2(-12,-12), p + Vector2(-23,-5-reach), ORANGE, 9, true)
	draw_line(p + Vector2(12,-12), p + Vector2(23,-5+reach), ORANGE, 9, true)
	draw_circle(p + Vector2(-23,-5-reach), 5, CREAM)
	draw_circle(p + Vector2(23,-5+reach), 5, CREAM)
	draw_line(p + Vector2(0,-14), p + Vector2(0,7), MINT, 25, true)
	draw_circle(p + Vector2(0,-29), 14, INK)
	draw_circle(p + Vector2(0,-31), 13, ORANGE)
	draw_arc(p + Vector2(0,-28), 12, 0, PI, 24, Color("#d65d3e"), 3, true)
	draw_rect(Rect2(p.x-12,p.y-17,24,30), INK)
	draw_rect(Rect2(p.x-10,p.y-15,20,25), Color("#387c82"))
	draw_rect(Rect2(p.x-10,p.y-14,20,8), MINT)
	draw_line(p + Vector2(-5,-4), p + Vector2(-5,8), CREAM, 2)
	draw_line(p + Vector2(5,-4), p + Vector2(5,8), CREAM, 2)

func _draw() -> void:
	if font == null:
		font = ThemeDB.fallback_font
	draw_sky()
	draw_mountain()
	draw_flag()
	draw_ice()
	draw_brittle()
	draw_wind()
	draw_pickups()
	draw_parry_pickup()
	draw_rockfalls()
	draw_birds()
	draw_ground()
	var p := player_point()
	if perfect_fx > 0:
		draw_perfect_trail(p)
	if held and pull().y >= 18 and gripping:
		var d := pull()
		var aim_color := CREAM if stamina > 0 else ORANGE
		for i in range(1, 9):
			var t := i * 0.035
			var dot := p + Vector2(-d.x * SIDE_GAIN * t, -d.y * RISE_GAIN * t * HEIGHT_SCALE + GRAVITY * t * t * 0.5 * HEIGHT_SCALE)
			draw_circle(dot, 3.5, aim_color)
		draw_line(pull_start, pull_now, MINT if stamina > 0 else ORANGE, 3, true)
	if immunity_left <= 0 or stun_left > 0 or int(time * 12) % 2 == 0:
		draw_climber(p)
	if held and pull().y >= 18 and on_rock() and stun_left <= 0:
		draw_charge_meter(p)
	if stun_left > 0:
		draw_stun_effect(p)
	draw_parry(p)
	if pickup_flash > 0:
		draw_string(font, p + Vector2(-65, -52 - (1 - pickup_flash) * 18), "+1 STAMINA", HORIZONTAL_ALIGNMENT_CENTER, 130, 17, PICKUP_COLOR)
	if parry_notice > 0:
		draw_string(font, p + Vector2(-75, -65), "PARRY ACQUIRED", HORIZONTAL_ALIGNMENT_CENTER, 150, 16, MINT)
	draw_rect(Rect2(0, 0, W, 135), INK)
	text_at(Vector2(22, 31), "LEVEL %d - %s" % [level_index + 1, LEVELS[level_index].name], 17, MINT)
	text_at(Vector2(22, 75), "%04d m" % int(maxf(0, altitude)), 31, CREAM)
	text_at(Vector2(185, 49), "TIME", 12, MINT)
	text_at(Vector2(185, 73), format_time(run_time), 20, CREAM)
	text_at(Vector2(185, 91), "BEST " + (format_time(best_time) if best_time > 0 else "--:--.---"), 11, Color("#a9bfce"))
	text_at(Vector2(22, 94), "LIVES", 13, CREAM)
	for i in range(MAX_LIVES):
		var heart := Vector2(81 + i * 19, 88)
		var heart_color := ORANGE if i < lives else Color("#415267")
		draw_colored_polygon(PackedVector2Array([
			heart + Vector2(-7,-2), heart + Vector2(-4,-6), heart + Vector2(0,-3),
			heart + Vector2(4,-6), heart + Vector2(7,-2), heart + Vector2(6,1),
			heart + Vector2(0,7), heart + Vector2(-6,1)
		]), heart_color)
	text_at(Vector2(345, 37), "STUNNED" if stun_left > 0 else "GOAL  %d m" % int(summit), 16, ORANGE if stun_left > 0 else CREAM)
	draw_rect(Rect2(350,55,165,9), Color("#415267"))
	if stun_left > 0:
		draw_rect(Rect2(350,55,165 * stun_left / STUN_DURATION,9), ORANGE)
	else:
		draw_rect(Rect2(350,55,165 * clampf(highest / summit, 0, 1),9), MINT)
	if level_index >= 2:
		text_at(Vector2(350, 85), "PARRY READY" if parry_stock > 0 else "PARRY EMPTY", 14, MINT if parry_stock > 0 else Color("#9bb4bd"))
	text_at(Vector2(22,112), "STAMINA", 15, CREAM)
	for i in range(STAMINA_MAX):
		var x := 145 + i * 125
		draw_rect(Rect2(x, 98, 116, 15), Color("#415267"))
		var fill := 1.0 if i < stamina else (regen_progress if i == stamina else 0.0)
		draw_rect(Rect2(x, 98, 116 * fill, 15), ORANGE if tired_flash > 0 else MINT)
	if level_index == 0 and camera_offset < 60 and p.y < 790:
		draw_rect(Rect2(14,855,512,88), INK)
		if sliding:
			centered(889, "Ice! You are sliding", 22, ICE)
		else:
			centered(889, "Release to launch" if held and pull().y >= 18 else "Drag down and release", 22, CREAM)
		centered(922, "Hold to grip the rock", 16, MINT)
	elif sliding:
		draw_rect(Rect2(140,142,260,38), INK)
		centered(168, "Ice! Sliding", 18, ICE)
	if absf(wind_force) > 12 and not sliding and not gripping and tired_flash <= 0 and brittle_pressure <= 0:
		draw_rect(Rect2(155,142,230,38), INK)
		centered(168, "WIND  >" if wind_force > 0 else "<  WIND", 18, WIND_COLOR)
	if brittle_pressure > 0:
		draw_rect(Rect2(105,142,330,46), INK)
		draw_rect(Rect2(115,178,310 * brittle_pressure,5), ORANGE)
		centered(169, "Rock breaking!", 18, CREAM)
	if tired_flash > 0:
		draw_rect(Rect2(95,142,350,42), INK)
		centered(170, "Not enough stamina!", 20, ORANGE)
	if flash > 0:
		draw_rect(Rect2(0,0,W,H), Color(1,0.5,0.3,flash * 0.16))
	if won:
		draw_rect(Rect2(0,135,W,H-135), Color(0.06,0.11,0.18,0.72))
		draw_rect(Rect2(40,320,460,310), INK)
		if level_index == LEVELS.size() - 1:
			centered(391, "NEW HIGH SCORE!" if new_high_score else "SUMMIT REACHED!", 34, MINT)
			centered(441, "Time  " + format_time(run_time), 24, CREAM)
			centered(481, "Best  " + format_time(best_time), 19, CREAM)
		else:
			centered(398, "LEVEL COMPLETE!", 34, MINT)
			centered(455, "Reached %d m" % int(summit), 22, CREAM)
		draw_rect(Rect2(112,525,316,72), MINT)
		centered(570, "Back to level 1" if level_index == LEVELS.size() - 1 else "Next level", 23, INK)
	elif lost:
		draw_rect(Rect2(0,135,W,H-135), Color(0.06,0.11,0.18,0.72))
		draw_rect(Rect2(40, 320, 460, 310), INK)
		centered(398, "GAME OVER" if lives <= 0 else "YOU FELL!", 38, CREAM)
		centered(455, "Best height  %d m" % int(highest) if lives <= 0 else "Lives left: %d" % lives, 22, CREAM)
		draw_rect(Rect2(112, 525, 316, 72), MINT)
		centered(570, "Start over" if lives <= 0 else "Try again", 23, INK)
