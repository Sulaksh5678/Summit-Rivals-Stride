extends Node
signal lobby_changed
signal race_started(map_id, types)
signal state_received(frame)
signal room_closed(reason)
signal hosts_changed
const PORT = 29473
const DISCOVERY = 29474
const Catalog = preload("res://scripts/catalog.gd")
const PROTOCOL = "SUMMIT-RIVALS-22"
var role = "offline"
var my_slot = 0
var map_id = 0
var selected =[0, 1, 2, 3]
var names =["HOST", "CPU • VALE", "CPU • PARK", "CPU • SOTO"]
var occupied =[true, false, false, false]
var players = {}
var guest_inputs = {}
var phase = "lobby"
var peer
var discovery
var found = {}
var announce_time = 0.0
var join_time = 0.0
var wanted_car = 0
const RESERVED_GRID = [0,0,0,0]

func _ready():
	get_tree().connect("network_peer_connected", self, "_peer_connected")
	get_tree().connect("network_peer_disconnected", self, "_peer_disconnected")
	get_tree().connect("connected_to_server", self, "_connected")
	get_tree().connect("connection_failed", self, "_failure",[], CONNECT_DEFERRED)
	get_tree().connect("server_disconnected", self, "_lost",[], CONNECT_DEFERRED)

func clear_room():
	role = "offline"
	phase = "lobby"
	if get_tree().network_peer != null: get_tree().network_peer = null
	if peer != null: peer.close_connection(0)
	peer = null
	stop_discovery()
	players = {}
	guest_inputs = {}
	my_slot = 0
	occupied =[true, false, false, false]
	names =["HOST", "CPU • VALE", "CPU • PARK", "CPU • SOTO"]
	join_time = 0.0

func host(map_index, car):
	clear_room()
	peer = NetworkedMultiplayerENet.new()
	var err = peer.create_server(PORT, 3)
	if err != OK:
		peer = null
		return err
	role = "host"
	map_id = map_index
	var n = Catalog.CARS.size()
	selected =[car, (car + 1) % n, (car + 2) % n, (car + 3) % n]
	get_tree().network_peer = peer
	discovery = PacketPeerUDP.new()
	discovery.set_broadcast_enabled(true)
	announce_time = 0
	emit_signal("lobby_changed")
	return OK

func browse():
	clear_room()
	discovery = PacketPeerUDP.new()
	if discovery.listen(DISCOVERY) != OK:
		discovery = null
	found = {}

func stop_discovery():
	if discovery != null: discovery.close()
	discovery = null
	found = {}

func join_room(ip, car):
	clear_room()
	if not ip.is_valid_ip_address(): return ERR_INVALID_PARAMETER
	peer = NetworkedMultiplayerENet.new()
	var err = peer.create_client(ip, PORT)
	if err != OK:
		peer = null
		return err
	role = "joining"
	wanted_car = car
	get_tree().network_peer = peer
	join_time = 0.0
	return OK

func addresses():
	var result =[]
	for ip in IP.get_local_addresses():
		if ip.find(":") == - 1 and ip != "127.0.0.1" and not ip.begins_with("169.254.") and ip != "0.0.0.0":
			result.append(ip)
	return result

func _process(dt):
	if role == "joining":
		join_time += dt
		if join_time > 7.0: _failure()
	if discovery == null: return
	if role == "host" and phase == "lobby":
		announce_time -= dt
		if announce_time <= 0:
			announce_time = 1.0
			discovery.set_dest_address("255.255.255.255", DISCOVERY)
			discovery.put_packet( (PROTOCOL + "|" + str(map_id) + "|" + str(1 + players.size())).to_utf8())
	elif role == "offline":
		var changed = false
		while discovery.get_available_packet_count() > 0:
			var msg = discovery.get_packet().get_string_from_utf8().split("|")
			var ip = discovery.get_packet_ip()
			if msg.size() != 3 or msg[0] != PROTOCOL: continue
			var newentry =[clamp(int(msg[1]), 0, Catalog.MAPS.size() - 1), clamp(int(msg[2]), 1, 4)]
			if not found.has(ip) or found[ip][0] != newentry[0] or found[ip][1] != newentry[1]: changed = true
			found[ip] = newentry +[OS.get_ticks_msec()]
		for ip in found.keys():
			if OS.get_ticks_msec() - found[ip][2] > 3900:
				found.erase(ip)
				changed = true
		if changed: emit_signal("hosts_changed")

func _peer_connected(id):
	if role != "host": return
	if phase != "lobby" or players.size() >= 3:
		peer.disconnect_peer(id)
		return
	var slot = occupied.find(false)
	if slot <= 0: return
	players[id] = slot
	occupied[slot] = true
	names[slot] = "DRIVER %02d" % (slot + 1)
	guest_inputs[slot] =[0.0, 0.0, 0.0, false, false]
	rpc_id(id, "assigned", slot)
	send_lobby()

func _peer_disconnected(id):
	if role != "host" or not players.has(id): return
	var slot = players[id]
	players.erase(id)
	guest_inputs.erase(slot)
	occupied[slot] = false
	names[slot] =["HOST", "CPU • VALE", "CPU • PARK", "CPU • SOTO"][slot]
	send_lobby()

func _connected():
	if role == "joining": join_time = 0
func _lost():
	if role in["guest", "joining"]:
		clear_room()
		emit_signal("room_closed", "The host left the race.")
func _failure():
	if role == "joining":
		clear_room()
		emit_signal("room_closed", "Couldn’t reach the host. Check the address and Wi-Fi.")

remote func assigned(slot):
	if get_tree().get_rpc_sender_id() != 1 or not role in["joining", "guest"]: return
	my_slot = int(clamp(slot, 1, 3))
	role = "guest"
	rpc_id(1, "choose_car", wanted_car)

func send_lobby():
	if role != "host": return
	if not players.empty(): rpc("lobby_packet", map_id, selected, names, occupied, RESERVED_GRID)
	emit_signal("lobby_changed")

remote func lobby_packet(route, vehicles, labels, seats, drivers):
	if get_tree().get_rpc_sender_id() != 1 or not role in["guest", "joining"]: return
	if vehicles.size() != 4 or labels.size() != 4 or seats.size() != 4 or drivers.size() != 4: return
	map_id = route
	selected = vehicles
	names = labels
	occupied = seats
	emit_signal("lobby_changed")

func set_car(index):
	if role == "host":
		selected[0] = index
		send_lobby()
	elif role == "guest": rpc_id(1, "choose_car", index)

remote func choose_car(index):
	var id = get_tree().get_rpc_sender_id()
	if role != "host" or phase != "lobby" or not players.has(id): return
	selected[players[id]] = int(clamp(index, 0, Catalog.CARS.size() - 1))
	send_lobby()

remote func choose_character(_index):
	# Legacy packet accepted but ignored: no character selection in V15.
	pass

func start_race():
	if role != "host" or phase != "lobby": return
	phase = "race"
	if not players.empty(): rpc("green_flag", map_id, selected, RESERVED_GRID)
	emit_signal("race_started", map_id, selected)

remote func green_flag(route, vehicles, drivers):
	if role != "guest" or get_tree().get_rpc_sender_id() != 1: return
	if vehicles.size() != 4 or drivers.size() != 4: return
	phase = "race"
	emit_signal("race_started", route, vehicles)

func send_controls(value):
	if role == "guest": rpc_unreliable_id(1, "driver_input", value[0], value[1], value[2], value.size()>5 and value[5])
	if role == "guest" and value[3]: rpc_id(1, "request_recovery")
	if role == "guest" and value.size() > 4 and value[4]: rpc_id(1, "request_nitro")

remote func request_nitro():
	var id = get_tree().get_rpc_sender_id()
	if role == "host" and phase == "race" and players.has(id): guest_inputs[players[id]][4] = true

remote func request_recovery():
	var id = get_tree().get_rpc_sender_id()
	if role == "host" and phase == "race" and players.has(id): guest_inputs[players[id]][3] = true

remote func driver_input(steer, gas, brake, handbrake=false):
	var id = get_tree().get_rpc_sender_id()
	if role != "host" or phase != "race" or not players.has(id): return
	var slot = players[id]
	guest_inputs[slot] =[clamp(float(steer), - 1, 1), clamp(float(gas), 0, 1), clamp(float(brake), 0, 1), guest_inputs[slot][3], guest_inputs[slot][4], bool(handbrake)]

func broadcast(packet, reliable = false):
	if role == "host" and not players.empty():
		if reliable: rpc("snapshot", packet)
		else: rpc_unreliable("snapshot", packet)

remote func snapshot(packet):
	if role == "guest" and phase == "race" and get_tree().get_rpc_sender_id() == 1: emit_signal("state_received", packet)


