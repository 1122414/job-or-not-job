class_name WorkEvents
extends RefCounted

# Optional grounded workplace micro-events across the 12-week internship and
# realistic post-ending epilogue paths. Persisted exclusively via existing
# career.facts & career.records so save schema compatibility stays intact.

const EVENTS := [
	{
		"id":"work_ev_friday_scope",
		"week":1,
		"title":"周五 17:45 的临时加需求",
		"body":"离下班只剩一刻钟，产品在群里 @ 你：「顺手把导出 Excel 的样式改一下，周一晨会要用，应该很快吧？」你手头这周的代码刚刚自测完。",
		"choices":[
			{"id":"log","label":"按流程回复：已登记到需求单，下周一上午优先排期","result":"你把范围和排期写在了公开群里，没被私聊口头绑架。周工看到后点了个赞。","record":"职场插曲：周五临下班遇临时加需求，按变更流程公开留痕排期。","role":"a_lead","affinity":1,"trust":3,"cents":0},
			{"id":"overtime","label":"先留下来做完，不想刚来就显得不配合","result":"你额外工作了三小时十五分才离开写字楼。对方回了个「辛苦啦」，但下周又多发来两个临时改动。","record":"职场插曲：周五主动加班消化临时需求，感受到边界被试探的代价。","role":"a_friend","affinity":2,"trust":0,"cents":0},
			{"id":"boundary","label":"礼貌说明今晚有私事，请走正式排期确认优先级","result":"群里沉默了十分钟，对方把需求转给了排期表。你准点赶上了 101 公交。","record":"职场插曲：明确了下班时间边界，未因临时的口头加塞打乱生活。","role":"a_hr","affinity":0,"trust":2,"cents":0}
		]
	},
	{
		"id":"work_ev_hc_rumor",
		"week":2,
		"title":"茶水间听到的 HC 风声",
		"body":"午休倒水时，隔壁组两个正式员工压低声音聊天：「听说今年校招 headcount 锁了一半，实习生估计只留一两个。」",
		"choices":[
			{"id":"ask_friend","label":"私下问小夏，核对团队真实的往年转正情况","result":"小夏实话告诉你：「名额确实紧，所以你做的每份交付都要留文档和邮件，别只靠口头表扬。」","record":"职场插曲：向小夏核实转正名额传闻，提前意识到留存交付证据的重要性。","role":"a_friend","affinity":3,"trust":3,"cents":0},
			{"id":"ask_lead","label":"给周工发一条礼貌的进度同步，顺带确认评审标准","result":"周工回复得很官方：「先把当前演示跑稳，指标达标我会帮你争取。」至少你把这句话截了图。","record":"职场插曲：就名额传闻主动找周工核对评审口径并保留记录。","role":"a_lead","affinity":0,"trust":2,"cents":0}
		]
	},
	{
		"id":"work_ev_team_dinner",
		"week":3,
		"title":"团队聚餐的账单与垫付",
		"body":"周五组里聚餐，结账时大家聊得正欢，有人半开玩笑地看你：「实习生先扫一下吧，回头走团建报销很快的。」这顿饭要 ¥480。",
		"choices":[
			{"id":"aa","label":"笑着提议直接在群里发起 AA 收款，或者让组长用公司卡","result":"气氛顿了两秒，周工爽快地掏出公司报销卡结了账。没人真怪你，你的房租预算保住了。","record":"职场插曲：团队聚餐未盲目垫付，妥善守住了实习生现金流。","role":"a_lead","affinity":1,"trust":2,"cents":0},
			{"id":"advance","label":"不好意思拒绝，先自己垫付 ¥480 等报销","result":"财务说团建发票缺审批单，流程卡到了下个月。你的余额立刻少了 ¥480。","record":"职场插曲：替团队垫付聚餐费 480 元，切身体验到报销回款周期的压力。","role":"a_friend","affinity":2,"trust":1,"cents":-48000},
			{"id":"skip","label":"提前说明晚上还要准备秋招复习，礼貌缺席聚餐","result":"小夏偷偷给你发消息：「挺好的，我其实也不爱应酬。」","record":"职场插曲：礼貌缺席非必要应酬，把晚间时间留给了自己。","role":"a_friend","affinity":2,"trust":2,"cents":0}
		]
	},
	{
		"id":"work_ev_doc_404",
		"week":5,
		"title":"需求文档突然“被覆盖”",
		"body":"换组磨合期，你照着上周的接口说明联调了一整天，对方却说「文档前天改过了，你怎么还按旧版做？」原链接已无法查看历史。",
		"choices":[
			{"id":"archive","label":"从本地备份翻出带时间戳的旧版截图，平静对齐差异","result":"对方看到带日期的截图立刻改了口风。许姐提醒大家以后变更必须同步到工单。","record":"职场插曲：遭遇需求静默变更，靠本地时间戳留痕避免了背锅。","role":"a_group","affinity":1,"trust":4,"cents":0},
			{"id":"notify","label":"提出建立每日变更摘要，避免后续重复返工","result":"虽然花了半小时写规范模板，但接下来两周联调顺畅了许多。","record":"职场插曲：推动了轻量变更通知习惯，减少了二组联调返工。","role":"a_group","affinity":2,"trust":3,"cents":0}
		]
	},
	{
		"id":"work_ev_utility_hike",
		"week":6,
		"title":"房东通知调整水电物业分摊",
		"body":"晚上回到东里 101，房东发来消息说夏季公共电费和物业分摊上涨，希望从下个月起每月多收 ¥150。",
		"choices":[
			{"id":"contract","label":"翻出当初的租房合同照片，指出合同期内费用已锁定","result":"房东看你条理清晰，回复说「行，那按原合同走到期再说」。你省下了不该花的钱。","record":"职场插曲：对照租房合同拒绝了合同期内的额外加价。","role":"a_hr","affinity":0,"trust":1,"cents":0},
			{"id":"budget","label":"不想把关系闹僵，预留 ¥150 当作生活应急支出","result":"你把这笔开支记进了账本，更加真切地算清了这座城市的生活底线。","record":"职场插曲：为租住成本上涨预留了 150 元支出，重新审视收支结构。","role":"a_friend","affinity":1,"trust":0,"cents":-15000}
		]
	},
	{
		"id":"work_ev_side_gig",
		"week":9,
		"title":"阿乐发来的周末独立小活",
		"body":"以前认识的阿乐发来微信：有个小工作室周末急需一个静态活动页，工作量半天，现结 ¥600。此时离第 12 周最终答辩还有三周。",
		"choices":[
			{"id":"take","label":"利用周末接下这单，既贴补房租也攒一份独立作品","result":"周日下午按时交付，对方爽快转来 ¥600。你发现离开大厂头衔，自己的手艺也能直接换来收入。","record":"职场插曲：周末与阿乐合作完成独立小项目，实得 600 元并积累自由职业线索。","role":"b_friend","affinity":4,"trust":4,"cents":60000},
			{"id":"decline","label":"婉拒这单，把周末留给最终答辩和休息","result":"阿乐回你：「没问题，先稳住转正，以后有机会再一起干。」","record":"职场插曲：为准备最终答辩婉拒周末外包，与阿乐保持了良好联系。","role":"b_friend","affinity":2,"trust":2,"cents":0}
		]
	}
]

const EPILOGUES := [
	{
		"id":"portfolio",
		"title":"路线一 · 整理书面证据与技术作品集",
		"subtitle":"把 12 周两份真实交付、评审记录与项目复盘整理成公开作品集，为春招和社招打下硬底气。",
		"body":"你在灯下把这两份真正跑通过的成果重新打包，写清了技术取舍、排障过程，也附上了自己留存的书面验收记录。没有拿这轮秋招的录用通知，但你带走的不再是一段口头评价，而是任何人都能验证的硬作品。"
	},
	{
		"id":"freelance",
		"title":"路线二 · 与阿乐合作接独立项目过渡",
		"subtitle":"不把人生押在单一招聘通道上，先靠外包协作和小项目稳住房租与现金流。",
		"body":"你给阿乐发了条消息，约好下周在榕树街碰头聊几个小型交付单子。离开大厂标准流水线后，每一分钱都要靠手艺和信用一单一单挣回来——辛苦，但主动权重新回到了自己手里。"
	},
	{
		"id":"bookshop",
		"title":"路线三 · 榕树街社区书屋兼职喘息",
		"subtitle":"在社区书屋做半天兼职整理手绘图册与活动，降下生活消耗，边工作边重新出发。",
		"body":"书屋正好需要人帮忙整理街区档案和周末分享会。工钱不高，但足够撑住水电和伙食，也让你每天都能在书架与海风之间慢下来，不再被招聘软件的已读不回牵着走。"
	},
	{
		"id":"coast",
		"title":"路线四 · 今天真的不上班 · 去海风步道走走",
		"subtitle":"关掉所有招聘消息通知，沿着海风步道吹一天风，允许自己先停下来。",
		"body":"你把手机调成静音，沿着海风步道从榕树街走到东里。这轮秋招确实没有落定，但海面上的光、街角书屋和一路上真正帮过你的人都在。没拿到这一份 Offer，不代表你输掉了接下来的日子。"
	}
]

static func internship_days(game: Node3D) -> int:
	if not game.story.arc.working() or not game.career.facts.has("a_join"): return -1
	return maxi(0,(game.payroll.minute-int(game.story.data.started_at))/Payroll.DAY)

static func available(game: Node3D) -> Array:
	var days := internship_days(game)
	if days<0: return []
	var list: Array=[]
	for ev in EVENTS:
		if days>=int(ev.week-1)*7 and not game.career.facts.has(ev.id):
			list.append(ev)
	return list

static func completed_count(game: Node3D) -> int:
	var count := 0
	for ev in EVENTS:
		if game.career.facts.has(ev.id): count+=1
	return count

static func resolve(game: Node3D,event_id: String,choice_id: String) -> String:
	var days := internship_days(game)
	for ev in EVENTS:
		if ev.id!=event_id or days<int(ev.week-1)*7: continue
		if game.career.facts.has(event_id): return "这件事你已经处理过了。"
		for choice in ev.choices:
			if choice.id!=choice_id: continue
			if int(choice.cents)<0 and game.payroll.balance < -int(choice.cents):
				var notice := "余额不足，无法垫付 ¥%.2f。可以选择其他安排。"%(-int(choice.cents)/100.0)
				game.say(notice)
				return notice
			game.career.facts[event_id]=true
			game.career.record(event_id+"_"+choice_id,choice.record)
			if int(choice.cents)!=0:
				game.payroll.balance+=int(choice.cents)
			if event_id=="work_ev_friday_scope" and choice_id=="overtime":
				game.advance_time(195)
			var npc: OfficeNPC=game.npc_for_role(choice.role)
			if npc:
				game.social.remember(npc,event_id,choice.record,int(choice.affinity),int(choice.trust))
			game.say(choice.result)
			game.queue_save()
			return choice.result
	return ""

# Old saves may contain the accepted choice but lack its journal entry.
static func restore_records(career: Career) -> void:
	for ev in EVENTS:
		if not career.facts.has(ev.id): continue
		for choice in ev.choices:
			if career.facts.has(ev.id+"_"+choice.id) and not career.records.has(choice.record):
				career.records.append(choice.record)

static func chosen_epilogue(game: Node3D) -> String:
	for item in EPILOGUES:
		if game.career.facts.get("epilogue_"+item.id,false):
			return item.id
	return ""

static func choose_epilogue(game: Node3D,path_id: String) -> String:
	for item in EPILOGUES:
		if item.id!=path_id: continue
		for other in EPILOGUES:
			game.career.facts.erase("epilogue_"+other.id)
		game.career.facts["epilogue_"+path_id]=true
		if path_id=="bookshop": game.city_life.shift.enroll(game.payroll.minute)
		var extra := ""
		if path_id=="portfolio" and (game.career.facts.has("renewal_written") or not game.story.response.state().written.is_empty()):
			extra="\n你提前留存的书面承诺与结论，让这份复盘比大多数人的简历更有说服力。"
		elif path_id=="freelance" and game.career.facts.get("work_ev_side_gig_take",false):
			extra="\n之前周末那单 ¥600 的合作已经帮你们建立起默契，第一批过渡单子很快敲定了。"
		elif path_id=="bookshop" and game.city_life.result!="":
			extra="\n因为你之前参与过社区书屋的活动，熟人们二话不说就把排班表留给了你。"
		game.career.record("epilogue_"+path_id,"秋招后选择："+item.title+"。")
		game.say("已记录你的下一步选择："+item.title)
		game.queue_save()
		return item.body+extra
	return ""

static func epilogue_text(game: Node3D) -> String:
	var chosen := chosen_epilogue(game)
	if chosen=="": return ""
	for item in EPILOGUES:
		if item.id==chosen:
			var extra := ""
			if chosen=="portfolio" and (game.career.facts.has("renewal_written") or not game.story.response.state().written.is_empty()):
				extra="\n你提前留存的书面承诺与结论，让这份复盘比大多数人的简历更有说服力。"
			elif chosen=="freelance" and game.career.facts.get("work_ev_side_gig_take",false):
				extra="\n之前周末那单 ¥600 的合作已经帮你们建立起默契，第一批过渡单子很快敲定了。"
			elif chosen=="bookshop" and game.city_life.result!="":
				extra="\n因为你之前参与过社区书屋的活动，熟人们二话不说就把排班表留给了你。"
			return item.title+"\n"+item.body+extra
	return ""
