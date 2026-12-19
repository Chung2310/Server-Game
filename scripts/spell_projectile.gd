extends Node3D

signal impact(point: Vector3)

var game_ref: Node
var spell_id := "fire"
var direction := Vector3.FORWARD
var speed := 12.0
var damage := 16.0
var tint := Color(1.0, 0.3, 0.08)
var age := 0.0
var distance_remaining := 13.0
var armor_piercing := false
var pierce_count := 1
var hit_targets: Array[Node3D] = []

func configure(game: Node, id: String, start: Vector3, heading: Vector3) -> void:
	game_ref = game
	spell_id = id
	position = start
	direction = heading.normalized()
	rotation.y = atan2(-direction.x, -direction.z)
	if id == "ice":
		speed = 10.5
		damage = 13.0
		tint = Color(0.28, 0.84, 1.0)
		pierce_count = 3
	else:
		speed = 13.0
		damage = 17.0
		tint = Color(1.0, 0.32, 0.08)

func _process(delta: float) -> void:
	age += delta
	var step_distance := minf(speed * delta, distance_remaining)
	var previous := global_position
	var next := global_position + direction * step_distance
	if is_instance_valid(game_ref) and not game_ref.field.clear(global_position, next):
		var wall_hit: Vector3 = game_ref.field.trace(global_position, next)
		queue_free()
		return
	global_position = next
	distance_remaining -= step_distance
	if is_instance_valid(game_ref):
		var targets: Array = game_ref.damage_targets()
		for enemy in targets.duplicate():
			if not is_instance_valid(enemy):
				continue
			if hit_targets.has(enemy):
				continue
			var target_point: Vector3 = enemy.global_position + Vector3.UP * 0.85
			if Geometry3D.get_closest_point_to_segment(target_point,previous,global_position).distance_to(target_point) < 0.78:
				impact.emit(enemy.global_position)
				hit_targets.append(enemy)
				if game_ref.has_method("on_projectile_hit"):
					game_ref.call("on_projectile_hit", enemy, spell_id, damage, target_point, armor_piercing)
				if hit_targets.size() >= pierce_count:
					queue_free()
					return
	if distance_remaining <= 0.0 or age > 2.4:
		queue_free()
