extends Node

var arena
var mode: String
var phase: String
var timer:=0.
var lane
var bot

func setup(game, config: Dictionary) -> void:
	arena=game
	mode=config.mode
	if mode in ["chaos","room"]:
		phase=mode
		lane=preload("res://scripts/chaos_lane.gd").new()
		add_child(lane)
		lane.setup(arena)
	elif mode=="bot_duel":
		phase="bot_duel"
		arena.player.position=arena.field.safe_spawn(Vector3(0,0,4))
		arena.player.face_direction(Vector3.FORWARD)
		bot=load("res://scripts/duel_bot.gd").new()
		bot.current_hero_index=config.bot_id
		if config.has("bot_difficulty"):
			bot.difficulty=config.bot_difficulty
		arena.add_child(bot)

func finish(title: String, won: bool) -> void:
	if phase=="over":
		return
	phase="over"
	arena._clear_attack()
	var score := "%d hạ gục   ·   %02d:%02d"%[arena.kills,int(timer)/60,int(timer)%60]
	if mode in ["chaos","room"]:
		score="%dv%d  ·  %d – %d  ·  %02d:%02d"%[lane.teams[0].size(),lane.teams[1].size(),lane.score[0],lane.score[1],int(timer)/60,int(timer)%60]
	if mode=="bot_duel":
		score="Bot %s · %s   ·   %02d:%02d"%[bot.tier_name(),bot.player.hero_name,int(timer)/60,int(timer)%60]
	arena.get_parent().result(title,score,won)

func tick(delta: float) -> void:
	if phase=="over":
		return
	timer+=delta
	if phase in ["chaos","room"]:
		lane.tick(delta)
		return
	if phase=="bot_duel":
		arena._grant_ultimate_charge(delta*5.)
		bot._grant_ultimate_charge(delta*5.)
		var hp: float=arena.player.health/arena.player.max_health
		var rival_hp: float=bot.player.health/bot.player.max_health
		if hp<=0. or rival_hp<=0. or timer>=120.:
			finish("Hòa" if is_equal_approx(hp,rival_hp) else ("Chiến thắng" if hp>rival_hp else "Thất bại"),hp>rival_hp)
		return
