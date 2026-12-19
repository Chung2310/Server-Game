extends "res://scripts/game.gd"

# Local opponent. The two arenas share the collision field, never controls or stats.
enum Tier { EASY, NORMAL, HARD }
const TIER_NAMES := ["Dễ","Thường","Khó"]
var difficulty := randi_range(Tier.EASY,Tier.HARD)
var host
var in_lane := false
var think_in := .65
var side := 1.
var strafe_left := 0.
var defend_until := 0.
var react_at := 0.
var next_defense := 0.
var last_opening := false
var foe

func tier_name() -> String:
	return TIER_NAMES[difficulty]

func _ready() -> void:
	set_process_input(false)
	set_process_unhandled_input(false)
	set_process_unhandled_key_input(false)
	host=get_parent()
	foe=host.player
	config={"mode":"bot_duel"}
	field=host.field
	_create_player()
	match difficulty:
		Tier.EASY:
			think_in=1.1
			player.spell_power*=.7
			_cooldown_scale=1.3
		Tier.HARD:
			think_in=.18
			player.max_health*=1.5
			player.health=player.max_health
			player.spell_power*=1.4
			_cooldown_scale=.7
	player.position=field.safe_spawn(Vector3(0,0,-4))
	player.face_direction(Vector3.BACK)
	if not in_lane:
		enemies.append(foe)
		host.enemies.append(player)
	skills=HeroSkills.new()
	add_child(skills)
	skills.setup(self,player.hero_id)
	guard_control=preload("res://scripts/combat_guard.gd").new()
	add_child(guard_control)
	guard_control.setup(self,false)

func _process(delta: float) -> void:
	if in_lane:
		var best := INF
		foe=null
		for candidate in enemies:
			if not is_instance_valid(candidate) or candidate.health<=0:
				continue
			var distance := player.position.distance_to(candidate.position)
			if distance<best:
				best=distance
				foe=candidate
	if player.health<=0 or host.flow.phase=="over":
		return
	if not is_instance_valid(foe) or foe.health<=0:
		player.move_input=Vector2.ZERO
		guard_control.release()
		return
	skill_clock+=delta
	if skill_clock>regen_at and skills.pending<0:
		mana=minf(100,mana+12.*minf(delta,skill_clock-regen_at))
	think_in-=delta
	strafe_left-=delta
	if guard_control.held and skill_clock>=defend_until:
		guard_control.release()
	if think_in>0.:
		return
	var hard := difficulty==Tier.HARD
	match difficulty:
		Tier.EASY: think_in=randf_range(.48,.72)
		Tier.NORMAL: think_in=randf_range(.14,.24)
		Tier.HARD: think_in=randf_range(.045,.075)
	var gap: Vector3=foe.global_position-player.global_position
	gap.y=0
	var distance := gap.length()
	var dir := gap.normalized() if distance>.01 else Vector3.BACK
	var lateral := Vector3(-dir.z,0,dir.x)
	if strafe_left<=0:
		strafe_left=randf_range(1.1,2.2)
		side=-side
	lateral*=side
	var id: String=player.hero_id
	var ranged := id in ["mi_nuong","lac_an","son_tinh"]
	var reach := 6.5 if ranged else (2.9 if id=="tran_binh" else 2.15)
	var visible: bool=field.clear(player.position+Vector3.UP,foe.position+Vector3.UP,.12)
	var path_clear: bool=field.clear(player.position,foe.position,field.BOT)
	var direction := Vector3.ZERO
	if not visible or (not path_clear and not ranged) or distance>reach+.4:
		direction=field.steer(player.position,foe.position,field.BOT)
	elif ranged and foe is PlayerScript and distance<(5.2 if hard else 4.):
		direction=(-dir+lateral*.7).normalized()
	elif distance<reach and not (id=="mi_nuong" and skills.focus<.8):
		direction=lateral*(.95 if hard else .6)
	player.move_input=Vector2(direction.x,direction.z)
	if skills.pending>=0 or skills.cast_lock>0 or player.is_invulnerable():
		return
	if hard and foe is PlayerScript and foe.is_invulnerable():
		return
	if guard_control.counter_ready() and visible and distance<reach+1.:
		skills.basic(dir)
		return
	if guard_control.held:
		return
	var opposing=foe.get_parent().skills if foe is PlayerScript else null
	var threat: bool=opposing!=null and (opposing.pending>=0 or (distance<4. and opposing.winding_basic))
	if threat and not last_opening:
		react_at=skill_clock+(.04 if hard else randf_range(.16,.3))
	last_opening=threat
	var timing := .14 if hard else .45
	if difficulty!=Tier.EASY and visible and skill_clock>=next_defense and threat and skill_clock>=react_at and opposing.remaining<timing:
		next_defense=skill_clock+(.65 if hard else randf_range(2.2,3.6))
		if player.get_dash_cooldown_remaining()<=0 and (opposing.pending==2 or randf()<(.35 if hard else .55)):
			player.move_input=Vector2(lateral.x,lateral.z)
			player.try_dash()
			return
		if guard_control.available():
			guard_control.press()
			defend_until=skill_clock+(.34 if hard else .52)
			return
	# Stay free to dodge during an enemy wind-up.
	if hard and visible and threat and skill_clock>=next_defense and (guard_control.available() or player.get_dash_cooldown_remaining()<=0):
		return
	if not visible or not path_clear and not ranged:
		return
	if hard and foe is PlayerScript and ranged and distance>3.:
		var lead: Vector3=foe.velocity*minf(distance*.025,.25)
		lead.y=0
		dir=(gap+lead.limit_length(1.5)).normalized()
	if hard and foe is PlayerScript and foe.blocking:
		if distance<reach+.65:
			skills.basic(dir)
		return
	var first_ready: bool=skill_clock>=_skill1_ready_at and mana>=10
	var second_ready: bool=skill_clock>=_skill2_ready_at and mana>=25
	if ultimate_charge>=100 and mana>=40 and distance<(8. if ranged or id=="phu_dong" else 5.):
		skills.cast(2,dir)
		return
	var use_second := false
	match id:
		"phu_dong": use_second=distance<4. and (skills.heat>=2 or player.health<player.max_health*.45)
		"lac_an": use_second=skills.seeds.size()>=2 or distance<3.
		"mi_nuong": use_second=distance<4.
		"tran_binh": use_second=distance<3.8
		"son_tinh": use_second=distance<7. and not is_instance_valid(skills.lotus)
		"yet_kieu": use_second=distance>3. and distance<=7.5
	if second_ready and use_second:
		skills.cast(1,dir)
		return
	var first_range: float={"phu_dong":4.4,"lac_an":9.,"mi_nuong":10.,"tran_binh":5.5,"son_tinh":5.3,"yet_kieu":3.4}[id]
	var prepared: bool=(id!="yet_kieu" or skills.mark_time>0) and (id!="son_tinh" or skills.stones>0) and (id!="mi_nuong" or skills.focus>=.8)
	if first_ready and prepared and distance<=first_range:
		skills.cast(0,dir)
	elif distance<reach+.65:
		skills.basic(dir)
