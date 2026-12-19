extends Node3D

const PlayerScript = preload("res://scripts/player.gd")
const DamageSystem = preload("res://scripts/damage_system.gd")

var config := {}
var flow
var growth
var chaos
const LaneUnit=preload("res://scripts/lane_unit.gd")
signal hero_struck(source: Node, victim: Node)
var guard_control
var items
var player: Node3D
const Battlefield = preload("res://scripts/battlefield.gd")
var field: Battlefield
var enemies: Array[Node3D] = []
var boss_ref: Node3D
const HERO_IDS := ["lac_an", "phu_dong", "mi_nuong", "tran_binh", "son_tinh", "yet_kieu"]
var current_hero_index := HERO_IDS.find("phu_dong")
const HeroSkills = preload("res://scripts/hero_skills.gd")
var skills: HeroSkills
var skill_clock := 0.0
var mana := 100.0
var regen_at := 0.0
var _skill1_ready_at := 0.0
var _skill2_ready_at := 0.0
var current_map_index := 0
var _cooldown_scale := 1.0
var _ultimate_gain_scale := 1.0
var kills := 0
var _dodge_shown := false
var ultimate_charge := 0.0
var ultimate_element := "fire"

func _clear_attack() -> void:
	if guard_control:
		guard_control.release()

func _ready() -> void:
	current_hero_index=config.hero
	current_map_index=config.map
	var bridge: bool=config.room_map==3
	field=preload("res://scripts/bridge_field.gd").new() if bridge else Battlefield.new()
	add_child(field)
	if bridge:
		field.build_lane()
	else:
		field.build(current_map_index)
	_create_player()
	skills=HeroSkills.new()
	field.add_child(skills)
	skills.setup(self,player.hero_id)
	guard_control=preload("res://scripts/combat_guard.gd").new()
	add_child(guard_control)
	guard_control.setup(self)
	flow=preload("res://scripts/match_flow.gd").new()
	add_child(flow)
	flow.setup(self,config)

func _process(delta: float) -> void:
	skill_clock+=delta
	if player.health<=0:
		_clear_attack()
	if skill_clock>regen_at and skills.pending<0 and player.health>0:
		mana=minf(100,mana+12*minf(delta,skill_clock-regen_at))
	flow.tick(delta)

func _create_player() -> void:
	player = PlayerScript.new()
	player.hero_id = HERO_IDS[current_hero_index]
	player.position = Vector3.ZERO
	add_child(player)
	player.dash_started.connect(_reset_dodge)

func damage_targets() -> Array:
	return chaos.physical_targets if chaos else enemies

func apply_damage(
	target: Node3D,
	base_damage: float,
	element: String,
	attack_multiplier: float = 1.0,
	source: Node = null,
	slow_duration: float = 0.0,
	stagger_duration: float = 0.0,
	ultimate_gain_per_damage: float = 0.12
) -> Dictionary:
	if not is_instance_valid(target) or base_damage<=0.:
		return {"amount":0.0,"critical":false}
	if target is LaneUnit and (target.protected or target.health<=0):
		return {"amount":0.0,"critical":false}
	var defender = target.get_parent() if target is PlayerScript else null
	if defender and target.is_invulnerable():
		defender.dodge_feedback()
		return {"amount":0.0,"critical":false,"dodged":true}
	var source_power := 1.0
	var source_crit_chance := 0.0
	var source_crit_multiplier := 1.5
	if is_instance_valid(player) and source == player:
		source_power = player.spell_power
		source_crit_chance = player.crit_chance
		source_crit_multiplier = player.crit_multiplier
		if target == boss_ref and boss_ref.exposed > 0.0:
			attack_multiplier *= 1.35
		if growth:
			attack_multiplier *= growth.outgoing(target) * items.multiplier(target)
			if flow.events.gift == 0:
				attack_multiplier *= 1.2
	elif growth and target == player:
		if base_damage > 0:
			items.defend()
		if flow.events.gift == 1:
			attack_multiplier *= 0.75
		attack_multiplier *= growth.incoming(source, base_damage)
	if defender and defender.guard_control and defender.guard_control.held:
		var reduction: float=defender.guard_control.defend()
		if reduction==0.:
			return {"amount":0.,"critical":false,"blocked":true}
		attack_multiplier*=reduction
	var result := DamageSystem.calculate(
		base_damage,
		element,
		target,
		source_power,
		attack_multiplier,
		source_crit_chance,
		source_crit_multiplier
	)
	var final_damage: float = result.get("amount", 0.0)
	if final_damage <= 0.0:
		return result
	if defender and defender.chaos:
		defender.chaos.reveal_left=maxf(defender.chaos.reveal_left,1.)
	if defender and source==player and target in damage_targets() and target.health>0:
		hero_struck.emit(source,target)
	if guard_control and source==player and target in damage_targets() and target.health>0:
		guard_control.hit()
		if chaos:
			chaos.hit()
		if items:
			items.on_damage(true)
	elif items and target==player:
		items.on_damage(false)
	if flow and flow.phase=="practice" and source==player and target==flow.practice.target and target.health>0:
		flow.practice.total+=minf(target.health,final_damage)
		flow.practice.hits+=1
	if target.has_method("take_damage"):
		target.call("take_damage", final_damage, slow_duration, stagger_duration)
	elif target.has_method("receive_damage"):
		target.call("receive_damage", final_damage)
		if defender and target._shield_timer>0:
			final_damage*=.25
			result.amount=final_damage
	if is_instance_valid(player) and source == player and ultimate_gain_per_damage > 0.0:
		var hero_bonus := float(player.get("ultimate_gain_bonus")) if player.get("ultimate_gain_bonus") != null else 1.0
		_grant_ultimate_charge(final_damage * ultimate_gain_per_damage * _ultimate_gain_scale * hero_bonus)
	return result

func _pull_enemies(center: Vector3, radius: float, force: float) -> void:
	for enemy in damage_targets().duplicate():
		if not is_instance_valid(enemy):
			continue
		var offset: Vector3 = center - enemy.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance > 0.01 and distance < radius:
			enemy.global_position = field.slide(enemy.global_position, offset.normalized() * force * (1.0 - distance / radius), Battlefield.BOSS if enemy.is_in_group("boss") else Battlefield.BOT)

func _grant_ultimate_charge(amount: float) -> void:
	ultimate_charge = clampf(ultimate_charge + amount, 0.0, 100.0)

func _reset_dodge() -> void:
	_dodge_shown=false

func dodge_feedback() -> void:
	if _dodge_shown or not player.is_invulnerable():
		return
	_dodge_shown=true
	if guard_control and player._dash_timer>=player.DASH_DURATION-.12:
		guard_control.perfect("Né chuẩn")

func on_projectile_hit(enemy: Node3D, spell_id: String, damage: float, hit_position: Vector3, armor_piercing := false) -> void:
	if not is_instance_valid(enemy):
		return
	var slow_duration := 1.8 if spell_id == "ice" else 0.0
	if armor_piercing:
		damage *= 1.0 + maxf(0,enemy.defense)/DamageSystem.DEFENSE_SCALE
	apply_damage(enemy, damage, spell_id, 1.0, player, slow_duration, 0.0, 0.18)
	if spell_id == "fire":
		# Small splash damage around fireball impact
		for other in enemies.duplicate():
			if other != enemy and is_instance_valid(other) and other.global_position.distance_to(enemy.global_position) <= 1.9:
				apply_damage(other, damage * 0.55, "fire", 1.0, player, 0.0, 0.0, 0.1)
