extends Node3D

signal performed(slot: int)

const Projectile = preload("res://scripts/spell_projectile.gd")
const COOLDOWNS := {"lac_an":6.0,"phu_dong":5.2,"mi_nuong":4.8,"tran_binh":7.2,"son_tinh":7.8,"yet_kieu":4.2}
const RELEASE := {"lac_an":[.16,.41,.32],"phu_dong":[.206,.49,.12],"mi_nuong":[.105,.098,.39],"tran_binh":[.195,.16,.48],"son_tinh":[.18,.26,.16],"yet_kieu":[.144,.11,.095]}
var game
var actor
var hero: String
var cast_lock := 0.0
const COST := [10,25,40]
# Total time from input to impact, including the animation's normal windup.
const CHANNEL := {
	"lac_an":[0,.65,1.45], "phu_dong":[0,.8,1.05], "mi_nuong":[0,0,1.2],
	"tran_binh":[0,0,.95], "son_tinh":[0,.7,1.35], "yet_kieu":[0,0,.65]
}
var pending := -1
var remaining := 0.0
var direction := Vector3.ZERO
const BASIC := {"lac_an":.52,"phu_dong":.48,"mi_nuong":.36,"tran_binh":.55,"son_tinh":.57,"yet_kieu":.34}
const TIPS := {
	"lac_an":["Bắn thêm một hạt sen. Các sen đang có phóng tia vào địch gần chúng, vẫn giữ sen cho 2 hoặc 3.","Kích nổ toàn bộ sen. Trống làm choáng địch gần người.","Mặt trời rơi tại mỗi sen và phía trước."],
	"phu_dong":["Lao tối đa 3 m rồi chém tích nhiệt. Nối Tre Ngà khi đủ 3 tầng.","Tiêu hao nhiệt để tăng sát thương và hồi máu. Đủ 3 tầng sẽ gây choáng lâu.","Lao thẳng, cuốn địch theo và nạp đầy nhiệt."],
	"mi_nuong":["Bắn xuyên khi đã lên dây nhờ đứng yên, đánh thường, Mưa Tên hoặc tháp băng.","Bắn 7 tên hình quạt rồi bật lùi và lên dây ngay.","Dựng tháp băng tự bắn trong 6 giây. Đứng trong vòng để luôn lên dây."],
	"tran_binh":["Đâm xuyên hàng, xả điện. Khi có khiên, kéo lính trúng đòn về phía mình.","Đỡ đòn trong 3 giây để tích điện. Đỡ trong 0,6 giây đầu sẽ phản đòn.","Sét chuyền giữa các mục tiêu. Mỗi điện tích cho thêm một lần đánh."],
	"son_tinh":["Tiêu linh lực để hồi máu và tăng sức sóng. Đài sen phát sóng thứ hai.","Đặt đài phía trước để làm chậm và hồi máu theo nhịp.","Thu đài về, kéo địch dọc đường và hồi máu khi đón đài."],
	"yet_kieu":["Chém dấu ấn để gây thêm sát thương. Khi còn bóng, bóng chém thêm một lần.","Lướt xuyên địch. Bấm 2 lần nữa trong 3 giây để quay về bóng.","Dồn 6 nhát vào con mồi yếu nhất. Hạ gục để đổi mục tiêu và hồi Ảnh Trảm."]
}
var seeds: Array[Node3D] = []
var heat := 0
var heat_left := 0.0
var focus := 0.0
var drawn := 0.0
var tower: Node3D
var guard := 0.0
var energy := 0
var lotus: Node3D
var shadow: Node3D
var return_left := 0.0

const FIRST_CD := {"lac_an":3.2,"phu_dong":2.8,"mi_nuong":2.2,"tran_binh":3.0,"son_tinh":2.8,"yet_kieu":2.1}
const BASIC_TIPS := {
	"lac_an":"Gieo sen khi bắn trúng. Tích tối đa 4 sen trong 6 giây.",
	"phu_dong":"Quét tre cận chiến. Mỗi lần đánh trúng tích 1 nhiệt cho Tre Ngà.",
	"mi_nuong":"Bắn nhanh một mục tiêu. Trúng hai lần sẽ lên dây cho Xuyên Tâm.",
	"tran_binh":"Đâm thương. Đánh trúng khi đang giữ Khiên Đồng tích 1 điện.",
	"son_tinh":"Bắn ngọc tích linh lực. Mỗi lần trúng tích 1 tầng, tối đa 3.",
	"yet_kieu":"Chém và đánh dấu con mồi trong 3 giây. Đánh mạnh hơn khi còn bóng."
}
var basic_left := 0.0
var winding_basic := false
var queued_slot := -1
var queued_aim := Vector3.ZERO
var stones := 0
var arrows := 0
var marked: Node3D
var mark_time := 0.0

func rank(branch: int) -> int:
	return game.growth.ranks[branch] if game.growth else 0

func basic(aim: Vector3) -> void:
	if basic_left>0 or pending>=0 or cast_lock>0 or actor.health<=0 or actor.is_invulnerable() or get_tree().paused:
		return
	var riposte: bool=game.guard_control!=null and game.guard_control.counter_ready()
	if actor.blocking:
		if not riposte:
			return
		game.guard_control.release()
	if game.chaos:
		game.chaos.reveal_left=1.8
	performed.emit(-1)
	basic_left=BASIC[hero]
	winding_basic=true
	var delay: float = RELEASE[hero][0]*.8
	cast_lock=delay+.04
	actor.face_direction(aim)
	actor.lock_facing(-1)
	_after(delay,func():
		if riposte:
			game.guard_control.counter(aim)
		else:
			_basic_hit(aim)
		winding_basic=false
		cast_lock=0
		if queued_slot>=0:
			var next := queued_slot
			queued_slot=-1
			cast(next,queued_aim)
	)

func _basic_hit(aim: Vector3) -> void:
	if game.chaos:
		game.chaos.basic(aim)
	var p: Vector3 = actor.global_position
	var chest := p+Vector3.UP
	var foes: Array
	match hero:
		"lac_an":
			_shoot(p,aim,14,1)
		"phu_dong":
			foes=_targets(p,3.1,aim,.55)
			if not foes.is_empty():
				heat=mini(3,heat+1)
				heat_left=4
			for foe in foes:
				game.apply_damage(foe,17,"fire",1.,actor)
		"mi_nuong":
			var pierce := false
			if game.growth:
				game.growth.shots+=1
				if game.growth.shots>=game.growth.interval():
					game.growth.shots=0
					pierce=true
					if rank(0)==2:
						for side in [-1,1]:
							_shoot(p,aim.rotated(Vector3.UP,.2*side),16,6).armor_piercing=true
			var arrow := _shoot(p,aim,24 if pierce else 12,6 if pierce else 1)
			arrow.armor_piercing=pierce
			arrow.impact.connect(func(_at):
				arrows+=1
				if arrows==2:
					drawn=2
					focus=.8
					arrows=0
			)
		"tran_binh":
			foes=_targets(p,3.75,aim,.86)
			var end: Vector3 = game.field.trace(chest,chest+aim*3.7)
			if not foes.is_empty():
				end=foes[0].global_position+Vector3.UP
				if guard>0:
					energy=mini(3,energy+1)
				game.apply_damage(foes[0],18,"physical",1.,actor)
		"son_tinh":
			foes=_targets(p,8.5,aim,.96)
			var end: Vector3 = game.field.trace(chest,chest+aim*8.5)
			if not foes.is_empty():
				end=foes[0].global_position+Vector3.UP
				stones=mini(3,stones+1)
				game.apply_damage(foes[0],15,"wind",1.,actor)
		"yet_kieu":
			foes=_targets(p,2.85,aim,.52)
			if not foes.is_empty():
				marked=foes[0]
				mark_time=3

func setup(arena: Node, id: String) -> void:
	game = arena
	actor = arena.player
	hero = id
	actor.dash_started.connect(cancel)
	if hero=="tran_binh":
		actor.blocked.connect(_on_block)


func _process(delta: float) -> void:
	basic_left=maxf(0,basic_left-delta)
	mark_time=maxf(0,mark_time-delta)
	if actor.health<=0:
		winding_basic=false
		queued_slot=-1
		stones=0
		arrows=0
		mark_time=0
	if mark_time>0 and (not is_instance_valid(marked) or marked.health<=0):
		mark_time=0
	cast_lock = maxf(0.0,cast_lock-delta)
	if pending>=0:
		if game.skills!=self or actor.health<=0:
			cancel()
			return
		remaining=maxf(0,remaining-delta)
		if remaining<=0:
			var slot := pending
			_finish_channel()
			_commit(slot,direction)
	guard = maxf(0,guard-delta)
	heat_left = maxf(0,heat_left-delta)
	if heat_left==0:
		heat=0
	return_left = maxf(0,return_left-delta)
	if hero=="mi_nuong":
		drawn=maxf(0,drawn-delta)
		if drawn>0 or (is_instance_valid(tower) and actor.global_position.distance_to(tower.global_position)<4.5):
			focus=.8
		elif actor.velocity.length_squared()>.1:
			focus=0
		else:
			focus=minf(.8,focus+delta)
	if not seeds.is_empty() and not is_instance_valid(seeds.front()):
		seeds=seeds.filter(func(seed): return is_instance_valid(seed))

func touch_status() -> String:
	match hero:
		"lac_an": return "Sen %d/4  ·  Dẫn Liên nối tia" % seeds.size()
		"phu_dong": return "Nhiệt %d/3  ·  Tre Ngà tiêu nhiệt" % heat
		"mi_nuong": return "Đã lên dây  ·  Xuyên Tâm" if focus>=.8 else "Lên dây %d/2  ·  Đứng yên hoặc bắn" % arrows
		"tran_binh": return "Điện %d/3  ·  Lôi Kích xả điện" % energy
		"son_tinh": return "Ngọc %d/3  ·  Song Triều hồi máu" % stones
		"yet_kieu":
			if return_left>0: return "Về bóng  ·  %.1fs" % return_left
			return "Phá dấu  ·  %.1fs" % mark_time if mark_time>0 else "Đánh tạo dấu  ·  Thủy Ảnh phá dấu"
	return ""

func status() -> String:
	match hero:
		"lac_an": return "Sen %d/4  ·  Đánh gieo sen  /  1 nối tia  /  2 hoặc 3 kích nổ" % seeds.size()
		"phu_dong": return "Nhiệt %d/3  ·  Đánh hoặc 1 tích nhiệt  /  2 tiêu hao" % heat
		"mi_nuong": return "Đã lên dây  ·  1 bắn xuyên" if focus>=.8 else "Đánh %d/2 hoặc đứng yên để lên dây  ·  2 bật lùi" % arrows
		"tran_binh": return "Điện %d/3  ·  Đánh khi có khiên để tích điện  /  1 hoặc 3 xả điện" % energy
		"son_tinh": return "Ngọc %d/3  ·  Đánh tích ngọc  /  1 hồi máu  /  2 đặt đài  /  3 thu đài" % stones
		"yet_kieu":
			var hint := "1 phá dấu · %.1fs" % mark_time if mark_time>0 else "Đòn thường tạo dấu  /  1 phá dấu"
			return hint+("  /  2 về bóng · %.1fs" % return_left if return_left>0 else "  /  2 lướt  /  3 truy sát")
	return ""

func _after(delay: float, fn: Callable) -> void:
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func():
		if game.skills == self and is_instance_valid(actor) and actor.health > 0 and actor.hero_id == hero:
			fn.call()
	)

func _finish_channel() -> void:
	pending=-1
	remaining=0
	actor.channel_speed=1.0

func cancel() -> void:
	if pending<0:
		return
	_finish_channel()
	actor.unlock_facing()
	cast_lock=0

func cast(slot: int, aim: Vector3) -> void:
	if actor.blocking:
		return
	if winding_basic and slot>=0 and slot<3 and not get_tree().paused:
		queued_slot=slot
		queued_aim=aim
		return
	if slot<0 or slot>2 or pending>=0 or cast_lock>0 or actor.health<=0 or get_tree().paused:
		return
	if slot==1 and return_left>0 and is_instance_valid(shadow):
		_return_shadow()
		return
	if slot==0 and game.skill_clock<game._skill1_ready_at:
		return
	if slot==1 and game.skill_clock<game._skill2_ready_at:
		return
	if slot==2 and game.ultimate_charge<100:
		return
	if game.mana<COST[slot]:
		return
	var duration: float = CHANNEL[hero][slot]
	if duration>0 and actor.is_invulnerable():
		return
	actor.face_direction(aim)
	if game.chaos:
		game.chaos.reveal_left=duration+1.8
	if duration>0:
		pending=slot
		remaining=duration
		direction=aim
		cast_lock=duration
		actor.channel_speed=RELEASE[hero][slot]/duration
	actor.lock_facing(slot)
	if duration<=0:
		_commit(slot,aim)

func _commit(slot: int, aim: Vector3) -> void:
	game.mana-=COST[slot]
	game.regen_at=game.skill_clock+.65
	if slot==0:
		game._skill1_ready_at=game.skill_clock+FIRST_CD[hero]*game._cooldown_scale
	elif slot==1:
		game._skill2_ready_at=game.skill_clock+COOLDOWNS[hero]*game._cooldown_scale
	else:
		game.ultimate_charge=0
	var release: float = RELEASE[hero][slot]
	cast_lock=maxf(release+.03,[.23,.44,.81][slot])
	if slot==1 and hero in ["yet_kieu","mi_nuong"]:
		cast_lock=.56
	if CHANNEL[hero][slot]>0:
		cast_lock=maxf(.18,cast_lock-release)
		_fire(slot,aim)
	else:
		_after(release,func(): _fire(slot,aim))

func _fire(slot: int, aim: Vector3) -> void:
	performed.emit(slot)
	if game.chaos:
		game.chaos.cast(slot)
	if game.items:
		game.items.on_cast(slot)
	if game.growth and hero=="lac_an":
		game.growth.cast_bird(slot)
	match slot:
		0: _primary(aim)
		1:
			if actor.combo_heal>0:
				actor.heal(actor.combo_heal)
			_secondary(aim)
		2: _ultimate(aim)

func _area(center: Vector3, radius: float, amount: float, element: String, slow := 0.0, stun := 0.0, ultimate := false, push := 0., lift := 0.) -> int:
	var count := 0
	for target in game.damage_targets().duplicate():
		if is_instance_valid(target) and target.health > 0 and center.distance_to(target.global_position)<=radius:
			game.apply_damage(target,amount,element,1.0,actor,slow,stun,0.0 if ultimate else .12)
			if (push>0. or lift>0.) and target.has_method("knockback"):
				target.knockback(center,push,lift)
			count += 1
	return count

func _targets(p: Vector3, reach: float, aim := Vector3.ZERO, cosine := -1.0) -> Array:
	var found := []
	for enemy in game.enemies:
		if not is_instance_valid(enemy) or enemy.health<=0:
			continue
		var offset: Vector3 = enemy.global_position-p
		offset.y=0
		if offset.length()>reach or (offset.length()>.7 and aim.dot(offset.normalized())<cosine):
			continue
		if game.field.clear(p+Vector3.UP,enemy.global_position+Vector3.UP):
			found.append(enemy)
	found.sort_custom(func(a,b): return p.distance_squared_to(a.global_position)<p.distance_squared_to(b.global_position))
	return found

func _shoot(p: Vector3, aim: Vector3, amount: float, pierce: int) -> Projectile:
	var shot := Projectile.new()
	shot.configure(game,"fire" if hero=="lac_an" else "ice",p+Vector3.UP*1.12,aim)
	shot.damage=amount
	shot.pierce_count=pierce
	if hero=="lac_an":
		shot.impact.connect(_plant)
	else:
		shot.speed=22 if pierce>1 else 16
	add_child(shot)
	return shot

func _plant(p: Vector3) -> void:
	if seeds.size()>=4:
		var oldest = seeds.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	seeds.append(_zone(p,6))

func _consume() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for seed in seeds:
		if is_instance_valid(seed):
			points.append(seed.global_position)
			seed.queue_free()
	seeds.clear()
	return points

func _on_block() -> void:
	if guard<=0 or game.skills!=self:
		return
	energy=mini(3,energy+1)
	if rank(1)>0:
		game.mana=minf(100,game.mana+8)
	if guard>2.4:
		guard=2.4
		energy=mini(3,energy+1)
		var p: Vector3 = actor.global_position
		_area(p,6 if rank(1)==2 else 4,55 if rank(1)==2 else 31,"lightning",0,.65,false,1.15,.42)

func _wave(p: Vector3, aim: Vector3) -> void:
	for enemy in _targets(p,5.5,aim,.49):
		game.apply_damage(enemy,19+stones*(10 if rank(0)>0 else 5),"wind",1.0,actor,.65,.8 if rank(0)==2 else 0.)
		if stones==3 and enemy.has_method("knockback"):
			enemy.knockback(p,.95,.68)

func _primary(aim: Vector3) -> void:
	var p: Vector3 = actor.global_position
	var chest := p+Vector3.UP*.92
	match hero:
		"lac_an":
			for bud in seeds:
				if not is_instance_valid(bud):
					continue
				var nearby := _targets(bud.global_position,7 if rank(0)>0 else 5)
				if not nearby.is_empty():
					var at: Vector3 = nearby[0].global_position+Vector3.UP
					game.apply_damage(nearby[0],18 if rank(0)>0 else 12,"fire",1.,actor)
			_shoot(p,aim,17,1)
			if rank(0)==2:
				for side in [-1,1]:
					_shoot(p,aim.rotated(Vector3.UP,.28*side),17,1)
		"phu_dong":
			var front := _targets(p,4.6,aim,.76)
			var travel := 3.0
			if not front.is_empty():
				travel=clampf(p.distance_to(front[0].global_position)-1.6,0,3)
			_move(aim*travel)
			p=actor.global_position
			chest=p+Vector3.UP*.92
			var foes := _targets(p,4.15,aim,.21)
			if not foes.is_empty():
				heat=mini(3,heat+1)
				heat_left=4
			for foe in foes:
				game.apply_damage(foe,26,"fire",1.0,actor,0,.1)
		"mi_nuong":
			var ready := focus>=.8
			_shoot(p,aim,48 if ready else 24,6 if ready else 2)
			arrows=0
			focus=0
			drawn=0
		"tran_binh":
			var end: Vector3 = game.field.trace(chest,chest+aim*5.6)
			var power := energy
			for enemy in _targets(p,6.5):
				var pos: Vector3 = enemy.global_position+Vector3.UP*.92
				if Geometry3D.get_closest_point_to_segment(pos,chest,end).distance_to(pos)<.92:
					if (guard>0 or rank(0)==2) and not enemy.is_in_group("boss"):
						var dest := pos.move_toward(chest,minf(2.,maxf(0.,pos.distance_to(chest)-1.4)))
						enemy.global_position=game.field.slide(enemy.global_position,dest-pos,game.field.BOT)
					game.apply_damage(enemy,24+power*(23 if rank(0)>0 else 15),"lightning",1.0,actor,0,.12+.18*power+(.5 if rank(0)==2 else 0.))
					energy=0
		"son_tinh":
			_wave(p,aim)
			if is_instance_valid(lotus):
				var origin := lotus.global_position
				origin.y=p.y
				var back := origin.direction_to(p)
				_wave(origin,back if back.length_squared()>.01 else aim)
			actor.heal(4*stones)
			stones=0
		"yet_kieu":
			var prey := _targets(p,3.5,aim,.38)
			if not prey.is_empty():
				var victim = prey[0]
				var bonus := 0
				if mark_time>0 and marked==victim:
					bonus=41 if rank(0)>0 else 23
					if rank(0)==2:
						game._skill1_ready_at=0
						game.mana=minf(100,game.mana+10)
					mark_time=0
				if return_left>0 and is_instance_valid(shadow) and game.field.clear(shadow.global_position+Vector3.UP,victim.global_position+Vector3.UP):
					bonus+=16
				game.apply_damage(victim,24+bonus,"lightning",1.,actor)

func _move(shift: Vector3) -> void:
	actor.slide_displacement(shift)

func _secondary(aim: Vector3) -> void:
	var p: Vector3 = actor.global_position
	p.y=0
	match hero:
		"lac_an":
			_area(p,5,18,"fire",0,.8,false,.68,.0)
			for center in _consume():
				_area(center,4 if rank(1)>0 else 3,35 if rank(1)>0 else 27,"fire",0,1. if rank(1)==2 else .26)
				if rank(1)==2:
					game.mana=minf(100,game.mana+6)
		"phu_dong":
			var end: Vector3 = game.field.trace(p+Vector3.UP,p+Vector3.UP+aim*3.1)
			end.y=0
			if _area(end,4.8,38+heat*15,"fire",0,1.25 if heat==3 else .32,false,1.45 if heat==3 else .65,1.15 if heat==3 else 0.)>0:
				actor.heal(5+heat*6)
			heat=0
		"mi_nuong":
			var count := 7+2*rank(1)
			for i in count:
				_shoot(p,aim.rotated(Vector3.UP,lerpf(-.54,.54,float(i)/(count-1))),19,3 if rank(1)==2 else 1)
			for i in 5:
				_after(.02+i*.04,func(): _move(-aim*.62))
			focus=.8
			drawn=1.7
		"tran_binh":
			guard=3
			actor.activate_shield(3)
		"son_tinh":
			var at: Vector3 = game.field.trace(p,p+aim*3.6,.35)
			if is_instance_valid(lotus):
				lotus.queue_free()
			lotus=_zone(at,6.2)
			var flower_id := lotus.get_instance_id()
			for tick in 6:
				_after(.01+tick,func():
					if is_instance_valid(lotus) and lotus.get_instance_id()==flower_id:
						if actor.global_position.distance_to(at)<=4.6:
							actor.heal(11 if rank(1)>0 else 7)
						_area(at,4.6,18 if rank(1)==2 else 9,"wind",1.1)
				)
		"yet_kieu":
			if is_instance_valid(shadow):
				shadow.queue_free()
			shadow=_zone(p,5.1 if rank(1)>0 else 3.1)
			return_left=5 if rank(1)>0 else 3
			var prey := _targets(p,9,aim,.62)
			var dest := p+aim*5
			if not prey.is_empty():
				var victim: Vector3 = prey[0].global_position
				dest=victim+p.direction_to(victim)*1.2
			_cut_path(dest)

func _cut_path(dest: Vector3) -> void:
	var p: Vector3 = actor.global_position
	dest.y=p.y
	_move(dest-p)
	var end: Vector3 = actor.global_position
	for foe in _targets(p,p.distance_to(end)+1):
		if Geometry3D.get_closest_point_to_segment(foe.global_position,p,end).distance_to(foe.global_position)<1.15:
			game.apply_damage(foe,52 if rank(1)==2 else 34,"lightning",1.0,actor,0,.26)

func _return_shadow() -> void:
	cast_lock=.28
	actor.lock_facing(1)
	_cut_path(shadow.global_position)
	if rank(1)==2:
		actor.heal(20)
	shadow.queue_free()
	return_left=0

func _sun(at: Vector3, amount: float, radius: float) -> void:
	_after(.3,func():
		if game.skills==self and actor.health>0:
			_area(at,radius,amount,"fire",0,.36,true,.7,.55 if radius>4 else .0)
	)

func _ultimate(aim: Vector3) -> void:
	var p: Vector3 = actor.global_position
	p.y=0
	match hero:
		"lac_an":
			_sun(game.field.boundary(p+aim*4.5,.4),93 if rank(2)>0 else 67,6.6)
			if rank(2)==2:
				_sun(game.field.boundary(p+aim*7.5,.4),48,4.4)
			for center in _consume():
				_sun(center,31,3.4)
		"phu_dong":
			heat=3
			heat_left=5
			for i in 10:
				_after(.01+i*.066,func():
					_move(aim*.82)
					var at: Vector3 = actor.global_position
					if i%3==0:
						_area(at,3.25,34 if rank(0)==2 else 22,"fire",0,.21,true)
					for foe in _targets(at,3.25):
						if not foe.is_in_group("boss"):
							foe.global_position=game.field.slide(foe.global_position,aim*.82,.46)
				)
		"mi_nuong":
			tower=_zone(p,6)
			for i in 10:
				_after(.01+i*.59,func():
					var foes := _targets(p,12)
					if not foes.is_empty():
						var dir: Vector3 = p.direction_to(foes[0].global_position)
						_shoot(p,dir if dir!=Vector3.ZERO else aim,23 if rank(2)>0 else 15,2)
						if rank(2)==2:
							var extra: Vector3=p.direction_to(foes[1].global_position) if foes.size()>1 else dir
							_shoot(p,extra if extra!=Vector3.ZERO else aim,15,2)
				)
		"tran_binh":
			var history := []
			var hits := 4+energy+(2 if rank(2)==2 else 0)
			energy=0
			for i in hits:
				_after(.01+i*.14,func():
					var from := p
					if not history.is_empty() and is_instance_valid(history.back()):
						from=history.back().global_position
					var foes := _targets(from,10 if rank(2)==2 else 7)
					if foes.is_empty():
						return
					var next: Node3D = foes[0]
					for foe in foes:
						if not history.has(foe):
							next=foe
							break
					game.apply_damage(next,(25 if rank(2)>0 else 15) if next in history else 34,"lightning",1,actor,0,.32,0)
					history.append(next)
				)
		"son_tinh":
			var linked := is_instance_valid(lotus)
			var origin: Vector3 = lotus.global_position if linked else game.field.trace(p,p+aim*6)
			if linked:
				lotus.queue_free()
				lotus=null
			for i in 9:
				_after(.01+i*.12,func():
					var at := origin.lerp(p,i/8.0)
					game._pull_enemies(at,7. if rank(2)>0 else 4.8,2.2)
					if i==8 and rank(2)==2:
						_area(at,4.2,45,"wind",0,1,true,.45,1.25)
					_area(at,4.2,10 if linked else 7,"wind",.63,0,true)
					if i==8 and linked and actor.global_position.distance_to(at)<4.2:
						actor.heal(25)
				)
		"yet_kieu":
			var hunt := []
			for i in 6:
				_after(.01+i*.114,func():
					if hunt.is_empty() or not is_instance_valid(hunt[0]) or hunt[0].health<=0:
						hunt.clear()
						var prey := _targets(actor.global_position,8)
						if prey.is_empty():
							return
						prey.sort_custom(func(a,b): return a.health/a.max_health < b.health/b.max_health)
						hunt.append(prey[0])
					var victim = hunt[0]
					var center: Vector3 = victim.global_position+Vector3.UP
					var dir := aim.rotated(Vector3.UP,i*PI/3)
					game.apply_damage(victim,26 if victim.health<victim.max_health*(.55 if rank(2)>0 else .35) else 16,"lightning",1,actor,0,.1,0)
					if i==5 and rank(2)==2:
						_area(center-Vector3.UP,3,42,"lightning",0,0,true,.85,.0)
					if not is_instance_valid(victim) or victim.health<=0:
						game._skill2_ready_at=0
						actor.reset_dash_cooldown()
				)

# Timed anchors for persistent skills, with the same height as the gameplay plane.
func _zone(point: Vector3, duration: float) -> Node3D:
	var anchor := Node3D.new()
	add_child(anchor)
	anchor.global_position=Vector3(point.x,.105,point.z)
	var timer := anchor.create_tween()
	timer.tween_interval(duration)
	timer.tween_callback(anchor.queue_free)
	return anchor
