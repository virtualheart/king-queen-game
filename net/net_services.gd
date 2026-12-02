extends Node
## Shared networking helpers: UPnP port mapping, local/public address
## discovery and LAN room discovery. No central server is required.

signal upnp_finished(ok: bool, public_ip: String)
signal rooms_changed(rooms: Array)

const DEFAULT_PORT := 13579
const DISCOVERY_PORT := 13580
const DISCOVERY_MAGIC := "KQ_DISCOVER_V1"

var public_ip := ""
var upnp_active := false
var upnp_status := ""

var room_name := ""
var room_players := 0
var room_port := DEFAULT_PORT

var rooms: Array = []
var _discovering := false
var _discovery_left := 0.0

var _upnp: UPNP = null
var _upnp_thread: Thread = null
var _upnp_busy := false
var _upnp_run := 0

var _host_socket: PacketPeerUDP = null
var _scan_socket: PacketPeerUDP = null
var _scan_ips: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _process(delta: float) -> void:
	if _host_socket != null:
		_poll_host_socket()

	if _discovering:
		_poll_scan_socket()
		_discovery_left -= delta
		if _discovery_left <= 0.0:
			_finish_discovery()


# ---------------------------------------------------------------- addresses

func local_ipv4_addresses() -> Array[String]:
	var result: Array[String] = []
	for address in IP.get_local_addresses():
		var text := str(address)
		if text.count(".") != 3:
			continue
		if text.begins_with("127.") or text.begins_with("169.254."):
			continue
		if text.begins_with("0."):
			continue
		if not result.has(text):
			result.append(text)

	result.sort_custom(_ip_priority)
	return result


func _ip_priority(a: String, b: String) -> bool:
	return _ip_score(a) < _ip_score(b)


func _ip_score(address: String) -> int:
	if address.begins_with("192.168."):
		return 0
	if address.begins_with("10."):
		return 1
	if address.begins_with("172."):
		return 2
	# Tailscale / VPN addresses are useful for internet play.
	if address.begins_with("100."):
		return 3
	return 4


func primary_lan_ip() -> String:
	var addresses := local_ipv4_addresses()
	return addresses[0] if addresses.size() > 0 else ""


func tailscale_ip() -> String:
	for address in local_ipv4_addresses():
		if address.begins_with("100."):
			return address
	return ""


func describe_addresses() -> String:
	var lines: Array[String] = []

	var lan := primary_lan_ip()
	if lan.is_empty():
		lines.append("Local:  no network address found")
	elif _is_common_home_lan(lan):
		lines.append("Same Wi-Fi:  %s:%d" % [lan, room_port])
	else:
		lines.append("Local (private):  %s:%d" % [lan, room_port])
		lines.append("Private address — only works on the same network.")

	var vpn := tailscale_ip()
	if not vpn.is_empty():
		lines.append("Tailscale:  %s:%d" % [vpn, room_port])

	if upnp_active and not public_ip.is_empty():
		lines.append("Internet:  %s:%d" % [public_ip, room_port])

	return "\n".join(lines)


func _is_common_home_lan(address: String) -> bool:
	if address.begins_with("192.168."):
		return true
	if address.begins_with("172."):
		var parts := address.split(".")
		if parts.size() == 4:
			var second := int(parts[1])
			return second >= 16 and second <= 31
	return false


func address_to_share() -> String:
	var vpn := tailscale_ip()
	if not vpn.is_empty():
		return "%s:%d" % [vpn, room_port]
	if upnp_active and not public_ip.is_empty():
		return "%s:%d" % [public_ip, room_port]
	var lan := primary_lan_ip()
	if not lan.is_empty():
		return "%s:%d" % [lan, room_port]
	return ""


# ------------------------------------------------------------------- UPnP

func start_upnp(port: int) -> void:
	if _upnp_busy:
		return

	_upnp_busy = true
	_upnp_run += 1
	upnp_status = "Opening a door on your router..."
	_upnp = UPNP.new()
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_worker.bind(port, _upnp_run))


func _upnp_worker(port: int, run_id: int) -> void:
	var found_ip := ""
	var ok := false

	var upnp := _upnp
	if upnp != null and upnp.discover(1200, 1, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS:
		var device: UPNPDevice = upnp.get_gateway()
		if device != null and device.is_valid_gateway():
			var map_result := device.add_port_mapping(port, port, "King Queen", "UDP", 0)
			if map_result == UPNP.UPNP_RESULT_SUCCESS:
				found_ip = device.query_external_address()
				ok = not found_ip.is_empty()

	_on_upnp_done.call_deferred(ok, found_ip, run_id)


func _on_upnp_done(ok: bool, address: String, run_id: int) -> void:
	if run_id != _upnp_run:
		# The room was closed while the router was still being probed.
		return

	_upnp_busy = false
	upnp_active = ok
	public_ip = address if ok else ""
	upnp_status = "Internet ready" if ok else "Router blocked direct hosting"

	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null

	upnp_finished.emit(ok, address)


func stop_upnp(port: int) -> void:
	_upnp_run += 1

	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	_upnp_busy = false

	if upnp_active and _upnp != null:
		var device: UPNPDevice = _upnp.get_gateway()
		if device != null and device.is_valid_gateway():
			device.delete_port_mapping(port, "UDP")

	upnp_active = false
	public_ip = ""
	upnp_status = ""
	_upnp = null


# -------------------------------------------------------------- discovery

func start_hosting(host_name: String, port: int, player_count: int) -> void:
	room_name = host_name
	room_port = port
	room_players = player_count

	_stop_host_socket()
	_host_socket = PacketPeerUDP.new()
	_host_socket.set_broadcast_enabled(true)
	if _host_socket.bind(DISCOVERY_PORT, "0.0.0.0") != OK:
		_host_socket = null
		push_warning("Room discovery unavailable (port %d busy)." % DISCOVERY_PORT)

	set_process(true)
	start_upnp(port)


func update_hosting_info(host_name: String, player_count: int) -> void:
	room_name = host_name
	room_players = player_count


func stop_hosting() -> void:
	_stop_host_socket()
	stop_upnp(room_port)
	room_name = ""
	room_players = 0
	set_process(false)


func _stop_host_socket() -> void:
	if _host_socket != null:
		_host_socket.close()
		_host_socket = null


func _poll_host_socket() -> void:
	while _host_socket.get_available_packet_count() > 0:
		var packet := _host_socket.get_packet()
		var sender_ip := _host_socket.get_packet_ip()
		var sender_port := _host_socket.get_packet_port()

		if packet.get_string_from_utf8() != DISCOVERY_MAGIC:
			continue

		var reply := {
			"name": room_name,
			"players": room_players,
			"port": room_port
		}
		_host_socket.set_dest_address(sender_ip, sender_port)
		_host_socket.put_packet(JSON.stringify(reply).to_utf8_buffer())


func find_rooms() -> void:
	_stop_scan_socket()

	rooms.clear()
	rooms_changed.emit(rooms)

	_scan_socket = PacketPeerUDP.new()
	_scan_socket.set_broadcast_enabled(true)

	if _scan_socket.bind(0, "0.0.0.0") != OK:
		_scan_socket = null
		return

	_scan_ips.clear()
	_scan_ips.append("127.0.0.1")
	_scan_ips.append("255.255.255.255")

	for address in local_ipv4_addresses():
		var parts := address.split(".")
		if parts.size() == 4:
			var broadcast := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			if not _scan_ips.has(broadcast):
				_scan_ips.append(broadcast)

	for target in _scan_ips:
		_scan_socket.set_dest_address(target, DISCOVERY_PORT)
		_scan_socket.put_packet(DISCOVERY_MAGIC.to_utf8_buffer())

	_discovering = true
	_discovery_left = 1.6
	set_process(true)


func _poll_scan_socket() -> void:
	if _scan_socket == null:
		return

	while _scan_socket.get_available_packet_count() > 0:
		var packet := _scan_socket.get_packet()
		var sender_ip := _scan_socket.get_packet_ip()

		var data = JSON.parse_string(packet.get_string_from_utf8())
		if typeof(data) != TYPE_DICTIONARY:
			continue

		var room := {
			"ip": sender_ip,
			"name": str(data.get("name", "Room")),
			"players": int(data.get("players", 0)),
			"port": int(data.get("port", DEFAULT_PORT))
		}

		var known := false
		for existing in rooms:
			if existing["ip"] == room["ip"]:
				known = true
				break

		if not known:
			rooms.append(room)
			rooms_changed.emit(rooms)


func _finish_discovery() -> void:
	_discovering = false
	_stop_scan_socket()
	rooms_changed.emit(rooms)
	if not _discovering and _host_socket == null:
		set_process(false)


func _stop_scan_socket() -> void:
	_discovering = false
	if _scan_socket != null:
		_scan_socket.close()
		_scan_socket = null


func is_discovering() -> bool:
	return _discovering


func clean_address(raw: String) -> String:
	var text := raw.strip_edges()
	text = text.trim_prefix("http://").trim_prefix("https://")
	if text.contains("/"):
		text = text.split("/")[0]
	if text.contains(":") and not text.contains("::"):
		text = text.split(":")[0]
	return text
