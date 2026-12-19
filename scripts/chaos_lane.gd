extends Node

const Unit=preload("res://scripts/lane_unit.gd")
const Cards=preload("res://scripts/chaos_cards.gd")
const COLORS := [Color("43ffe2"),Color("ff676d")]
const PICKS := [0.,25.,55.,90.]
const LIMIT := 210
var game
var flow
var teams := [[],[]]
var bases := []
var towers := [[],[]]
var breached := [0,0]
var troops := [[],[]]
var respawn := {}
var score := [0,0]
var next_wave := 0.
var turn := 0
var siege := true
var hosted := false
var dummy
const TEAM_LIMIT := 180
const WIN_SCORE := 5

func spawn_at(side: int,index: int) -> Vector3:
	if dummy:
		return game.field.safe_spawn(Vector3([0,-2,2][index],0,4))
	if siege:
		return game.field.point([0,-2,2][index],(game.field.BASE-4)*(1-2*side))
	return game.field.safe_spawn(Vector3([0,-3,3][index],0,7*(1-2*side)))

func facing(side: int) -> Vector3:
	return game.field.point(0,2*side-1) if siege else Vector3(0,0,2*side-1)

func setup(arena) -> void:
	game=arena
	hosted=game.config.get("hosted",false)
	flow=game.flow
	siege=game.config.mode=="chaos"
	var lineup: Array=game.config.get("teams",[])
	if not lineup.is_empty() and lineup[1].is_empty():
		dummy=Unit.new()
		game.add_child(dummy)
		dummy.setup(1,false,COLORS[1])
		dummy.position=game.field.safe_spawn(Vector3.ZERO)
		dummy.max_health=1000.
		dummy.health=dummy.max_health
	var ids := [0,1,2,3,4,5]
	ids.erase(game.current_hero_index)
	ids.shuffle()
	for side in 2:
		if siege:
			var base := Unit.new()
			game.add_child(base)
			base.position=game.field.point(0,game.field.BASE*(1-side*2))
			base.setup(side,true,COLORS[side])
			base.protected=true
			bases.append(base)
			for index in 2:
				var tower := preload("res://scripts/guard_tower.gd").new()
				game.add_child(tower)
				tower.position=game.field.point((1.5 if index==0 else -1.5)*(1-2*side),(10.+10.*index)*(1-2*side))
				tower.build(side,index==1,COLORS[side])
				towers[side].append(tower)
		var count: int=3 if lineup.is_empty() else lineup[side].size()
		for i in count:
			var fighter=game
			if side!=0 or i!=0:
				fighter=load("res://scripts/duel_bot.gd").new()
				fighter.current_hero_index=ids.pop_back() if lineup.is_empty() else lineup[side][i].hero
				fighter.difficulty=1 if lineup.is_empty() else lineup[side][i].difficulty
				fighter.in_lane=true
				if hosted:
					fighter.set_meta("human",lineup[side][i].human)
				game.add_child(fighter)
			teams[side].append(fighter)
			var actor=fighter.player
			actor.set_meta("lane_layer",actor.collision_layer)
			actor.set_meta("lane_mask",actor.collision_mask)
			actor.position=spawn_at(side,i)
			actor.face_direction(facing(side))
			if not dummy:
				actor.max_health*=1.65
			actor.health=actor.max_health
			if siege:
				fighter.chaos=Cards.new()
				fighter.add_child(fighter.chaos)
				fighter.chaos.setup(fighter)
	if siege:
		for side in 2:
			for f in teams[side]:
				for tower in towers[1-side]:
					f.hero_struck.connect(tower.retaliate)
	_targets()
	if not siege:
		return
	_wave()
	_defenses()
	_targets()
	offer()

func offer() -> void:
	if hosted:
		for team in teams:
			for f in team:
				f.chaos.deal()
				if f!=game and not f.get_meta("human",false):
					f.chaos.choose(f.chaos.offered.pick_random())
		turn+=1
		return

func _wave() -> void:
	next_wave=flow.timer+13.
	for side in 2:
		for x in [-1,1]:
			if troops[side].size()>=6:
				break
			var minion := Unit.new()
			game.add_child(minion)
			minion.position=game.field.point(x*1.6,(game.field.BASE-6)*(1-2*side))
			minion.setup(side,false,COLORS[side])
			troops[side].append(minion)

func front(side: int) -> Node3D:
	return towers[side][breached[side]] if breached[side]<2 else bases[side]

func _defenses() -> void:
	for side in 2:
		if breached[side]<2 and front(side).health<=0:
			breached[side]+=1
			var next=front(side)
			next.protected=false
		var target=front(side)
		target.defense=150. if breached[side]<2 else 270.
		for attacker in troops[1-side]:
			if attacker.health>0 and attacker.position.distance_to(target.position)<=7.:
				target.defense=30.
				break

func _spotted(side: int,actor,patch: int) -> bool:
	var p: Vector3=actor.position
	p.y=0
	if bases[side].position.distance_squared_to(p)<=64.:
		return true
	for tower in towers[side]:
		if tower.health>0 and tower.inside(actor):
			return true
	var concealed: bool=patch>=0 and (actor is Unit or actor.get_parent().chaos.reveal_left<=0.)
	for scout in teams[side]:
		if scout.player.health<=0:
			continue
		var q: Vector3=scout.player.position
		q.y=0
		if q.distance_squared_to(p)<=11.5*11.5 and (not concealed or game.field.brush_at(q)==patch):
			return true
	for unit in troops[side]:
		if unit.health>0 and unit.position.distance_squared_to(p)<=6.5*6.5 and (not concealed or game.field.brush_at(unit.position)==patch):
			return true
	return false

func _targets() -> void:
	for side in 2:
		var targets: Array[Node3D]=[]
		var physical: Array[Node3D]=[]
		for f in teams[1-side]:
			var actor=f.player
			if actor.health<=0:
				continue
			var patch: int=game.field.brush_at(actor.position) if siege else -1
			var seen := not siege or _spotted(side,actor,patch)
			if seen:
				targets.append(actor)
			physical.append(actor)
		for minion in troops[1-side]:
			if minion.health<=0:
				continue
			var seen := _spotted(side,minion,game.field.brush_at(minion.position))
			if seen:
				targets.append(minion)
			physical.append(minion)
		if siege:
			targets.append(front(1-side))
			physical.append(front(1-side))
		elif dummy and side==0:
			targets.append(dummy)
		for f in teams[side]:
			f.enemies=targets
			if siege:
				f.chaos.physical_targets=physical

func tick(delta: float) -> void:
	if siege and (bases[0].health<=0 or bases[1].health<=0 or flow.timer>=LIMIT):
		var diff: float=bases[0].health-bases[1].health
		if is_zero_approx(diff):
			diff=breached[1]-breached[0]
		if is_zero_approx(diff):
			diff=score[0]-score[1]
		flow.finish("Hòa" if diff==0 else ("Chiến thắng" if diff>0 else "Thất bại"),diff>0)
		return
	for side in 2:
		for minion in troops[side].duplicate():
			if minion.health<=0:
				troops[side].erase(minion)
				minion.queue_free()
				for f in teams[1-side]:
					if "hunt" in f.chaos.owned:
						f.chaos.hunt=mini(12,f.chaos.hunt+1)
		for i in teams[side].size():
			var f=teams[side][i]
			var actor=f.player
			if actor.health<=0:
				if not respawn.has(f):
					score[1-side]+=1
					respawn[f]=flow.timer+6.
					f._clear_attack()
					f.skills.cancel()
					actor.hide()
					actor.collision_layer=0
					actor.collision_mask=0
				elif flow.timer>=respawn[f]:
					respawn.erase(f)
					actor.respawn()
					actor.collision_layer=actor.get_meta("lane_layer")
					actor.collision_mask=actor.get_meta("lane_mask")
					actor.position=spawn_at(side,i)
					actor.move_input=Vector2.ZERO
					actor.face_direction(facing(side))
					actor.show()
					actor.activate_shield(1.5)
					f.mana=100.
				continue
			if siege:
				f.chaos.reveal_left=maxf(0.,f.chaos.reveal_left-delta)
			f._grant_ultimate_charge(delta*3.)
	if not siege:
		if dummy:
			if dummy.health<=0:
				dummy.health=dummy.max_health
				dummy.position=game.field.safe_spawn(Vector3.ZERO)
		elif score.max()>=WIN_SCORE or flow.timer>=TEAM_LIMIT:
			flow.finish("Hòa" if score[0]==score[1] else ("Chiến thắng" if score[0]>score[1] else "Thất bại"),score[0]>score[1])
			return
		_targets()
		return
	if flow.timer>=next_wave:
		_wave()
	_defenses()
	_targets()
	for side in 2:
		var foes: Array=teams[side][0].enemies
		for tower in towers[side]:
			tower.tick(delta,foes,game)
		bases[side].tick(delta,foes,game)
		for minion in troops[side]:
			minion.tick(delta,foes,game)
	if bases[0].health>0 and bases[1].health>0 and turn<PICKS.size() and flow.timer>=PICKS[turn]:
		offer()
