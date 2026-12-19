extends Node

const CARDS := ["storm","frost","salvo","mirror","nova","hunt","trade","wind","ward","tempo","moon","rift"]

var game
var reveal_left := 0.
var physical_targets: Array[Node3D]=[]
var hero: String
var owned: Array=[]
var offered: Array=[]
var hunt := 0
var attacks := 0
var spells := 0
var wind := false
var drain_until := 0.
var heal_at := 0.

func setup(arena) -> void:
	game=arena
	hero=game.player.hero_id
	game.player.dash_started.connect(dash)

func deal() -> void:
	var pool := CARDS.duplicate()
	pool.append("special")
	for id in owned+offered:
		pool.erase(id)
	if owned.size()>=2:
		pool.erase("hunt")
	pool.shuffle()
	if owned.is_empty():
		pool.erase("special")
		pool.push_front("special")
	offered=pool.slice(0,3)

func choose(id: String) -> bool:
	if id not in offered:
		return false
	owned.append(id)
	offered.clear()
	return true

func _pulse(p: Vector3,r: float,damage: float,stun:=0.) -> void:
	for target in physical_targets:
		if not is_instance_valid(target) or target.health<=0 or target.position.distance_to(p)>r:
			continue
		game.apply_damage(target,damage,"physical",1.,game.player,0.,stun,0.)

func _bolts(count: int,reach: float,damage: float) -> void:
	var p: Vector3=game.player.position
	for target in game.skills._targets(p,reach).slice(0,count):
		game.apply_damage(target,damage,"lightning",1.,game.player,0.,0.,0.)

func dash() -> void:
	var p: Vector3=game.player.position
	if "storm" in owned:
		_bolts(3,6,22)
	wind="wind" in owned
	if "special" in owned:
		if hero=="phu_dong":
			game.skills.heat=mini(game.skills.heat+1,3)
			game.skills.heat_left=4
			if game.skills.heat==3:
				_pulse(p,4,40)
		elif hero=="yet_kieu":
			_pulse(p,3,26)
			game.skills._after(.32,func(): _pulse(p,3,26))

func perfect() -> void:
	if "mirror" in owned:
		game.mana=minf(100,game.mana+12)
		_pulse(game.player.position,4,45)
	if "special" in owned and hero=="tran_binh":
		game.skills.energy=3
		_bolts(4,8,25)

func basic(aim: Vector3) -> void:
	attacks+=1
	if wind:
		wind=false
		_pulse(game.player.position,4,26)
	if "salvo" in owned and attacks%3==0:
		_bolts(3,9,16)
	if "tempo" in owned and attacks%4==0:
		game._skill1_ready_at=maxf(0,game._skill1_ready_at-2.)
		game._skill2_ready_at=maxf(0,game._skill2_ready_at-2.)
		game.mana=minf(100,game.mana+10)
	if "special" in owned:
		if hero=="lac_an" and attacks%2==0:
			for side in [-1,1]:
				game.skills._shoot(game.player.position,aim.rotated(Vector3.UP,side*.21),10,1)
		if hero=="mi_nuong" and attacks%3==0:
			for side in [-2,-1,1,2]:
				game.skills._shoot(game.player.position,aim.rotated(Vector3.UP,side*.16),11,4)

func hit() -> void:
	if game.skill_clock<drain_until and game.skill_clock>=heal_at:
		heal_at=game.skill_clock+.3
		game.player.heal(4)

func cast(slot: int) -> void:
	spells+=1
	var actor=game.player
	if "ward" in owned and spells%3==0:
		actor.activate_shield(2.)
		actor.heal(8)
	if slot==0:
		if "hunt" in owned and hunt>=5:
			_bolts(2 if hunt>=12 else 1,10,38)
		if "trade" in owned:
			actor.health=maxf(1.,actor.health-5.)
			game.mana=minf(100,game.mana+18)
			game._skill1_ready_at=lerpf(game._skill1_ready_at,game.skill_clock,.45)
		if "rift" in owned:
			var targets: Array=game.skills._targets(actor.position,10.)
			if not targets.is_empty():
				var pos: Vector3=targets[0].position
				game.skills._after(.5,func(): _pulse(pos,3,38))
		if "special" in owned and hero=="son_tinh":
			_pulse(actor.position,5,30)
	elif slot==1:
		if "wind" in owned:
			actor.reset_dash_cooldown()
		if "frost" in owned:
			_pulse(actor.position,4,24,.7)
		if "special" in owned and hero=="son_tinh":
			game.skills.stones=3
	else:
		if "moon" in owned:
			game.mana=minf(100,game.mana+25)
			drain_until=game.skill_clock+4
		if "nova" in owned:
			for i in 3:
				game.skills._after(.25+i*.5,func(): _pulse(actor.position,5,28))
