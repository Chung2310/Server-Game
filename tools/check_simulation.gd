extends SceneTree

const Arena = preload("res://scripts/game.gd")
var casts := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for hero in Arena.HERO_IDS.size():
		var game := Arena.new()
		game.config={"hosted":true,"mode":"room","hero":hero,"map":0,"room_map":0,"teams":[[{"hero":hero,"human":true}],[]]}
		root.add_child(game)
		game.skills.performed.connect(record)
		var target=game.flow.lane.dummy
		target.max_health=100000
		target.health=target.max_health
		for slot in 3:
			game.player.position=Vector3(0,0,2)
			target.position=Vector3.ZERO
			game.mana=100
			game.ultimate_charge=100
			game.skills.cast(slot,Vector3.FORWARD)
			await create_timer(2.0).timeout
		if target.health>=target.max_health or casts!=(hero+1)*3:
			printerr("Failed skill check ", hero, " casts ", casts)
			quit(1)
			return
		print("OK ",game.player.hero_id)
		game.queue_free()
		await process_frame
	quit()

func record(_slot: int) -> void:
	casts+=1
