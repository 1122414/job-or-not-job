class_name SocialLife
extends RefCounted
var game: Node3D
var people := {}
var outing := {}
const CORE := ["a_hr","a_friend","a_lead","b_friend"]
const PROFILES := {
	"a_hr":["林岚","招聘接待与入职引导","说话克制，重视约定和边界。","每天都有人问进展，我也在等别人回我。有时候表上先写了日期，事情却没定。"],
	"a_friend":["小夏","邻座同事与原始资料作者","乐于分享方法，也珍惜自己的下班时间。","以前我总怕拒绝会让别人失望，现在想把自己的晚上留出来。"],
	"a_lead":["周工","技术主管与第一份成果验收人","在意结果，遇到用工难题时有时会回避。","我知道先做出来听着像推话。可会上问我的永远是交付日期，没人问资料到底齐没齐。"],
	"a_group":["许姐","二组负责人与现场项目对接","雷厉风行，看重现场可用性和书面分工。","换组不是重来，你做过的东西我都认，但名额拍板不在我手里。"],
	"a_boss":["方总","规程科技用工负责人","习惯从组织预算与名额口径看问题，很少流露个人情绪。","公司每个季度的编制都要过几道审批，我只能按最后落到纸面上的数字签字。"],
	"b_hr":["沈宁","自己人网络招聘接待","语气温和，擅长在人情与流程之间打圆场。","小公司流程快，但很多约定也容易只停在口头上，你自己心里得有本账。"],
	"b_friend":["阿乐","帮你安顿设备的同事","热心，不太擅长拒绝别人的请求。","我经常先答应下来，回头才发现自己的事一点没做。"],
	"b_boss":["陈总","自己人网络负责人","强调“自己人”和默契，不太习惯条条框框的边界。","大家一块把活干漂亮最重要，真到发奖金和定岗的时候自然不会亏待。"],
	"guard":["老赵","园区安保","话不多，按规矩维持秩序，但也见过太多加班到深夜的年轻人。","天黑了就早点回去，写字楼的灯永远关不完。"],
	"medic":["陈医生","园区医护","冷静细致，提醒每个人别拿身体硬扛。","绷太紧的时候歇十分钟不丢人，真躺下了才麻烦。"]
}

const STAGE_LINES := {
	"a_hr":{
		"early":"入职前把薪资、周期和评审口径都问清楚，是我最希望候选人做的事。",
		"intern":"这几周我看你都在工位上挺稳的。记得把每次确认过的日期留个记录，别全靠脑子记。",
		"after":"流程走到这里我也很遗憾。至少你这两份成果是实打实的，实习证明不会含糊。"
	},
	"a_friend":{
		"early":"刚来那阵我也紧张得不敢问，其实文档里很多坑都是前人踩出来的，随时问我。",
		"intern":"这周改需求改得我都麻了……下班一起走一段吧，走出园区大门才算喘上气。",
		"after":"别怀疑自己，你做的演示和投影我都亲眼见过，真不是你能力不行。以后常联系。"
	},
	"a_lead":{
		"early":"把演示样例跑稳、边界讲明白，比堆一堆炫酷概念实在得多。",
		"intern":"第一份成果的稳定度不错，评审时我会按真实结果给评价，至于上面的名额我也只能尽量报。",
		"after":"按交付质量你完全达标。这轮没留下来是编制口径的问题，面试新公司时可以直接讲这段项目。"
	},
	"a_group":{
		"early":"二组节奏快，动手前先对清楚范围，省得白费功夫。",
		"intern":"你接手投影恢复以后现场稳了不少。记住，做完一件事就留一份书面交接。",
		"after":"你这段实习干得不差。外面行情紧，别把一家的决定当成对自己的全部评价。"
	},
	"b_friend":{
		"early":"刚来别客气，工位插座和文档链接我都给你整理好了。",
		"intern":"最近我也在学着对不合理的临时加活说「不」，不然永远忙不完。",
		"after":"要是有空，咱们周末可以一起接点独立小活，手艺在自己身上比什么都踏实。"
	}
}

func chat_line_for(npc: OfficeNPC) -> String:
	var follow_up := ""
	for week in InternshipArc.DAYS:
		if npc.stable_id==InternshipArc.DAYS[week].role and game.career.facts.has(InternshipArc.day_key(week,"contact")):
			follow_up="\n"+InternshipArc.DAYS[week].reply
	var pool: Dictionary=STAGE_LINES.get(npc.role_id,{})
	if not pool.is_empty():
		var stage_key := "early"
		if game.career.facts.has("conversion_failed") or game.story.data.phase in ["departure","late_autumn","ending"]:
			stage_key="after"
		elif game.career.employer!="":
			stage_key="intern"
		if pool.has(stage_key): return pool[stage_key]+follow_up
	return PROFILES.get(npc.role_id,["","","","今天想把事情做好，也想准时回家。"])[3]

func state(npc: OfficeNPC) -> Dictionary:
	if not people.has(npc.stable_id): people[npc.stable_id]={"met":false,"trust":0,"fear":0,"memories":[],"days":{}}
	return people[npc.stable_id]

func remember(npc: OfficeNPC,key: String,line: String,liking: int=0,trust: int=0,fear: int=0) -> bool:
	var p := state(npc)
	if p.days.has(key): return false
	p.days[key]=game.payroll.minute/1440
	p.memories.append("第%d天 · %s"%[game.payroll.minute/1440+1,line])
	if p.memories.size()>8: p.memories.pop_front()
	p.trust=clampi(int(p.trust)+trust,-100,100)
	p.fear=clampi(int(p.fear)+fear,0,100)
	npc.affinity=clampi(npc.affinity+liking,-100,100)
	game.queue_save()
	return true

func meet(npc: OfficeNPC) -> void:
	state(npc).met=true
	remember(npc,"meet","你们第一次正式交谈。",2)

func hurt(npc: OfficeNPC,action: int) -> void:
	meet(npc)
	state(npc).days["peace"]=game.payroll.minute/1440
	remember(npc,"hurt_"+str(action),"你动手伤害了对方；这件事没有因返岗而消失。",0,-20,25)
	if outing.get("person")==npc.stable_id:
		if game.meals: game.meals.cancel(npc.stable_id)
		outing.clear()

func describe(npc: OfficeNPC) -> String:
	var p := state(npc)
	if npc.dead: return "已故 · 经历保留"
	if npc.care_state!="awake": return "受伤休养 · 暂时无法交谈"
	if p.fear>=20: return "熟悉 · 有戒心" if npc.affinity>=10 else "疏远 · 有戒心"
	if npc.affinity< -10 or p.trust< -10: return "疏远"
	if p.trust>=18 and npc.affinity>=15: return "信任"
	if npc.affinity>=8: return "熟悉"
	return "认识不久" if p.met else "陌生"

func roster() -> Array[OfficeNPC]:
	var result: Array[OfficeNPC]=[]
	for role in CORE:
		for npc in game.npcs:
			if npc.role_id==role: result.append(npc)
	for npc in game.npcs:
		if not result.has(npc) and state(npc).met: result.append(npc)
	return result

func kind_now() -> String:
	var minute: int=game.payroll.minute%1440
	if minute>=12*60 and minute<14*60: return "lunch"
	if minute>=18*60 and minute<22*60: return "walk"
	return "tea" if minute>=9*60 and minute<18*60 else ""

func kind_name(kind: String) -> String:
	return {"tea":"茶水间聊聊","lunch":"一起吃午饭","walk":"下班同行"}.get(kind,"稍后再约")

func destination(npc: OfficeNPC,kind: String) -> Vector3:
	if kind=="walk" and outing.get("person")==npc.stable_id and outing.has("venue"): return CityOuting.place_position(npc,outing.venue)
	if kind=="tea": return OfficeRooms.point(game,npc.company,"tea")
	if kind=="lunch" and game.meals and game.meals.orders.get(npc.stable_id,{}).get("stage") in ["carrying","eating"]: return CityMeals.TABLES[3]
	# Both original meeting places now adjoin the city road. Meet on the public
	# sidewalk behind the stall/shelter, not at their former roadside coordinates.
	return Vector3(10,0,18) if kind=="lunch" else Vector3(-6,0,18)

func options(npc: OfficeNPC) -> Dictionary:
	var p := state(npc)
	if outing.get("person")==npc.stable_id:
		if outing.has("venue"): return CityOuting.options(self,npc)
		if outing.stage=="paused": return {"text":npc.title.split(" · ")[0]+"："+kind_name(outing.kind)+"的约定还在。现在先各自安排，时间合适再继续。","choices":[["继续之前的约定","people_resume"],["这次先算了","people_decline"],["先说工作上的事","people_work"]]}
		if outing.stage=="offered": return {"text":npc.title.split(" · ")[0]+"：要不要"+kind_name(outing.kind)+"？不方便也没关系。","choices":[["好，一起走","people_accept"],["今天先不了","people_decline"],["先说工作上的事","people_work"]]}
		if outing.stage=="walking":
			var arrived: bool=npc.position.distance_to(destination(npc,outing.kind))<0.7 and npc.position.distance_to(game.player.position)<3
			return {"text":"到了。我们聊几句？" if arrived else "我在前面等你。想先忙自己的事也可以。","choices":[["聊聊最近的生活" if arrived else "继续同行","people_share" if arrived else "people_continue"],["先忙别的，稍后再约","people_pause"],["先说工作上的事","people_work"]]}
	var choices: Array=[["聊聊近况","people_chat"]]
	if CityEvening.at_place(npc)!="" and willing(npc): choices.push_front(["在这里一起歇一会儿","people_evening_join"])
	var kind := kind_now()
	if kind!="": choices.append([kind_name(kind),"people_invite_"+kind])
	if p.fear>0 or p.trust<0: choices.append(["为之前动手认真道歉","people_apologize"])
	choices.append(["回到工作话题","people_work"])
	var greeting := CityEvening.greeting(npc)
	return {"text":greeting if greeting!="" else npc.title.split(" · ")[0]+" · "+describe(npc),"choices":choices}

func npc_target(npc: OfficeNPC) -> Variant:
	if outing.get("person")!=npc.stable_id or not npc.available(): return null
	if work_following(npc) or game.office.visit_target(npc)!=null or outing.stage=="paused": return null
	if game.speaker==npc and not game.conversation.is_empty(): return npc.position
	if outing.stage in ["walking","sharing"]:
		return npc.position if npc.position.distance_to(game.player.position)>6 and CityFootRoutes.crossing_at(npc.position)=="" else destination(npc,outing.kind)
	return npc.position

func work_following(npc: OfficeNPC) -> bool:
	return game.story.response.owns(npc) or game.friend_handover.owns(npc) or npc.role_id=="b_friend" and (game.career.b_event=="negotiating" or game.handover.owns(npc))

func willing(npc: OfficeNPC) -> bool:
	var p := state(npc)
	return npc.available() and npc.hostile<=0 and p.fear<20 and p.trust>=-10 and npc.affinity>=0

func handle(action: String,npc: OfficeNPC) -> bool:
	if not action.begins_with("people_"): return false
	var p := state(npc)
	var day := str(game.payroll.minute/1440)
	if CityOuting.handle(self,npc,action): return true
	if action=="people_menu": game.conversation=options(npc); return true
	if action=="people_bookshop": game.city_life.share(npc); return true
	if action=="people_story_walk": game.city_life.walk.share(npc); return true
	if action=="people_work":
		game.conversation=game.story.decorate(npc,OfficeDialogue.options(npc,game.career))
		return true
	if action=="people_continue": game.close_interaction(); return true
	if action=="people_resume":
		if outing.get("person")==npc.stable_id and outing.get("stage")=="paused" and not outing.has("venue"):
			if willing(npc) and kind_now()==outing.kind and not work_following(npc):
				outing.stage="walking"; outing.elapsed=0.0; npc.route_clock=0
				game.close_interaction(); game.say("好，继续之前的约定。也可以随时结束。")
				game.queue_save()
			else: game.say("现在不方便"+kind_name(outing.kind)+"，约定会保留，时间合适再来。")
		return true
	if action=="people_apologize":
		var repaired := remember(npc,"apology","你道了歉；对方愿意听，但还需要时间观察。",0,3,-5)
		game.close_interaction()
		game.say("我听到了。但我现在还不放心，先让彼此有些距离。" if repaired else "道歉我已经听过了，之后怎么相处更重要。")
		return true
	if action in ["people_pause","people_decline"]:
		if game.meals: game.meals.cancel(npc.stable_id)
		outing.clear()
		game.close_interaction()
		game.say("好，你先忙。拒绝邀约不会扣关系。")
		game.queue_save()
		return true
	if action.begins_with("people_invite_") or action=="people_accept":
		var kind: String=outing.get("kind",kind_now()) if action=="people_accept" else action.trim_prefix("people_invite_")
		game.close_interaction()
		if not willing(npc): game.say("现在只谈必要的工作吧，我还不想私下相处。"); return true
		if not outing.is_empty() and outing.person!=npc.stable_id: game.say("先结束原来的约定，再约其他人；暂缓会保留原约定。" if outing.has("venue") else "先结束或暂停正在进行的约定。"); return true
		if kind!=kind_now(): game.say("这个时间不合适，换个时间再约。"); return true
		if kind=="walk": CityOuting.menu(self,npc); return true
		outing={"person":npc.stable_id,"kind":kind,"stage":"walking","elapsed":0.0}
		game.say(npc.title.split(" · ")[0]+"：走吧，我会等你。P人物页可找到我们的约定。")
		game.queue_save()
		return true
	if action=="people_share":
		if outing.get("person")!=npc.stable_id or npc.position.distance_to(destination(npc,outing.kind))>0.7: return true
		var line: String={"tea":"接杯水，歇一会儿。", "lunch":game.meals.lunch_line(npc) if game.meals else "在这里歇一会儿吧。", "walk":"一起走到公交站吧。"}[outing.kind]+PROFILES.get(npc.role_id,["","","","工作以外，我也想留点时间给自己的生活。"])[3]
		game.conversation={"text":npc.title.split(" · ")[0]+"："+line,"choices":[["听他说完，尊重他的安排","people_listen"],["说说自己的边界和困扰","people_boundary"],["今天先聊到这里","people_pause"]]}
		return true
	if action in ["people_listen","people_boundary"]:
		if outing.get("person")!=npc.stable_id: return true
		var is_boundary := action=="people_boundary"
		var mem_text := "你们"+kind_name(outing.kind)+"，你坦诚说出了自己的边界和近况，彼此更清楚底线。" if is_boundary else "你们"+kind_name(outing.kind)+"，你认真倾听了对方的难处与安排。"
		remember(npc,"outing_"+day,mem_text,4 if is_boundary else 7,8 if is_boundary else 4,-3 if is_boundary else -4)
		if game.meals: game.meals.cancel(npc.stable_id)
		outing.clear()
		game.close_interaction()
		game.say(npc.title.split(" · ")[0]+"：你能把真实想法和边界说出来挺好的，之后合作咱们也照这个来。" if is_boundary else npc.title.split(" · ")[0]+"：谢谢你愿意静下来听我说完，轻松多了。之后有事也可以来找我。")
		game.queue_save()
		return true
	if action=="people_chat":
		if not willing(npc): game.close_interaction(); game.say("我现在想保持距离，工作需要的事可以照常谈。"); return true
		remember(npc,"chat_"+day,"你们聊过近况，没有把拒绝加班当作不合群。",2,2)
		game.conversation={"text":npc.title.split(" · ")[0]+"："+chat_line_for(npc),"choices":[["谢谢你和我说这些","people_continue"],["回到工作话题","people_work"]]}
		game.conversation.text+=CityOuting.memory_line(self,npc)
		if game.city_life and game.city_life.can_share(npc): game.conversation.choices.push_front(["聊起社区书屋的分享会","people_bookshop"])
		if game.city_life.walk.stage==5 and game.city_life.can_share(npc): game.conversation.choices.push_front(["聊起旧站到海边的走访记录","people_story_walk"])
		return true
	return true

func reconcile_days() -> void:
	# Time and restraint, not gifts or repeated clicks, allow some fear to subside.
	var day: int=game.payroll.minute/1440
	for npc in game.npcs:
		var p := state(npc)
		if p.fear>0 and p.days.has("apology"):
			var last: int=p.days.get("peace",p.days.apology)
			if day>last and npc.available() and npc.hostile<=0:
				p.fear=maxi(0,int(p.fear)-mini(day-last,7)*4)
				p.trust=mini(0,int(p.trust)+mini(day-last,7)*3) if p.trust<0 else p.trust
				npc.affinity=mini(0,npc.affinity+mini(day-last,7)*3) if npc.affinity<0 else npc.affinity
				p.days["peace"]=day

func close_outing_conversation() -> void:
	# A private plan ending must not close another person's conversation or
	# a work discussion which merely contains the private-menu shortcut.
	if is_instance_valid(game.speaker) and game.speaker.stable_id==outing.person and game.conversation.get("choices",[]).any(func(c): return c[1] in ["people_accept","people_decline","people_pause","people_share","people_listen","people_boundary"] or c[1].begins_with("people_city_")):
		game.close_interaction()

func expire_offer() -> void:
	close_outing_conversation()
	outing.clear()
	game.queue_save()

func pause_outing(message: String) -> void:
	if outing.is_empty() or outing.stage=="paused": return
	if game.meals: game.meals.cancel(outing.person)
	outing.stage="paused"
	for npc in game.npcs:
		if npc.stable_id==outing.person: npc.route_clock=0
	close_outing_conversation()
	game.say(message)
	game.queue_save()

func time_changed(previous: int,skipped_seconds: float=0.0) -> void:
	if game.payroll.minute<=previous and skipped_seconds<=0: return
	reconcile_days()
	if outing.is_empty() or outing.stage=="paused": return
	var person: OfficeNPC
	for npc in game.npcs:
		if npc.stable_id==outing.person: person=npc
	if not person or not willing(person): outing.clear(); game.queue_save(); return
	if work_following(person): return
	var local := previous%Payroll.DAY
	var end: int=1320 if outing.kind=="walk" else 840 if outing.kind=="lunch" else 720 if local<720 else 1080
	if outing.has("venue") and outing.venue=="bookshop": end=1200
	var crossed: bool=game.payroll.minute>=previous-local+end or kind_now()!=outing.kind
	if outing.stage=="offered":
		outing.elapsed+=skipped_seconds
		if crossed or outing.elapsed>60:
			expire_offer()
	elif crossed:
		pause_outing("时间已经过去，私人约定已暂缓。彼此先各自安排，方便时可继续或结束。")

func tick(delta: float) -> void:
	reconcile_days()
	var day: int=game.payroll.minute/1440
	if not outing.is_empty():
		var person: OfficeNPC
		for npc in game.npcs:
			if npc.stable_id==outing.person: person=npc
		if not person or not willing(person): outing.clear(); game.queue_save(); return
		# A confirmed work follow takes precedence without cancelling a private plan.
		if work_following(person): return
		CityOuting.tick(self)
		if outing.stage=="paused": return
		outing.elapsed+=delta
		if outing.stage=="offered" and outing.elapsed>60: expire_offer()
		return
	if game.onboarding.active(): return
	if game.career.employer=="" or not game.conversation.is_empty() or kind_now()=="": return
	if game.career.employer=="a" and not game.career.facts.has("brief"): return
	if game.career.employer=="b" and not game.career.facts.has("welcome_b"): return
	var npc: OfficeNPC=game.npc_for_role(game.career.employer+"_friend")
	if not npc or work_following(npc) or not willing(npc) or not state(npc).met or game.office.visit_target(npc)!=null: return
	if npc.position.distance_to(game.player.position)>3: return
	var key := "invite_"+str(day)+"_"+kind_now()
	if state(npc).days.has("outing_"+str(day)): return
	if state(npc).days.has(key): return
	state(npc).days[key]=day
	outing={"person":npc.stable_id,"kind":kind_now(),"stage":"offered","elapsed":0.0}
	game.say(npc.title.split(" · ")[0]+"邀请你"+kind_name(kind_now())+" · E回应，也可以先忙")
	game.queue_save()

static func valid(data: Variant,npcs: Dictionary,allow_legacy_pause: bool=true) -> bool:
	if not data is Dictionary or not data.get("people") is Dictionary or not data.get("outing") is Dictionary: return false
	for id in data.people:
		if not npcs.has(id): return false
		var p: Variant=data.people[id]
		if not p is Dictionary or not p.get("met") is bool or not p.get("memories") is Array or not p.get("days") is Dictionary: return false
		for key in ["trust","fear"]:
			if not (p.get(key) is int or p.get(key) is float) or not is_finite(p[key]) or p[key]<-100 or p[key]>100: return false
		if p.fear<0: return false
		if p.has("city") and not CityOuting.valid_visit(p.city): return false
		if p.memories.size()>8: return false
		for line in p.memories:
			if not line is String or line.length()>600: return false
		for key in p.days:
			if not (key is String or key is StringName) or not (p.days[key] is int or p.days[key] is float) or not is_finite(p.days[key]) or p.days[key]<0: return false
	var o: Dictionary=data.outing
	if not o.is_empty():
		if not npcs.has(o.get("person","")) or not o.get("kind") in ["tea","lunch","walk"] or not o.get("stage") in ["offered","walking","sharing","paused"]: return false
		if o.has("venue"):
			if o.kind!="walk" or not o.venue in CityOuting.VENUES or o.stage=="offered": return false
			if o.has("guiding") and not o.guiding is bool: return false
		elif (not o.stage in ["offered","walking"] and not (allow_legacy_pause and o.stage=="paused")) or o.has("guiding"): return false
		if not (o.get("elapsed") is int or o.get("elapsed") is float) or not is_finite(o.elapsed) or o.elapsed<0: return false
	return true
