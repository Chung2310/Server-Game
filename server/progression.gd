extends RefCounted

const Account=preload("res://scripts/account.gd")
const Stages=preload("res://scripts/stages.gd")
const Wire=preload("res://scripts/room_protocol.gd")
const Items=preload("res://scripts/match_items.gd")

# The client sends an action, never a balance or an unlocked roster.
static func prepare(session: Dictionary,m: Dictionary) -> Dictionary:
	var a=Account.new()
	a.load_cloud(session.progress)
	var key=m.get("key")
	if not key is String or key.length()!=32 or not key.is_valid_hex_number(false):
		return {}
	if key==a.last:
		return {"duplicate":true}
	if not Wire._integer(m.get("rev"),2147483647) or int(m.rev)!=a.rev:
		return {"stale":true}
	var completed: int=a.book.data.total.get("story",0)
	var summary := ""
	match m.get("action"):
		"begin":
			if m.get("mode") not in ["story","survival"] or not Wire._integer(m.get("hero"),5) or not a.owns(int(m.hero)):
				return {}
			if not Wire._integer(m.get("level"),8) or (m.mode=="story" and m.level>completed):
				return {}
			session.run={"mode":m.mode,"level":int(m.level),"key":key,"start":Time.get_ticks_msec()}
			return {"begin":true,"rev":a.rev}
		"buy":
			if not Wire._integer(m.get("index"),5) or not a.buy(int(m.index)):
				return {}
		"learn":
			if not Wire._integer(m.get("index"),2) or not a.learn(int(m.index)):
				return {}
		"refund":
			a.refund()
		"claim":
			if not m.get("gift") is String or not Wire._integer(m.get("day"),100000):
				return {}
			var amount: int=a.claim(m.gift,int(m.day))
			if amount<=0:
				return {}
			summary="Đã nhận %d vàng"%amount
		"finish":
			var run: Dictionary=session.get("run",{})
			if run.is_empty() or run.key!=m.get("run") or not m.get("won") is bool:
				return {}
			var elapsed := int((Time.get_ticks_msec()-run.start)/1000)
			var story: bool=run.mode=="story"
			var steps: int=Stages.LEVELS[run.level][4].size() if story else elapsed+1
			if not Wire._integer(m.get("clears"),steps) or not Wire._integer(m.get("kills"),elapsed*6+10):
				return {}
			if m.won and (not story or m.clears!=steps):
				return {}
			if not Wire._integer(m.get("elites"),int(m.kills)) or not Wire._integer(m.get("chests"),int(m.clears)+1):
				return {}
			if m.get("gear","")!="" and not Items.GEAR.has(m.gear):
				return {}
			if m.get("relic","")!="" and not Items.RELICS.has(m.relic):
				return {}
			a.gear=m.get("gear","")
			a.relic=m.get("relic","")
			summary=a.reward(run.mode,m.won,int(m.kills),int(m.clears),run.level>=completed,run.level+1,int(m.elites),int(m.chests))
		_:
			return {}
	a.rev+=1
	a.last=key
	return {"progress":a.snapshot(),"summary":summary,"run":m.get("run","") if m.action=="finish" else ""}
