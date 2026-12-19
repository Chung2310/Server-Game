extends Node3D

# All positions use arena coordinates. A footprint feeds both physics and routing.
const BOT := 0.46
const BOSS := 1.05
const EDGE := 17.45
var cover: Array[AABB] = []
var networks := {}

func build(theme: int) -> void:
	# Walkable collision floor
	var floor_body := StaticBody3D.new()
	floor_body.position.y = -0.5
	var floor_col := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(44.0, 1.0, 44.0)
	floor_col.shape = floor_shape
	floor_body.add_child(floor_col)
	add_child(floor_body)
	# Leave room around spawn and stagger the entrances to each lane.
	var layouts := [
		[[-5,-3,4,1,"wall"],[5,3,4,1,"wall"],[5,-4,2,1,"cart"],[-5,4,2,1,"stores"],
		[-10,1,4,1,"stakes",true],[10,-1,4,1,"stakes",true],[-1,-9,3,1,"stores"],[1,9,3,1,"cart"],
		[-6,-11,3,1,"stakes"],[6,11,3,1,"stakes"],[11,-7,2,2,"tower"],[-11,7,2,2,"tower"]],
		[[-4,-2,3,1,"slag",true],[4,2,3,1,"slag",true],[1,-6,3,1,"rail"],[-1,6,3,1,"rail"],
		[8,-4,3,1,"cart"],[-8,4,3,1,"cart"],[-10,-3,2,2,"kiln"],[10,3,2,2,"kiln"],
		[-5,-10,4,1,"wall"],[5,10,4,1,"wall"],[6,-10,2,2,"kiln"],[-6,10,2,2,"kiln"]],
		[[-5,1,3,1,"ice",true],[5,-1,3,1,"ice",true],[-2,-5,3,1,"boat"],[2,5,3,1,"boat"],
		[-8,-5,3,1,"stakes"],[8,5,3,1,"stakes"],[-4,9,3,1,"stores"],[4,-9,3,1,"stores"],
		[-11,3,3,1,"ice"],[11,-3,3,1,"ice"],[-6,-11,2,2,"tower"],[6,11,2,2,"tower"]]
	]
	for entry in layouts[theme]:
		var p := Vector3(entry[0], 0, entry[1])
		var h: float = {"wall":1.91,"stakes":1.35,"tower":2.55,"slag":2.12,"kiln":2.42,"ice":2.2,"boat":0.75,"cart":0.92,"stores":0.88,"rail":0.74}[entry[4]]
		var size := Vector3(entry[2],h,entry[3])
		var turned: bool = entry.size() > 5
		_block(p, Vector3(size.z,h,size.x) if turned else size)
	for i in 4:
		var a := (i + 0.5) * PI / 2
		_block(Vector3(cos(a),0,sin(a)) * 13.5, Vector3(1.48,1.92,1.48))
	for radius in [BOT, BOSS]:
		_build_routes(radius)

func _block(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center + Vector3.UP * size.y * 0.5
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	add_child(body)
	cover.append(AABB(body.position - size * 0.5, size))

func boundary(p: Vector3, radius: float) -> Vector3:
	var limit := EDGE - radius
	p.x = clampf(p.x, -limit, limit)
	p.z = clampf(p.z, -limit, limit)
	var excess := maxf(0, (absf(p.x) + absf(p.z) - limit * sqrt(2.0)) * 0.5)
	return p - Vector3(signf(p.x), 0, signf(p.z)) * excess

func safe_spawn(p: Vector3, radius := BOT) -> Vector3:
	p = boundary(p, radius)
	for pass_index in 3:
		var moved := false
		for box in cover:
			var rect := Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(radius)
			if not rect.has_point(Vector2(p.x,p.z)):
				continue
			var distances := [p.x - rect.position.x,rect.end.x - p.x,p.z - rect.position.y,rect.end.y - p.z]
			match distances.find(distances.min()):
				0: p.x = rect.position.x - 0.04
				1: p.x = rect.end.x + 0.04
				2: p.z = rect.position.y - 0.04
				3: p.z = rect.end.y + 0.04
			p = boundary(p, radius)
			moved = true
		if not moved:
			break
	return p

# Limit one movement or projectile segment to its first contact.
func trace(start: Vector3, end: Vector3, radius := 0.0) -> Vector3:
	var result := boundary(end, radius)
	for box in cover:
		var expanded := box.grow(radius)
		if expanded.has_point(start):
			if radius == 0.0:
				return start
			continue
		var hit = expanded.intersects_segment(start, result)
		if hit != null:
			result = (hit as Vector3).move_toward(start, 0.025)
	return result

func slide(p: Vector3, delta: Vector3, radius: float) -> Vector3:
	var target := p + delta
	var stop := trace(p,target,radius)
	if not target.is_equal_approx(stop):
		stop = trace(stop,Vector3(target.x,stop.y,stop.z),radius)
		stop = trace(stop,Vector3(stop.x,stop.y,target.z),radius)
	return safe_spawn(stop, radius)

func clear(a: Vector3, b: Vector3, radius := 0.0) -> bool:
	for box in cover:
		if box.grow(radius).intersects_segment(a,b) != null:
			return false
	return true

func _connect_visible(graph: AStar2D, id: int, p: Vector3, radius: float) -> void:
	var others := graph.get_point_ids()
	graph.add_point(id,Vector2(p.x,p.z))
	for other in others:
		var q := graph.get_point_position(other)
		if clear(p,Vector3(q.x,0,q.y),radius):
			graph.connect_points(id, other)

func _build_routes(radius: float) -> void:
	var graph := AStar2D.new()
	networks[radius] = graph
	for box in cover:
		var extent := box.size * 0.5
		for x in [-1,1]:
			for z in [-1,1]:
				var p := box.get_center() + Vector3((extent.x + radius + 0.11) * x, -extent.y, (extent.z + radius + 0.11) * z)
				if p.is_equal_approx(safe_spawn(p,radius)):
					_connect_visible(graph,graph.get_point_count()+2,p,radius)

func steer(p: Vector3, goal: Vector3, radius: float) -> Vector3:
	goal.y = 0
	goal = safe_spawn(goal,radius)
	if clear(p,goal,radius):
		return p.direction_to(goal)
	var graph: AStar2D = networks[radius]
	_connect_visible(graph,0,p,radius)
	_connect_visible(graph,1,goal,radius)
	var path := graph.get_point_path(0,1)
	graph.remove_point(0)
	graph.remove_point(1)
	if path.size() < 2:
		return Vector3.ZERO
	return p.direction_to(Vector3(path[1].x,0,path[1].y))
