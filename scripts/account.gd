extends RefCounted

const SAVE := "user://arena_account.cfg"
const PRICE := 200
const BRANCHES := ["Công kích","Phòng thủ","Cơ động"]
const NODES := [
	["+5% sức mạnh","+4% tỉ lệ chí mạng","+12% tích tối thượng từ đòn đánh"],
	["+12 máu tối đa","+10 giáp","+15 máu tối đa"],
	["+5% tốc chạy","Giảm 10% hồi lướt","Giảm 8% hồi chiêu 1 và 2"]
]
var rev := 0
var gear := ""
var relic := ""
var last := ""
var gold := 0
var xp := 0
var heroes := 3
var ranks := [0,0,0]
var path := SAVE
var failure := ""
var book=preload("res://scripts/reward_book.gd").new()

func load_cloud(value: Dictionary) -> void:
	path=""
	book.online=true
	rev=int(value.get("rev",0))
	last=value.get("last","")
	gold=int(value.get("gold",0))
	xp=int(value.get("xp",0))
	heroes=int(value.get("heroes",3))
	gear=value.get("gear","")
	relic=value.get("relic","")
	ranks=[0,0,0]
	for i in 3:
		ranks[i]=int(value.get("ranks",[0,0,0])[i])
	if value.has("book"):
		book.data=value.book.duplicate(true)
		book.data.day=int(book.data.day)
		book.data.logins=int(book.data.logins)
		for counters in [book.data.daily,book.data.total]:
			for key in counters:
				counters[key]=int(counters[key])
	book.refresh(book.today())

func snapshot() -> Dictionary:
	return {"rev":rev,"last":last,"gold":gold,"xp":xp,"heroes":heroes,"ranks":ranks.duplicate(),
		"book":book.data.duplicate(true),"gear":gear,"relic":relic}

func load_profile(legacy: bool, location: String=SAVE) -> void:
	path=location
	book.refresh(book.today())
	if path=="":
		return
	if not FileAccess.file_exists(path):
		if legacy:
			heroes=63
		_store()
		return
	var file := ConfigFile.new()
	if file.load(path)!=OK or not file.has_section("account"):
		failure="Không đọc được hồ sơ. Đã ngừng ghi để bảo vệ dữ liệu."
		return
	book.load_data(file)
	book.refresh(book.today())
	gold=maxi(0,int(file.get_value("account","gold",0)))
	xp=clampi(int(file.get_value("account","xp",0)),0,threshold(7))
	heroes=3 | (int(file.get_value("account","heroes",3)) & 63)
	for i in 3:
		ranks[i]=clampi(int(file.get_value("account","branch"+str(i),0)),0,mini(3,points()))

func _store() -> bool:
	if failure!="":
		return false
	if path=="":
		return true
	var file := ConfigFile.new()
	book.save_data(file)
	file.set_value("account","gold",gold)
	file.set_value("account","xp",xp)
	file.set_value("account","heroes",heroes)
	for i in 3:
		file.set_value("account","branch"+str(i),ranks[i])
	if file.save(path+".tmp")!=OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))!=OK:
		failure="Không thể lưu hồ sơ. Hãy kiểm tra dung lượng lưu trữ."
		return false
	return true

func threshold(lv: int) -> int:
	return (lv-1)*(100+25*(lv-2))

func level() -> int:
	var lv := 1
	while lv<7 and xp>=threshold(lv+1):
		lv+=1
	return lv

func points() -> int:
	return level()-1-ranks[0]-ranks[1]-ranks[2]

func owns(index: int) -> bool:
	return index>=0 and index<6 and (heroes & (1<<index))!=0

func buy(index: int) -> bool:
	if index<0 or index>=6 or owns(index) or gold<PRICE:
		return false
	gold-=PRICE
	heroes|=1<<index
	if _store():
		return true
	gold+=PRICE
	heroes&=~(1<<index)
	return false

func learn(branch: int) -> bool:
	if branch<0 or branch>=3 or points()<=0 or ranks[branch]>=3:
		return false
	ranks[branch]+=1
	if _store():
		return true
	ranks[branch]-=1
	return false

func refund() -> void:
	var old := ranks
	ranks=[0,0,0]
	if not _store():
		ranks=old

func claim(key: String,shown_day: int) -> int:
	book.refresh(book.today())
	if shown_day!=book.data.day or failure!="":
		return 0
	var old: Dictionary=book.data.duplicate(true)
	var amount: int=book.take(key)
	if amount<=0:
		return 0
	gold+=amount
	if _store():
		return amount
	gold-=amount
	book.data=old
	return 0

func reward(mode: String,won: bool,kills: int,clears: int,first: bool,stage:=1,elites:=0,chests:=0) -> String:
	if mode not in ["story","survival"]:
		return ""
	book.refresh(book.today())
	var previous: Dictionary=book.data.duplicate(true)
	book.record(mode,won,kills,clears,stage,elites,chests)
	var coins := 3*kills+10*clears
	var gain := 4*kills+12*clears
	if mode=="story" and won:
		coins+=80 if first else 35
		gain+=80 if first else 35
	var before := level()
	var old := xp
	gold+=coins
	xp=mini(threshold(7),xp+gain)
	if not _store():
		book.data=previous
		gold-=coins
		xp=old
		return failure
	var summary := "+%d vàng   ·   "%coins
	summary+="Cấp tối đa" if before==7 else "+%d XP tài khoản"%(xp-old)
	if level()>before:
		summary+="   ·   Cấp %d  (+%d điểm)"%[level(),level()-before]
	return summary

func apply(game) -> void:
	if game.config.mode not in ["story","survival"]:
		return
	var player=game.player
	if ranks[0]>=1:
		player.spell_power*=1.05
	if ranks[0]>=2:
		player.crit_chance+=.04
	if ranks[0]>=3:
		game._ultimate_gain_scale*=1.12
	if ranks[1]>=1:
		var bonus := 27 if ranks[1]==3 else 12
		player.max_health+=bonus
		player.health+=bonus
	if ranks[1]>=2:
		player.defense+=10
	if ranks[2]>=1:
		player.move_speed*=1.05
	if ranks[2]>=2:
		player.dash_cooldown_duration*=.9
	if ranks[2]>=3:
		game._cooldown_scale*=.92
