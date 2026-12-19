extends RefCounted

# Room lobby messages. No connection is opened in local matches.
const VERSION := 2
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

static func normalize_code(value: String) -> String:
	var code := value.strip_edges().to_upper()
	if code.length()!=6:
		return ""
	for letter in code:
		if letter not in ALPHABET:
			return ""
	return code

static func create(room) -> Dictionary:
	var bots := []
	for slot in range(1,6):
		if room.slots[slot]>=0:
			bots.append({"slot":slot,"hero":room.slots[slot],"difficulty":room.tiers[slot]})
	return {"v":VERSION,"type":"room_create","hero":room.slots[0],"map":room.selected,"bots":bots}

static func join(value: String,hero: int,slot: int) -> Dictionary:
	var code := normalize_code(value)
	if code.is_empty() or hero<0 or hero>5 or slot<1 or slot>5:
		return {}
	return {"v":VERSION,"type":"room_join","code":code,"hero":hero,"slot":slot}

static func valid_state(msg: Dictionary) -> bool:
	if msg.get("v")!=VERSION or msg.get("type")!="room_state":
		return false
	var code=msg.get("code")
	if not code is String or code.is_empty() or normalize_code(code)!=code:
		return false
	if not _integer(msg.get("map"),3) or not _integer(msg.get("rev"),2147483647):
		return false
	var slots=msg.get("slots")
	if not slots is Array or slots.size()!=6:
		return false
	var used := []
	for i in 6:
		var entry=slots[i]
		if entry==null and i>0:
			continue
		if not entry is Dictionary or not _integer(entry.get("hero"),5) or int(entry.hero) in used:
			return false
		used.append(int(entry.hero))
		if entry.get("kind")=="bot" and i>0:
			if not _integer(entry.get("difficulty"),3):
				return false
		elif entry.get("kind")!="player" or not entry.get("ready") is bool:
			return false
	return true

static func _integer(value,limit: int) -> bool:
	return (value is int or value is float) and value>=0 and value<=limit and value==floor(value)

