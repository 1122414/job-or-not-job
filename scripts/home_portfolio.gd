extends RefCounted

const FOLDER := "home_hard_folder"
const FRAME := "home_photo_frame"
const PORTFOLIO := "home_portfolio"
const GIFT := "home_photo_returned"
const KEEPSAKE := "neighbor_keepsake_resident_liang_bo"
const SOURCES := {
	"output_one":"演示交付记录","output_two":"现场恢复记录","representative_4_evidence":"演示验收回执",
	"representative_8_evidence":"两组交接邮件","representative_12_evidence":"现场恢复对照",
	"b_handover_receipt":"第一单交接回执","b_interface_receipt":"跨组复核回执"
}

static func contents(facts: Dictionary) -> PackedStringArray:
	var labels := PackedStringArray()
	for id in SOURCES:
		if facts.get(id,false): labels.append(SOURCES[id])
	return labels

static func shop(game: Node3D,action: String) -> void:
	var counter: Node3D=game.city_life.point_for("paper")
	if game.in_vehicle() or game.player.hp<=0 or game.speaker!=counter or not game.city_life.is_open() or game.player.position.distance_to(counter.position)>3 or not game.can_see(game.player,counter): return
	var facts: Dictionary=game.career.facts
	var stock := [[FOLDER,"硬壳档案资料夹",38],[FRAME,"老照片高清复印装框",45]]
	var text := "书屋便民柜台 · 资料夹买好可以拿回自家书桌，按已有交付记录编目录。"
	var choices := []
	for item in stock:
		var key: String=item[0]
		var cents := int(item[2])*100
		if key==FRAME and not facts.get(KEEPSAKE,false):
			text+="\n老照片装框需要先请梁伯辨认原片。"
			continue
		if action==key and not facts.get(key,false):
			if game.payroll.balance<cents: text+="\n余额不足，这件需 ¥%d，已保留预算。"%item[2]
			else:
				game.payroll.balance-=cents
				game.career.record(key,"在书屋花 ¥%d 买了%s。"%[item[2],item[1]])
				text+="\n已付款，"+item[1]+"收好了。"
				game.queue_save()
		if facts.get(key,false): text+="\n已购买 · "+item[1]
		else: choices.append(["购买"+item[1]+" · ¥"+str(item[2]),key])
	choices.append(["离开柜台","city_leave"])
	game.conversation={"text":text,"choices":choices}

static func desk(game: Node3D,assemble: bool) -> void:
	var labels := contents(game.career.facts)
	var body: String=game.home.room.address+" · "+("窗外是园区小路。明早步行就到公司，今晚可以安静地理清页码。" if game.home.room==game.get_node("ConnectedDistrict/TalentRoom") else "东里早班车的时刻表压在桌角。把材料按顺序排好，明早就能拿了出门。")
	var choices := []
	if game.career.facts.get(PORTFOLIO,false):
		body+="\n作品集已归档，可在启衡投递页勾选附件。"
	elif game.career.facts.get(FOLDER,false):
		if labels.is_empty(): body+="\n资料夹还是空的，等有自己的交付回执再来。"
		elif assemble:
			game.career.record(PORTFOLIO,"在自家书桌整理秋招作品集，逐页编目："+ "、".join(labels)+"。")
			game.advance_time(30)
			body+="\n花了半小时编好目录："+ "、".join(labels)+"。启衡投递时可以单独附上这册作品集。"
			game.queue_save()
		else:
			body+="\n可归档："+ "、".join(labels)
			choices.append(["整理秋招作品集与交付回执 · 30 分钟","home_assemble"])
	else: body+="\n书屋便民柜台有硬壳档案资料夹。"
	choices.append(["收好，继续自己的安排","home_leave"])
	game.conversation={"text":body+"\n"+game.home.memory_text(),"choices":choices}
	if game.career.facts.get(FOLDER,false): game.conversation.gesture="portfolio"

static func can_give(game: Node3D,person: CityResident) -> bool:
	return person.stable_id=="resident_liang_bo" and person.available() and person.fear<=0 and (person.hits==0 or person.apologized) and game.career.facts.get(FRAME,false) and not game.career.facts.get(GIFT,false)

static func give(game: Node3D,person: CityResident) -> void:
	if not can_give(game,person) or game.speaker!=person or game.player.position.distance_to(person.position)>3 or not game.can_see(game.player,person): return
	game.career.record(GIFT,"把高清复印、装好框的旧站照片送还梁伯。他要把它摆在窗台上，给孙女讲当年的路。")
	game.conversation={"text":"梁伯用袖口擦了擦相框：连站牌上的小字都看清了！我把它摆窗台上，下次孙女回来，就从这条路讲起。","choices":[["跟梁伯道别","resident_bye"]]}
	game.queue_save()

static func valid(facts: Dictionary) -> bool:
	for key in [FOLDER,FRAME,PORTFOLIO,GIFT]:
		if facts.has(key) and not is_same(facts[key],true): return false
	return (not facts.get(PORTFOLIO,false) or facts.get(FOLDER,false) and not contents(facts).is_empty()) and (not facts.get(FRAME,false) or facts.get(KEEPSAKE,false)) and (not facts.get(GIFT,false) or facts.get(FRAME,false))
