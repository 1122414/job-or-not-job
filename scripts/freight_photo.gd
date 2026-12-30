extends RefCounted

# The two-evening clock starts when the player first passes the bookshop.
# After that the exhibition follows the calendar even if the player leaves.
var data := {}
const WEST := "photo_waterfront"
const VERIFIED := "1998 年秋，老货场最后一批木箱由窄轨送到码头。宋安核对了箱号，摄影者是当班的林师傅。"
const BRIEF := "约在九十年代末，旧货场仍向码头运货。居民记得那排木箱，确切年份和摄影者尚待核实。"

func visit(game: Node3D, notice: Node3D) -> void:
	# Both approaching the shop and opening its board between physics ticks
	# count as a visit. Rebuilding a conversation from elsewhere does not.
	if not data.is_empty() or game.player.position.distance_to(notice.position)>=9 or game.story.campus(): return
	var now: int=game.payroll.minute
	data={"start":(now/Payroll.DAY+int(now%Payroll.DAY>1290))*Payroll.DAY+1140}
	game.queue_save()

func accepting(now: int) -> bool:
	return data.has("start") and not data.has("asked") and now>=data.start and now<=data.start+150

func hearing(now: int) -> bool:
	return data.has("asked") and not data.has("heard") and now<=data.start+Payroll.DAY+180 and now%Payroll.DAY>=1140 and now%Payroll.DAY<=1320

func edition(now: int) -> String:
	if data.is_empty(): return ""
	if data.has("heard"):
		return "verified" if now>=(int(data.heard)/Payroll.DAY+1)*Payroll.DAY+480 else ""
	return "brief" if now>=(int(data.start)/Payroll.DAY+2)*Payroll.DAY+480 else ""

func destination(now: int) -> String:
	if data.is_empty() or data.has("read"): return ""
	if edition(now)!="" or data.has("heard"): return "garden_board"
	if data.has("asked") and now<=data.start+Payroll.DAY+180: return WEST
	return "bookshop" if now<=data.start+150 else ""

func hint(now: int) -> String:
	match destination(now):
		"bookshop": return "书屋收摊时有人在找旧货场照片的摄影者。第%d天 19:00–21:30 在榕树街门口碰面。"%(int(data.start)/Payroll.DAY+1)
		WEST: return "旧货场照片 · 宋安在海风步道西段散步。19:00–22:00 去问箱号，最迟第%d天晚上。"%(int(data.start)/Payroll.DAY+2)
		"garden_board": return "旧货场照片 · 去东里社区花园读展签（08:00–18:00）。" if edition(now)!="" else "宋安已经核实，请次日 08:00 后把口信带到东里花园展示架。"
	return ""

func redirect(person: CityResident,now: int) -> bool:
	if data.is_empty() or not person.available() or person.fear>0 or person.crossing!="" or person.game.speaker==person: return false
	var target := ""
	if person.stable_id=="resident_lin_qiao" and not data.has("asked") and now>=data.start-90 and now<=data.start+150: target="bookshop_entry"
	if person.stable_id=="resident_song_an" and data.has("asked") and not data.has("heard") and now<=data.start+Payroll.DAY+180 and now%Payroll.DAY>=1050 and now%Payroll.DAY<=1320: target="sea_west"
	if target=="": return false
	if person.destination!=target: person.plan(target)
	person.phase=person.population.time_phase()
	if person.state=="activity": person.activity_left=2
	return true

func action_at(game: Node3D,target: Node3D) -> String:
	var now: int=game.payroll.minute
	var id: String=target.stable_id
	if (id=="notice" or id=="resident_lin_qiao" and target.position.distance_to(CityPopulation.POINTS.bookshop_entry)<5) and accepting(now): return "photo_accept"
	if id=="resident_song_an" and hearing(now) and target.position.distance_to(CityPopulation.POINTS.sea_west)<4: return "photo_hear"
	if id=="garden" and edition(now)!="" and now%Payroll.DAY>=480 and now%Payroll.DAY<1080: return "photo_read"
	return ""

func offer(game: Node3D,target: Node3D) -> void:
	if target.stable_id=="notice": visit(game,target)
	match action_at(game,target):
		"photo_accept":
			game.conversation.text+="\n收摊留言 · 林巧：这张旧货场照片背面只剩个箱号。海风步道的宋安认得它，谁路过能帮我问一声？"
			game.conversation.choices.append(["接下寻访，去海风步道问宋安","photo_accept"])
		"photo_hear": game.conversation.choices.append(["拿出箱号，请宋安辨认旧货场照片","photo_hear"])
		"photo_read":
			game.conversation.text+="\n展架新到：旧货场码头照片。"
			game.conversation.choices.append(["读街区展签"+("，带回宋安的口信" if edition(game.payroll.minute)=="verified" and not data.has("read") else ""),"photo_read"])

func handle(game: Node3D,target: Node3D,action: String) -> void:
	if game.speaker!=target or game.in_vehicle() or game.player.hp<=0 or game.player.position.distance_to(target.position)>3 or not game.can_see(game.player,target): return
	if target is CityResident and (not target.available() or target.fear>0 or target.crossing!=""): return
	if action!=action_at(game,target): return
	var now: int=game.payroll.minute
	var body := ""
	match action:
		"photo_accept":
			data.asked=now
			body="照片背面抄着箱号 17。今晚或明晚，去海风步道西段找宋安。"
		"photo_hear":
			data.heard=now
			body="宋安：17 号箱，我还抬过！那是 1998 年秋，最后一批木箱走窄轨运到码头。当班的林师傅拍的，他让我别挡镜头。明天替我把这句话带给花园布展的人吧。"
		"photo_read":
			var verified := edition(now)=="verified"
			body=("玩家核实注记 · "+VERIFIED) if verified else ("居民走访简记 · "+BRIEF)
			if not data.has("read"):
				data.read=now
				game.career.record("freight_photo_story","东里社区花园展签："+body)
		_: return
	game.conversation={"text":body,"choices":[["记下了","resident_bye" if target is CityResident else "city_leave"]]}
	game.city_life.sync_scene()
	game.queue_save()

static func valid(value: Variant,world: Dictionary) -> bool:
	if not value is Dictionary: return false
	if world.career.facts.has("freight_photo_story") and not is_same(world.career.facts.freight_photo_story,true): return false
	var read_story: bool=world.career.facts.get("freight_photo_story",false)
	if value.is_empty(): return not read_story
	var now: int=world.payroll.minute
	if not CityPopulation.number(value.get("start"),0,(now/Payroll.DAY+1)*Payroll.DAY+1140,true) or int(value.start)%Payroll.DAY!=1140: return false
	if value.has("asked") and not CityPopulation.number(value.asked,value.start,minf(now,value.start+150),true): return false
	if value.has("heard"):
		if not value.has("asked") or not CityPopulation.number(value.heard,value.asked,minf(now,value.start+Payroll.DAY+180),true): return false
		if int(value.heard)%Payroll.DAY<1140 or int(value.heard)%Payroll.DAY>1320: return false
	if read_story!=value.has("read"): return false
	if not read_story: return true
	var release := (int(value.heard)/Payroll.DAY+1 if value.has("heard") else int(value.start)/Payroll.DAY+2)*Payroll.DAY+480
	return CityPopulation.number(value.read,release,now,true) and int(value.read)%Payroll.DAY>=480 and int(value.read)%Payroll.DAY<1080
