extends Control
const Catalog = preload("res://scripts/catalog.gd")
const Glyph = preload("res://scripts/glyph.gd")
const Course = preload("res://scripts/course.gd")
const INK = Color("f1f6ff")
const MUTED = Color("a4b7cf")
const AMBER = Color("45f0cf")
const CYAN = Color("66ffe1")
const DARK = Color("081524")

var app
var page = ""
var fonts = {}
var labels = {}
var touch_zones = {}
var press = {}
var input_ip
var bars = {}
var hud_text = {}
var last_size = Vector2()
var wheel_node
var wheel_center = Vector2()
var wheel_rect = Rect2()
var wheel_tex
var spinner = 0.0
var fade = 1.0

func _ready():
	set_anchors_and_margins_preset(Control.PRESET_WIDE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func ft(size, face = "body"):
	var key = face + str(size)
	if not fonts.has(key):
		var f = DynamicFont.new()
		f.font_data = load("res://assets/font/" + {"title": "BarlowCondensed-BoldItalic", "label": "BarlowCondensed-SemiBold", "body": "Barlow-Medium"}[face] + ".ttf")
		f.size = size
		f.use_filter = true
		fonts[key] = f
	return fonts[key]

func at(c, x, y, w, h):
	c.rect_position = Vector2(x, y)
	c.rect_size = Vector2(w, h)
	add_child(c)
	return c

func panel(x, y, w, h, color):
	var p = ColorRect.new()
	p.color = color
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return at(p, x, y, w, h)

func label(value, x, y, w, h, size = 22, face = "body", tint = INK, align = 0):
	var l = Label.new()
	l.text = str(value)
	l.add_font_override("font", ft(size, face))
	l.add_color_override("font_color", tint)
	l.align = align
	l.valign = Label.VALIGN_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return at(l, x, y, w, h)

func glyph(name, x, y, w, h, color = INK, parent = null):
	var g = Glyph.new()
	g.kind = name
	g.ink = color
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent == null: return at(g, x, y, w, h)
	parent.add_child(g)
	g.rect_position = Vector2(x, y)
	g.rect_size = Vector2(w, h)
	return g

func style(bg, stroke = Color(0, 0, 0, 0), width = 0):
	var s = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = stroke
	s.set_border_width_all(width)
	s.set_corner_radius_all(8)
	return s

func button(text, x, y, w, h, action, variant = "dark", icon = ""):
	var b = Button.new()
	var primary = variant == "primary"
	var base = AMBER if primary else Color(0.075, 0.115, 0.185, 0.96)
	if variant == "chosen": base = Color("16534f")
	var border = Color(0.53, 0.70, 0.90, 0.32)
	b.add_stylebox_override("normal", style(base, border, 0 if primary else 1))
	b.add_stylebox_override("hover", style(base.lightened(0.13), AMBER, 1))
	b.add_stylebox_override("pressed", style(base.darkened(0.15), AMBER, 2))
	var focus = style(Color.transparent, INK, 2)
	focus.draw_center = false
	b.add_stylebox_override("focus", focus)
	var fg = DARK if primary else INK
	b.text = text
	b.add_font_override("font", ft(24 if h > 54 else 20, "label"))
	for n in ["font_color", "font_color_hover", "font_color_pressed", "font_color_focus"]: b.add_color_override(n, fg)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	at(b, x, y, w, h)
	if icon != "":
		var sz = 27 if h < 55 else 31
		if text != "":
			b.text = "      " + text
			var length = ft(24 if h > 54 else 20, "label").get_string_size(text).x
			glyph(icon, (w - length - sz - 8) * 0.5, (h - sz) * 0.5, sz, sz, fg, b)
		else: glyph(icon, (w - sz) * 0.5, (h - sz) * 0.5, sz, sz, fg, b)
	b.connect("pressed", self, "_act", [action])
	return b

func _act(action):
	app.action(action)

func title(text, x, y, w):
	label(text, x, y, w, 68, 56, "title")

func eyebrow(text, x, y, w):
	label(text, x, y, w, 25, 17, "label", AMBER)

func brand(x, y):
	glyph("mark", x, y - 3, 49, 42, AMBER)
	label("SUMMIT RIVALS", x + 54, y, 180, 36, 25, "title")

func nav(title_text, w):
	button("", 44, 26, 52, 44, "back", "dark", "back")
	label(title_text, 110, 28, w - 260, 40, 24, "label")
	button("", w - 98, 26, 54, 44, "settings", "dark", "settings")

func select_line(x, y, w, kicker, value, dec, inc):
	eyebrow(kicker, x, y, w)
	label(value, x, y + 23, w - 113, 49, 35, "title")
	button("", x + w - 104, y + 18, 46, 46, dec, "dark", "left")
	button("", x + w - 50, y + 18, 46, 46, inc, "dark", "right")
	panel(x, y + 76, w, 1, Color(1, 1, 1, 0.19))

func stat_bar(x, y, w, name, ratio, val_text):
	label(name, x, y, 96, 22, 16, "label", MUTED)
	label(val_text, x + w - 88, y, 88, 22, 16, "label", INK, 2)
	panel(x, y + 24, w, 5, Color(1, 1, 1, 0.16))
	panel(x, y + 24, max(4, w * clamp(ratio, 0.0, 1.0)), 5, AMBER)

func slider_line(name, key, x, y, w, setting):
	label(name, x, y, 155, 37, 22, "body")
	var s = HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.value = round(setting * 100)
	at(s, x + 177, y + 3, w - 248, 32)
	labels[key] = label(str(int(s.value)) + "%", x + w - 66, y, 66, 39, 24, "label", INK, 2)
	s.connect("value_changed", self, "_volume", [key])

func _volume(value, key):
	app.volume(key, value / 100.0)
	labels[key].text = str(int(value)) + "%"

func rebuild(p):
	if page != p:
		fade = 0.0 if p != "loading" else 1.0
		modulate.a = fade
	page = p
	for c in get_children():
		remove_child(c)
		c.queue_free()
	labels = {}
	touch_zones = {}
	press = {}
	input_ip = null
	wheel_node = null
	bars = {}
	hud_text = {}
	var w = rect_size.x
	var h = rect_size.y
	var x = 54.0
	last_size = rect_size
	update()
	match page:
		"loading":
			brand(x, 34)
			label("V30  /  NIGHT GARAGE", w-300, 36, 245, 35, 20, "label", MUTED, 2)
			var lx = w*0.12
			var lw = w*0.76
			var ly = h*0.34
			eyebrow("SUMMIT RIVALS  /  PERFORMANCE FIRST", lx, ly-45, lw)
			label(app.load_title, lx, ly, lw, 88, 65, "title")
			labels.load_status = label(app.load_status, lx, ly+108, lw-110, 42, 25, "body", MUTED)
			labels.load_step = label("", lx+lw-120, ly+108, 120, 42, 27, "label", CYAN, 2)
			panel(lx, ly+165, lw, 9, Color("273b54"))
			bars.load = panel(lx, ly+165, 1, 9, CYAN)
			bars.load_width = lw
			label("A ACCELERATES  /  Z BRAKES AND REVERSES", lx, h-106, lw, 38, 20, "label", MUTED)
			label("Loading only the assets required for this session", lx, h-64, lw, 32, 18, "body", MUTED)
			loading_update()
		"home":
			brand(x, 30)
			label("V30  /  NIGHT GARAGE", x+238, 31, 240, 35, 19, "label", MUTED)
			button("", w-169, 29, 50, 47, "mute", "dark", "mute" if app.muted() else "sound")
			button("", w-110, 29, 55, 47, "settings", "dark", "settings")
			var mid = h*0.20
			eyebrow("THE ROAD IS YOURS", x, mid, 350)
			label("SUMMIT", x-4, mid+17, 470, 87, 89, "title")
			label("RIVALS", x-4, mid+84, 470, 92, 96, "title", AMBER)
			label("17 circuits  /  20 vehicles  /  4 racers", x, mid+177, 435, 30, 21, "body", MUTED)
			var bw = min(360.0,w*0.34)
			button("QUICK RACE", x, mid+221, bw, 62, "solo", "primary", "flag")
			button("GARAGE", x, mid+295, bw, 53, "garage")
			button("LAN MULTIPLAYER", x, mid+359, bw, 53, "network", "dark", "wifi")
			button("EXIT GAME", x, mid+423, bw, 43, "exit")
			panel(x, h-75, w-2*x, 1, Color(0.53,0.7,0.9,0.38))
			label(Catalog.CARS[app.car_id][1]+"  /  "+Catalog.CARS[app.car_id][0], x, h-64, w*0.52, 42, 22, "label")
			label(app.wallet(), w-430, h-64, 375, 42, 20, "label", MUTED, 2)
		"setup":
			var is_map = app.menu_tab == "map"
			nav("SUMMIT GARAGE" if app.garage_only else "RACE SETUP", w)
			var left_w = min(472.0, w*0.43)
			panel(25, 80, left_w+30, h-110, Color(0.035,0.06,0.105,0.95))
			var tab_w = (left_w-12.0)/2.0
			button("TRACKS", x, 92, tab_w, 49, "tab_map", "primary" if is_map else "dark")
			button("GARAGE", x+tab_w+12, 92, tab_w, 49, "tab_vehicle", "primary" if not is_map else "dark")
			var entries = Catalog.MAPS if is_map else Catalog.CARS
			var row_count = int(ceil(entries.size()/2.0))
			var card_h = min(56.0,(h-226.0)/max(1,row_count)-5.0)
			var cell_w = (left_w-12.0)/2.0
			var selected = app.map_id if is_map else app.car_id
			for i in range(entries.size()):
				var bx = x+(i%2)*(cell_w+12)
				var by = 155+int(i/2)*(card_h+5)
				var cmd = ("select_map:" if is_map else "select_car:")+str(i)
				var name = entries[i][0]
				if not is_map and i in app.favorite_cars: name = "* "+name
				var tile = button(name,bx,by,cell_w,card_h-2,cmd,"chosen" if i==selected else "dark")
				tile.add_font_override("font",ft(16,"label"))
				tile.clip_text = true
				if i==selected: panel(bx,by+2,3,card_h-6,CYAN)
			var px = left_w+96.0
			var pw = w-px-46.0
			panel(px, 93, pw, 93, Color(0.025,0.044,0.083,0.90))
			eyebrow(("TRACK OVERVIEW" if is_map else "GARAGE  /  LIVE PREVIEW")+"  /  %02d OF %02d" % [selected+1,entries.size()],px+16,98,pw-32)
			label(entries[selected][0],px+16,122,pw-32,51,41,"title")
			if is_map:
				var m = entries[selected]
				panel(px,196,pw,h-326,Color(0.035,0.065,0.115,0.96))
				route_preview(selected,Rect2(px+35,210,pw-70,h-394))
				label("START  /  ROUTE SCHEMATIC  /  FINISH",px+15,h-180,pw-30,25,17,"label",CYAN,1)
				label(m[1]+"   /   %.2f KM" % (m[2]/1000.0),px+15,h-151,pw-30,38,23,"label",INK,1)
			else:
				var action_w = (pw-16.0)/3.0
				button("AUTO ORBIT ON" if app.orbit_auto else "AUTO ORBIT OFF",px,196,action_w,37,"orbit")
				button("RESET VIEW",px+action_w+8,196,action_w,37,"cam_reset")
				button("FAVORITED" if selected in app.favorite_cars else "FAVORITE",px+2*(action_w+8),196,action_w,37,"favorite","chosen" if selected in app.favorite_cars else "dark")
				var car = entries[selected]
				var tune=app.upgrade_level(selected)
				var top_speed=car[3]*(1.0+Catalog.UPGRADE_SPEED*tune)
				var acceleration=car[2]*(1.0+Catalog.UPGRADE_ACCEL*tune)
				var grip=car[4]*(1.0+Catalog.UPGRADE_GRIP*tune)
				if selected in app.owned:
					var level=app.upgrade_level(selected)
					if level==Catalog.MAX_UPGRADE:
						label("UPGRADES MAX",px,240,pw,42,21,"label",CYAN,1)
					else:
						var affordable=app.gold>=app.upgrade_price(selected)
						button("UPGRADE %d/%d  •  %d GOLD" % [level,Catalog.MAX_UPGRADE,app.upgrade_price(selected)],px,240,pw,42,"upgrade","primary" if affordable else "dark")
				panel(px,h-241,pw,138,Color(0.025,0.044,0.083,0.92))
				label(car[1]+"  /  DRAG TO ORBIT  /  SCROLL TO ZOOM",px+15,h-239,pw-30,26,18,"label",CYAN)
				stat_bar(px+15,h-207,pw-30,"TOP SPEED",top_speed/104.0,str(round(top_speed*3.6))+" KM/H")
				stat_bar(px+15,h-174,pw-30,"ACCELERATION",acceleration/22.0,"%.1f M/S²" % acceleration)
				stat_bar(px+15,h-141,pw-30,"GRIP",grip/1.5,"%.2f" % grip)
			label(app.wallet(),x,h-75,left_w,42,20,"label",INK)
			if app.car_id in app.owned:
				button("CREATE ROOM" if app.setup_host else "START RACE",w-300,h-90,252,60,"launch","primary")
			else:
				var affordable = (app.diamonds if app.premium(app.car_id) else app.gold)>=app.price(app.car_id)
				button(("BUY  " if affordable else "NEED  ")+app.cost_label(app.car_id),w-300,h-90,252,60,"buy","primary" if affordable else "dark")
		"network", "join", "lobby", "settings", "pause", "results":
			var cw = min(w - 88, 690)
			var lx = (w - cw) / 2
			if page == "settings": cw = min(w - 88, 740); lx = (w - cw) / 2
			var by = max(30.0, (h - 620) * 0.45)
			panel(lx - 28, by, cw + 56, min(650, h - by * 2), Color(0.035, 0.065, 0.115, 0.97))
			panel(lx - 28, by, 5, 74, AMBER)
			button("", lx + 4, by + 20, 45, 42, "back", "dark", "back")
			label({"network": "LOCAL MULTIPLAYER", "join": "JOIN A ROOM", "lobby": "PADDOCK", "settings": "PREFERENCES", "pause": "RACE MENU", "results": "FINISH LINE"}[page], lx + 62, by + 21, cw - 73, 39, 22, "label", MUTED)
			if page == "network":
				title("WI-FI RACE", lx, by + 93, cw)
				label("Connect to the same Wi-Fi or phone hotspot.", lx, by + 171, cw, 42, 24)
				button("HOST RACE", lx, by + 255, cw, 66, "host_setup", "primary", "flag")
				button("JOIN RACE", lx, by + 338, cw, 66, "browse", "dark", "wifi")
				label("Open grid places are filled by computer drivers.", lx, by + 452, cw, 42, 21, "body", MUTED)
				if app.notice != "": label(app.notice, lx, by + 523, cw, 56, 20, "body", AMBER)
			elif page == "join":
				title("JOIN A RACE", lx, by + 74, cw)
				eyebrow("HOST ADDRESS", lx, by + 164, cw)
				input_ip = LineEdit.new()
				input_ip.placeholder_text = "e.g. 192.168.1.4"
				input_ip.text = app.ip_text
				input_ip.max_length = 45
				input_ip.add_font_override("font", ft(25))
				input_ip.add_stylebox_override("normal", style(Color("1c314b"), Color("53739a"), 1))
				at(input_ip, lx, by + 196, cw - 144, 54)
				input_ip.connect("text_changed", self, "_ip_changed")
				input_ip.connect("text_entered", self, "_ip_enter")
				button("JOIN", lx + cw - 129, by + 196, 129, 54, "join_ip", "primary")
				select_line(lx, by + 280, cw, "YOUR VEHICLE", Catalog.CARS[app.car_id][0], "lobby_car-", "lobby_car+")
				eyebrow("NEARBY HOSTS", lx, by + 388, cw)
				var row = 0
				for ip in app.link.found:
					if row >= 2: break
					var info = app.link.found[ip]
					button("%s    •    %s    •    %d/4" % [ip, Catalog.MAPS[int(info[0])][0], int(info[1])], lx, by + 421 + 49 * row, cw, 44, "ip:" + ip)
					row += 1
				if row == 0: label("Searching on Wi-Fi… You can also enter the host’s address.", lx, by + 422, cw, 51, 21, "body", MUTED)
				label(app.notice, lx, by + 530, cw, 54, 20, "body", AMBER)
			elif page == "lobby":
				title("STARTING GRID", lx, by + 70, cw)
				var ips = app.link.addresses()
				var host_address = PoolStringArray(ips).join("  /  ") if not ips.empty() else "Wi-Fi unavailable"
				label("Host address    " + host_address if app.link.role == "host" else "Connected to host    " + app.ip_text, lx, by + 144, cw, 34, 22, "body", MUTED)
				eyebrow(Catalog.MAPS[app.link.map_id][0].to_upper(), lx, by + 191, cw)
				for i in range(4):
					var ry = by + 227 + i * 39
					panel(lx, ry + 35, cw, 1, Color(1, 1, 1, 0.12))
					label("%02d" % (i + 1), lx, ry, 46, 33, 22, "title", AMBER)
					label("YOU" if i == app.link.my_slot else app.link.names[i], lx + 59, ry, cw * 0.43, 33, 21, "label")
					label(Catalog.CARS[app.link.selected[i]][0], lx + cw * 0.52, ry, cw * 0.45, 33, 22, "body", INK, 2)
				select_line(lx, by + 406, cw, "YOUR VEHICLE", Catalog.CARS[app.car_id][0], "lobby_car-", "lobby_car+")
				if app.link.role == "host": button("START RACE", lx, by + 522, cw, 62, "start_wifi", "primary", "flag")
				else: label("Waiting for the host to start…", lx, by + 523, cw, 57, 25, "label", AMBER, 1)
			elif page == "settings":
				title("SETTINGS", lx, by + 64, cw)
				eyebrow("GRAPHICS QUALITY", lx, by + 145, cw)
				for i in range(4):
					var wid = (cw - 24) / 4
					button(Catalog.QUALITIES[i], lx + i * (wid + 8), by + 174, wid, 46, "quality:" + str(i), "chosen" if app.quality == i else "dark")
				eyebrow("FRAME RATE LIMIT", lx, by + 236, cw)
				for i in range(4):
					var wid = (cw - 24) / 4
					button(str(Catalog.CAPS[i]) + " FPS", lx + i * (wid + 8), by + 265, wid, 46, "fps:" + str(i), "chosen" if app.cap == i else "dark")
				eyebrow("DESKTOP CAMERA", lx, by + 324, cw)
				label("RIGHT MOUSE DRAG  /  SCROLL TO ZOOM", lx, by + 352, cw, 44, 20, "label", INK)
				slider_line("Music", "music", lx, by + 414, cw, app.radio.music)
				slider_line("Engine & effects", "effects", lx, by + 468, cw, app.radio.effects)
				button("DONE", lx, by + 536, cw, 52, "back", "primary")
			elif page == "pause":
				title("RACE MENU", lx, by + 87, cw)
				label("Race paused" if app.link.role == "offline" else "The Wi-Fi race is still running.", lx, by + 156, cw, 40, 23, "body", MUTED)
				button("RESUME", lx, by + 233, cw, 62, "resume", "primary")
				button("SETTINGS", lx, by + 313, cw, 62, "settings")
				button("LEAVE RACE", lx, by + 393, cw, 62, "leave")
			else:
				var rank = app.sim.order()
				var mine = app.sim.cars[app.local_slot]
				var win = rank[0] == app.local_slot and mine.time >= 0
				title("SUMMIT VICTORY" if win else "RACE RESULTS", lx, by + 74, cw)
				label(Catalog.MAPS[app.map_id][0], lx, by + 145, cw, 38, 25, "body", MUTED)
				for j in range(4):
					var i = rank[j]
					var c = app.sim.cars[i]
					var y = by + 207 + j * 58
					panel(lx, y, cw, 53, Color(0.13, 0.32, 0.55, 0.85) if i == app.local_slot else Color(0.09, 0.15, 0.24, 0.9))
					label("%02d" % (j + 1), lx + 14, y, 47, 51, 30, "title", AMBER)
					label(app.driver_name(i), lx + 71, y, 185, 51, 23, "label")
					label(Catalog.CARS[c.type][0], lx + cw * 0.4, y, cw * 0.35, 51, 21, "body", MUTED)
					label(app.time_string(c.time) if c.time >= 0 else "DNF", lx + cw * 0.75, y, cw * 0.22, 51, 23, "label", INK, 2)
				label(app.reward, lx, by+441,cw,38,22,"label",AMBER)
				button("RACE AGAIN" if app.link.role == "offline" else "MAIN MENU", lx, by + 489, cw, 59, "again", "primary", "flag")
		"race": race_hud(w, h)

func _ip_changed(value): app.ip_text = value
func _ip_enter(_value): app.action("join_ip")

func zone(key, x, y, w, h, text, icon, variant = "dark"):
	var rect = Rect2(x, y, w, h)
	touch_zones[key] = rect
	var color = Color(0.85, 0.34, 0.1, 0.88) if variant == "gas" else (Color(0.08, 0.56, 0.82, 0.86) if variant == "boost" else Color(0.065, 0.092, 0.081, 0.82))
	bars[key] = panel(x, y, w, h, color)
	panel(x, y, w, 3, CYAN if variant == "boost" else Color(1, 1, 1, 0.58))
	if icon != "": glyph(icon, x + (w - 40) * 0.5, y + (h - 40) * 0.5, 40, 40)
	else: label(text, x, y, w, h, 30, "title", INK, 1)

func race_hud(w, h):
	# Desktop-only race HUD: non-interactive keyboard legend.
	panel(28, 25, 254, 220, Color(0.035, 0.065, 0.115, 0.66))
	panel(28, 25, 3, 220, CYAN)
	eyebrow("PC CONTROLS", 43, 29, 220)
	var rows = [["A", "Accelerate"], ["Z", "Brake / reverse"], ["LEFT / RIGHT", "Steer"], ["SPACE", "Nitro"], ["Z + LEFT / RIGHT", "Drift"], ["R", "Recover car"], ["C / V", "Camera / reset"], ["RMB + DRAG", "Look around"], ["SCROLL / ESC", "Zoom / pause"]]
	for i in range(rows.size()):
		label(rows[i][0], 43, 53 + i * 21, 130, 21, 15, "label", INK)
		label(rows[i][1], 174, 53 + i * 21, 104, 21, 15, "body", MUTED)
	panel(w - 183, 25, 155, 77, Color(0.035, 0.065, 0.115, 0.82))
	panel(w - 183, 25, 4, 77, AMBER)
	eyebrow("POSITION", w - 168, 30, 129)
	labels.rank = label("1 / 4", w - 169, 48, 130, 49, 39, "title")
	var bw = min(360, w * 0.29)
	var cx = w / 2 - bw / 2
	panel(cx - 13, 25, bw + 26, 54, Color(0.035, 0.065, 0.115, 0.82))
	labels.route = label(Catalog.MAPS[app.map_id][0].to_upper(), cx, 27, bw * 0.72, 30, 19, "label")
	labels.dist = label("", cx + bw * 0.6, 27, bw * 0.4, 30, 19, "label", INK, 2)
	panel(cx, 62, bw, 4, Color(0.78, 0.82, 0.76, 0.34))
	bars.progress = panel(cx, 62, 1, 4, AMBER)
	bars["bw"] = bw
	panel(w * 0.5 - 94, h - 128, 188, 106, Color(0.035, 0.065, 0.115, 0.82))
	labels.speed = label("0", w * 0.5 - 86, h - 124, 102, 68, 58, "title", INK, 2)
	label("KM/H", w * 0.5 + 24, h - 90, 58, 29, 18, "label", MUTED)
	panel(w*0.5-76,h-50,152,5,Color("273b54"))
	bars.rpm = panel(w*0.5-76,h-50,1,5,CYAN)
	labels.rpm = label("ENGINE",w*0.5-76,h-45,152,20,14,"label",MUTED,1)
	panel(w - 270, h - 112, 240, 90, Color(0.025, 0.045, 0.07, 0.83))
	labels.nitro = label("NITRO READY", w - 254, h - 108, 208, 36, 25, "label", CYAN)
	panel(w - 254, h - 64, 208, 10, Color(0.16, 0.28, 0.38, 0.8))
	bars.nitro = panel(w - 254, h - 64, 208, 10, CYAN)
	label("BLUE PADS AUTO-BOOST", w - 254, h - 48, 208, 22, 16, "label", MUTED)
	labels.count = label("", w / 2 - 290, h * 0.29, 580, 150, 114, "title", INK, 1)
	labels.message = label("", w / 2 - 270, h * 0.29 + 130, 540, 51, 25, "label", INK, 1)
	for key in ["count", "message"]:
		labels[key].add_color_override("font_color_shadow", Color(0.04, 0.055, 0.04, 0.82))
		labels[key].add_constant_override("shadow_offset_x", 2)
		labels[key].add_constant_override("shadow_offset_y", 3)

func hud(sim, i, pad):
	if page != "race": return
	var c = sim.cars[i]
	labels.rank.text = str(sim.order().find(i) + 1) + " / 4"
	labels.dist.text = "%.2f KM" % (max(0.0, c.s) / 1000.0)
	bars.progress.rect_size.x = max(1, bars.bw * clamp(c.s / sim.track.length_m, 0, 1))
	bars.nitro.rect_size.x = 208 * (c.boost_left / 5.0 if c.boost_left > 0.0 else float(c.nitro))
	labels.nitro.text = "BOOST  %.1f s" % c.boost_left if c.boost_left > 0.0 else ("NITRO READY" if c.nitro > 0 else "COLLECT BLUE NITRO")
	labels.speed.text = str(int(round(abs(c.v) * 3.6)))
	bars.rpm.rect_size.x = max(1,152*clamp(c.rpm,0.0,1.0))
	if wheel_node != null:
		wheel_node.rect_rotation = app.wheel_steer * 120.0
	for key in ["gas", "brake", "boost", "left", "right"]:
		if not bars.has(key): continue
		if pad.get(key, false):
			bars[key].color = CYAN.lightened(0.18) if key == "boost" else AMBER.lightened(0.14)
		else:
			if key == "gas": bars[key].color = Color(0.85, 0.34, 0.1, 0.88)
			elif key == "boost": bars[key].color = Color(0.08, 0.56, 0.82, 0.86)
			else: bars[key].color = Color(0.065, 0.092, 0.081, 0.82)
	var big = ""
	var msg = ""
	if sim.elapsed < 0:
		big = str(max(1, int(ceil(- sim.elapsed))))
		msg = "A / Z TO DRIVE  •  ARROWS TO STEER"
	elif sim.elapsed < 0.8: big = "GO!"
	elif c.time >= 0:
		big = "FINISHED"
		msg = "Waiting for the remaining drivers…"
	elif abs(c.v) < 1.0:
		for crossing in sim.track.crossings():
			if abs(c.s - crossing) < 15.0 and sim.track.crossing_closed(sim.elapsed, crossing): msg = "RAIL CROSSING / WAIT FOR TRAIN"
	elif c.drifting: msg = "DRIFT"
	elif not c.grounded: msg = "AIRBORNE  /  LANDING AHEAD"
	elif c.recover > 0.45: msg = "RECOVERING TO CHECKPOINT"
	elif c.rescues > 0 and c.lock > 0.65: msg = "BACK ON TRACK"
	labels.count.text = big
	labels.message.text = msg

func route_preview(index, bounds):
	var course = Course.new(index)
	var points = []
	var low = Vector2(1e20,1e20)
	var high = Vector2(-1e20,-1e20)
	for i in range(101):
		var p = course.plan_point(course.length_m*float(i)/100.0,0.0)
		var v = Vector2(p.x,p.z)
		points.append(v)
		low = Vector2(min(low.x,v.x),min(low.y,v.y))
		high = Vector2(max(high.x,v.x),max(high.y,v.y))
	var span = high-low
	var ratio = min(bounds.size.x/max(1.0,span.x),bounds.size.y/max(1.0,span.y))
	var fitted = PoolVector2Array()
	for p in points:
		fitted.append(bounds.position+bounds.size*0.5+(p-(low+high)*0.5)*ratio)
	var outline = Line2D.new()
	outline.width = 9
	outline.default_color = Color("244866")
	outline.points = fitted
	add_child(outline)
	var path = Line2D.new()
	path.width = 3
	path.default_color = CYAN
	path.points = fitted
	add_child(path)
	var start = fitted[0]
	var finish = fitted[fitted.size()-1]
	panel(start.x-5,start.y-5,10,10,Color("62e8a0"))
	panel(finish.x-5,finish.y-5,10,10,Color("f1f6ff"))

func loading_update():
	if page != "loading" or not labels.has("load_status"): return
	labels.load_status.text = app.load_status
	labels.load_step.text = "%d / %d" % [app.load_done,app.load_total]
	bars.load.rect_size.x = max(1,bars.load_width*float(app.load_done)/max(1,app.load_total))

func _process(dt):
	if page == "loading":
		spinner = fmod(spinner+dt*3.0,TAU)
		update()
	elif fade < 1.0:
		fade = min(1.0,fade+dt*7.5)
		modulate.a = fade

func _draw():
	var w = rect_size.x
	var h = rect_size.y
	if page == "loading":
		draw_rect(Rect2(0,0,w,h),Color("091322"))
		for i in range(8):
			var x = w*0.54+i*43.0
			draw_line(Vector2(x,0),Vector2(x-w*0.26,h),Color(0.18,0.35,0.54,0.13),2.0)
		draw_rect(Rect2(0,h-5,w,5),Color("45f0cf"))
		draw_arc(Vector2(w-85,h-95),22,spinner,spinner+PI*1.5,24,CYAN,3.0,true)
	elif page in ["home", "setup"]:
		var deep = 0.83 if page == "home" else 0.9
		var shaded = Color(0.023, 0.043, 0.078, deep)
		var clear = Color(0.023, 0.043, 0.078, 0)
		draw_polygon(PoolVector2Array([Vector2(0, 0), Vector2(w * 0.67, 0), Vector2(w * 0.67, h), Vector2(0, h)]), PoolColorArray([shaded, clear, clear, shaded]))
		var base = Color(0.023, 0.043, 0.078, 0.73)
		draw_polygon(PoolVector2Array([Vector2(0, h * 0.72), Vector2(w, h * 0.72), Vector2(w, h), Vector2(0, h)]), PoolColorArray([clear, clear, base, base]))
		draw_rect(Rect2(0, 0, w, 96), Color(0.02, 0.04, 0.08, 0.20))
	elif page != "race": draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.04, 0.08, 0.67))
