extends "res://scripts/battlefield.gd"

const HALF_WIDTH := 6.
const HALF_LENGTH := 34.
const BASE := 30.
const ANGLE := -PI/4.

# Bridge-local footprints used both by rendering and sight checks.
const BRUSH_SIZE := Vector2(2.35,5.2)
const BRUSH := [Vector2(-4.55,-16.3),Vector2(4.55,-14),Vector2(-4.55,0),Vector2(4.55,0),Vector2(-4.55,14),Vector2(4.55,16.3)]

func brush_at(p: Vector3) -> int:
	var q := p.rotated(Vector3.UP,-ANGLE)
	for i in BRUSH.size():
		if absf(q.x-BRUSH[i].x)<=BRUSH_SIZE.x*.5 and absf(q.z-BRUSH[i].y)<=BRUSH_SIZE.y*.5:
			return i
	return -1

func point(x: float,z: float) -> Vector3:
	return Vector3(x,0,z).rotated(Vector3.UP,ANGLE)

func boundary(p: Vector3,radius: float) -> Vector3:
	var q := p.rotated(Vector3.UP,-ANGLE)
	q.x=clampf(q.x,-HALF_WIDTH+radius,HALF_WIDTH-radius)
	q.z=clampf(q.z,-HALF_LENGTH+radius,HALF_LENGTH-radius)
	return q.rotated(Vector3.UP,ANGLE)

func clear(_a: Vector3,b: Vector3,radius:=0.) -> bool:
	return b.distance_squared_to(boundary(b,radius))<.0001

func steer(p: Vector3,goal: Vector3,radius: float) -> Vector3:
	goal.y=p.y
	return p.direction_to(boundary(goal,radius))

func build_lane() -> void:
	var deck := StaticBody3D.new()
	add_child(deck)
	deck.rotation.y=ANGLE
	var floor_col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size=Vector3(12.6,1,69)
	floor_col.shape=shape
	floor_col.position.y=-.5
	deck.add_child(floor_col)
