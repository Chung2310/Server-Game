extends SubViewport

signal scored(rows: Array)
var names := {}

const Wire=preload("res://scripts/room_protocol.gd")
var arena
var users: Dictionary
var send: Callable
var fighters := {}
var loaded := {}
var control := {}
var events := []
var seq := 0
var elapsed := 0.
var next := 0.
var ended := false
var running := false
var duel := false
var code: String

func start(state,peers,transmit: Callable) -> void:
	own_world_3d=true
	size=Vector2i(1280,720)
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	users=peers
	send=transmit
	code=state.code
	var teams := [[],[]]
	var indices := {}
	for i in 6:
		var row=state.slots[i]
		if row==null:
			continue
		indices[i]=teams[i/3].size()
		var difficulty: int=row.get("difficulty",1)
		if difficulty==3:
			difficulty=randi_range(0,2)
			row.difficulty=difficulty
		teams[i/3].append({"hero":row.hero,"difficulty":difficulty,"human":peers.has(i)})
	var siege: bool=state.map==3 and not teams[1].is_empty()
	duel=state.map!=3 and teams[0].size()==1 and teams[1].size()==1
	arena=preload("res://scripts/game.gd").new()
	arena.config={"hosted":true,"mode":"chaos" if siege else "bot_duel" if duel else "room","hero":state.slots[0].hero,"map":state.map%3,"level":0,"room_map":state.map,"teams":teams}
	if duel:
		arena.config.bot_id=teams[1][0].hero
		arena.config.bot_difficulty=teams[1][0].difficulty
	add_child(arena)
	arena.process_mode=Node.PROCESS_MODE_DISABLED
	for i in indices:
		var f=(arena if i==0 else arena.flow.bot) if duel else arena.flow.lane.teams[i/3][indices[i]]
		fighters[i]=f
		f.skills.performed.connect(_action.bind(i))
		if users.has(i):
			names[i]=state.slots[i].get("user","")
			if i!=0:
				f.set_process(false)
			control[i]={"attack":false,"aim":f.player.forward_direction,"last":0.}
	for ws in users.values():
		send.call(ws,{"type":"match_start","code":code,"map":state.map,"slots":state.slots})

func _action(slot: int,seat: int) -> void:
	events.append([seat,slot])

func command(i: int,m: Dictionary) -> void:
	if m.type=="loaded":
		loaded[i]=true
		if loaded.size()==users.size() and not running:
			running=true
			arena.process_mode=Node.PROCESS_MODE_INHERIT
		return
	if running and not ended and m.type=="pick":
		var deck=fighters[i].chaos
		if deck and m.get("id") is String and m.id in deck.offered:
			deck.choose(m.id)
		return
	if not running or ended or m.type not in ["input","action"]:
		return
	var f= fighters[i]
	if f.player.health<=0:
		return
	for key in ["dx","dz","x","z"]:
		var v=m.get(key,0)
		if not (v is float or v is int) or not is_finite(v) or absf(v)>1.01:
			return
	var dir := Vector3(m.get("dx",0),0,m.get("dz",0)).normalized()
	if dir.is_zero_approx():
		dir=f.player.forward_direction
	if m.type=="input":
		if not m.get("attack") is bool or not m.get("block") is bool:
			return
		f.player.move_input=Vector2(m.get("x",0),m.get("z",0)).limit_length()
		control[i]={"attack":m.attack,"aim":dir,"last":elapsed}
		if m.block:
			f.guard_control.press()
		else:
			f.guard_control.release()
	elif Wire._integer(m.get("slot"),5):
		var slot := int(m.slot)-1
		match slot:
			-1: f.skills.basic(dir)
			3:
				if f.player.try_jump():
					_action(slot,i)
			4:
				if f.player.try_dash():
					_action(slot,i)
			_: f.skills.cast(slot,dir)

func advance(delta: float) -> void:
	elapsed+=delta
	if not running:
		if elapsed>18.:
			result("Hòa","timeout",false)
		return
	if ended:
		return
	for i in users:
		var f=fighters[i]
		if f.chaos and not f.chaos.offered.is_empty() and _choice_time()<=0.:
			f.chaos.choose(f.chaos.offered[0])
		if i!=0:
			f.skill_clock+=delta
			if f.skill_clock>f.regen_at and f.skills.pending<0 and f.player.health>0:
				f.mana=minf(100.,f.mana+12.*minf(delta,f.skill_clock-f.regen_at))
		var cmd=control[i]
		if elapsed-cmd.last>.45 or f.player.health<=0:
			f.player.move_input=Vector2.ZERO
			f.guard_control.release()
		elif cmd.attack:
			f.skills.basic(cmd.aim)
	if elapsed<next:
		return
	next=elapsed+.05
	seq+=1
	for i in users:
		_snapshot(i)
	events.clear()

func _choice_time() -> float:
	var lane=arena.flow.lane
	return maxf(0.,lane.PICKS[lane.turn-1]+8.-arena.flow.timer)

func _unit(id: String,a,side: int,kind: String) -> Dictionary:
	return {"id":id,"side":side,"kind":kind,"x":a.position.x,"y":a.position.y,"z":a.position.z,"hp":a.health,"max":a.max_health,"locked":a.protected,"angle":a.rotation.y}

func _snapshot(i: int) -> void:
	var f=fighters[i]
	var units := []
	var actions := []
	var lane=arena.flow.lane
	for j in fighters:
		var a=fighters[j].player
		if j/3!=i/3 and a not in f.enemies:
			continue
		units.append({"id":str(j),"side":j/3,"kind":"hero","x":a.position.x,"y":a.position.y,"z":a.position.z,"dx":a.forward_direction.x,"dz":a.forward_direction.z,"hp":a.health,"max":a.max_health,"block":a.blocking,"hidden":lane!=null and lane.siege and a not in lane.teams[1-j/3][0].enemies and arena.field.brush_at(a.position)>=0})
		for event in events:
			if event[0]==j:
				actions.append(event)
	var hint := "%ds"%maxi(0,ceili(120.-arena.flow.timer))
	if lane:
		hint="%d – %d   ·   %ds"%[lane.score[0],lane.score[1],maxi(0,ceili((210. if lane.siege else 180.)-arena.flow.timer))]
		if lane.dummy:
			units.append(_unit("dummy",lane.dummy,1,"minion"))
			hint="Tập tự do"
		if lane.siege:
			for side in 2:
				units.append(_unit("b"+str(side),lane.bases[side],side,"base"))
				for tower in lane.towers[side]:
					var row=_unit("t%d%d"%[side,int(tower.inner)],tower,side,"tower")
					row.inner=tower.inner
					row.aim=tower.locked_target==f.player and tower.health>0
					units.append(row)
				for soldier in lane.troops[side]:
					if side==i/3 or soldier in f.enemies:
						units.append(_unit("m"+str(soldier.get_instance_id()),soldier,side,"minion"))
			hint="Lõi %d%%   %s   %d%%"%[ceili(lane.bases[0].health/12.),hint,ceili(lane.bases[1].health/12.)]
	var s=f.skills
	send.call(users[i],{"type":"snapshot","code":code,"seq":seq,"units":units,"events":actions,"hint":hint,"mana":f.mana,"ult":f.ultimate_charge,"basic":s.basic_left,"cd1":maxf(0.,f._skill1_ready_at-f.skill_clock),"cd2":maxf(0.,f._skill2_ready_at-f.skill_clock),"dash":f.player.get_dash_cooldown_remaining(),"lock":s.cast_lock,"cast":s.pending,"left":s.remaining,"offer":f.chaos.offered if f.chaos else [],"seconds":ceili(_choice_time()) if f.chaos else 0,"status":s.touch_status(),"counter":maxf(0.,f.guard_control.counter_until-f.skill_clock),"cards":f.chaos.owned if f.chaos else []})

func result(title: String,score: String,won: bool) -> void:
	ended=true
	var rows := []
	for i in users:
		var outcome := "draw" if title=="Hòa" else "win" if won==(i<3) else "loss"
		if running and names[i]!="" and not (arena.flow.lane and arena.flow.lane.dummy):
			rows.append([names[i],outcome])
		send.call(users[i],{"type":"result","code":code,"outcome":outcome,"score":score})
	scored.emit(rows)
