extends "res://scripts/lane_unit.gd"

const RANGE := 6.6
const WINDUP := .42
const INTERVAL := 1.15
var inner := false
var locked_target: Node3D
var aggressor: Node3D
var aggro_left := 0.
var volley := 0
var windup := 0.
var head: Node3D

func build(side: int,second: bool,color: Color) -> void:
	team=side
	inner=second
	core=true
	tint=color
	health=420. if inner else 360.
	max_health=health
	defense=150.
	protected=inner
	add_to_group("boss")
	rotation.y=preload("res://scripts/bridge_field.gd").ANGLE

func take_damage(amount: float,_slow:=0.,_stun:=0.) -> void:
	if health<=0 or protected:
		return
	health=maxf(0.,health-amount)

func inside(actor) -> bool:
	if not is_instance_valid(actor) or actor.health<=0:
		return false
	var offset: Vector3=actor.position-position
	return offset.x*offset.x+offset.z*offset.z<=RANGE*RANGE

func retaliate(source,victim) -> void:
	if health>0 and inside(victim) and inside(source):
		aggressor=source
		aggro_left=2.6

func _pick(targets: Array) -> Node3D:
	if aggro_left>0 and inside(aggressor) and aggressor in targets:
		return aggressor
	aggressor=null
	var nearest: Node3D
	var best := INF
	for actor in targets:
		if not inside(actor) or actor.is_in_group("boss"):
			continue
		var weight := position.distance_squared_to(actor.position)
		if actor is CharacterBody3D:
			weight+=100.
		if actor==locked_target:
			weight-=50.
		if weight<best:
			nearest=actor
			best=weight
	return nearest

func tick(delta: float,targets: Array,arena) -> void:
	if health<=0:
		return
	cooldown-=delta
	aggro_left-=delta
	var selected := _pick(targets)
	if selected!=locked_target or not is_instance_valid(selected):
		locked_target=selected
		volley=0
		windup=0.
	if not is_instance_valid(locked_target):
		return
	if windup<=0.:
		if cooldown>0.:
			return
		windup=WINDUP
	else:
		windup-=delta
	if windup<=0.:
		cooldown=INTERVAL-WINDUP
		var power := 34. if locked_target is CharacterBody3D else 24.
		arena.apply_damage(locked_target,power*(1.+volley*.2),"lightning",1.,self)
		volley=mini(volley+1,3)
