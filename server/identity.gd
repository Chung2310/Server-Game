extends RefCounted

var worker := {}
var pending := {}
var sessions := {}
var limits := {}
var crypto := Crypto.new()
var serial := 0
var buffer := PackedByteArray()
var cleanup := 0

func start(test: bool) -> void:
	var script := ProjectSettings.globalize_path("res://server/accounts.mjs")
	var args := PackedStringArray([script])
	if test:
		args.append("--test-match")
	worker=OS.execute_with_pipe("node",args,false)
	if worker.is_empty():
		printerr("Accounts unavailable. Install Node.js 24.")

func _write(m: Dictionary) -> bool:
	if worker.is_empty() or not OS.is_process_running(worker.pid):
		return false
	worker.stdio.store_line(JSON.stringify(m))
	return worker.stdio.get_error()==OK

func score(rows: Array) -> void:
	if not rows.is_empty() and not _write({"op":"score","rows":rows}):
		printerr("Account result storage unavailable")

func user(token) -> String:
	if token is String and sessions.has(token) and sessions[token].until>Time.get_ticks_msec():
		return sessions[token].name
	return ""

func _reject(ws,send,reason: String) -> void:
	send.call(ws,{"type":"account_error","reason":reason})

func request(ws,c,m,send) -> void:
	var op: String=m.type.trim_prefix("account_")
	if op not in ["register","login","profile","change","logout","progress"] or c.code!="" or c.pending:
		return _reject(ws,send,"busy")
	var token=m.get("token","")
	var name := user(token)
	if op in ["register","login"]:
		if not m.get("name") is String:
			return _reject(ws,send,"name")
		name=m.name.strip_edges().to_lower()
	elif name=="":
		return _reject(ws,send,"expired")
	if op=="logout":
		sessions.erase(token)
		send.call(ws,{"type":"account_logout"})
		return
	if op not in ["profile","progress"]:
		var now := Time.get_ticks_msec()
		for key in ["ip:"+c.ip,"user:"+name]:
			if not limits.has(key) or limits[key].until<=now:
				limits[key]={"count":0,"until":now+60000}
			limits[key].count+=1
			if limits[key].count>(40 if key.begins_with("ip:") else 10):
				return _reject(ws,send,"limit")
	if pending.size()>=12:
		return _reject(ws,send,"busy")
	serial+=1
	var job := {"id":serial,"op":op,"name":name,"password":m.get("password"),"next":m.get("next")}
	var change := {}
	if op=="progress":
		change=preload("res://server/progression.gd").prepare(sessions[token],m)
		if change.is_empty():
			return _reject(ws,send,"invalid_action")
		if change.has("duplicate"):
			send.call(ws,{"type":"progress_ok","progress":sessions[token].progress,"summary":"Đã đồng bộ"})
			return
		if change.has("stale") or change.has("begin"):
			job.op="profile"
		else:
			job.progress=change.progress
	if not _write(job):
		return _reject(ws,send,"storage")
	c.pending=true
	pending[serial]={"change":change,"ws":ws,"op":op,"token":token,"until":Time.get_ticks_msec()+10000}

func poll(clients: Dictionary,send: Callable,now: int) -> void:
	if now>=cleanup:
		cleanup=now+5000
		for table in [sessions,limits]:
			for key in table.keys():
				if table[key].until<=now:
					table.erase(key)
	for id in pending.keys():
		var req=pending[id]
		if now>req.until:
			if clients.has(req.ws):
				clients[req.ws].pending=false
				_reject(req.ws,send,"storage")
			pending.erase(id)
	if worker.is_empty():
		return
	var count: int=worker.stdio.get_length()
	if count<=0:
		return
	buffer.append_array(worker.stdio.get_buffer(count))
	while buffer.has(10):
		var end := buffer.find(10)
		var reply=JSON.parse_string(buffer.slice(0,end).get_string_from_utf8())
		buffer=buffer.slice(end+1)
		if reply is Dictionary and reply.has("database"):
			if reply.database=="ready":
				print("MongoDB accounts ready")
			else:
				printerr("MongoDB account error: ",reply.database)
			continue
		if not reply is Dictionary or not pending.has(int(reply.get("id",-1))):
			continue
		var id := int(reply.id)
		var req=pending[id]
		pending.erase(id)
		if clients.has(req.ws):
			clients[req.ws].pending=false
		if reply.has("error"):
			if clients.has(req.ws):
				_reject(req.ws,send,reply.error)
			continue
		if req.op=="change":
			for key in sessions.keys():
				if sessions[key].name==reply.name:
					sessions.erase(key)
		if not clients.has(req.ws):
			continue
		var token: String=req.token if req.op in ["profile","progress"] else crypto.generate_random_bytes(32).hex_encode()
		if req.op in ["profile","progress"] and user(token)=="":
			_reject(req.ws,send,"expired")
			continue
		if req.op not in ["profile","progress"]:
			sessions[token]={"name":reply.name,"role":reply.role,"until":now+8*3600000,"progress":{}}
		var session=sessions[token]
		if reply.progress.get("rev",0)>=session.progress.get("rev",0):
			session.progress=reply.progress
		else:
			reply.progress=session.progress
		if req.op=="progress":
			var conflict: bool=reply.get("conflict",false) or req.change.has("stale")
			if req.change.has("begin") and req.change.rev!=reply.progress.get("rev",0):
				conflict=true
				session.erase("run")
			if not conflict and session.has("run") and req.change.get("run","")==session.run.key:
				session.erase("run")
			send.call(req.ws,{"type":"progress_ok","progress":reply.progress,"conflict":conflict,"summary":req.change.get("summary","")})
			continue
		reply.erase("id")
		reply.type="account_ok"
		reply.token=token
		send.call(req.ws,reply)
