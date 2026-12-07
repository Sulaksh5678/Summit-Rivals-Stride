extends Node
const Catalog = preload("res://scripts/catalog.gd")
const Course = preload("res://scripts/course.gd")
var race_script = null
const Scenery = preload("res://scripts/world.gd")
const Vehicle = preload("res://scripts/vehicle.gd")
const Interface = preload("res://scripts/interface.gd")
const Lan = preload("res://scripts/lan.gd")
const Radio = preload("res://scripts/radio.gd")
const Showroom = preload("res://scripts/showroom.gd")
const MeshLoader = preload("res://scripts/srm_loader.gd")

var view
var screen
var scene
var ui
var link
var radio
var objects = []
var sim
var page = "loading"
var loading = false
var load_done = 0
var load_total = 1
var load_status = ""
var load_title = ""
var garage_only = false
var orbit_auto = true
var orbit_idle = 0.0
var favorite_cars = []
var quality = 0
var cap = 0
var map_id = 0
var car_id = 0
var local_slot = 0
var setup_host = false
var notice = ""
var ip_text = ""
var previous_settings = "home"
var preferences = ConfigFile.new()
var touches = {}
var mouse_down = false
var recovery = false
var net_tick = 0
var snapshot_age = 0.0
var cue_index = - 4
var last_supply = 0
var clock = 0.0
var last_hud = 0.0
var cam_set = false
var session_types = [0, 1, 2, 3]
var local_pad = {}
var boost_request = false
var physics_debug = false
var physics_debug_label
const STARTERS = [8, 10, 9]
var garage_backdrop
var owned = []
var upgrades = {}
var gold = 0
var diamonds = 0
var finishes = 0
var reward = ""
var awarded = false

func premium(i):
	return Catalog.CARS[i][3] >= 89

func price(i):
	if premium(i): return 2 if i == 1 else 1
	return 55 + int(Catalog.CARS[i][3] - 75) * 8

func wallet():
	return "%d GOLD   /   %d DIAMONDS" % [gold, diamonds]

func cost_label(i):
	return str(price(i)) + (" DIAMONDS" if premium(i) else " GOLD")

var menu_tab = "map"
var menu_cache = {}
var before_mute = [0.74, 0.8]

# Interactive Tiltable POV Camera State
var cam_yaw = 0.0
var cam_pitch = 0.0
var cam_zoom = 1.0
var cam_preset = 0
var gyro_pov = false
var menu_yaw = 0.0
var menu_pitch = 0.0
var menu_zoom = 1.0
var drag_touch_id = - 99
var drag_mouse = false
var last_drag_pos = Vector2()

# Interactive Rotatable Steering Wheel State
var wheel_steer = 0.0
var wheel_touch_id = - 99
var wheel_mouse = false
var wheel_last_angle = 0.0

func _ready():
	get_tree().set_quit_on_go_back(false)
	OS.keep_screen_on = true
	preferences.load("user://rally.cfg")
	quality = int(clamp(preferences.get_value("graphics", "quality", 0), 0, 3))
	cap = int(clamp(preferences.get_value("graphics", "cap", 0), 0, 3))
	map_id = int(clamp(preferences.get_value("garage", "map", 0), 0, Catalog.MAPS.size() - 1))
	car_id = int(clamp(preferences.get_value("garage", "car", 0), 0, Catalog.CARS.size() - 1))
	owned = preferences.get_value("driver","owned",STARTERS.duplicate())
	upgrades = preferences.get_value("garage", "upgrades", {})
	favorite_cars = preferences.get_value("garage", "favorites", [])
	gold = preferences.get_value("driver","gold",0)
	diamonds = preferences.get_value("driver","diamonds",0)
	finishes = preferences.get_value("driver","finishes",0)
	if not car_id in owned: car_id = STARTERS[0]
	gyro_pov = false
	ip_text = str(preferences.get_value("lan", "last_host", ""))
	Engine.target_fps = Catalog.CAPS[cap]

	view = Viewport.new()
	view.name = "RaceView"
	view.own_world = true
	view.usage = Viewport.USAGE_3D
	view.disable_3d = false
	view.render_target_v_flip = true
	view.render_target_update_mode = Viewport.UPDATE_ALWAYS
	add_child(view)

	garage_backdrop = TextureRect.new()
	var image = Image.new()
	var file = File.new()
	if file.open("res://assets/ui/garage.jpg", File.READ) == OK:
		if image.load_jpg_from_buffer(file.get_buffer(file.get_len())) == OK:
			var texture = ImageTexture.new()
			texture.create_from_image(image, Texture.FLAG_FILTER)
			garage_backdrop.texture = texture
		file.close()
	garage_backdrop.expand = true
	garage_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	garage_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(garage_backdrop)
	garage_backdrop.set_anchors_and_margins_preset(Control.PRESET_WIDE)

	screen = TextureRect.new()
	screen.name = "RaceImage"
	screen.expand = true
	screen.stretch_mode = TextureRect.STRETCH_SCALE
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.texture = view.get_texture()
	add_child(screen)
	screen.set_anchors_and_margins_preset(Control.PRESET_WIDE)

	link = Lan.new()
	link.name = "RaceLink"
	add_child(link)
	link.connect("lobby_changed", self, "lobby_changed")
	link.connect("race_started", self, "start_race")
	link.connect("state_received", self, "received")
	link.connect("room_closed", self, "closed")
	link.connect("hosts_changed", self, "nearby_changed")

	radio = Radio.new()
	add_child(radio)
	radio.music = clamp(float(preferences.get_value("sound", "music", 0.74)), 0.0, 1.0)
	radio.effects = clamp(float(preferences.get_value("sound", "effects", 0.8)), 0.0, 1.0)

	var layer = CanvasLayer.new()
	add_child(layer)
	ui = Interface.new()
	ui.app = self
	layer.add_child(ui)
	physics_debug_label = Label.new()
	physics_debug_label.rect_position = Vector2(12,155)
	physics_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	physics_debug_label.hide()
	layer.add_child(physics_debug_label)
	get_viewport().connect("size_changed", self, "resize")
	resize()
	call_deferred("boot_showroom")

func resize():
	var pixels = OS.window_size
	if pixels.x < 2 or pixels.y < 2: pixels = Vector2(1280, 720)
	var logical = get_viewport().get_visible_rect().size
	if logical.x < 2: logical = Vector2(1280, 720)
	var width = min(max(pixels.x, pixels.y), [640, 1120, 1600, 2240][quality])
	view.size = Vector2(round(width), round(width * logical.y / logical.x))
	view.msaa = Viewport.MSAA_4X if quality == 3 else (Viewport.MSAA_2X if quality == 2 else Viewport.MSAA_DISABLED)
	if ui != null and ui.is_inside_tree(): ui.call_deferred("rebuild", page)

func upgrade_level(index):
	if not index in owned: return 0
	return int(clamp(upgrades.get(str(index), 0), 0, Catalog.MAX_UPGRADE))

func upgrade_price(index):
	return 100 + 50 * upgrade_level(index)

func save_prefs():
	preferences.set_value("garage", "upgrades", upgrades)
	for field in ["owned","gold","diamonds","finishes"]:
		preferences.set_value("driver",field,get(field))
	preferences.set_value("graphics", "cap", cap)
	preferences.set_value("graphics", "quality", quality)
	preferences.set_value("garage", "map", map_id)
	preferences.set_value("garage", "car", car_id)
	preferences.set_value("garage", "favorites", favorite_cars)
	preferences.set_value("camera", "gyro", gyro_pov)
	preferences.set_value("sound", "music", radio.music)
	preferences.set_value("sound", "effects", radio.effects)
	preferences.set_value("lan", "last_host", ip_text)
	preferences.save("user://rally.cfg")

func clean_scene():
	objects = []
	if scene != null and is_instance_valid(scene):
		view.remove_child(scene)
		scene.free()
	scene = null
	cam_set = false

func clear_menu_cache():
	for v in menu_cache.values():
		if is_instance_valid(v): v.free()
	menu_cache.clear()

func cached_vehicle(index):
	if not menu_cache.has(index):
		if menu_cache.size() >= 2:
			var oldest = menu_cache.keys()[0]
			menu_cache[oldest].free()
			menu_cache.erase(oldest)
		var v = Vehicle.new()
		view.add_child(v)
		v.setup(index, 0, quality)
		v.visible = false
		menu_cache[index] = v
	return menu_cache[index]

func spawn_visuals(course, types):
	clear_menu_cache()
	clean_scene()
	MeshLoader.clear_cache()
	scene = Scenery.new()
	view.add_child(scene)
	scene.setup(course, quality)
	for i in range(types.size()):
		var v = Vehicle.new()
		scene.add_child(v)
		v.setup(types[i], i, quality if i == local_slot else max(0, quality - 1))
		objects.append(v)

func begin_loading(heading, total, status):
	loading = true
	load_title = heading
	load_done = 0
	load_total = total
	load_status = status
	show_page("loading")

func loading_stage(done, status):
	load_done = done
	load_status = status
	ui.loading_update()

func boot_showroom():
	begin_loading("ENTER THE SUMMIT", 3, "Preparing showroom")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	menu_scene(false)
	loading_stage(1, "Preparing selected vehicle")
	yield(get_tree(), "idle_frame")
	select_menu_vehicle()
	loading_stage(2, "Drawing first frame")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	loading_stage(3, "Ready")
	yield(get_tree(), "idle_frame")
	loading = false
	show_page("home")

func menu_scene(with_vehicle = true):
	view.transparent_bg = garage_backdrop.texture != null
	var needs_world = sim != null or scene == null or not (scene is Showroom) or scene.quality != quality
	sim = null
	if needs_world:
		clear_menu_cache()
		clean_scene()
		MeshLoader.clear_cache()
		scene = Showroom.new()
		view.add_child(scene)
		scene.setup(quality)
	if with_vehicle: select_menu_vehicle()
	radio.mode(false)

func select_menu_vehicle():
	if scene == null: return
	for cached in menu_cache.values(): cached.visible = false
	var v = cached_vehicle(car_id)
	objects = [v]
	v.translation = Vector3.ZERO
	v.rotation = Vector3.ZERO
	v.visible = true
	hero_camera()

func load_menu_vehicle():
	begin_loading("SUMMIT GARAGE", 2, "Preparing vehicle mesh")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	select_menu_vehicle()
	loading_stage(1, "Drawing vehicle")
	yield(get_tree(), "idle_frame")
	loading_stage(2, "Ready")
	yield(get_tree(), "idle_frame")
	loading = false
	show_page("setup")

func hero_camera():
	if scene == null or objects.empty() or not (scene is Showroom): return
	var is_map = page == "setup" and menu_tab == "map"
	objects[0].visible = not is_map
	var p = objects[0].translation
	var dist = 7.5 * menu_zoom
	var angle = 0.78 + menu_yaw
	var pitch_angle = clamp(0.24 + menu_pitch, 0.06, 1.15)
	var horiz = Vector3(sin(angle), 0, -cos(angle))
	var eye = p + horiz * (dist * cos(pitch_angle)) + Vector3.UP * (0.50 + dist * sin(pitch_angle))
	var subject = p + Vector3.UP * 0.75
	var screen_right = (subject - eye).normalized().cross(Vector3.UP).normalized()
	var center = subject - screen_right * (1.40 if page == "home" else 1.65)
	scene.camera.fov = 42.0
	scene.camera.translation = eye
	scene.camera.look_at(center, Vector3.UP)

func show_page(value):
	page = value
	if sim != null and link.role == "offline": sim.set_paused(value != "race")
	if is_instance_valid(physics_debug_label): physics_debug_label.visible = physics_debug and value == "race"
	touches.clear()
	mouse_down = false
	drag_touch_id = - 99
	drag_mouse = false
	wheel_touch_id = - 99
	wheel_mouse = false
	wheel_steer = 0.0
	local_pad = {}
	boost_request = false
	if sim == null and value in ["home", "setup"]:
		if objects.empty() or objects[0].kind != car_id: select_menu_vehicle()
		else: hero_camera()
	ui.rebuild(value)

func start_race(route, types):
	if loading: return
	if link.role == "offline":
		load_offline_race(route, types)
		return
	if not prepare_race(route, types): return
	spawn_visuals(sim.track, types)
	scene.advance(sim.cars[local_slot].s, true)
	finish_race_setup()

func prepare_race(route, types):
	view.transparent_bg = false
	if race_script == null:
		for path in ["res://scripts/gevp3/wheel.gd", "res://scripts/gevp3/vehicle.gd", "res://scripts/gevp3/road.gd", "res://scripts/gevp3/config.gd", "res://scripts/race.gd"]:
			print("[V21.1] Physics script: ", path)
			var checked = load(path)
			if checked == null or not checked.can_instance():
				report_physics_error(path)
				return false
		race_script = load("res://scripts/race.gd")
	awarded = false
	reward = ""
	map_id = route
	session_types = types.duplicate()
	local_slot = link.my_slot if link.role != "offline" else 0
	sim = race_script.new(route, types)
	if sim != null and link.role == "offline":
		sim.player_upgrade = upgrade_level(types[0])
	if sim == null or sim.cars.size() != 4:
		sim = null
		report_physics_error("Race initialization")
		return false
	return true

func report_physics_error(path):
	loading = false
	notice = "Physics initialization failed: " + path
	push_error(notice)
	show_page("setup")
	var dialog = AcceptDialog.new()
	dialog.window_title = "Summit Rivals | Physics startup error"
	dialog.dialog_text = notice + "\nRun START-DIAGNOSTICS.bat and send startup-log.txt."
	add_child(dialog)
	dialog.popup_centered(Vector2(620, 180))

func load_offline_race(route, types):
	begin_loading("PREPARING THE GRID", 9, "Preparing selected circuit")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	if not prepare_race(route, types): return
	clear_menu_cache()
	clean_scene()
	MeshLoader.clear_cache()
	scene = Scenery.new()
	view.add_child(scene)
	var stage = scene.setup(sim.track, quality, true)
	if stage is GDScriptFunctionState: yield(stage, "completed")
	loading_stage(1, "Building starting road sections")
	var chunks = scene.prepare_start(sim.cars[local_slot].s)
	if chunks is GDScriptFunctionState: yield(chunks, "completed")
	loading_stage(2, "Preparing starting grid")
	for i in range(types.size()):
		var v = Vehicle.new()
		scene.add_child(v)
		v.setup(types[i], i, quality if i == local_slot else max(0, quality - 1))
		objects.append(v)
		loading_stage(3+i, "Vehicle %d / %d ready" % [i+1, types.size()])
		yield(get_tree(), "idle_frame")
	loading_stage(7, "Building physical road and suspension")
	yield(get_tree(), "idle_frame")
	if not sim.attach(scene,objects,true):
		menu_scene()
		report_physics_error("Vehicle suspension initialization")
		return
	scene.camera.fov = 63.0
	for i in range(4): objects[i].physical_pose(sim.track,sim.cars[i],0.0,sim.bodies[i])
	cam_yaw = 0.0
	cam_pitch = 0.0
	cam_zoom = 1.0
	follow_camera(1, true)
	loading_stage(8, "Drawing race scene")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	loading_stage(9, "Ready to race")
	yield(get_tree(), "idle_frame")
	loading = false
	finish_race_setup()

func finish_race_setup():
	if sim.bodies.empty() and link.role != "guest":
		if not sim.attach(scene,objects,true):
			menu_scene()
			report_physics_error("Vehicle suspension initialization")
			return
	scene.camera.fov = 63.0
	for i in range(4): objects[i].physical_pose(sim.track,sim.cars[i],0.0,sim.bodies[i] if sim.bodies.size()==4 else null)
	cam_yaw = 0.0
	cam_pitch = 0.0
	cam_zoom = 1.0
	wheel_steer = 0.0
	follow_camera(1, true)
	net_tick = 0
	cue_index = - 4
	last_supply = 0
	recovery = false
	snapshot_age = 0
	radio.mode(true)
	show_page("race")

func gameplay_active():
	return not loading and sim != null and page != "results" and (page == "race" or link.role in ["guest", "host"])

func _physics_process(dt):
	if not gameplay_active(): return
	net_tick += 1
	var drive = controls(dt)
	var is_driving = page == "race"
	if not is_driving: drive = [0.0, 0.0, 0.0, false, false]
	if link.role == "guest":
		if net_tick % 3 == 0 or drive[3] or drive[4]:
			link.send_controls(drive)
			recovery = false
			boost_request = false
		return
	var inputs = link.guest_inputs.duplicate() if link.role == "host" else {}
	inputs[local_slot] = drive
	sim.step(dt, inputs)
	snapshot_age = 0.0
	recovery = false
	boost_request = false
	for input in link.guest_inputs.values():
		input[3] = false
		input[4] = false
	if link.role == "host" and (net_tick % 3 == 0 or sim.done): link.broadcast(sim.packet(), sim.done)
	if sim.done: finish()

func received(packet):
	if sim == null or sim.done or packet[0] < sim.elapsed - 0.02: return
	sim.accept(packet)
	snapshot_age = 0.0
	if sim.done: finish()

func finish():
	if sim != null: sim.set_paused(true)
	if not awarded and sim.cars[local_slot].time >= 0:
		awarded = true
		var earned = 70 - 10*sim.order().find(local_slot)
		gold += earned
		finishes += 1
		reward = "+%d GOLD" % earned
		if finishes % 5 == 0:
			diamonds += 1
			reward += "   +1 DIAMOND"
		save_prefs()
	radio.mode(false)
	show_page("results")

func controls(dt):
	local_pad = {"left": Input.is_key_pressed(KEY_LEFT), "right": Input.is_key_pressed(KEY_RIGHT), "gas": Input.is_key_pressed(KEY_A), "brake": Input.is_key_pressed(KEY_Z), "boost": sim.cars[local_slot].boost_left > 0.0}
	var key_steer = int(local_pad.right) - int(local_pad.left)
	wheel_steer = move_toward(wheel_steer, float(key_steer), dt * (14.0 if key_steer == 0 else 10.0))
	var gas_val = 1.0 if local_pad.gas else 0.0
	return [wheel_steer if key_steer != 0 else 0.0, gas_val, float(local_pad.brake), recovery, boost_request and not local_pad.brake, local_pad.brake and key_steer != 0]

func _process(dt):
	clock += dt
	if loading or scene == null: return
	var rpm = 0.13
	var vehicle = car_id
	var gas = 0.0
	var slip = 0.0
	if sim == null and page in ["home", "setup"]:
		orbit_idle += dt
		if orbit_auto and orbit_idle > 2.0 and not drag_mouse and (page == "home" or menu_tab == "vehicle"):
			menu_yaw += dt * 0.16
		hero_camera()

	elif sim != null:
		var c = sim.cars[local_slot]
		rpm = c.rpm
		vehicle = c.type
		gas = c.gas
		slip = c.side
		if gameplay_active() or page == "results":
			scene.advance(c.s)
			snapshot_age = min(snapshot_age + dt,0.085)
			var interval = 0.05 if link.role == "guest" else 1.0/60.0
			var render_cars = sim.render_rows(clamp(snapshot_age/interval,0.0,1.0))
			for i in range(4):
				var show = render_cars[i]
				objects[i].visible = show.time<0.0 or i==local_slot
				if not objects[i].visible: continue
				var physical = sim.bodies[i] if sim.bodies.size()==4 and is_instance_valid(sim.bodies[i]) else null
				objects[i].physical_pose(sim.track,show,dt,physical)
			follow_camera(dt, false)
			scene.animate_supplies(clock, c.supply)
			scene.animate_crossings(sim.elapsed)
			scene.update_dust(dt, sim.cars, objects)
			if sim.elapsed <= 0.75:
				var n = int(ceil(- sim.elapsed))
				if n != cue_index and n >= 0:
					radio.cue("go" if n == 0 else "tick")
					cue_index = n
			if c.supply > last_supply:
				radio.cue("pickup")
				last_supply = c.supply
			last_hud -= dt
			if last_hud <= 0:
				ui.hud(sim, local_slot, local_pad)
				if physics_debug: update_physics_debug()
				last_hud = 0.10 if quality == 0 else 0.067
	scene.update_weather(clock)
	radio.update(dt, rpm, vehicle, gas, slip)

func follow_camera(dt, immediate):
	var c = sim.cars[local_slot]
	var p = objects[local_slot].translation
	var f = -objects[local_slot].transform.basis.z.normalized()
	var horizontal = Vector3(f.x, 0, f.z).normalized()
	if horizontal.length_squared() < 0.001: horizontal = Vector3.FORWARD

	var gyro_yaw = 0.0
	var gyro_pitch = 0.0
	if gyro_pov:
		var g = Input.get_gravity()
		if g.length() > 1.0:
			gyro_yaw = clamp(- g.x * 0.08, - 0.85, 0.85)
			gyro_pitch = clamp((g.z + 5.0) * 0.06, - 0.35, 0.65)

	var preset_dist = [6.85, 5.2, 13.5, 0.25][cam_preset]
	var preset_height = [3.0, 1.55, 10.2, 1.35][cam_preset]
	var preset_fov = [63.0, 68.0, 56.0, 74.0][cam_preset]

	var speed_ratio = clamp(abs(c.v) / 90.0, 0.0, 1.0)
	var boost_fov = 6.0 if c.boost_left > 0.0 else 0.0
	scene.camera.fov = lerp(scene.camera.fov, preset_fov + speed_ratio * 12.5 + boost_fov, 1.0 if immediate else min(1.0, dt * 6.0))

	if cam_preset == 3 and abs(cam_yaw) < 0.05 and abs(cam_pitch) < 0.05:
		var eye = p + horizontal * 0.55 + Vector3.UP * preset_height
		var target = p + horizontal * 18.0 + Vector3.UP * (1.25 + clamp(f.y * 4.0, - 1.2, 1.5))
		var blend = 1.0 if immediate or not cam_set else 1.0 - exp(- 16.0 * dt)
		scene.camera.translation = scene.camera.translation.linear_interpolate(eye, blend)
		scene.camera.look_at(target, Vector3.UP)
		cam_set = true
		return

	var total_yaw = cam_yaw + gyro_yaw
	var total_pitch = clamp(cam_pitch + gyro_pitch, - 0.22, 1.22)
	var base_dist = (preset_dist + abs(c.v) * 0.023) * cam_zoom
	var base_dir = (- horizontal).rotated(Vector3.UP, total_yaw)
	var pitch_h = max(1.0, base_dist * cos(total_pitch))
	var pitch_y = preset_height + abs(c.v) * 0.008 + base_dist * sin(total_pitch)
	var eye = p + base_dir * pitch_h + Vector3.UP * pitch_y
	eye.y = max(eye.y, sim.track.drive_surface(c.s, c.lane) + 1.2)
	var look_ahead = horizontal * (7.0 + abs(c.v) * 0.035) * max(0.0, 1.0 - abs(total_yaw) * 0.85)
	var target = p + look_ahead + Vector3.UP * (1.05 + clamp(f.y * 3.0, - 0.6, 0.7))
	if f.y > 0.04: target.y += 0.44
	var blend = 1.0 if immediate or not cam_set or scene.camera.translation.distance_to(eye) > 22.0 else 1.0 - exp(- 11.5 * dt)
	scene.camera.translation = scene.camera.translation.linear_interpolate(eye, blend)
	scene.camera.look_at(target, Vector3.UP)
	cam_set = true

func action(cmd):
	if loading: return
	var num_cars = Catalog.CARS.size()
	var num_maps = Catalog.MAPS.size()
	if cmd == "mute":
		if muted():
			radio.music = before_mute[0]
			radio.effects = before_mute[1]
		else:
			before_mute = [radio.music, radio.effects]
			radio.music = 0
			radio.effects = 0
		save_prefs()
		show_page(page)
	elif cmd in ["solo", "host_setup", "garage"]:
		setup_host = cmd == "host_setup"
		garage_only = cmd == "garage"
		menu_tab = "vehicle" if garage_only else "map"
		notice = ""
		show_page("setup")
	elif cmd == "exit":
		get_tree().quit()
	elif cmd == "orbit":
		orbit_auto = not orbit_auto
		ui.rebuild(page)
	elif cmd == "favorite":
		if car_id in favorite_cars: favorite_cars.erase(car_id)
		else: favorite_cars.append(car_id)
		save_prefs()
		ui.rebuild(page)
	elif cmd == "network":
		notice = ""
		show_page("network")
	elif cmd == "upgrade":
		var level = upgrade_level(car_id)
		var fee = upgrade_price(car_id)
		if not car_id in owned or level >= Catalog.MAX_UPGRADE or gold < fee: return
		gold -= fee
		upgrades[str(car_id)] = level + 1
		save_prefs()
		ui.rebuild(page)
	elif cmd == "buy":
		if car_id in owned: return
		var amount = price(car_id)
		if premium(car_id):
			if diamonds < amount: return
			diamonds -= amount
		else:
			if gold < amount: return
			gold -= amount
		owned.append(car_id)
		save_prefs()
		ui.rebuild("setup")
	elif cmd == "launch":
		if not car_id in owned: return
		save_prefs()
		if setup_host:
			if link.host(map_id, car_id) == OK: show_page("lobby")
			else:
				notice = "Couldn’t open the room. Check Wi-Fi and try again."
				show_page("network")
		else:
			link.clear_room()
			start_race(map_id, [car_id, (car_id + 1) % num_cars, (car_id + 2) % num_cars, (car_id + 3) % num_cars])
	elif cmd == "tab_map" or cmd == "tab_vehicle":
		menu_tab = "map" if cmd == "tab_map" else "vehicle"
		hero_camera()
		ui.rebuild("setup")
	elif cmd.begins_with("select_map:"):
		map_id = int(clamp(int(cmd.split(":")[1]), 0, num_maps - 1))
		save_prefs()
		show_page("setup")
	elif cmd.begins_with("select_car:"):
		car_id = int(clamp(int(cmd.split(":")[1]), 0, num_cars - 1))
		menu_tab = "vehicle"
		save_prefs()
		if menu_cache.has(car_id):
			select_menu_vehicle()
			show_page("setup")
		else: load_menu_vehicle()
	elif cmd in ["car+", "car-", "map+", "map-"]:
		var delta = 1 if cmd.ends_with("+") else - 1
		if cmd.begins_with("car"): car_id = posmod(car_id + delta, num_cars)
		else: map_id = posmod(map_id + delta, num_maps)
		save_prefs()
		menu_scene()
		show_page("setup")
	elif cmd in ["lobby_car+", "lobby_car-"]:
		car_id = posmod(car_id + (1 if cmd.ends_with("+") else - 1), num_cars)
		while not car_id in owned: car_id = posmod(car_id + (1 if cmd.ends_with("+") else -1), num_cars)
		link.set_car(car_id)
		save_prefs()
		show_page(page)
	elif cmd == "browse":
		notice = ""
		link.browse()
		show_page("join")
	elif cmd.begins_with("ip:") or cmd == "join_ip":
		if link.role == "joining": return
		if cmd.begins_with("ip:"): ip_text = cmd.substr(3)
		ip_text = ip_text.strip_edges()
		if not car_id in owned: car_id = owned[0]
		if link.join_room(ip_text, car_id) == OK: notice = "Connecting…"
		else: notice = "Enter the host’s local IP address."
		show_page("join")
	elif cmd == "start_wifi": link.start_race()
	elif cmd == "settings":
		previous_settings = page
		show_page("settings")
	elif cmd.begins_with("quality:"):
		var q = int(cmd.split(":")[1])
		if q != quality:
			quality = q
			resize()
			if sim == null: menu_scene()
			else:
				spawn_visuals(sim.track, session_types)

				scene.advance(sim.cars[local_slot].s, true)
				sim.attach(scene,objects,link.role != "guest")
				sim.set_paused(link.role=="offline" and page!="race")
				for i in range(4): objects[i].physical_pose(sim.track,sim.cars[i],0.0,sim.bodies[i] if sim.bodies.size()==4 else null)
				scene.camera.fov = 63
				follow_camera(1, true)
			save_prefs()
		show_page("settings")
	elif cmd.begins_with("fps:"):
		cap = int(cmd.split(":")[1])
		Engine.target_fps = Catalog.CAPS[cap]
		save_prefs()
		show_page("settings")
	elif cmd == "gyro":
		gyro_pov = not gyro_pov
		save_prefs()
		show_page("settings")
	elif cmd == "cam_preset":
		cam_preset = (cam_preset + 1) % 4
		cam_yaw = 0.0
		cam_pitch = 0.0
		cam_zoom = 1.0
	elif cmd == "cam_reset":
		cam_yaw = 0.0
		cam_pitch = 0.0
		cam_zoom = 1.0
		menu_yaw = 0.0
		menu_pitch = 0.0
		menu_zoom = 1.0
	elif cmd == "recover" and sim != null: recovery = true
	elif cmd == "pause" and page == "race":
		radio.duck = true
		show_page("pause")
	elif cmd == "resume":
		radio.duck = false
		show_page("race")
	elif cmd == "leave" or cmd == "again":
		var repeat = cmd == "again" and link.role == "offline"
		link.clear_room()
		if repeat:
			setup_host = false
			menu_scene()
			show_page("setup")
		else:
			menu_scene()
			show_page("home")
	elif cmd == "back":
		match page:
			"settings": show_page(previous_settings)
			"race": action("pause")
			"pause": action("resume")
			"results": action("leave")
			"setup": show_page("network" if setup_host else "home")
			"lobby", "join":
				link.clear_room()
				notice = ""
				menu_scene()
				show_page("network")
			"network": show_page("home")
			"home": get_tree().quit()

func lobby_changed():
	if page in ["setup", "join", "lobby"] and link.role in ["guest", "host"]:
		if link.role == "guest": save_prefs()
		show_page("lobby")

func nearby_changed():
	if page == "join" and (ui.input_ip == null or not ui.input_ip.has_focus()): show_page("join")

func closed(reason):
	notice = reason
	if sim != null: menu_scene()
	show_page("network")

func volume(key, value):
	if key == "music": radio.music = value
	else: radio.effects = value
	save_prefs()

func muted(): return radio.music <= 0.001 and radio.effects <= 0.001

func driver_name(i):
	if i == local_slot: return "YOU"
	return link.names[i] if link.role != "offline" else Catalog.DRIVERS[i]

func time_string(sec):
	var cent = int(round(max(0.0, sec) * 100))
	return "%d:%02d.%02d" % [int(cent / 6000), int(cent / 100) % 60, cent % 100]

func locate_touch(index, pos, down):
	touches.erase(index)
	if not down: return false
	for name in ui.touch_zones:
		if ui.touch_zones[name].has_point(pos):
			touches[index] = name
			return true
	return false

func _wheel_angle(pos):
	var d = pos - ui.wheel_center
	return atan2(d.y, d.x)

func _input(event):
	if loading: return
	if page in ["home", "setup"]:
		if event is InputEventMouseButton or event is InputEventScreenTouch: orbit_idle = 0.0
		if event is InputEventScreenTouch:
			if event.pressed and drag_touch_id == - 99:
				drag_touch_id = event.index
				last_drag_pos = event.position
			elif not event.pressed and event.index == drag_touch_id:
				drag_touch_id = - 99
		elif event is InputEventScreenDrag and event.index == drag_touch_id:
			var d = event.position - last_drag_pos
			last_drag_pos = event.position
			menu_yaw -= d.x * 0.007
			menu_pitch = clamp(menu_pitch + d.y * 0.005, - 0.22, 0.95)
		elif event is InputEventMouseButton:
			if event.button_index == BUTTON_LEFT or event.button_index == BUTTON_RIGHT:
				drag_mouse = event.pressed and (event.button_index == BUTTON_RIGHT or event.position.x > get_viewport().get_visible_rect().size.x * 0.44)
				last_drag_pos = event.position
			elif event.button_index == BUTTON_WHEEL_UP and event.pressed:
				menu_zoom = clamp(menu_zoom - 0.08, 0.55, 1.8)
			elif event.button_index == BUTTON_WHEEL_DOWN and event.pressed:
				menu_zoom = clamp(menu_zoom + 0.08, 0.55, 1.8)
		elif event is InputEventMouseMotion and drag_mouse:
			var d = event.relative
			menu_yaw -= d.x * 0.007
			menu_pitch = clamp(menu_pitch + d.y * 0.005, - 0.22, 0.95)
		return

	if page != "race": return
	if event is InputEventMouseButton:
		if event.button_index == BUTTON_RIGHT:
			drag_mouse = event.pressed
		elif event.button_index == BUTTON_WHEEL_UP and event.pressed:
			cam_zoom = clamp(cam_zoom - 0.08, 0.60, 1.85)
		elif event.button_index == BUTTON_WHEEL_DOWN and event.pressed:
			cam_zoom = clamp(cam_zoom + 0.08, 0.60, 1.85)
	elif event is InputEventMouseMotion and drag_mouse:
		cam_yaw -= event.relative.x * 0.008
		cam_pitch = clamp(cam_pitch + event.relative.y * 0.006, - 0.22, 1.22)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.scancode == KEY_SPACE: boost_request = true
		elif event.scancode == KEY_R: recovery = true
		elif event.scancode == KEY_C: action("cam_preset")
		elif event.scancode == KEY_V: action("cam_reset")

func _unhandled_key_input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.scancode == KEY_F3:
		physics_debug = not physics_debug
		physics_debug_label.visible = physics_debug and page=="race"
		get_tree().set_input_as_handled()
		return
	if event.pressed and not event.echo and event.scancode == KEY_F11:
		OS.window_fullscreen = not OS.window_fullscreen
		get_tree().set_input_as_handled()
		return
	if event.pressed and not event.echo and event.scancode == KEY_ESCAPE:
		get_tree().set_input_as_handled()
		action("back")

func _notification(what):
	if ui == null: return
	if what == MainLoop.NOTIFICATION_WM_GO_BACK_REQUEST: action("back")
	if what == MainLoop.NOTIFICATION_WM_FOCUS_OUT:
		touches.clear()
		mouse_down = false
		drag_touch_id = - 99
		drag_mouse = false
		wheel_touch_id = - 99
		wheel_mouse = false
		if page == "race" and link.role == "offline": action("pause")


func update_physics_debug():
	if sim == null: return
	var c = sim.cars[local_slot]
	var lines = ["PHYSICS DEBUG [F3]", "FPS %d | %.1f km/h | gear %d | RPM %.0f" % [Engine.get_frames_per_second(),c.v*3.6,c.gear,c.rpm*7100.0], "Physics %.2f ms | progress %.1f | CP %d" % [Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,c.s,c.checkpoint]]
	if sim.bodies.size()==4 and is_instance_valid(sim.bodies[local_slot]):
		var b=sim.bodies[local_slot]
		lines.append("Velocity "+str(b.linear_velocity)+" | RPM "+str(int(b.motor_rpm)))
		for i in range(b.wheel_array.size()):
			var w=b.wheel_array[i]
			lines.append("W%d contact %s | compression %.3f | slip %.2f | steer %.1f deg" % [i+1,str(w.is_colliding()),w.spring_length-w.spring_current_length,w.slip_vector.length(),rad2deg(w.rotation.y)])
	physics_debug_label.text = "\n".join(PoolStringArray(lines))
