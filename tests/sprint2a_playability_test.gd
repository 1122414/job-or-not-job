extends SceneTree

var game: Node3D
var failures := 0
var checks := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		push_error(label)
		failures+=1

func snapshot() -> Dictionary:
	return JSON.parse_string(JSON.stringify(SaveGame.snapshot(game)))

func restore(value: Dictionary,label: String) -> void:
	check(SaveGame.valid(value,game) and SaveGame.restore(game,value),label)

func button(id: String) -> void:
	var b: Button=game.panels.view.buttons.get(id)
	check(b!=null and not b.disabled,"页面可操作："+id)
	if b and not b.disabled: b.pressed.emit()

func click_visible(id: String) -> void:
	var view: GamePageView=game.panels.view
	for frame in range(3): await process_frame
	var b: Button=view.buttons[id]
	view.scroll.ensure_control_visible(b)
	for frame in range(3): await process_frame
	var point := b.get_global_rect().get_center()
	check(view.scroll.get_global_rect().has_point(point),"OW-03 切换案例按钮在可点击区域")
	root.set_disable_input(false)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down
		root.push_input(event,true)
	root.set_disable_input(true)
	check(game.projects.active_case()=="1","OW-03 工作台鼠标点击切换案例")

func keys(sequence: Array) -> void:
	for i in sequence: game.panels.activate_key(KEY_1+int(i)-1)
	game.panels.view.refresh()

func result_has(text: String) -> bool:
	return game.panels.view.feedback.text.contains(text)

func practice_result(fragment: String,label: String) -> void:
	check(result_has(fragment),label)
	var expected: String=game.panels.view.feedback.text
	var id: String=game.projects.active_case()
	restore(snapshot(),label+" · JSON")
	game.panels.show_page("computer")
	check(id==game.projects.active_case() and game.panels.view.feedback.text==expected,label+" · 恢复原案例及校验结果")

func check_projects() -> void:
	var project: WorkProjects=game.projects
	var default_save := snapshot()
	restore(default_save,"OW-03 无 practice 字段的原版存档")
	game.panels.show_page("computer")
	check(project.active_case()=="0" and not project.state("a").has("practice"),"OW-03 打开默认工位不改存档形状")
	keys([1,2,3,4,4,6])
	check(result_has("自动退款") and project.state("a").preview=="error","OW-03 正式项目拒绝销售草稿")
	restore(snapshot(),"OW-03 案例0错误档")
	check(project.state("a").note.contains("自动退款"),"OW-03 案例0错误恢复")
	game.panels.show_page("computer")
	keys([4,6])
	check(project.state("a").preview.contains("A-017") and game.career.facts.has("prepared"),"OW-03 案例0原顺序成功")
	var formal: Dictionary=project.state("a").duplicate(true)
	await click_visible("case-1")
	keys([1,4,6])
	practice_result("旧说明漏算","OW-03 复用案例0解法会漏算退款")
	keys([4,2,6])
	check(result_has("确认邮件"),"OW-03 签回单还要核对邮件范围")
	keys([3,5,6])
	check(result_has("未授权"),"OW-03 签字不等于开放生产数据")
	keys([5,6])
	practice_result("100 元","OW-03 样例采用签回净额")
	button("case-2")
	keys([1,2,3,4,4,6])
	check(result_has("旧版兼容口径"),"OW-03 照搬上一案例的第二份依据失败")
	keys([4,6])
	practice_result("失效字段","OW-03 正式说明和离线集也不能直接导出旧字段")
	keys([7,5,6])
	check(result_has("昨日缓存"),"OW-03 删字段也不能解冻生产")
	keys([5,6])
	practice_result("settled_count = 18","OW-03 离线校验集过滤字段后通过")
	var good := snapshot()
	for fault in ["unknown","mask","document","fraction","boolean","active"]:
		var bad := good.duplicate(true)
		var practice: Dictionary=bad.recruitment.work.project_a.practice
		var p: Dictionary=practice.cases["2"]
		match fault:
			"unknown": practice.cases["3"]=p
			"mask": p.read=8
			"document": p.read=0
			"fraction": p.mode=0.5
			"boolean": p.checked=1
			"active": practice.cases.erase("2")
		check(not SaveGame.restore(game,bad),"OW-03 拒绝非法练习档："+fault)
	button("case-1")
	check(result_has("100 元"),"OW-03 切回上个案例保留各自结果")
	button("case-0")
	var after: Dictionary=project.state("a").duplicate(true)
	after.erase("practice")
	check(after==formal and game.career.facts.has("prepared"),"OW-03 两项练习均不覆盖已准备的正式成果")
	game.panels.show_page("")
	project.handle("submit")
	check(game.career.stage==1,"OW-03 练习通过仍须核实正式项目离线条件")
	game.career.apply("shortcut");project.handle("submit")
	check(game.career.stage==2 and project.state("a").delivered,"OW-03 原正式成果仍可归档")
	restore(snapshot(),"OW-03 案例0交付和两项练习共同恢复")
	var station: WorkStation=find_station("desk_a")
	check(game.office.desk_choices(station).choices.any(func(c): return c[1]=="computer_open"),"OW-03 交付后工位仍可进入练习")

func find_station(id: String) -> WorkStation:
	for station in game.stations:
		if station.stable_id==id: return station
	return null

func stop_menu() -> Dictionary:
	return game.story.decorate(find_station("rest"),{"text":"公交站","choices":[]})

func skip(week: int,defaulted: bool) -> void:
	var arc: InternshipArc=game.story.arc
	var menu := stop_menu()
	check(menu.choices.any(func(c): return c[1]=="story_milestone_wait"),"OW-02 原站牌动作仍在")
	check(menu.text.contains("直接跳周")==defaulted,"OW-02 站牌只在尚未选择时警告损失")
	var start: int=game.payroll.minute
	var funds: int=game.payroll.balance+game.payroll.pending.a
	game.speaker=find_station("rest")
	arc.handle("story_milestone_wait")
	check(game.payroll.minute==arc.date(week),"OW-02 一步直达目标周")
	check(game.payroll.balance+game.payroll.pending.a-funds==(arc.date(week)-start)*Payroll.CENTS_PER_MINUTE,"OW-02 跳周工资不变")
	check(game.hud.toast.contains(InternshipArc.SKIP_NOTE)==defaulted,"OW-02 如实告知默认处理或保留选择")
	if game.rest_transition.active: game.rest_transition.finish()

func test_day(week: int) -> void:
	var arc: InternshipArc=game.story.arc
	var baseline := snapshot()
	check(arc.pending_week()==week and arc.chosen(week)=="" and stop_menu().text.contains("未处理"),"OW-02 站牌第%d周未处理" % week)
	var early := baseline
	var time_before: int=game.payroll.minute
	var funds_before: int=game.payroll.balance+game.payroll.pending.a
	game.panels.show_page("journal")
	check(not arc.choose_day(week,"cash") and game.panels.view.buttons["day-cash"].disabled,"OW-02 不在第%d周前预领代表日收益" % week)
	button("day-wait")
	check(game.payroll.minute==arc.day_opens_at(week) and not arc.wait_for_day(week),"OW-02 J 页准确到本周首日，重复快进无效")
	check(game.payroll.balance+game.payroll.pending.a-funds_before==(arc.day_opens_at(week)-time_before)*Payroll.CENTS_PER_MINUTE,"OW-02 只快进到当周仍按原规则计薪")
	check(not game.panels.view.buttons["day-cash"].disabled and arc.chosen(week)=="","OW-02 快进只开放抉择，未自动结算")
	baseline=snapshot()
	var contact: OfficeNPC=game.npc_for_role(InternshipArc.DAYS[week].role)
	contact.affinity=-50
	var before: int=game.payroll.minute
	check(not arc.choose_day(week,"contact") and arc.chosen(week)=="" and game.payroll.minute==before,"OW-02 尊重同事拒约，其他选项仍在")
	for choice in ["cash","contact","evidence"]:
		restore(baseline,"OW-02 第%d周分支起点" % week)
		game.panels.show_page("journal")
		var start: int=game.payroll.minute
		var funds: int=game.payroll.balance+game.payroll.pending.a
		var npc: OfficeNPC=game.npc_for_role(InternshipArc.DAYS[week].role)
		var trust: int=game.social.state(npc).trust
		check(not arc.choose_day(week+4,choice),"OW-02 拒绝越阶段选择")
		button("day-"+choice)
		check(arc.chosen(week)==choice and not game.panels.view.buttons.has("day-cash"),"OW-02 真实 J 页互斥选择")
		check(game.payroll.minute==start+720 and not arc.choose_day(week,"cash"),"OW-02 半天世界时钟且防重领")
		var extra := int(InternshipArc.DAYS[week].yuan)*100 if choice=="cash" else 0
		check(game.payroll.balance+game.payroll.pending.a-funds==720*Payroll.CENTS_PER_MINUTE+extra,"OW-02 工资和外快独立入账")
		var expected_trust := trust+(8 if choice=="contact" else 0)
		check(game.social.state(npc).trust==expected_trust,"OW-02 仅赴约提升对应同事的信任")
		check(arc.evidence_reply().contains(InternshipArc.DAYS[week].proof)==(choice=="evidence"),"OW-02 答辩只引用确已留存的材料")
		restore(snapshot(),"OW-02 第%d周 %s 恢复" % [week,choice])
		check(arc.chosen(week)==choice and stop_menu().text.contains("已处理") and not arc.choose_day(week,choice),"OW-02 读档后状态和防重")
		if choice=="contact":
			game.social.handle("people_chat",npc)
			check(game.conversation.get("text","").contains(InternshipArc.DAYS[week].reply),"OW-02 本人后续对话回应赴约")
			if week==4: check(game.promises.support_available(),"OW-02 小夏可按既有信任规则出面")
		var bad := snapshot()
		bad.career.facts[arc.day_key(week,"skipped")]=true
		check(not SaveGame.restore(game,bad),"OW-02 拒绝一周两种结算")
		bad=snapshot();bad.career.facts[arc.day_key(week,choice)]=1
		check(not SaveGame.restore(game,bad),"OW-02 代表日标记只接受布尔值")
	restore(early,"OW-02 提前从站牌直接略过，无需进入代表日")
	skip(week,true)
	restore(snapshot(),"OW-02 默认略过可读档")
	check(arc.chosen(week)=="skipped" and not arc.choose_day(week,"evidence"),"OW-02 略过后不补领奖励")
	restore(early,"OW-02 独立站牌保留抉择分支")
	game.speaker=find_station("rest")
	arc.handle("story_wait_for_day")
	check(arc.chosen(week)=="" and game.panels.page=="journal" and game.payroll.minute==arc.day_opens_at(week),"OW-02 站牌进入代表周不扣半天或默认略过")
	arc.choose_day(week,"evidence")
	game.panels.show_page("")
	skip(week,false)

func run() -> void:
	root.size=Vector2i(1280,800)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game);root.set_disable_input(true)
	for i in range(10): await physics_frame
	game.story.start_new();game.career.recruit.a=3;game.career.apply("join_a");game.story.joined();game.story.sync_scene()
	game.career.apply("brief");game.career.apply("data")
	await check_projects()
	test_day(4)
	game.promises.handle("no_hc",game.npc_for_role("a_lead"))
	game.promises.handle("transfer_confirm",game.npc_for_role("a_group"))
	test_day(8)
	game.speaker=game.npc_for_role("a_group");game.story.arc.handle("story_renewal_written")
	game.career.apply("backup")
	test_day(12)
	game.promises.handle("defend",game.npc_for_role("a_boss"))
	for week in InternshipArc.DAYS:
		check(game.conversation.text.contains(InternshipArc.DAYS[week].proof),"OW-02 答辩现场回应第%d周原始证据" % week)
	game.promises.handle("defend_confirm",game.npc_for_role("a_boss"))
	check(game.career.facts.has("conversion_failed") and not game.story.arc.choose_day(12,"cash"),"OW-02 不改最终 HC 结果或事后发钱")
	var path := "user://sprint2a-%d.json" % OS.get_process_id()
	check(SaveGame.write(game,path)==OK,"OW-02/03 写入独立测试档（含校验和）")
	restore(SaveGame.read(path,game),"OW-02/03 从磁盘恢复答辩与三案例共存档")
	check(game.story.arc.summary().contains("第12周代表日") and game.projects.state("a").delivered,"OW-02/03 完成后仍可回顾选择及正式成果")
	DirAccess.remove_absolute(path)
	game.queue_free();await process_frame
	print("SPRINT2A_PLAYABILITY_TEST checks=",checks," failures=",failures)
	quit(failures)
