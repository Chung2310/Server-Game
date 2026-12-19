extends Node3D

var team: int
var core: bool
var protected := false
var health: float
var max_health: float
var defense := 0.
var element_resistances := {}
var cooldown := 0.
var stunned := 0.
var tint: Color

func setup(side: int,base: bool,color: Color) -> void:
	team=side
	core=base
	tint=color
	max_health=1200. if base else 68.
	health=max_health
	if core:
		add_to_group("boss")
		defense=270
		rotation.y=preload("res://scripts/bridge_field.gd").ANGLE

func take_damage(amount: float,_slow:=0.,stun:=0.) -> void:
	if protected:
		return
	health=maxf(0.,health-amount)
	if not core:
		stunned=maxf(stunned,stun)

func tick(delta: float,targets: Array,arena) -> void:
	cooldown-=delta
	stunned-=delta
	if stunned>0. or health<=0.:
		return
	var target
	var best := INF
	for candidate in targets:
		if candidate.health<=0:
			continue
		var d := position.distance_to(candidate.position)
		if d<best:
			best=d
			target=candidate
	if target==null:
		return
	if not core:
		var flat: Vector3=target.position
		flat.y=position.y
		if position.distance_to(flat)>.01:
			look_at(flat)
	if best>(7. if core else 2.6):
		if not core:
			var heading: Vector3=target.position-position
			heading.y=0
			position=arena.field.slide(position,heading.normalized()*4.55*delta,.32)
	elif cooldown<=0:
		cooldown=.84 if core else 1.15
		arena.apply_damage(target,25. if core else 7.,"physical",1.,self)
