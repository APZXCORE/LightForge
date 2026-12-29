extends Node
## Talks to a LIGHTFORGE server. The server decides everything; this only sends requests and reports what came back.
signal message(m: Dictionary)
signal status(text: String, problem: bool)
signal found(servers: Array)
const PROTOCOL := 1
const DISCOVERY_PORT := 47801

var ws: WebSocketPeer
var udp: PacketPeerUDP
var servers := {}
var me := 0
var session := ""
var online := false
var ping_ms := 0
var _url := ""
var _auth := {}
var _greeted := false
var _tries := 0
var _retry := -1.0
var _opened := 0.0
var _probe := 0.0
var _ping := 0.0
var _seq := 0

func search(on: bool) -> void:
	servers.clear()
	if on and udp == null:
		udp = PacketPeerUDP.new()
		udp.set_broadcast_enabled(true)
		if udp.bind(0) != OK: udp = null
		_probe = 0.0
	elif not on and udp: udp.close(); udp = null

func join(host: String, port: int, code := "", token := "") -> void:
	host = host.strip_edges()
	if host == "" or port < 1 or port > 65535: status.emit("Enter the address shown on the laptop.", true); return
	leave()
	_url = "ws://%s:%d/play" % [host, port]
	_auth = {}
	if code.strip_edges() != "": _auth.code = code.strip_edges()
	if token != "": _auth.token = token
	session = ""
	_tries = 0
	status.emit("Connecting to %s" % host, false)
	_open()
## Accepts http://IP:PORT/join?k=TOKEN, or lightforge://join?h=IP:PORT&k=TOKEN&v=1 from the join page.
func join_link(link: String) -> bool:
	link = link.strip_edges()
	if link.begins_with("http://") or link.begins_with("https://"):
		var rest := link.get_slice("://", 1); link = "lightforge://join?h=" + rest.get_slice("/", 0) + ("&" + rest.get_slice("?", 1) if rest.contains("?") else "")
	if not link.begins_with("lightforge://join?"): return false
	var q := {}
	for part in link.get_slice("?", 1).split("&"): q[part.get_slice("=", 0)] = part.get_slice("=", 1).uri_decode()
	var h: String = q.get("h", "")
	if not h.contains(":"): return false
	Prefs.put("host", h.get_slice(":", 0)); Prefs.put("port", int(h.get_slice(":", 1))); join(h.get_slice(":", 0), int(h.get_slice(":", 1)), "", q.get("k", ""))
	return true
func leave() -> void:
	if ws and ws.get_ready_state() == WebSocketPeer.STATE_OPEN: send({"t": "leave"}); ws.poll()
	ws = null; online = false; _url = ""; _retry = -1.0; me = 0
func send(m: Dictionary) -> void:
	if ws and ws.get_ready_state() == WebSocketPeer.STATE_OPEN: ws.send_text(JSON.stringify(m))
func input(move: Vector2, aim: float, buttons: int) -> void:
	_seq += 1
	send({"t": "input", "seq": _seq, "mx": snappedf(move.x, 0.001), "my": snappedf(move.y, 0.001), "aim": snappedf(aim, 0.001), "buttons": buttons})

func _open() -> void:
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 18
	_greeted = false
	_opened = 0.0
	if ws.connect_to_url(_url) != OK: _lost("That address does not look right.")
func _lost(why: String) -> void:
	ws = null
	online = false
	# A seat is held for a minute, so keep trying to get back to it.
	if session != "" and _tries < 12:
		_tries += 1
		_retry = min(0.5 * _tries, 4.0)
		status.emit("Connection lost. Reconnecting", true)
	else:
		_url = ""
		status.emit(why, true)
		message.emit({"t": "closed", "reason": why})

func _process(dt: float) -> void:
	_discover(dt)
	if _retry >= 0.0:
		_retry -= dt
		if _retry < 0.0 and _url != "": _open()
	if ws == null: return
	ws.poll()
	match ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_opened += dt
			if _opened > 6.0: _lost("No answer. Check the address, that both devices share the same Wi-Fi, and Windows Firewall on the laptop.")
		WebSocketPeer.STATE_OPEN:
			if not _greeted:
				_greeted = true
				_seq = 0
				var h := {"t": "hello", "protocol": PROTOCOL, "name": Prefs.data.name, "avatar": Prefs.data.avatar}
				h.merge({"session": session} if session != "" else _auth)
				send(h)
			while ws and ws.get_available_packet_count() > 0:
				var m = JSON.parse_string(ws.get_packet().get_string_from_utf8())
				if m is Dictionary: _got(m)
			_ping -= dt
			if _ping <= 0.0: _ping = 1.0; send({"t": "ping", "ts": Time.get_ticks_msec()})
		WebSocketPeer.STATE_CLOSED: _lost("The server closed the connection.")
func _got(m: Dictionary) -> void:
	match m.get("t"):
		"welcome":
			me = int(m.player_id); session = m.session; online = true; _tries = 0
			status.emit("Connected to %s" % m.server_name, false)
		"reject", "kicked":
			session = ""; _url = ""; online = false; ws = null
			status.emit(m.reason, true)
			message.emit({"t": "closed", "reason": m.reason})
			return
		"pong": ping_ms = int(Time.get_ticks_msec() - m.ts); return
	message.emit(m)

func _discover(dt: float) -> void:
	if udp == null: return
	_probe -= dt
	if _probe <= 0.0:
		_probe = 1.5
		var targets := {"255.255.255.255": 1}
		# Some routers drop the global broadcast, so ask each local subnet too.
		for a in IP.get_local_addresses():
			var p := a.split(".")
			if p.size() == 4 and p[0] != "169": targets["127.0.0.1" if p[0] == "127" else "%s.%s.%s.255" % [p[0], p[1], p[2]]] = 1
		for t in targets:
			udp.set_dest_address(t, DISCOVERY_PORT)
			udp.put_packet("LIGHTFORGE?1".to_ascii_buffer())
	var changed := false
	while udp.get_available_packet_count() > 0:
		var raw := udp.get_packet()
		var ip := udp.get_packet_ip()
		var d = JSON.parse_string(raw.get_string_from_utf8()) if raw.size() < 1024 else null
		if d is Dictionary and d.get("game") == "LIGHTFORGE" and d.get("port") is float:
			var id := "%s" % int(d.port) + str(d.get("name", ""))
			# The same server can answer on loopback and Wi-Fi; keep the reachable address.
			if servers.has(id) and servers[id].host != "127.0.0.1" and ip == "127.0.0.1": ip = servers[id].host
			servers[id] = {"host": ip, "port": int(d.port), "name": str(d.get("name", "Server")).left(32), "players": int(d.get("players", 0)), "code": bool(d.get("needs_code", false)), "seen": Time.get_ticks_msec()}
			changed = true
	for k in servers.keys():
		if Time.get_ticks_msec() - servers[k].seen > 6000: servers.erase(k); changed = true
	if changed: found.emit(servers.values())
