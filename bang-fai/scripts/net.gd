extends Node
## Lobby and transport. ENet for now (LAN / direct IP). Everything else in the game talks
## to Godot's high-level multiplayer API, so swapping in a Steam peer only touches this file.

signal roster_changed
signal join_failed(why: String)
signal disconnected

const PORT := 24565
const MAX_PLAYERS := 4
const VERSION := 1
const BOT_NAMES := ["Noy", "Kham", "Boun", "Seng"]

var roster: Dictionary = {}      # slot -> {peer:int, name:String, bot:bool}
var my_name := "Player"
var online := false
var port := PORT
var fill_bots := true

func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.connected_to_server.connect(func() -> void: _register.rpc_id(1, my_name, VERSION))
	multiplayer.connection_failed.connect(func() -> void:
		leave()
		join_failed.emit("Could not reach that host."))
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

func solo() -> void:
	leave()
	roster = {0: {"peer": 1, "name": my_name, "bot": false}}
	refill()

func host() -> int:
	leave()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = p
	online = true
	roster = {0: {"peer": 1, "name": my_name, "bot": false}}
	refill()
	return OK

func join(address: String) -> int:
	leave()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(address.strip_edges(), port)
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

## Host only: empty seats become bots (or empty again).
func refill() -> void:
	for s in MAX_PLAYERS:
		if fill_bots and not roster.has(s):
			roster[s] = {"peer": 1, "name": BOT_NAMES[s], "bot": true}
		elif not fill_bots and roster.has(s) and roster[s].bot:
			roster.erase(s)
	_push()

func _push() -> void:
	if online and multiplayer.is_server():
		_set_roster.rpc(roster)
	roster_changed.emit()

@rpc("any_peer", "call_remote", "reliable")
func _register(pname: String, version: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != VERSION:
		_refuse.rpc_id(id, "Different game version. Both players need the same build.")
		return
	for s: int in roster:
		if not roster[s].bot and roster[s].peer == id:
			return
	for s in MAX_PLAYERS:
		if not roster.has(s) or roster[s].bot:
			roster[s] = {"peer": id, "name": pname.strip_edges().left(16) if pname.strip_edges() != "" else "Player", "bot": false}
			_push()
			return
	_refuse.rpc_id(id, "That game is full.")

@rpc("authority", "call_remote", "reliable")
func _refuse(why: String) -> void:
	leave()
	join_failed.emit(why)

@rpc("authority", "call_remote", "reliable")
func _set_roster(r: Dictionary) -> void:
	roster = r
	roster_changed.emit()

func _on_peer_left(id: int) -> void:
	if not multiplayer.is_server():
		return
	for s: int in roster.keys():
		if not roster[s].bot and roster[s].peer == id:
			roster.erase(s)
	refill()
