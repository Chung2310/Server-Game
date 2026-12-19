extends Node

const NAMES := {"phu_dong":"Hỏa Chấn","lac_an":"Liên Kích","mi_nuong":"Tam Tiễn","tran_binh":"Lôi Phản","son_tinh":"Thạch Chấn","yet_kieu":"Song Ảnh"}
const WINDOW := .2
const REARM := .55
var game
var actor
var held := false
var started := 0.
var ready_at := 0.
var parried := false
var counter_until := 0.
var cue := ""
var combo := 0
var combo_until := 0.
var bonus_ready := 0.

func setup(arena, _show_ui:=true) -> void:
	game=arena
	actor=game.player
	actor.dash_started.connect(release)

func available() -> bool:
	return actor.health>0 and game.skill_clock>=ready_at and game.mana>=8 and game.skills.pending<0 and game.skills.cast_lock<=0 and not actor.is_invulnerable()

func press() -> void:
	if held or get_tree().paused or not available():
		return
	held=true
	actor.blocking=true
	parried=false
	started=game.skill_clock

func release() -> void:
	if not held:
		return
	held=false
	actor.blocking=false
	ready_at=game.skill_clock+REARM

func counter_ready() -> bool:
	return game.skill_clock<counter_until

func perfect(reason: String) -> void:
	if game.chaos:
		game.chaos.perfect()
	cue=reason
	counter_until=game.skill_clock+2.
	game.skills.basic_left=0.

func defend() -> float:
	if not held:
		return 1.
	if not parried and game.skill_clock-started<=WINDOW:
		parried=true
		if game.items:
			game.items.on_parry()
		perfect("Đỡ chuẩn")
		if actor._shield_timer>0:
			actor.blocked.emit()
		return 0.
	if game.mana<8:
		release()
		return 1.
	game.mana-=8
	if game.mana<8:
		release()
	# Use the stronger of the two defenses.
	return 1. if actor._shield_timer>0 else .35

func hit() -> void:
	combo=combo+1 if game.skill_clock<combo_until else 1
	combo_until=game.skill_clock+1.8
	if combo%5==0 and game.skill_clock>=bonus_ready:
		bonus_ready=game.skill_clock+3.
		game.mana=minf(100,game.mana+8)

func _process(delta: float) -> void:
	if actor.health<=0:
		release()
		counter_until=0
		combo=0
	if held:
		game.mana=maxf(0,game.mana-14*delta)
		game.regen_at=game.skill_clock+.45
		if game.mana<8:
			release()
	if game.skill_clock>=combo_until:
		combo=0

func counter(aim: Vector3) -> void:
	counter_until=0.
	var s=game.skills
	var p: Vector3=actor.global_position
	var foes: Array=s._targets(p,8.,aim,.15)
	match actor.hero_id:
		"phu_dong":
			s.heat=3
			s.heat_left=4.

			s._area(p,4.,36,"fire",0,.5,false,.75,.75)
		"lac_an":

			for foe in foes.slice(0,3):

				s._plant(foe.position)
				game.apply_damage(foe,30,"fire",1.,actor)
		"mi_nuong":
			for i in [-1,0,1]:
				s._shoot(p,aim.rotated(Vector3.UP,i*.15),22,4).armor_piercing=true
			s.drawn=2.
			s.focus=.8
		"tran_binh":
			s.energy=3
			actor.activate_shield(1.25)

			s._area(p,5.,32,"lightning",0,.75)
		"son_tinh":
			s.stones=3
			actor.heal(10)

			s._area(p,4.5,26,"wind",1.,.6,false,.9,.6)
		"yet_kieu":
			if not foes.is_empty():
				var prey=foes[0]
				var at: Vector3=prey.position
				s._cut_path(at+p.direction_to(at)*1.2)
				if is_instance_valid(prey) and prey.health>0 and actor.position.distance_to(at)<2.8:

					game.apply_damage(prey,24,"lightning",1.,actor)
