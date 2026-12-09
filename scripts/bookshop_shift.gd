extends RefCounted

const PAY := 16000
const OPEN := 9*60
const NOON := 12*60
const HANDOVER := 14*60
const CLOSE := 20*60
# Each paid receipt advances the rotation; skipping a Saturday never changes an unfinished assignment.
const TASKS := [
	{
		"brief":"熟客来找旧货运站的装卸图，请去室内纸本阅览台核对推荐架索引。",
		"question":"熟客想找老货运站的装卸图。索引 A12《货运站旧影》，B04《今日沿街店铺》。替他从推荐架挑一本。",
		"correct":"找出 A12 并核对归架卡",
		"wrong":"先拿 B04 看看",
		"correction":"那本是今日街景，里面没有旧站装卸图。再核对索引。",
		"result":"熟客在 A12 找到了装卸图。",
		"receipt":"核对推荐架、替熟客找回旧站图册"
	},
	{
		"brief":"有两位同名读者留了预约，请到纸本阅览台核对预约卡。",
		"question":"来取书的林青带着周四预约条。借阅簿上有两笔林青：周二 R13《沿街店铺》，周四 R27《旧站口述》。按预约日期留书。",
		"correct":"按周四预约卡留 R27",
		"wrong":"按周二登记留 R13",
		"correction":"R13 是另一位同名读者周二的预约，不能只凭姓名发书。",
		"result":"预约日期和 R27 均已核对，书已留给来取书的林青。",
		"receipt":"对照同名读者的预约日期，按 R27 留书"
	},
	{
		"brief":"本周轮到社区照片，请到纸本阅览台核对作者的展示许可。",
		"question":"两张照片都标着海风步道。授权簿 S08 是旧稿，只有馆内保管许可；S21 附摄影作者签字，准许本周公开展示复制件。选哪一件交值班展架？",
		"correct":"登记 S21 的授权复制件",
		"wrong":"送展 S08 旧稿",
		"correction":"S08 只许保管；收到原稿不等于取得公开展示许可。",
		"result":"S21 的署名与展示期限已核对，复制件列入值班清单。",
		"receipt":"核对作者签字，仅登记 S21 授权复制件"
	}
]
var data := {}

func task(facts: Dictionary) -> Dictionary:
	var paid := 0
	for key in facts:
		if str(key).begins_with("bookshop_pay_"): paid+=1
	return TASKS[paid%TASKS.size()]

static func saturday(now: int) -> int:
	var day := now/Payroll.DAY
	var target := day+posmod(5-day,7) # Day one (index zero) is Monday.
	return target+7 if target==day and now%Payroll.DAY>=NOON else target

func enroll(now: int) -> void:
	if data.is_empty(): data={"day":saturday(now),"stage":"scheduled","last_paid":-1}

func time_changed(now: int) -> void:
	if data.is_empty(): return
	var deadline := NOON if data.stage=="scheduled" else CLOSE
	if now>=int(data.day)*Payroll.DAY+deadline:
		data.day=saturday(now)
		data.stage="scheduled"

func status() -> String:
	if data.is_empty(): return "书屋在招周六半日帮工，每班 ¥160，9:00—12:00 签到。"
	var step: String={"scheduled":"上午签到，最晚 12:00 前到","signed":"已接班，去室内纸本阅览台核对本周工单","shelved":"推荐架已核对，到门口公告牌交班，14:00 后结薪"}[data.stage]
	return "书屋排班 · 第%d天（周六） · %s。"%[int(data.day)+1,step]

func offer(game: Node3D, point: CityActivityPoint) -> void:
	if point.stable_id=="notice":
		game.conversation.text+="\n"+status()
		game.conversation.choices.append(["查看周六帮工排班","shift_board"])
	elif point.stable_id=="paper" and data.get("stage")=="signed":
		game.conversation.choices.append(["处理本周书架工单","shift_shelf"])

func handle(game: Node3D,point: CityActivityPoint,action: String) -> void:
	if game.speaker!=point or point.position.distance_to(game.player.position)>3.5 or game.in_vehicle() or game.player.hp<=0: return
	var now: int=game.payroll.minute
	var local := now%Payroll.DAY
	var today := now/Payroll.DAY
	time_changed(now)
	var assignment := task(game.career.facts)
	var choices := []
	var line := ""
	if point.stable_id=="notice":
		match action:
			"shift_enroll": enroll(now)
			"shift_wait":
				if data.is_empty() or data.stage!="scheduled": return
				var opens := int(data.day)*Payroll.DAY+OPEN
				if opens<=now: return
				game.advance_time(opens-now)
			"shift_sign":
				if data.get("day")!=today or data.stage!="scheduled" or local<OPEN or local>=NOON: return
				data.stage="signed"
				game.advance_time(15)
				line="签到完毕。"+str(assignment.brief)
			"shift_pay":
				if data.get("day")!=today or data.stage!="shelved" or local>=CLOSE: return
				var key := "bookshop_pay_%d"%today
				if game.career.facts.has(key): return
				game.payroll.balance+=PAY
				game.career.record(key,"第%d天周六书屋兼职：%s，交班实收 ¥160。"%[today+1,assignment.receipt])
				data.last_paid=today
				data.day=today+7
				data.stage="scheduled"
				game.advance_time(maxi(15,HANDOVER-local+15))
				line="下午交班完成，兼职工钱 ¥160 已到账。"
			"shift_board": game.career.facts["read_shift_notice"]=true
			_: return
		line+=("\n" if line!="" else "")+status()
		if data.is_empty(): choices.append(["答应周六来帮半天","shift_enroll"])
		elif data.stage=="scheduled":
			if game.payroll.minute<int(data.day)*Payroll.DAY+OPEN: choices.append(["等到排班周六 09:00 开店","shift_wait"])
			else: choices.append(["开店签到 · 交接 15 分钟","shift_sign"])
		elif data.stage=="shelved":
			choices.append(["留到 14:00 交班并领 ¥160" if local<HANDOVER else "交班 15 分钟并领 ¥160","shift_pay"])
	elif point.stable_id=="paper" and data.get("day")==today and data.stage=="signed" and local>=OPEN and local<CLOSE:
		if action=="shift_shelf" or action=="shift_wrong":
			line=(str(assignment.correction)+"\n" if action=="shift_wrong" else "")+str(assignment.question)
			choices=[[assignment.correct,"shift_found"],[assignment.wrong,"shift_wrong"]]
			if assignment==TASKS[1]: choices.reverse()
		elif action=="shift_found":
			if local+45>=CLOSE:
				line="距闭馆不足45分钟，这班来不及完成核对，下周可重新签到。"
			else:
				data.stage="shelved"
				game.advance_time(45)
				line=str(assignment.result)+" 值班清单已核对，去门口交班。"
		else: return
	else: return
	choices.append(["先离开","city_leave"])
	game.conversation={"text":line,"choices":choices}
	game.queue_save()

static func valid(value: Variant,now: int,facts: Dictionary) -> bool:
	if not value is Dictionary: return false
	var latest := -1
	for key in facts:
		if not str(key).begins_with("bookshop_pay_"): continue
		var suffix := str(key).trim_prefix("bookshop_pay_")
		if not suffix.is_valid_int() or str(int(suffix))!=suffix or int(suffix)<0 or int(suffix)%7!=5 or int(suffix)>now/Payroll.DAY or not facts[key] is bool or not facts[key]: return false
		latest=maxi(latest,int(suffix))
	if value.is_empty(): return latest==-1
	if not CityPopulation.number(value.get("day"),0,now/Payroll.DAY+7,true) or int(value.day)%7!=5: return false
	if not value.get("stage") in ["scheduled","signed","shelved"]: return false
	if not CityPopulation.number(value.get("last_paid"),-1,now/Payroll.DAY,true): return false
	var paid := int(value.last_paid)
	if paid!=latest or paid>=value.day: return false
	if value.stage=="scheduled": return int(value.day)==saturday(now)
	return int(value.day)==now/Payroll.DAY and now%Payroll.DAY>=OPEN and now%Payroll.DAY<CLOSE and not facts.has("bookshop_pay_%d"%int(value.day))
