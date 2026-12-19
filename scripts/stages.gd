extends RefCounted

const MAPS := ["Đền Đông Sơn","Lò Rèn Phù Đổng","Hồ Tây Băng Giá"]
const BOTS := ["talisman_imp","cyber_lynx","rune_sentinel","lantern_weaver","ember_bomber","jade_healer","frost_sniper","thunder_totem"]
# Objective list followed by the named boss. Each group specifies the bot roster.
const LEVELS := [
	["Tiếng trống đầu tiên",0,0,"Diệt hai toán canh đền.",[
		["clear",[0,0,1]],["clear",[0,1,2,0]]]],
	["Lửa trong lò",1,1,"Đứng trong hai ấn lửa để thắp lò.",[
		["hold",[0,4],Vector3(-6,0,4),5],["hold",[1,4],Vector3(6,0,-4),5]]],
	["Sương phủ mặt hồ",2,2,"Nhặt ba mảnh ngọc giữa làn tên băng.",[
		["collect",[6,0],[Vector3(-6,0,-4),Vector3(7,0,3),Vector3(1,0,-8)]],["clear",[6,1,6,0]]]],
	["Giữa dòng lôi",2,3,"Sống sót trong bão rồi phá đội hình trụ lôi.",[
		["survive",[7,0,1],23],["clear",[7,2,7,0,1]]]],
	["Đêm hội mặt nạ",0,4,"Hạ đội đèn kéo quân rồi giữ sân khấu.",[
		["clear",[3,3,1,5,1]],["hold",[3,1,0],Vector3(0,0,0),10]]],
	["Cửa thành Cổ Loa",0,5,"Mở hai cửa thành, đánh bại đội hộ vệ.",[
		["hold",[2,6],Vector3(-7,0,2),6],["hold",[6,1],Vector3(7,0,-2),6],["clear",[2,5,2,6,0]]]],
	["Vực Hắc Giao",2,6,"Thu hồi bốn ngọc ấn rồi vượt vòng vây.",[
		["collect",[1,7,6],[Vector3(-8,0,4),Vector3(5,0,-5),Vector3(-5,0,-6),Vector3(7,0,6)]],["survive",[6,1,7,3],25]]],
	["Rèn kiếm thiêng",1,7,"Giữ lò rèn và dập hai đợt phản công.",[
		["hold",[4,3,2],Vector3(0,0,-3),10],["clear",[4,2,5,6,1]],["clear",[2,2,7,3,6,1]]]],
	["Thiên mệnh Văn Lang",0,8,"Khôi phục ba ấn, giữ đàn tế và sống sót.",[
		["collect",[6,3,2],[Vector3(-7,0,5),Vector3(7,0,6),Vector3(1,0,-6)]],["hold",[1,4,7],Vector3.ZERO,10],["survive",[3,6,2,1],30]]]
]

const SAVE := "user://arena_progress.cfg"

static func stats() -> ConfigFile:
	var file := ConfigFile.new()
	file.load(SAVE)
	return file

static func record(mode: String, value: int) -> void:
	if "--test-match" in OS.get_cmdline_user_args():
		return
	var data := stats()
	if value>int(data.get_value("best",mode,0)):
		data.set_value("best",mode,value)
		if data.save(SAVE)!=OK:
			push_warning("Không thể lưu tiến độ trận đấu.")
