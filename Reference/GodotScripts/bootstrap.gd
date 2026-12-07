extends Node

var startup_layer
var status

func _ready():
	startup_layer = CanvasLayer.new()
	startup_layer.layer = 100
	add_child(startup_layer)
	var bg = ColorRect.new()
	bg.color = Color(0.035, 0.055, 0.08, 1)
	startup_layer.add_child(bg)
	bg.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	status = Label.new()
	status.text = "SUMMIT RIVALS | V30\nStarting game..."
	status.align = Label.ALIGN_CENTER
	status.valign = Label.VALIGN_CENTER
	status.autowrap = true
	startup_layer.add_child(status)
	status.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	call_deferred("start_game")

func start_game():
	yield(get_tree(), "idle_frame")
	print("[V30] Bootstrap started")
	var paths = [
		"res://scripts/catalog.gd",
		"res://scripts/course.gd",
		"res://scripts/world.gd",
		"res://scripts/vehicle.gd",
		"res://scripts/interface.gd",
		"res://scripts/lan.gd",
		"res://scripts/radio.gd",
		"res://scripts/showroom.gd",
		"res://scripts/srm_loader.gd",
		"res://scripts/main.gd"
	]
	for path in paths:
		print("[V30] Loading ", path)
		var script = load(path)
		if script == null or not script.can_instance():
			status.text = "STARTUP ERROR\n" + path + "\nClose the game and run START-DIAGNOSTICS.bat.\nSend the startup-log.txt file."
			push_error("Cannot instantiate startup script: " + path)
			return
	var main_script = load("res://scripts/main.gd")
	var game = main_script.new()
	if game == null:
		status.text = "STARTUP ERROR\nCould not create game node. Run START-DIAGNOSTICS.bat."
		return
	game.name = "Game"
	add_child(game)
	# Wait until the original UI has actually reached its home page, not a GPU signal.
	for attempt in range(600):
		if game.get("page") == "home":
			startup_layer.queue_free()
			print("[V30] Home screen ready")
			return
		yield(get_tree(), "idle_frame")
	status.text = "STARTUP DID NOT COMPLETE\nRun START-DIAGNOSTICS.bat and send startup-log.txt."
	push_error("Startup timed out before home screen")
