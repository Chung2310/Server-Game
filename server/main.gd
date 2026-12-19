extends SceneTree

const Wire=preload("res://scripts/room_protocol.gd")
const Battle=preload("res://server/battle.gd")
var listener := TCPServer.new()
var clients := {}
var rooms := {}
var identity=preload("res://server/identity.gd").new()
var crypto := Crypto.new()

func _initialize() -> void:
	var port := 24580
	var bind_ip := "127.0.0.1"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port=arg.trim_prefix("--port=").to_int()
		if arg.begins_with("--bind="):
			bind_ip=arg.trim_prefix("--bind=")
	if port<1 or port>65535 or listener.listen(port,bind_ip)!=OK:
		printerr("Cannot listen on ",bind_ip,":",port)
		quit(1)
		return
	identity.start("--test-match" in OS.get_cmdline_user_args())
	Engine.max_fps=60
	print("ROOM SERVER READY ws://%s:%d"%[bind_ip,port])

func _process(delta: float) -> bool:
	var now := Time.get_ticks_msec()
	identity.poll(clients,_send,now)
	if listener.is_connection_available():
		var tcp := listener.take_connection()
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size=16384
		ws.outbound_buffer_size=131072
		ws.max_queued_packets=64
		ws.heartbeat_interval=5.
		if clients.size()<96 and ws.accept_stream(tcp)==OK:
			clients[ws]={"ip":tcp.get_connected_host(),"pending":false,"code":"","seat":-1,"last":now,"tokens":60.}
		else:
			tcp.disconnect_from_host()
	for ws in clients.keys():
		ws.poll()
		var c: Dictionary=clients[ws]
		var state=ws.get_ready_state()
		if state==WebSocketPeer.STATE_CLOSED or now-c.last>20000:
			_leave(ws)
			ws.close(-1)
			clients.erase(ws)
			continue
		if state!=WebSocketPeer.STATE_OPEN:
			continue
		c.tokens=minf(60.,c.tokens+delta*45.)
		for i in mini(16,ws.get_available_packet_count()):
			var packet=ws.get_packet()
			c.tokens-=1.
			if packet.size()>2048 or not ws.was_string_packet() or c.tokens<0.:
				ws.close(1008)
				break
			var m=JSON.parse_string(packet.get_string_from_utf8())
			if not m is Dictionary or not m.get("type") is String or m.get("v")!=2:
				_error(ws,"protocol")
				continue
			c.last=now
			_handle(ws,c,m)
	for code in rooms.keys():
		var r=rooms[code]
		if r.battle:
			r.battle.advance(delta)
			if r.battle.ended:
				_close(r,"finished")
	return false

func _send(ws,m: Dictionary) -> void:
	if ws.get_ready_state()==WebSocketPeer.STATE_OPEN:
		m.v=2
		if ws.send_text(JSON.stringify(m))!=OK:
			ws.close(1011)

func _error(ws,reason: String) -> void:
	_send(ws,{"type":"room_error","reason":reason})

func _close(r,reason: String) -> void:
	for peer in r.users.values():
		clients[peer].code=""
		clients[peer].seat=-1
		if reason!="finished":
			_error(peer,reason)
	if r.battle:
		r.battle.queue_free()
	rooms.erase(r.state.code)

func _leave(ws) -> void:
	var c=clients[ws]
	if not rooms.has(c.code):
		return
	var r=rooms[c.code]
	if c.seat==0 or r.battle:
		_close(r,"closed")
	else:
		r.users.erase(c.seat)
		r.state.slots[c.seat]=null
		c.code=""
		c.seat=-1
		_update(r,true)

func _update(r,reset: bool) -> void:
	r.state.rev+=1
	for seat in r.users:
		if reset:
			r.state.slots[seat].ready=seat==0
	for peer in r.users.values():
		_send(peer,r.state)

func _code() -> String:
	var code := ""
	for b in crypto.generate_random_bytes(6):
		code+=Wire.ALPHABET[b%Wire.ALPHABET.length()]
	return code

func _bot(slots: Array,m) -> bool:
	if not m is Dictionary or not Wire._integer(m.get("slot"),5) or m.slot<1 or not Wire._integer(m.get("hero"),5) or not Wire._integer(m.get("difficulty"),3):
		return false
	var i := int(m.slot)
	if slots[i]!=null and slots[i].kind!="bot":
		return false
	slots[i]={"kind":"bot","hero":int(m.hero),"difficulty":int(m.difficulty)}
	return true

func _handle(ws,c,m) -> void:
	if rooms.has(c.code) and rooms[c.code].battle and rooms[c.code].battle.ended:
		_close(rooms[c.code],"finished")
	if m.type.begins_with("account_"):
		identity.request(ws,c,m,_send)
		return
	if m.type=="ping":
		_send(ws,{"type":"pong"})
		return
	if c.code=="":
		if not Wire._integer(m.get("hero"),5):
			return _error(ws,"hero")
		var name := identity.user(m.get("token"))
		if m.has("token") and name=="":
			return _error(ws,"expired")
		var player := {"user":name,"kind":"player","hero":int(m.hero),"ready":false}
		var r
		var index := 0
		if m.type=="room_create":
			if rooms.size()>=32 or not Wire._integer(m.get("map"),3) or not m.get("bots") is Array or m.bots.size()>5:
				return _error(ws,"config")
			var code := _code()
			while rooms.has(code):
				code=_code()
			var slots := [player,null,null,null,null,null]
			for bot in m.bots:
				if not _bot(slots,bot):
					return _error(ws,"bot")
			if slots.count(null)!=5-m.bots.size():
				return _error(ws,"bot")
			r={"users":{},"battle":null,"state":{"v":2,"type":"room_state","code":code,"rev":0,"map":int(m.map),"slots":slots}}
			if not Wire.valid_state(r.state):
				return _error(ws,"duplicate")
			rooms[code]=r
		elif m.type=="room_join":
			if not m.get("code") is String or not rooms.has(m.code) or not Wire._integer(m.get("slot"),5) or m.slot<1:
				return _error(ws,"code")
			r=rooms[m.code]
			index=int(m.slot)
			if r.battle or r.state.slots[index]!=null:
				return _error(ws,"occupied")
			for member in r.state.slots:
				if name!="" and member and member.get("user")==name:
					return _error(ws,"same_user")
			r.state.slots[index]=player
			if not Wire.valid_state(r.state):
				r.state.slots[index]=null
				return _error(ws,"duplicate")
		else:
			return _error(ws,"protocol")
		c.code=r.state.code
		c.seat=index
		r.users[index]=ws
		_send(ws,{"type":"room_seat","code":c.code,"slot":index})
		_update(r,true)
		return
	var room=rooms[c.code]
	if not m.get("code") is String or m.code!=c.code:
		return _error(ws,"code")
	if m.type=="room_leave":
		_leave(ws)
		return
	if room.battle:
		room.battle.command(c.seat,m)
		return
	var state=room.state
	if not Wire._integer(m.get("rev"),2147483647) or m.rev!=state.rev:
		_error(ws,"stale")
		return _send(ws,state)
	if m.type=="room_ready" and c.seat!=0 and m.get("ready") is bool:
		state.slots[c.seat].ready=m.ready
		return _update(room,false)
	if c.seat!=0:
		return _error(ws,"owner")
	match m.type:
		"room_map":
			if not Wire._integer(m.get("map"),3):
				return _error(ws,"config")
			state.map=int(m.map)
		"room_clear":
			if not Wire._integer(m.get("slot"),5) or not state.slots[int(m.slot)] or state.slots[int(m.slot)].kind!="bot":
				return _error(ws,"bot")
			state.slots[int(m.slot)]=null
		"room_bot":
			var next=state.duplicate(true)
			if not _bot(next.slots,m) or not Wire.valid_state(next):
				return _error(ws,"bot")
			state.slots=next.slots
		"room_start":
			for seat in room.users:
				if not state.slots[seat].ready:
					return _error(ws,"ready")
			var n := 0
			for active in rooms.values():
				if active.battle:
					n+=1
			if n>=4:
				return _error(ws,"busy")
			room.battle=Battle.new()
			root.add_child(room.battle)
			room.battle.start(state,room.users,_send)
			room.battle.scored.connect(identity.score)
			return
		_:
			return _error(ws,"protocol")
	_update(room,true)
