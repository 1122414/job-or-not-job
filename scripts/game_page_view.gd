class_name GamePageView
extends Control

const TITLES := {"rental":"找房与租约 · 先有地方住","interview_setup":"面试准备 · 简历与方式","llm_settings":"自由对话 · 模型设置","search":"秋招后段 · 投递记录","city":"城区与出行","transit":"101 · 城区环线","journal":"今天的安排","messages":"招聘消息","computer":"工作台","people":"认识的人","promises":"谈过的约定","bag":"随身物品","history":"经历与成果","ledger":"工资到账明细","help":"操作说明"}
const ACCENT := Color("e6c785")
const MUTED := Color("afc0c8")
var game: Node3D
var sheet: PanelContainer
var heading: Label
var body: VBoxContainer
var scroll: ScrollContainer
var back_button: Button
var feedback: Label
var buttons: Dictionary={}
var displayed_page := ""
var font_scale := 1.0

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color=Color(0.015,0.025,0.035,0.72)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	theme=Theme.new()
	theme.default_font=preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
	theme.default_font_size=17
	for state in ["normal","hover","pressed","focus","disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color=Color("1d2d36") if state=="normal" else Color("2c434f") if state=="hover" else Color("17242c") if state=="disabled" else Color("34515f")
		style.border_color=Color("354f5c") if state=="normal" else ACCENT if state in ["hover","focus"] else Color("23343d") if state=="disabled" else Color("8bb4c2")
		style.set_border_width_all(1 if state!="focus" else 2)
		style.set_content_margin_all(11)
		style.set_corner_radius_all(6)
		if state=="focus":
			style.bg_color=Color(0.18,0.28,0.34,0.85)
		theme.set_stylebox(state,"Button",style)
	var input_style := StyleBoxFlat.new()
	input_style.bg_color=Color("142129")
	input_style.border_color=Color("354f5d")
	input_style.set_border_width_all(1)
	input_style.set_corner_radius_all(6)
	input_style.set_content_margin_all(10)
	theme.set_stylebox("normal","LineEdit",input_style)
	theme.set_stylebox("normal","TextEdit",input_style)
	sheet=PanelContainer.new()
	var panel := StyleBoxFlat.new()
	panel.bg_color=Color("0e1820")
	panel.border_color=Color("2e4754")
	panel.set_border_width_all(1)
	panel.set_content_margin_all(24)
	panel.set_corner_radius_all(10)
	sheet.add_theme_stylebox_override("panel",panel)
	add_child(sheet)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation",16)
	sheet.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	heading=Label.new()
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_font_size_override("font_size",28)
	header.add_child(heading)
	back_button=Button.new()
	back_button.text="返回 · Esc"
	back_button.pressed.connect(func(): game.panels.back())
	header.add_child(back_button)
	scroll=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	layout.add_child(scroll)
	body=VBoxContainer.new()
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",14)
	scroll.add_child(body)
	feedback=Label.new()
	feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	feedback.add_theme_color_override("font_color",ACCENT)
	layout.add_child(feedback)
	var footer := Label.new()
	footer.text="Tab 选择 · Enter 确认 · 滚轮翻阅"
	footer.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	footer.add_theme_color_override("font_color",MUTED)
	footer.add_theme_font_size_override("font_size",14)
	layout.add_child(footer)
	resized.connect(arrange)
	arrange()
	hide()

func arrange() -> void:
	if not sheet: return
	var width := minf(1000,size.x-32)
	sheet.position=Vector2((size.x-width)/2,24)
	sheet.size=Vector2(width,size.y-48)

func set_font_scale(value: float) -> void:
	font_scale=clampf(value,1,1.5)
	theme.default_font_size=roundi(18*font_scale)
	heading.add_theme_font_size_override("font_size",roundi(28*font_scale))
	refresh()

func paragraph(value: String, color: Color=Color.WHITE) -> Label:
	var label := Label.new()
	label.text=value
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color",color)
	body.add_child(label)
	return label

func action(id: String, value: String, callback: Callable, disabled: bool=false) -> Button:
	var button := Button.new()
	button.text=value
	button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y=46*font_scale
	button.disabled=disabled
	button.set_meta("action_id",id)
	button.pressed.connect(callback)
	body.add_child(button)
	buttons[id]=button
	return button

func key_action(id: String, value: String, key: int, disabled: bool=false) -> void:
	action(id,value,func(): game.panels.activate_key(key),disabled)

func make_card(parent: Control=null,accent_border: bool=false) -> VBoxContainer:
	var card := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color=Color("15232c")
	box.border_color=ACCENT if accent_border else Color("2b414d")
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(14)
	card.add_theme_stylebox_override("panel",box)
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	(parent if parent else body).add_child(card)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation",8)
	card.add_child(inner)
	return inner

func card_label(container: Control,value: String,color: Color=Color.WHITE,font_px: int=0) -> Label:
	var label := Label.new()
	label.text=value
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color",color)
	if font_px>0: label.add_theme_font_size_override("font_size",roundi(font_px*font_scale))
	container.add_child(label)
	return label

func action_in(container: Control,id: String,value: String,callback: Callable,disabled: bool=false) -> Button:
	var button := Button.new()
	button.text=value
	button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y=42*font_scale
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.disabled=disabled
	button.set_meta("action_id",id)
	button.pressed.connect(callback)
	container.add_child(button)
	buttons[id]=button
	return button

func refresh() -> void:
	var page: String=game.panels.page
	theme.default_font=preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
	visible=TITLES.has(page)
	if not visible: displayed_page=""; return
	var same_page := displayed_page==page
	var old_scroll := scroll.scroll_vertical if same_page else 0
	var focused := get_viewport().gui_get_focus_owner()
	var focus_id: String=focused.get_meta("action_id","") if is_instance_valid(focused) and same_page else ""
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	buttons.clear()
	displayed_page=page
	heading.text=TITLES[page]
	feedback.visible=page=="computer"
	feedback.text=""
	match page:
		"rental": game.rental.page(self)
		"interview_setup": game.interview_ai.setup_page(self)
		"llm_settings": llm_settings_page()
		"city": city_page()
		"transit": transit_page()
		"search": autumn_search()
		"journal": journal()
		"help": help_page()
		"bag": bag()
		"messages": messages()
		"computer": computer()
		"people": people()
		"promises": promises()
		"history":
			if game.career.records.is_empty(): paragraph("还没有经历。先了解岗位，再决定是否入职。",MUTED)
			for record in game.career.records: paragraph(record)
		"ledger": ledger()
	restore_focus.call_deferred(page,focus_id,old_scroll)

func restore_focus(page: String,id: String,old_scroll: int) -> void:
	if not visible or displayed_page!=page: return
	scroll.scroll_vertical=old_scroll
	if buttons.has(id) and not buttons[id].disabled: buttons[id].grab_focus()
	else: back_button.grab_focus()

func journal() -> void:
	var photo=game.city_life.photo
	var destination_id: String=photo.destination(game.payroll.minute)
	if destination_id!="":
		paragraph(photo.hint(game.payroll.minute),ACCENT)
		action("freight-photo-guide","旧照寻访 · 街区指路",func(): CityMapView.navigate(game,destination_id))
	if game.interface_review.eligible(game): paragraph(game.interface_review.status(game),ACCENT)
	if game.career.facts.get("home_hard_folder",false) and not game.career.facts.get("home_portfolio",false):
		paragraph("硬壳资料夹已备好。回住处书桌可以整理已有的交付回执。",ACCENT)
	if game.rental.state().started: action("rental-open","找房对比 / 租金与押金记录",func(): game.panels.open_child("rental"))
	if not game.city_life.shift.data.is_empty(): paragraph(game.city_life.shift.status(),ACCENT)
	for id in game.commons.goals:
		paragraph(game.commons.goal_status(id),ACCENT)
		if game.city_life.appointment_pending(id):
			var destination: String=id
			action("meet-"+id,"在地图上指路 · "+str(CityCommons.NEIGHBOR_GOALS[id].place),func(): CityMapView.navigate(game,destination))
	if not game.story.campus():
		var tips := []
		if not game.career.facts.has("heard_meal_tip"):
			tips.append("街角面摊午晚开火。坐下慢慢吃，唐可或同桌的人会讲讲近况。")
		if game.city_life.shift.data.is_empty() and not game.career.facts.has("read_shift_notice"):
			tips.append("榕树街书屋门口贴了周六帮工告示，可以先去看看。")
		if tips.size()<2 and game.rental.state().started and not game.rental.state().has("queued_at"):
			tips.append("海风步道的人才公寓登记处可以免费排号，早点去就早点轮到。")
		if not tips.is_empty():
			var hints := make_card(null)
			card_label(hints,"街坊捎来的消息",ACCENT,16)
			for tip in tips: card_label(hints,tip,Color.WHITE)
	if game.rental.state().has("queued_at"): paragraph(game.rental.talent_status(),ACCENT)
	action("city-map","城区与出行 · M",func(): game.panels.open_child("city"))
	paragraph("当前目标",ACCENT)
	paragraph(game.objective_text())
	if game.story.active(): paragraph(game.story.chapter_text(),ACCENT)
	if game.story.arc.active():
		paragraph(game.story.arc.summary())
		var arc: InternshipArc=game.story.arc
		var week := arc.pending_week()
		if week>0:
			var card := make_card(null,true)
			card_label(card,"第%d周代表日 · %s" % [week,arc.day_status(week)],ACCENT,16)
			if arc.chosen(week)=="":
				card_label(card,InternshipArc.DAYS[week].title+"。任选一项占用 12 小时，工资照常计算。",Color.WHITE)
				var early: bool=game.payroll.minute<arc.day_opens_at(week)
				if early:
					var when: String=game.recruitment.stamp(arc.day_opens_at(week))
					action_in(card,"day-wait","保留选择，只快进到第%d周首日 · %s（工资照常）" % [week,when],func(): arc.wait_for_day(week); refresh())
				for option in ["evidence","cash","contact"]:
					var choice: String=option
					var missing := not early and choice=="contact" and not arc.day_contact(week)
					action_in(card,"day-"+choice,arc.day_label(week,choice)+("（本人暂不能赴约）" if missing else ""),func(): arc.choose_day(week,choice); refresh(),early or missing)
		var micro_events := WorkEvents.available(game)
		if not micro_events.is_empty():
			var ev: Dictionary=micro_events[0]
			var ev_card := make_card(null,true)
			card_label(ev_card,"本周职场插曲（第 %d 周 · 已处理 %d / %d）"%[int(ev.week),WorkEvents.completed_count(game),WorkEvents.EVENTS.size()],ACCENT,15)
			card_label(ev_card,ev.title,Color.WHITE,18)
			card_label(ev_card,ev.body.replace("东里 101",game.home.room.address),Color("e3edf2"))
			for choice in ev.choices:
				var eid: String=ev.id
				var cid: String=choice.id
				var insufficient: bool=int(choice.cents)<0 and game.payroll.balance < -int(choice.cents)
				var label: String=choice.label+("（余额不足）" if insufficient else "（耗时 3 小时 15 分）" if cid=="overtime" else "")
				action_in(ev_card,"work-event-"+eid+"-"+cid,label,func(): WorkEvents.resolve(game,eid,cid); refresh(),insufficient)
	if game.story.data.phase=="ending":
		_render_epilogue_section()
	var response: DepartureResponse=game.story.response
	if response.status()!="": paragraph(response.status(),ACCENT)
	var meeting: Dictionary=response.state().meeting
	if not meeting.is_empty() and not meeting.phase in ["done","cancelled"]:
		action("response-find","继续寻找见证者 / 会面现场",func(): response.focus("meeting");game.panels.show_page(""))
		action("response-cancel","取消本次会面，保留已有记录",func(): response.cancel_meeting();game.panels.show_page("journal"))
	if response.state().guide!="":
		action("response-clear","取消这条导航",func(): response.clear_guide();game.queue_save();game.panels.show_page("journal"))
	var places: Array=response.opportunities()
	if not places.is_empty():
		paragraph("接下来的时间 · 可以选择，也可以自己走走",ACCENT)
		for place in places:
			var id: String=place.id
			action("response-place-"+id,place.text,func(): response.choose_place(id))
	if game.career.employer=="":
		paragraph("了解岗位后再决定。导航选择可以随时更改。",MUTED)
		key_action("company-a","1  规程科技 · 演示项目岗位 / 三轮沟通",KEY_1)
		key_action("company-b","2  自己人网络 · 协作与资料交接 / 一轮沟通",KEY_2)
	var pending: Array=game.office.pending_visits()
	if not pending.is_empty():
		paragraph("可选交谈",ACCENT)
		key_action("work-goal","3  回到工作目标",KEY_3)
		for i in range(mini(6,pending.size())):
			var person: OfficeNPC=game.npc_for_role(pending[i].npc)
			key_action("visit-"+str(i),str(i+4)+"  "+(person.title if person else "岗位接替中")+" · 有未读事项",KEY_4+i)
	var navigation := HFlowContainer.new()
	navigation.add_theme_constant_override("h_separation",12)
	navigation.add_theme_constant_override("v_separation",12)
	body.add_child(navigation)
	for page in ["messages","history","people","bag","promises","ledger"]:
		var destination: String=page
		var button := action("open-"+page,TITLES[page],func(): game.panels.open_child(destination))
		button.custom_minimum_size.x=210*font_scale
		button.reparent(navigation,false)
	paragraph("最近发生",ACCENT)
	var records: Array=game.career.records
	if records.is_empty(): paragraph("先了解岗位，再决定是否入职。",MUTED)
	for i in range(maxi(0,records.size()-5),records.size()): paragraph(records[i])

func help_page() -> void:
	for section in [
		["走进城市","WASD 移动 · Shift 跑 · 空格跳跃 · 鼠标转向。\nE 交互或推进台词，数字键回应；移动或动手可中断对话。"],
		["城区出行","M 查看城区、站点和可用车辆。站牌旁 E 乘坐 101 公交；乘车后 E 请求下车。\n共享车旁 E 驾驶；通行车低速时 E 抢夺，公交页面可接管驾驶位。\nW 加速，S 刹车/倒车，A/D 转向，空格手刹，刹停后 E 下车。"],
		["随身物品","Q 收纳 · R 轮换取出 · Tab 打开背包。\n背包内可点击物品取出、收纳或放下，Esc 返回；Tab 在按钮间移动焦点。"],
		["信息与工作","J 已知事项 · P 人物关系 · L 工资明细。\nN 招聘消息 · O 实际约定 · K 历史经历。\n电脑可点击阅读资料与配置，保留 1—7 快捷键。"],
		["冲突与后果","左键左右拳交替；空手 F 推搡、C 踢击。手持重物 Alt＋左键举起摔砸。\n右键投掷；G 放下。新伤害最多暂时昏迷，不永久死亡。\n正常对话框可直接输入，T 聚焦输入；Esc 菜单配置模型。\n星级代表当前公司后果：警告、机会取消、决裂。"],
		["伤者与清理","新伤害最多暂时昏迷；同事救助离场后次日上午返岗。\n旧档已有的死亡历史保留；恢复清醒不会抹去关系损伤。\n按 E 找保安清理堵路大件；已经造成的后果不会消失。"],
		["保存与返回","F5 保存 · F9 读取 · Esc 菜单。\n页面支持鼠标、Tab/Shift＋Tab、Enter，也可用手柄方向与确认/返回按钮。\n菜单期间世界暂停，关闭即恢复。"],
		["自由选择","蓝色 A：规程科技 · 棕色 B：自己人网络。\n所有职业内容均可不动手完成；你可以离开、拒绝或改变决定。"]]:
		paragraph(section[0],ACCENT)
		paragraph(section[1])
	action("help-end","已了解，返回",func(): game.panels.back())

func bag() -> void:
	var p: OfficePlayer=game.player
	if game.in_vehicle(): paragraph("乘车时物品留在背包，下车后可取出。",MUTED)
	paragraph("手持："+(p.held.title if p.held else "无"),ACCENT)
	key_action("store","Q  收纳手持物",KEY_Q,p.held==null)
	key_action("drop","G  放下手持物",KEY_G,p.held==null)
	var pages := maxi(1,ceili(p.inventory.size()/8.0))
	p.bag_page=clampi(p.bag_page,0,pages-1)
	if p.inventory.is_empty(): paragraph("靠近可携带物件，按 E 收纳。",MUTED)
	for i in range(p.bag_page*8,mini(p.inventory.size(),(p.bag_page+1)*8)):
		key_action("item-"+str(i),str(i%8+1)+"  取出 "+p.inventory[i].title,KEY_1+i%8,game.in_vehicle())
	paragraph("第 %d / %d 页" % [p.bag_page+1,pages],MUTED)
	key_action("previous","上一页 · PgUp",KEY_PAGEUP,p.bag_page==0)
	key_action("next","下一页 · PgDn",KEY_PAGEDOWN,p.bag_page>=pages-1)

func messages() -> void:
	if game.story.search.available(): action("open-search","查看秋招后段岗位与投递记录",func(): game.panels.open_child("search"))
	var flow: RecruitmentFlow=game.recruitment
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation",10)
	body.add_child(tabs)
	action_in(tabs,"firm-a",("● " if flow.selected=="a" else "")+"规程科技  [←]",func(): game.panels.activate_key(KEY_LEFT))
	action_in(tabs,"firm-b",("● " if flow.selected=="b" else "")+"自己人网络  [→]",func(): game.panels.activate_key(KEY_RIGHT))
	var phase: String=flow.applications[flow.selected].phase
	var status_text: String={"idle":"尚未完成面试","waiting":"等待反馈","offered":"等待回复","deferred":"已暂缓，可继续考虑","declined":"已拒绝，可重新联系","accepted":"待现场报到","reported":"已报到","rejected":"岗位取消 / 未录用"}.get(phase,phase)
	var status_color := Color("7ad19a") if phase in ["offered","accepted","reported"] else Color("e88a6d") if phase=="rejected" else ACCENT
	var msg_card := make_card(null,phase in ["offered","accepted"])
	card_label(msg_card,"当前投递状态："+status_text,status_color,16)
	var selected: Array=flow.messages.filter(func(item): return item.firm==flow.selected)
	flow.message_page=clampi(flow.message_page,0,maxi(0,selected.size()-1))
	if selected.is_empty(): card_label(msg_card,"暂无消息。面试结束后，约定时间会在这里收到反馈。",MUTED)
	else:
		var item: Dictionary=selected[selected.size()-1-flow.message_page]
		card_label(msg_card,item.sender+" · "+flow.stamp(int(item.minute))+"  （%d / %d）"%[selected.size()-flow.message_page,selected.size()],ACCENT,15)
		card_label(msg_card,item.body,Color("edf3f6"))
	var pager := HBoxContainer.new()
	pager.add_theme_constant_override("separation",10)
	body.add_child(pager)
	action_in(pager,"older","较早消息 · PgUp",func(): game.panels.activate_key(KEY_PAGEUP),flow.message_page>=selected.size()-1)
	action_in(pager,"newer","较新消息 · PgDn",func(): game.panels.activate_key(KEY_PAGEDOWN),flow.message_page==0)
	if phase in ["offered","deferred","declined"]:
		for i in range(3): key_action("reply-"+str(i),["1  接受并预约报到","2  暂缓决定","3  拒绝邀请"][i],KEY_1+i)
	if phase=="accepted":
		key_action("reply-0","1  改约到再下一日",KEY_1)
		key_action("reply-1","2  取消报到安排",KEY_2)
	key_action("conditions","Q  追问条件",KEY_Q)

func computer() -> void:
	var firm: String=game.career.employer
	if not firm in ["a","b"]: paragraph("当前没有可用的工作账号。",MUTED); return
	var project: Dictionary=game.projects.state(firm)
	var assigned: bool=firm=="b" and not game.handover.data.is_empty()
	var docs: Array=WorkProjects.A_DOCS if firm=="a" else WorkProjects.B_DOCS
	heading.text="演示工作台" if firm=="a" else "交接工作台"
	if firm=="b" and game.interface_review.eligible(game):
		paragraph(game.interface_review.status(game),ACCENT)
		action("interface-review","打开第二单 · 跨组接口清单复核",func():
			var terminal: WorkStation=game.projects.terminal
			if is_instance_valid(terminal):
				game.panels.show_page("")
				game.interact(terminal)
				if game.speaker==terminal: game.interface_review.handle(game,"interface_open"))
	if firm=="a":
		var selected: String=game.projects.active_case()
		paragraph("切换演示案例练习 · 每份练习独立保存。演示台只交付案例 0 的正式成果。",MUTED)
		for code in ["0","1","2"]:
			var id: String=code
			var name_text: String="正式项目 · 订单查询" if id=="0" else WorkProjects.CASES[id].name
			action("case-"+id,"案例 "+id+" · "+name_text+("（当前）" if id==selected else ""),func(): game.projects.select_case(id); refresh(),id==selected)
		if selected!="0":
			practice_computer(selected)
			return
	for i in range(3): key_action("document-"+str(i),str(i+1)+"  "+docs[i][0]+("  · 已打开" if game.projects.document==i else ""),KEY_1+i)
	paragraph(docs[game.projects.document][0],ACCENT)
	paragraph(docs[game.projects.document][1])
	var choices: Array
	if firm=="a": choices=["演示依据："+{"":"未选择","official":"正式说明 v1.2","draft":"未确认草稿 v2"}[project.source],"运行方式："+("离线样例" if project.mode=="offline" else "生产环境"),"运行预览"]
	else: choices=["交接版本："+{"":"未选择","complete":"完整交接包","old":"旧交接包"}[project.package],"计划时间："+{"":"未填写","tonight":"今晚","tomorrow":"明早10:00"}[project.deadline],"检查交接包","发送 / 准备协商材料"]
	if assigned:
		choices[1]="已确认时间："+(game.recruitment.stamp(game.handover.data.due_at) if game.handover.data.due_at>=0 else "旧记录未注明，可找同事确认")
		paragraph(game.handover.status(),ACCENT)
	for i in range(choices.size()): key_action("project-"+str(i+4),str(i+4)+"  "+choices[i],KEY_4+i,assigned)
	paragraph("预览 / 检查结果",ACCENT)
	paragraph("检查未通过，请查看具体问题。" if project.preview=="error" else project.preview if project.preview!="" else "尚未运行。配置改变后需要重新检查。")
	if firm=="a" and project.preview!="":
		paragraph("自动退款 · 未确认\n实时数据 · 缺少来源" if project.preview=="error" else "A-017 · 已处理 · 1\nA-018 · 待确认 · 1")
	feedback.text=game.projects.feedback

func practice_computer(id: String) -> void:
	var puzzle: Dictionary=WorkProjects.CASES[id]
	var p: Dictionary=game.projects.practice_state()
	heading.text="演示练习 · "+puzzle.name
	for i in range(3):
		var read := (int(p.read) & (1 << i))!=0
		key_action("document-"+str(i),"%d  %s%s" % [i+1,puzzle.docs[i][0]," · 已读" if read else ""],KEY_1+i)
	if p.doc>0:
		paragraph(puzzle.docs[int(p.doc)-1][0],ACCENT)
		paragraph(puzzle.docs[int(p.doc)-1][1])
	key_action("project-4","4  验收依据："+("未选择" if p.source==0 else puzzle.sources[int(p.source)-1]),KEY_4)
	key_action("project-5","5  数据来源："+puzzle.modes[int(p.mode)],KEY_5)
	if id=="2": key_action("project-7","7  导出字段："+("仅 settled_count" if p.omit else "settled_count 和 live_total"),KEY_7)
	key_action("project-6","6  校验本次演示",KEY_6)
	if p.checked:
		var problem := WorkProjects.practice_error(id,p)
		feedback.text=puzzle.output if problem=="" else "校验失败 · "+problem
	else: feedback.text="读资料、配置演示，再运行校验。"

func people() -> void:
	var roster: Array[OfficeNPC]=game.social.roster()
	if roster.is_empty(): paragraph("还没有认识的人。",MUTED); return
	game.person_index=clampi(game.person_index,0,roster.size()-1)
	var selector := OptionButton.new()
	selector.set_meta("action_id","person-selector")
	selector.custom_minimum_size.y=46*font_scale
	selector.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	selector.fit_to_longest_item=false
	for person in roster: selector.add_item(person.title)
	selector.select(game.person_index)
	selector.item_selected.connect(func(index: int): game.person_index=index; refresh.call_deferred())
	body.add_child(selector)
	buttons["person-selector"]=selector
	var person: OfficeNPC=roster[game.person_index]
	var profile: Array=SocialLife.PROFILES.get(person.role_id,[person.title,"公司同事","需要相处才能了解。",""])
	paragraph(person.title+" · "+game.social.describe(person),ACCENT)
	paragraph(profile[1])
	paragraph(profile[2] if game.social.state(person).met else "尚未正式认识。可在招聘接待或办公区找到对方。")
	if game.social.outing.get("person")==person.stable_id:
		var place: String=CityOuting.VENUES[game.social.outing.venue][0] if game.social.outing.has("venue") else game.social.kind_name(game.social.outing.kind)
		paragraph("当前约定："+place+(" · 暂缓；时间合适时靠近 E 继续或结束。" if game.social.outing.stage=="paused" else " · 等待回应。" if game.social.outing.stage=="offered" else " · 同行中；靠近 E 可暂缓或结束。"))
	if game.social.outing.get("person")==person.stable_id and game.social.outing.has("venue"):
		action("follow-companion","找到同行的人",func(): CityOuting.focus(game.social); game.panels.show_page(""))
	paragraph("最近的经历",ACCENT)
	var memories: Array=game.social.state(person).memories
	if memories.is_empty(): paragraph("还没有共同经历。",MUTED)
	for i in range(memories.size()-1,maxi(-1,memories.size()-5),-1): paragraph(memories[i])
	action("open-promises","查看实际约定",func(): game.panels.open_child("promises"))

func promises() -> void:
	if game.story.arc.active(): paragraph(game.story.arc.summary(),ACCENT)
	if game.story.response.status()!="": paragraph(game.story.response.status())
	var items: Array=game.recruitment.promises
	if items.is_empty(): paragraph("尚无记录。只保存实际完成过的关键交流。",MUTED); return
	game.promises.page=clampi(game.promises.page,0,items.size()-1)
	var item: Dictionary=items[items.size()-1-game.promises.page]
	paragraph(item.name+" · "+game.recruitment.stamp(int(item.minute)),ACCENT)
	paragraph("你当时说："+item.reply)
	paragraph("对方的原话："+item.quote)
	paragraph("岗位："+{"a_hr":"规程科技 · 招聘接待","a_lead":"规程科技 · 技术主管","a_boss":"规程科技 · 用工负责人","b_hr":"自己人网络 · 招聘接待"}.get(item.role,"岗位事务"),MUTED)
	var holder: OfficeNPC=game.npc_for_role(item.role)
	if holder and holder.stable_id!=item.person: paragraph("岗位现由"+holder.title+"接手；此前原话保留，私人关系独立。")
	key_action("older","较早约定 · PgUp",KEY_PAGEUP,game.promises.page>=items.size()-1)
	key_action("newer","较新约定 · PgDn",KEY_PAGEDOWN,game.promises.page==0)

func ledger() -> void:
	paragraph("余额 ¥%.2f" % (game.payroll.balance/100.0),ACCENT)
	paragraph("应付：规程 ¥%.2f · 自己人 ¥%.2f\n在职计薪，不按工作量扣款。" % [game.payroll.pending.a/100.0,game.payroll.pending.b/100.0],MUTED)
	if game.payroll.payments.is_empty(): paragraph("暂无到账记录。",MUTED)
	for entry in game.payroll.payments:
		paragraph("第%d天 · %s · 到账 ¥%.2f\n编号 %s" % [int(entry.minute)/1440+1,"规程科技" if entry.company=="a" else "自己人网络",entry.cents/100.0,entry.id])

func city_page() -> void:
	paragraph("当前位置："+game.location_name())
	paragraph(game.city_life.status_text())
	paragraph(game.response.status_text(),MUTED)
	action("city-home","回家 · %s · %dm" % [game.home.room.address,game.player.position.distance_to(game.home.entrance.position)],func(): CityMapView.navigate(game,"home"))
	action("city-bookshop","前往社区书屋 · 自由阅览与手绘图册分享",func(): CityMapView.navigate(game,"bookshop"))
	if game.city_life.result!="":
		action("city-walk","旧站到海边 · "+("找到带路人" if game.city_life.walk.stage in [1,2,3] else "查看书屋走访记录"),func():
			game.story.response.clear_guide()
			game.rental.clear_guide()
			game.home.guiding=false
			if game.city_life.walk.stage==0:
				game.city_life.guide="notice"
				game.driving.guide_car=""
				game.transit.waypoint=""
			else: game.city_life.walk.set_guide()
			game.queue_save()
			game.panels.show_page(""))
	var map := CityMapView.new()
	map.game=game
	map.custom_minimum_size.y=290
	body.add_child(map)
	paragraph("101 环线：下班路 → 榕树街 → 海风步道 → 东里社区 → 下班路。步行可达全部站点；在站牌旁按 E 乘车，也可主动跳过等车。",MUTED)
	paragraph("绿色标记是可用共享车，灰色标记是通行车辆。共享车旁按 E 驾驶；灰色通行车低速时也可抢夺，公交可在乘坐页面接管。刹停后 E 下车。",MUTED)
	for stop in CityLayout.STOPS:
		var id: String=stop.id
		var distance: float=game.player.position.distance_to(stop.platform)
		action("city-"+id,stop.title+" · %dm" % distance+(" · 已到访" if id in game.transit.visited else ""),func():
			game.story.response.clear_guide()
			game.rental.clear_guide()
			game.home.guiding=false
			game.city_life.walk.guiding=false
			game.city_life.guide=""
			game.driving.guide_car=""
			game.transit.waypoint=id
			game.queue_save()
			game.panels.show_page(""))
	for entry in CityDriving.PARKED:
		var car: CityCar=game.driving.car_for(entry.id)
		action("guide-"+entry.id,entry.title+" · %dm" % game.player.position.distance_to(car.position),func():
			game.story.response.clear_guide()
			game.rental.clear_guide()
			game.home.guiding=false
			game.city_life.walk.guiding=false
			game.city_life.guide=""
			game.driving.guide_car=car.stable_id
			game.transit.waypoint=""
			game.queue_save()
			game.panels.show_page(""))
	action("city-clear","返回职业目标",func():
		game.story.response.clear_guide()
		game.rental.clear_guide()
		game.home.guiding=false
		game.city_life.walk.guiding=false
		game.city_life.guide=""
		game.driving.guide_car=""
		game.transit.waypoint=""
		game.queue_save()
		game.panels.show_page(""))

func transit_page() -> void:
	var t: CityTransit=game.transit
	if t.bus.taken or t.bus.crashed:
		paragraph("101 暂离运营路线 · 停稳后可上下车。司机离座、乘客全部下车后，可在站台交回空车。",ACCENT)
		if t.at_platform(t.selected_stop):
			action("bus-return","将空车交回本站运营路线",func(): t.return_to_service(t.selected_stop); refresh(),not t.can_return_bus())
		if t.riding: action("bus-leave","就地下车",func(): t.leave())
		else: action("bus-board","乘坐公交",func(): t.board_vehicle(),game.player.position.distance_to(t.bus.position)>4.5)
	elif t.riding:
		paragraph("当前到站："+CityLayout.STOPS[t.current_stop].title if t.current_stop>=0 else "前往："+CityLayout.STOPS[t.next_stop].title)
		if t.current_stop>=0:
			action("bus-leave","下车 · 继续自由探索",func():
				if not t.leave(): paragraph("站台被挡住了，请稍后再下车。",ACCENT))
		else: action("bus-request","请求下一站下车",func(): t.request_stop())
		action("bus-continue","继续乘坐",func():
			t.requested=false
			game.panels.show_page(""))
	else:
		var index: int=t.selected_stop
		paragraph(CityLayout.STOPS[index].title)
		paragraph("101 城区环线 · 免费乘坐 · 到站后主动上车，行驶中可看风景或请求下一站下车。",MUTED)
		if t.current_stop==index:
			action("bus-board","上车",func(): t.board(index),not t.at_platform(index))
		else:
			paragraph("车辆正在前往："+CityLayout.STOPS[t.next_stop].title)
			action("bus-wait","跳过等车时间",func():
				if not t.wait_for_bus(index): paragraph("当前位置或站点车道不允许跳过等车。",ACCENT),not t.at_platform(index) or t.blocked)
		action("bus-observe","留在站台等车",func(): game.panels.show_page(""))
	action("bus-take","接管公交驾驶位" if t.bus.taken else "抢夺公交驾驶位",func(): game.driving.enter(t.bus),game.player.position.distance_to(t.bus.position)>4.5 or absf(t.bus.speed if t.bus.taken else t.speed)>2)
	action("bus-map","查看城区",func(): game.panels.open_child("city"))

func autumn_search() -> void:
	var search: AutumnSearch=game.story.search
	if not search.available():
		paragraph("目前尚未进入秋招后段。",MUTED)
		return
	search.select(search.selected)
	paragraph(game.story.chapter_text(),ACCENT)
	paragraph("应届研究生 · 一段规程科技实习 · 两份实际成果，业务考核通过，未转正。",MUTED)
	if game.story.data.phase=="ending":
		paragraph("你按要求留在学校，又按承诺完成了实习。现在简历上多了一段经历，收件箱里仍没有录用。")
		paragraph("岗位因AI调整被取消；另一家公司需要更成熟的经验；还有一份投递，追问后仍无回复。")
		paragraph("这一段故事停在这里：你仍然没有找到工作。可以关掉页面，继续在街区生活；原承诺、成果与投递记录都会保留。",ACCENT)
		_render_epilogue_section()
	var job_tabs := HBoxContainer.new()
	job_tabs.add_theme_constant_override("separation",8)
	body.add_child(job_tabs)
	for i in range(AutumnSearch.JOBS.size()):
		var index: int=i
		var job_item: Dictionary=AutumnSearch.JOBS[i]
		var st: Dictionary=search.state(job_item.id)
		var tag: String="未投" if st.is_empty() else str(AutumnSearch.STATUS.get(st.status,st.status)).left(4)
		action_in(job_tabs,"search-job-"+str(i),("● " if search.selected==i else "")+job_item.company+" ["+tag+"]",func(): search.select(index); refresh())
	var job: Dictionary=AutumnSearch.JOBS[search.selected]
	var detail_card := make_card(null,true)
	card_label(detail_card,job.company+" · "+job.title,ACCENT,19)
	card_label(detail_card,job.listing,Color("e3edf2"))
	var item: Dictionary=search.state(job.id)
	if item.is_empty():
		if job.id=="experience":
			for key in AutumnSearch.MATERIALS:
				if not game.career.facts.get(key,false): continue
				var material_id: String=key
				action_in(detail_card,"attach-"+key,("已附 · " if search.draft().has(key) else "附上 · ")+str(AutumnSearch.MATERIALS[key].label),func(): search.toggle_material(material_id); refresh())
		action_in(detail_card,"search-submit","提交简历与实习成果",func(): search.submit(); refresh())
	else:
		card_label(detail_card,"投递于 "+game.recruitment.stamp(int(item.submitted))+" · "+AutumnSearch.STATUS[item.status],ACCENT,15)
		card_label(detail_card,item.body,Color("f0f5f7"))
		if item.has("materials") and item.status!="sent": card_label(detail_card,"投递时随附："+"、".join(AutumnSearch.labels(item.materials)),MUTED,14)
		if item.due>0: card_label(detail_card,"公交站可以等待下一次进度检查，也可以先去做别的。",MUTED,14)
		if item.status=="invited":
			var beat: Array=AutumnSearch.interview_materials(item.get("materials",[]),int(item.step))
			card_label(detail_card,"线上沟通 · 随时关闭，回答进度保留",MUTED,14)
			card_label(detail_card,beat[0] if item.reply<0 else beat[2][int(item.reply)],Color.WHITE)
			if item.reply>=0:
				action_in(detail_card,"search-next","继续沟通",func(): search.continue_interview(); refresh())
			else:
				for i in beat[1].size():
					var answer_index: int=i
					action_in(detail_card,"search-answer-"+str(i),beat[1][i],func(): search.answer(answer_index); refresh())
		if item.status=="silent": action_in(detail_card,"search-followup","追问岗位是否仍在招聘",func(): search.follow_up(); refresh())
	if search.ready_to_end() and game.story.data.phase!="ending": action("search-finish","整理本轮求职结果",func(): search.finish(); refresh())


func input_field(label: String,value: String,secret: bool=false) -> LineEdit:
	paragraph(label,MUTED)
	var field := LineEdit.new()
	field.text=value;field.secret=secret;field.max_length=512
	field.custom_minimum_size.y=44
	body.add_child(field)
	return field

func _render_epilogue_section() -> void:
	var card := make_card(null,true)
	card_label(card,"这一轮之后 · 你的下一条路",ACCENT,18)
	var chosen_summary := WorkEvents.epilogue_text(game)
	if chosen_summary!="":
		card_label(card,chosen_summary,Color("eef5f8"))
		card_label(card,"你可以随时更换想法，也可以直接关闭页面在城区继续生活。",MUTED,13)
	else:
		card_label(card,"没有拿到这轮秋招录用，但你留下的交付、关系、储蓄和证据都在。选一个接下来的方向：",MUTED,14)
	for item in WorkEvents.EPILOGUES:
		var pid: String=item.id
		var selected: bool=WorkEvents.chosen_epilogue(game)==pid
		action_in(card,"epilogue-"+pid,("● " if selected else "")+item.title+" — "+item.subtitle,func(): WorkEvents.choose_epilogue(game,pid); refresh())

func llm_settings_page() -> void:
	var chat: FreeChat=game.free_chat
	paragraph("默认 DeepSeek；也支持提供 Chat Completions 接口的云端或本地服务。未填写云端密钥时，自由输入仍会自动启用本地角色回应。",ACCENT)
	paragraph("使用云端服务时会把你输入的文字、该人物最近8轮聊天、关系和相关游戏经历发送到下方地址。固定选项不联网。API 密钥绝不写入游戏存档。",MUTED)
	var url := input_field("完整接口地址（含 /chat/completions）",chat.endpoint)
	url.name="ChatEndpoint"
	var model := input_field("模型名称",chat.model)
	model.name="ChatModel"
	var key := input_field("API 密钥（可选；本地服务或离线回应可留空）",chat.api_key if chat.remember_key else "",true)
	key.name="ChatKey"
	key.placeholder_text="填写自己的密钥；留空则使用本地角色回应"
	var remember := CheckButton.new()
	remember.name="RememberKey"
	remember.text="在本机记住 API 密钥（仅写入本地配置文件，绝不进入游戏存档）"
	remember.button_pressed=chat.remember_key
	body.add_child(remember)
	action("chat_configure","应用设置",func():
		chat.configure(url.text,model.text,key.text,remember.button_pressed)
		refresh())
	action("chat_deepseek","填入 DeepSeek 默认地址与模型",func(): url.text=FreeChat.DEFAULT_ENDPOINT;model.text=FreeChat.DEFAULT_MODEL)
	paragraph("本地示例：http://127.0.0.1:8000/v1/chat/completions；模型名请按本地服务填写。",MUTED)
	paragraph(chat.notice,ACCENT)
