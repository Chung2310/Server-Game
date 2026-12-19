extends CharacterBody3D

signal blocked
signal dash_started
var blocking := false
var channel_speed := 1.0

const DamageSystem = preload("res://scripts/damage_system.gd")

const GRAVITY := 22.0
const JUMP_VELOCITY := 8.6
const DASH_SPEED := 17.5
const DASH_DURATION := 0.22
const DASH_COOLDOWN := 1.1

var hero_id := "lac_an"
var hero_name := "LẠC AN"
var hero_class := "PHÁP SƯ"
var ultimate_gain_bonus := 1.0
var combo_heal := 0.0
var dash_cooldown_duration := DASH_COOLDOWN
var max_health := 100.0
var health := 100.0
var defense := 10.0
var spell_power := 1.0
var crit_chance := 0.08
var crit_multiplier := 1.5
var element_resistances := {
	"physical": 1.0,
	"fire": 1.0,
	"wind": 1.0,
	"ice": 1.0,
	"lightning": 1.0,
}
var move_input := Vector2.ZERO
var forward_direction := Vector3.FORWARD
var move_speed := 6.0
var _dead := false
var _face_locked := false
var _cast_facing_timer := 0.0
var _hit_flash_timer := 0.0
var _dash_timer := 0.0
var _dash_cooldown_timer := 0.0
var _dash_direction := Vector3.FORWARD
var _dash_trail_timer := 0.0
var _coyote_timer := 0.0
var _was_on_floor := true
var _land_squash_timer := 0.0
var _shield_timer := 0.0

func _ready() -> void:
	# Keep shallow tangential input even when pushing almost directly into a wall.
	wall_min_slide_angle=0.0
	_build_character()

func _build_character() -> void:
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.75
	collision.shape = capsule
	collision.position.y = 0.88
	add_child(collision)

	_apply_hero_stats(hero_id)

func _apply_hero_stats(id: String) -> void:
	match id:
		"phu_dong":
			hero_name = "PHÙ ĐỔNG"
			hero_class = "ĐẤU SĨ"
			max_health = 135.0
			defense = 18.0
			move_speed = 5.9
			spell_power = 1.18
			crit_chance = 0.1
			crit_multiplier = 1.5
			ultimate_gain_bonus = 1.0
			combo_heal = 3.0
			dash_cooldown_duration = 1.1
		"mi_nuong":
			hero_name = "MỊ NƯƠNG"
			hero_class = "XẠ THỦ"
			max_health = 90.0
			defense = 8.0
			move_speed = 7.1
			spell_power = 1.0
			crit_chance = 0.26
			crit_multiplier = 1.8
			ultimate_gain_bonus = 1.05
			combo_heal = 0.0
			dash_cooldown_duration = 0.95
		"tran_binh":
			hero_name = "TRẦN BÌNH"
			hero_class = "ĐỠ ĐÒN"
			max_health = 175.0
			defense = 34.0
			move_speed = 5.45
			spell_power = 1.05
			crit_chance = 0.08
			crit_multiplier = 1.5
			ultimate_gain_bonus = 1.1
			combo_heal = 8.0
			dash_cooldown_duration = 1.2
		"son_tinh":
			hero_name = "SƠN TINH"
			hero_class = "HỖ TRỢ"
			max_health = 120.0
			defense = 14.0
			move_speed = 6.0
			spell_power = 1.12
			crit_chance = 0.1
			crit_multiplier = 1.5
			ultimate_gain_bonus = 1.45
			combo_heal = 10.0
			dash_cooldown_duration = 1.05
		"yet_kieu":
			hero_name = "YẾT KIÊU"
			hero_class = "SÁT THỦ"
			max_health = 85.0
			defense = 6.0
			move_speed = 7.6
			spell_power = 1.1
			crit_chance = 0.3
			crit_multiplier = 1.9
			ultimate_gain_bonus = 1.1
			combo_heal = 0.0
			dash_cooldown_duration = 0.65
		_:
			hero_name = "LẠC AN"
			hero_class = "PHÁP SƯ"
			max_health = 100.0
			defense = 10.0
			move_speed = 6.0
			spell_power = 1.0
			crit_chance = 0.08
			crit_multiplier = 1.5
			ultimate_gain_bonus = 1.0
			combo_heal = 0.0
			dash_cooldown_duration = 1.1
	health = max_health

func heal(amount: float) -> void:
	if _dead or amount <= 0.0:
		return
	health = minf(max_health, health + amount)

func _physics_process(delta: float) -> void:
	if _dead:
		return
	_cast_facing_timer = maxf(0.0, _cast_facing_timer - delta * channel_speed)
	if _cast_facing_timer <= 0.0:
		_face_locked = false
	_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)
	_land_squash_timer = maxf(0.0, _land_squash_timer - delta)
	if _shield_timer > 0.0:
		_shield_timer = maxf(0.0, _shield_timer - delta)

	var input_axis := _read_move_axis()
	var move_dir := _move_direction(input_axis)

	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		velocity.x = _dash_direction.x * DASH_SPEED
		velocity.z = _dash_direction.z * DASH_SPEED
		velocity.y = maxf(velocity.y, 0.0)
	else:
		if move_dir.length_squared() > 0.001 and not _face_locked:
			forward_direction = move_dir
			var target_yaw := atan2(-move_dir.x, -move_dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 15.0))
		var pace := move_speed * (.35 if channel_speed<1 or blocking else 1.0)
		velocity.x = move_dir.x * pace
		velocity.z = move_dir.z * pace
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		elif velocity.y < 0.0:
			velocity.y = 0.0

	var on_floor_before := is_on_floor()
	if on_floor_before:
		_coyote_timer = 0.09
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	var intended := Vector3(velocity.x,0,velocity.z)*delta
	var before := global_position
	move_and_slide()
	# When both keys point directly into a convex corner the tangent vanishes.
	var spent := Vector3(global_position.x-before.x,0,global_position.z-before.z).length()
	if spent<intended.length()*.2:
		for i in get_slide_collision_count():
			var tangent := _corner_tangent(intended,get_slide_collision(i).get_normal())
			if not tangent.is_zero_approx():
				slide_displacement(tangent*(intended.length()-spent)*.7)
				break
	if get_parent().get("field") != null:
		global_position = get_parent().field.boundary(global_position, 0.38)

	var on_floor_now := is_on_floor()
	if on_floor_now and not _was_on_floor:
		_land_squash_timer = 0.16
	_was_on_floor = on_floor_now

# Prefer the side indicated by the input. Break a symmetric tie consistently.
func _corner_tangent(motion: Vector3, normal: Vector3) -> Vector3:
	if absf(normal.y)>.1 or minf(absf(normal.x),absf(normal.z))<.2:
		return Vector3.ZERO
	var tangent := Vector3(-normal.z,0,normal.x).normalized()
	var heading := motion.normalized()
	if heading.dot(normal)>-.98:
		return Vector3.ZERO
	return -tangent if tangent.dot(heading)<-.001 else tangent

# Skills and forced movement must sweep the same capsule as normal locomotion.
func slide_displacement(displacement: Vector3) -> void:
	var remaining := displacement
	remaining.y=0
	for contact in 4:
		if remaining.length_squared()<0.000001:
			break
		var hit := move_and_collide(remaining)
		if not hit:
			break
		var normal := hit.get_normal()
		normal.y=0
		if normal.length_squared()<.001:
			break
		var tail := hit.get_remainder()
		var tangent := _corner_tangent(remaining,normal)
		if not tangent.is_zero_approx():
			remaining=tangent*tail.length()*.7
			continue
		remaining=tail.slide(normal.normalized())
		remaining.y=0
		if remaining.dot(displacement)<=0:
			break
	global_position=get_parent().field.boundary(global_position,.38)

func _read_move_axis() -> Vector2:
	return move_input.limit_length()

func _move_direction(axis: Vector2) -> Vector3:
	return Vector3(axis.x,0,axis.y).normalized() if axis.length()>.01 else Vector3.ZERO

func try_jump() -> bool:
	if _dead or blocking:
		return false
	if is_on_floor() or _coyote_timer > 0.0:
		velocity.y = JUMP_VELOCITY
		_coyote_timer = 0.0
		_was_on_floor = false
		return true
	return false

func try_dash() -> bool:
	if _dead or _dash_timer > 0.0 or _dash_cooldown_timer > 0.0:
		return false
	var desired := _move_direction(_read_move_axis())
	_dash_direction = desired if desired.length_squared() > 0.01 else forward_direction.normalized()
	_dash_direction.y = 0.0
	if _dash_direction.length_squared() < 0.01:
		_dash_direction = Vector3.FORWARD
	_dash_direction = _dash_direction.normalized()
	forward_direction = _dash_direction
	rotation.y = atan2(-_dash_direction.x, -_dash_direction.z)
	_dash_timer = DASH_DURATION
	_dash_cooldown_timer = dash_cooldown_duration
	dash_started.emit()
	_dash_trail_timer = 0.0
	return true

func is_invulnerable() -> bool:
	return _dash_timer > 0.0

func get_dash_cooldown_remaining() -> float:
	return _dash_cooldown_timer

func reset_dash_cooldown() -> void:
	_dash_cooldown_timer = 0.0

func activate_shield(duration: float) -> void:
	_shield_timer = maxf(_shield_timer, duration)

func face_direction(direction: Vector3) -> void:
	var horizontal_direction := Vector3(direction.x, 0.0, direction.z)
	if horizontal_direction.length_squared() < 0.0001:
		return
	forward_direction = horizontal_direction.normalized()
	rotation.y = atan2(-forward_direction.x, -forward_direction.z)

func unlock_facing() -> void:
	_cast_facing_timer=0
	_face_locked=false

func lock_facing(slot: int) -> void:
	_face_locked=true
	_cast_facing_timer=0.85 if slot==2 else (0.7 if slot==1 else 0.42)

func set_move_input(value: Vector2) -> void:
	move_input = value

func receive_damage(amount: float) -> void:
	if _dead or is_invulnerable():
		return
	if _shield_timer>0 and amount>0:
		blocked.emit()
	var final_amt := amount * (0.25 if _shield_timer > 0.0 else 1.0)
	health = maxf(0.0, health - final_amt)
	if health <= 0.0:
		_dead = true
		velocity = Vector3.ZERO
		set_physics_process(false)

func respawn() -> void:
	health = max_health
	_dead = false
	velocity = Vector3.ZERO
	global_position = Vector3.ZERO
	set_physics_process(true)
	_face_locked = false
	_cast_facing_timer = 0.0
	_dash_timer = 0.0
	_dash_cooldown_timer = 0.0
	_land_squash_timer = 0.0
