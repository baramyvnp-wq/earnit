extends Node
## Rooms, seats and transport. ENet for now (same network, VPN, or a forwarded port). Everything else
## talks to Godot's multiplayer API and to `room`/`roster`, so a Steam lobby only has to replace this file.

signal roster_changed
signal room_changed
signal rooms_found
signal join_failed(why: String)
signal disconnected

const PORT := 24565
const BEACON_PORT := 24566
const MAX_PLAYERS := 4
const VERSION := 2
const BOT_NAMES := ["Noy", "Kham", "Boun", "Seng"]
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"    # 32 letters and digits, no I O 0 1

var roster: Dictionary = {}      # slot -> {peer, name, bot, ready, look:[color, hat]}
var room := new_room()
var my_name := "Player"
var my_look := [0, 0]
var online := false
var port := PORT
var beacon_port := BEACON_PORT
var found: Dictionary = {}       # "ip:port" -> room info heard on the network
var _udp: PacketPeerUDP
var _scan: PacketPeerUDP
var _t := 0.0

static func new_room() -> Dictionary:
	return {"mode": 0, "chapter": 0, "tier": 0, "diff": 1, "weather": 0, "bots": true, "public": true, "name": "", "playing": false}

func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.connected_to_server.connect(func() -> void: _register.rpc_id(1, my_name, my_look, VERSION))
	multiplayer.connection_failed.connect(func() -> void:
		leave()
		join_failed.emit("Could not reach that room. Check the code, and that you're on the same network."))
	multiplayer.server_disconnected.connect(func() -> void:
		leave()
		disconnected.emit())

func is_host() -> bool:
	return not online or multiplayer.is_server()

func my_id() -> int:
	return multiplayer.get_unique_id() if online else 1

func my_slot() -> int:
	for s: int in roster:
		if not roster[s].bot and roster[s].peer == my_id():
			return s
	return -1

func human_count() -> int:
	var n := 0
	for s: int in roster:
		if not roster[s].bot:
			n += 1
	return n

func waiting_for() -> PackedStringArray:
	var out := PackedStringArray()
	for s: int in roster:
		if not roster[s].bot and not roster[s].ready and roster[s].peer != 1:
			out.append(roster[s].name)
	return out

func _seat(peer: int, pname: String, look: Array) -> Dictionary:
	return {"peer": peer, "name": pname, "bot": false, "ready": false, "look": look}

# ---------------------------------------------------------------- rooms
func solo() -> void:
	leave()
	roster = {0: _seat(1, my_name, my_look)}
	refill()

func host() -> int:
	leave()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = p
	online = true
	room.name = my_name + "'s room"
	room.playing = false
	roster = {0: _seat(1, my_name, my_look)}
	refill()
	return OK

func join(address: String, on_port := 0) -> int:
	leave()
	var ip := address.strip_edges()
	if not ip.contains(".") and not ip.contains(":"):
		ip = ip_from_code(ip)
		if ip == "":
			return ERR_INVALID_PARAMETER
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(ip, on_port if on_port > 0 else port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = p
	online = true
	return OK

func leave() -> void:
	if online and multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	roster = {}
	if _udp:
		_udp.close()
		_udp = null

func kick(slot: int) -> void:
	if online and multiplayer.is_server() and roster.has(slot) and not roster[slot].bot and roster[slot].peer != 1:
		var id: int = roster[slot].peer
		_refuse.rpc_id(id, "The host removed you from the room.")
		get_tree().create_timer(0.4).timeout.connect(func() -> void:
			if online and multiplayer.is_server() and id in multiplayer.get_peers():
				multiplayer.multiplayer_peer.disconnect_peer(id))

func set_room(key: String, value: Variant) -> void:
	if not is_host():
		return
	room[key] = value
	if key == "bots":
		refill()
	if online:
		_set_room.rpc(room)
	room_changed.emit()

## Host only: empty seats become bots (or empty again).
func refill() -> void:
	for s in MAX_PLAYERS:
		if room.bots and not roster.has(s):
			roster[s] = {"peer": 1, "name": BOT_NAMES[s], "bot": true, "ready": true, "look": [s, s]}
		elif not room.bots and roster.has(s) and roster[s].bot:
			roster.erase(s)
	_push()

func clear_ready() -> void:
	for s: int in roster:
		if not roster[s].bot:
			roster[s].ready = false
	_push()

func set_me(look: Array, ready: bool) -> void:
	my_look = look
	if is_host():
		_apply_me(my_id(), look, ready)
	else:
		_set_me.rpc_id(1, look, ready)

func _apply_me(id: int, look: Array, ready: bool) -> void:
	for s: int in roster:
		if not roster[s].bot and roster[s].peer == id:
			roster[s].look = _clean_look(look)
			roster[s].ready = ready
	_push()

static func _clean_look(l: Array) -> Array:
	if l.size() != 2 or not l[0] is int or not l[1] is int:
		return [0, 0]
	return [posmod(l[0], PlayerModel.COLORS.size()), posmod(l[1], PlayerModel.HATS.size())]

func _push() -> void:
	if online and multiplayer.is_server():
		_set_roster.rpc(roster)
	roster_changed.emit()

@rpc("any_peer", "call_remote", "reliable")
func _set_me(look: Array, ready: bool) -> void:
	if multiplayer.is_server():
		_apply_me(multiplayer.get_remote_sender_id(), look, ready)

@rpc("any_peer", "call_remote", "reliable")
func _register(pname: String, look: Array, version: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != VERSION:
		_refuse.rpc_id(id, "Different game version. Everyone needs the same build.")
		return
	for s: int in roster:
		if not roster[s].bot and roster[s].peer == id:
			return
	for s in MAX_PLAYERS:
		if not roster.has(s) or roster[s].bot:
			var nm := pname.strip_edges().left(16)
			_set_room.rpc_id(id, room)
			roster[s] = _seat(id, nm if nm != "" else "Player", _clean_look(look))
			_push()
			return
	_refuse.rpc_id(id, "That room is full.")

@rpc("authority", "call_remote", "reliable")
func _refuse(why: String) -> void:
	leave()
	join_failed.emit(why)

@rpc("authority", "call_remote", "reliable")
func _set_roster(r: Dictionary) -> void:
	roster = r
	roster_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _set_room(r: Dictionary) -> void:
	room = r
	room_changed.emit()

func _on_peer_left(id: int) -> void:
	if not online or not multiplayer.is_server():
		return
	for s: int in roster.keys():
		if not roster[s].bot and roster[s].peer == id:
			roster.erase(s)
	refill()

# ---------------------------------------------------------------- room codes: an address you can read out loud
static func code_from_ip(ip: String) -> String:
	var p := ip.split(".")
	if p.size() != 4:
		return ""
	var n := 0
	for x in p:
		n = n * 256 + clampi(int(x), 0, 255)
	var out := ""
	for i in 7:
		out = ALPHABET[n & 31] + out
		n >>= 5
	return out.left(3) + "-" + out.substr(3)

static func ip_from_code(code: String) -> String:
	var c := code.to_upper().replace("-", "").replace(" ", "")
	if c.length() != 7:
		return ""
	var n := 0
	for ch in c:
		var i := ALPHABET.find(ch)
		if i < 0:
			return ""
		n = n * 32 + i
	if n >= 1 << 32:
		return ""
	return "%d.%d.%d.%d" % [(n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255]

func my_ips() -> PackedStringArray:
	var good := PackedStringArray()
	var rest := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") != 3 or a.begins_with("127.") or a.begins_with("169.254"):
			continue
		if a.begins_with("192.168.") or a.begins_with("10."):
			good.append(a)
		else:
			rest.append(a)
	good.append_array(rest)
	return good

func my_code() -> String:
	var ips := my_ips()
	return code_from_ip(ips[0]) if ips.size() > 0 else ""

# ---------------------------------------------------------------- finding open rooms on the network
func start_scan() -> void:
	stop_scan()
	found = {}
	_scan = PacketPeerUDP.new()
	if _scan.bind(beacon_port) != OK:
		_scan = null

func stop_scan() -> void:
	if _scan:
		_scan.close()
		_scan = null

func _process(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 1.0
		if online and multiplayer.is_server() and room.public:
			_beacon()
		_expire()
	while _scan and _scan.get_available_packet_count() > 0:
		var raw := _scan.get_packet()
		var ip := _scan.get_packet_ip()
		if raw.size() < 600 and ip != "":
			_heard(ip, raw.get_string_from_utf8())

func _beacon() -> void:
	if _udp == null:
		_udp = PacketPeerUDP.new()
		_udp.set_broadcast_enabled(true)
	var msg := JSON.stringify({"g": "bangfai", "v": VERSION, "n": room.name, "p": human_count(), "m": MAX_PLAYERS, "s": room.playing, "port": port,
		"w": Story.CHAPTERS[room.chapter].title if room.mode == 0 else "Quick play: " + str(Rocket.TIERS[room.tier].name), "d": Story.DIFF[room.diff].name}).to_utf8_buffer()
	var to := PackedStringArray(["255.255.255.255", "127.0.0.1"])
	for ip in my_ips():
		to.append(ip.get_basename() + ".255")
	for a in to:
		_udp.set_dest_address(a, beacon_port)
		_udp.put_packet(msg)

## Anyone on the network can send these, so nothing in them is trusted beyond short plain text and numbers.
func _heard(ip: String, text: String) -> void:
	var d: Variant = JSON.parse_string(text)
	if not d is Dictionary or d.get("g") != "bangfai":
		return
	var pt := int(d.get("port", 0)) if d.get("port") is float else 0
	if pt < 1024 or pt > 65535:
		return
	# the same room is heard on several addresses: keep one entry per name and port, loopback last
	var key := "%s:%d" % [str(d.get("n", "")).left(28), pt]
	if found.has(key) and ip.begins_with("127.") and not str(found[key].ip).begins_with("127."):
		ip = found[key].ip
	found[key] = {"ip": ip, "port": pt, "name": str(d.get("n", "Room")).left(28), "p": clampi(int(d.get("p", 1)), 1, 4) if d.get("p") is float else 1,
		"playing": d.get("s") == true, "what": str(d.get("w", "")).left(40), "diff": str(d.get("d", "")).left(12), "ok": d.get("v") == VERSION, "seen": Time.get_ticks_msec()}
	rooms_found.emit()

func _expire() -> void:
	for k: String in found.keys():
		if Time.get_ticks_msec() - int(found[k].seen) > 4000:
			found.erase(k)
			rooms_found.emit()

## Busiest rooms first, then the ones still in the lobby.
func room_list() -> Array:
	var l := found.values()
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.playing != b.playing:
			return b.playing
		return a.p > b.p)
	return l
