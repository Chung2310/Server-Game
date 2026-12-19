extends RefCounted

const LOGIN := [15,20,20,25,30,35,60]
# Title, counter, target, gold.
const DAILY := [
	["Hạ 12 đối thủ","kills",12,15],
	["Thắng 1 trận Vượt ải","wins",1,20],
	["Vượt tổng cộng 4 đợt Sinh tồn","waves",4,20],
	["Mở 1 rương báu","chests",1,20],
	["Hạ 2 tinh anh","elites",2,25]
]
const BADGES := [
	["Vượt ải đầu tiên","story",1,30],
	["Chinh phục cả 9 ải","story",9,120],
	["Sống sót 10 đợt trong một trận","best",10,75],
	["Hạ tổng cộng 100 đối thủ","kills",100,45],
	["Săn 15 tinh anh","elites",15,60],
	["Mở 10 rương báu","chests",10,50]
]
var online := false
var data := {"day":-1,"daily":{},"total":{},"claimed":[],"badges":[],"logins":0,"checked":false}

func load_data(file: ConfigFile) -> void:
	for key in data:
		data[key]=file.get_value("rewards",key,data[key])

func save_data(file: ConfigFile) -> void:
	for key in data:
		file.set_value("rewards",key,data[key])

func today() -> int:
	if online:
		return floori((Time.get_unix_time_from_system()+7*3600)/86400.)
	var date := Time.get_date_dict_from_system()
	return int(Time.get_unix_time_from_datetime_dict(date)/86400)

func refresh(day: int) -> bool:
	if day<=data.day:
		return false
	data.day=day
	data.daily={}
	data.claimed=[]
	data.checked=false
	return true

func import_best(story: int,best: int) -> void:
	data.total.story=maxi(story,data.total.get("story",0))
	data.total.best=maxi(best,data.total.get("best",0))

func record(mode: String,won: bool,kills: int,clears: int,stage: int,elites: int,chests: int) -> void:
	var increments := {"kills":kills,"elites":elites,"chests":chests,
		"waves":clears if mode=="survival" else 0,"wins":1 if mode=="story" and won else 0}
	for key in increments:
		for counters in [data.daily,data.total]:
			counters[key]=counters.get(key,0)+increments[key]
	import_best(stage if mode=="story" and won else 0,clears if mode=="survival" else 0)

func tasks(badges: bool) -> Array:
	if badges:
		return BADGES
	var i: int=data.day%4
	return [DAILY[0],DAILY[1+i%2],DAILY[3+i/2]]

func login_index() -> int:
	return (data.logins-int(data.checked))%7

func entries(badges: bool) -> Array:
	var list := []
	var counters: Dictionary=data.total if badges else data.daily
	var taken: Array=data.badges if badges else data.claimed
	var rows := tasks(badges)
	for i in rows.size():
		var row: Array=rows[i]
		var value := mini(row[2],counters.get(row[1],0))
		var key := ("badge_" if badges else "daily_")+str(i)
		list.append({"key":key,"title":row[0],"value":value,"goal":row[2],"gold":row[3],
			"taken":key in taken,"ready":value>=row[2] and key not in taken})
	return list

func count_ready() -> int:
	var count := int(not data.checked)
	for item in entries(false)+entries(true):
		count+=int(item.ready)
	return count

func take(key: String) -> int:
	if key=="login" and not data.checked:
		var amount: int=LOGIN[login_index()]
		data.checked=true
		data.logins+=1
		return amount
	for item in entries(false)+entries(true):
		if item.key==key and item.ready:
			if key.begins_with("badge_"):
				data.badges.append(key)
			else:
				data.claimed.append(key)
			return item.gold
	return 0
