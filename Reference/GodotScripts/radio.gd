extends Node
var menu_player
var race_player
var idle
var rev
var skid_player
var fx
var music = 0.74
var effects = 0.8
var mix = 0.0
var racing = false
var duck = false

func load_ogg_raw(path, looping):
	var f = File.new()
	if f.open(path, File.READ) == OK:
		var stream = AudioStreamOGGVorbis.new()
		stream.data = f.get_buffer(f.get_len())
		stream.loop = looping
		f.close()
		return stream
	var fallback = load(path)
	if fallback != null: fallback.loop = looping
	return fallback

func channel(name, looping):
	var player = AudioStreamPlayer.new()
	player.stream = load_ogg_raw("res://assets/audio/" + name + ".ogg", looping)
	player.volume_db = - 80
	add_child(player)
	return player

func _ready():
	menu_player = channel("paddock", true)
	race_player = channel("race", true)
	idle = channel("motor_low", true)
	rev = channel("motor_high", true)
	skid_player = channel("skid", true)
	fx = AudioStreamPlayer.new()
	add_child(fx)
	menu_player.play()

func mode(on):
	racing = on
	duck = false
	if on:
		if not race_player.playing: race_player.play()
		if not idle.playing: idle.play()
		if not rev.playing: rev.play()
		if not skid_player.playing: skid_player.play()
	elif not menu_player.playing: menu_player.play()

func level(player, amount):
	player.volume_db = linear2db(max(0.0001, amount))

func update(dt, rpm, car_type, drive = 0.0, slip = 0.0):
	mix = move_toward(mix, 1.0 if racing else 0.0, dt * 0.87)
	var pause_vol = 0.36 if duck else 1.0
	level(menu_player, music * 0.62 * (1 - mix))
	level(race_player, music * 0.48 * mix * pause_vol)
	idle.pitch_scale = 0.75 + 1.55 * rpm
	rev.pitch_scale = 0.70 + 1.50 * rpm
	level(idle, effects * mix * (0.48 - 0.14 * rpm) * pause_vol)
	level(rev, effects * mix * (0.08 + 0.54 * rpm + 0.14 * drive) * pause_vol)
	var skid_amt = clamp((abs(slip) - 2.2) / 6.0, 0.0, 1.0)
	skid_player.pitch_scale = 0.9 + skid_amt * 0.35
	level(skid_player, effects * mix * skid_amt * 0.36 * pause_vol)
	if mix >= 1 and menu_player.playing: menu_player.stop()
	if mix <= 0 and not racing:
		for p in [race_player, idle, rev, skid_player]:
			if p.playing: p.stop()

func cue(name):
	fx.stream = load("res://assets/audio/" + name + ".ogg")
	fx.stream.loop = false
	level(fx, effects * 0.42)
	fx.play()
