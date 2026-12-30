extends SceneTree

var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, msg: String) -> void:
	if not ok:
		push_error("REMEDIATION_CHECK_FAILED: "+msg)
		failures+=1

func check_events(game: Node3D) -> void:
	var saved := SaveGame.snapshot(game)
	var line: String=WorkEvents.EVENTS[5].choices[0].record
	check(game.career.records.count(line)==1,"OW-01 选择写入一次经历正文")
	var balance: int=game.payroll.balance
	WorkEvents.resolve(game,"work_ev_side_gig","take")
	check(game.career.records.count(line)==1 and game.payroll.balance==balance,"OW-01 重试不重复结算")
	var legacy := saved.duplicate(true)
	legacy.career.records.erase(line)
	check(SaveGame.restore(game,legacy) and game.career.records.count(line)==1,"OW-01 恢复已有选择的旧档正文")
	game.payroll.minute+=1065-game.payroll.minute%Payroll.DAY
	game.social.outing={"person":game.npc_for_role("a_friend").stable_id,"kind":"tea","stage":"offered","elapsed":0.0}
	var start: int=game.payroll.minute
	WorkEvents.resolve(game,"work_ev_friday_scope","overtime")
	check(game.payroll.minute==start+195 and game.payroll.minute%Payroll.DAY==1260 and game.social.outing.is_empty(),"OW-01 17:45 加班到21:00，错过原有邀请")
	WorkEvents.resolve(game,"work_ev_hc_rumor","ask_friend")
	game.payroll.balance=47999
	game.panels.show_page("journal")
	var advance: Button=game.panels.view.buttons.get("work-event-work_ev_team_dinner-advance")
	check(advance!=null and advance.disabled,"OW-01 差一分钱时页面禁用垫付")
	check(WorkEvents.resolve(game,"work_ev_team_dinner","advance").contains("余额不足") and game.payroll.balance==47999 and not game.career.facts.has("work_ev_team_dinner"),"OW-01 余额不足可换选项")
	game.payroll.balance=48000
	WorkEvents.resolve(game,"work_ev_team_dinner","advance")
	check(game.payroll.balance==0 and game.career.records.count(WorkEvents.EVENTS[2].choices[1].record)==1,"OW-01 恰好480元只扣一次")
	game.story.data.phase="departure"
	game.panels.view.refresh()
	check(WorkEvents.available(game).is_empty() and not game.panels.view.buttons.keys().any(func(k):return str(k).begins_with("work-event-")),"OW-01 离职后页面隐藏插曲")
	check(WorkEvents.resolve(game,"work_ev_doc_404","archive").is_empty(),"OW-01 过期按钮不能结算")
	game.panels.show_page("")
	check(SaveGame.restore(game,saved),"恢复实习基线")

func check_meal_choices(game: Node3D) -> void:
	var saved := SaveGame.snapshot(game)
	var meals: CityMeals=game.meals
	game.payroll.minute=720
	game.payroll.balance=3000
	var vendor: CityResident=meals.person(CityMeals.VENDOR)
	vendor.position=CityPopulation.POINTS.meal_vendor
	vendor.route.clear()
	vendor.velocity=Vector3.ZERO
	vendor.state="activity"
	for id in CityMeals.CUSTOMERS: meals.served[id]=0
	game.player.position=CityMeals.PICKUP
	var counter: CityMealPoint=meals.points[0]
	meals.open_point(counter)
	check(game.conversation.choices.size()<=4 and game.conversation.choices.any(func(item):return item[1]=="meal_pack_menu"),"OW-06 柜台四键可达")
	meals.answer(counter,"meal_pack_menu")
	check(game.conversation.choices.any(func(item):return item[1]=="meal_pack_noodles"),"OW-06 柜台提供打包")
	meals.answer(counter,"meal_pack_noodles")
	var packed := SaveGame.snapshot(game)
	check(SaveGame.valid(packed,game) and SaveGame.restore(game,JSON.parse_string(JSON.stringify(packed))),"OW-06 打包排队状态可读档")
	check(meals.orders.get("player",{}).get("takeaway",false) and not meals.take("player"),"OW-06 仍须等待制作")
	meals.cancel("player")
	check(game.payroll.balance==3000,"OW-06 打包取餐前全额退款")
	meals.answer(counter,"meal_pack_soup")
	meals._physics_process(CityMeals.COOK_SECONDS)
	meals.answer(counter,"meal_take")
	check(not meals.orders.has("player") and game.payroll.balance==1800 and game.hud.toast.contains("打包快吃"),"OW-06 实际取餐即结束打包，未重复收费")
	meals.answer(counter,"meal_buy_noodles")
	meals._physics_process(CityMeals.COOK_SECONDS)
	meals.answer(counter,"meal_take")
	game.player.position=CityMeals.TABLES[4]
	meals.answer(meals.points[1],"meal_eat")
	meals._physics_process(CityMeals.EAT_SECONDS-1)
	check(meals.orders.get("player",{}).get("stage")=="eating","OW-06 慢吃真实占用桌边时间")
	meals._physics_process(1)
	check(not meals.orders.has("player") and game.hud.toast.contains("社区书屋") and game.payroll.balance==1000,"OW-06 慢吃完成取得街区消息")
	check(SaveGame.restore(game,saved),"恢复饭摊测试基线")

func check_bus_return(game: Node3D) -> void:
	var saved := SaveGame.snapshot(game)
	var transit: CityTransit=game.transit
	game.player.position=transit.bus.to_global(Vector3(-2,0,0))
	if not game.driving.enter(transit.bus):
		check(false,"OW-08 进入驾驶位");return
	check(not transit.can_return_bus(),"OW-08 司机仍在车内不能交回")
	game.driving.step_entry(CityDriving.ENTRY_SECONDS)
	check(game.driving.leave(),"OW-08 驾驶员实际离座")
	var taken := SaveGame.snapshot(game)
	check(SaveGame.valid(taken,game) and SaveGame.restore(game,JSON.parse_string(JSON.stringify(taken))),"OW-08 停运存档可恢复")
	game.player.position=CityLayout.STOPS[0].platform
	var rider: CityResident=game.population.residents[0]
	game.passengers.trips[rider.stable_id]={"stage":"riding","seat":0}
	check(not transit.return_to_service(0) and transit.bus.taken,"OW-08 车上有居民不可召回")
	game.passengers.trips.erase(rider.stable_id)
	transit.open_stop(0)
	var button: Button=game.panels.view.buttons.get("bus-return")
	check(button!=null and not button.disabled,"OW-08 站牌可交回空车")
	if button: button.pressed.emit()
	check(not transit.bus.taken and not transit.bus.crashed and transit.bus.driver.visible and transit.current_stop==0,"OW-08 正常班次和司机复位")
	transit.visual.set_night(true)
	check(transit.visual.lamps.all(func(lamp):return lamp.visible and not lamp.shadow_enabled),"OW-08 空车夜灯保持低成本")
	var restored := SaveGame.snapshot(game)
	check(SaveGame.valid(restored,game) and restored.city_transit.manual.is_empty() and not restored.city_driving.vehicles.has("bus_101"),"OW-08 存档无残留接管状态")
	check(SaveGame.restore(game,restored) and transit.board(0),"OW-08 恢复运营后读档并上车")
	game.panels.show_page("")
	check(SaveGame.restore(game,saved),"恢复公交测试基线")

func check_visuals(game: Node3D) -> void:
	var colors := []
	for person in game.population.residents:
		var cloth: MeshInstance3D=person.visual.get_node("Model").find_children("*suit*","MeshInstance3D",true,false)[0]
		var mat := cloth.get_active_material(0)
		var tint: Color=mat.get_shader_parameter("fabric_tint") if mat is ShaderMaterial else mat.albedo_color
		check(tint.is_equal_approx(HumanVisual.RESIDENT_PALETTE[person.index]),"居民实际衣料颜色与人物编号一致")
		colors.append(tint.to_html())
	check(colors.size()==12 and colors.all(func(c):return colors.count(c)==1),"12种实际服装颜色全部不同")
	var body: MeshInstance3D=game.player.visual.get_node("Model").find_child("body",true,false)
	var skin := body.get_active_material(0) as StandardMaterial3D
	# The graduate has distinct hands and face. Preserve the authored roughness
	# maps at full strength, including the per-instance face material.
	check(skin!=null and body.get_surface_override_material(0)==null and skin.albedo_texture==load("res://assets/characters/cast/graduate/hands.png") and skin.roughness_texture==load("res://assets/characters/cast/graduate/hand_roughness.png") and is_equal_approx(skin.roughness,1.),"毕业生双手保留原生肤色及完整粗糙度贴图")
	var head: MeshInstance3D=game.player.visual.get_node("Model").find_child("Face",true,false)
	var complexion := head.get_active_material(0) as StandardMaterial3D
	check(complexion!=null and complexion.albedo_texture==load("res://assets/characters/cast/graduate/face.png") and complexion.roughness_texture==load("res://assets/characters/cast/graduate/face_roughness.png") and is_equal_approx(complexion.roughness,1.) and complexion.normal_texture==load("res://assets/characters/cast/graduate/skin_normal.png") and complexion.normal_enabled,"毕业生面部实例保留独立肤色、粗糙度及法线")
	var lin: HumanVisual=game.npc_for_role("a_hr").visual
	var face: StandardMaterial3D=lin.get_node("Model").find_child("body",true,false).get_active_material(0)
	check(face.albedo_texture!=null and face.albedo_color.b<face.albedo_color.r and is_equal_approx(face.roughness,.53),"林岚原生肤色与皮肤粗糙度")
	var blouse:MeshInstance3D=lin.get_node("Model").find_child("Oxford_blue_grey",true,false)
	var shirt:=blouse.get_active_material(0) as StandardMaterial3D
	check(blouse.get_surface_override_material(0)==null and shirt!=null and shirt.albedo_texture!=null and not shirt.normal_enabled,"林岚的细纹衬衫使用原生材质，保留主次层次")
	var idle: Animation=lin.animation.get_animation("idle")
	var original: AnimationLibrary=load("res://assets/animations/cast/lin_lan.res")
	var hand_path:=NodePath(str(lin.get_path_to(lin.skeleton))+":finger3-2.R")
	var track:=idle.find_track(hand_path,Animation.TYPE_ROTATION_3D)
	var finger: Quaternion=idle.track_get_key_value(track,0)
	var baked: Quaternion=original.get_animation("idle").track_get_key_value(track,0)
	check(finger.angle_to(Quaternion.IDENTITY)<baked.angle_to(Quaternion.IDENTITY),"实际播放的待机放松手指并保留原动画资源")

func run() -> void:
	var game: Node3D=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in range(10): await physics_frame

	check_visuals(game)
	check_meal_choices(game)
	check_bus_return(game)

	# 1. Performance caching & lighting proximity
	check(Shapes.shared_material(Color("abcdef"))==Shapes.shared_material(Color("abcdef")),"Shapes shared_material caches identical color")
	check(game.hud.panel_style()==game.hud.panel_style(),"HUD caches StyleBoxFlat without per-frame allocations")
	check(game.environment.glow_enabled,"Global Glow/Bloom enabled")
	check(game.get_node_or_null("SkyCloudLayer")!=null,"High-altitude procedural cloud layer exists")

	# 2. Unified typography across HUD & all pages
	check(game.hud.font!=ThemeDB.fallback_font,"HUD uses unified CJK font")
	for page in ["journal","city","messages","rental","people","help"]:
		game.panels.show_page(page)
		await process_frame
		check(game.panels.view.theme.default_font!=null,"Page uses unified CJK font: "+page)
	game.panels.show_page("")

	# 3. Rental viewing hosts (HumanVisual) present at all 3 locations
	check(game.rental.points.size()==3,"3 rental viewing locations exist")
	for pt in game.rental.points:
		var has_human := false
		for c in pt.get_children():
			if c is HumanVisual: has_human=true
		check(has_human,"Rental point has visible HumanVisual host: "+pt.stable_id)

	# 4. SocialLife expanded profiles & distinct listen vs boundary branches
	check(SocialLife.PROFILES.size()>=10,"SocialLife covers full office roster")
	var friend: OfficeNPC=game.npc_for_role("a_friend")
	check(friend!=null,"a_friend exists")
	game.social.meet(friend)
	game.social.outing={"person":friend.stable_id,"kind":"tea","stage":"sharing","elapsed":0.0}
	var aff_before: int=friend.affinity
	var trust_before: int=int(game.social.state(friend).trust)
	game.social.handle("people_boundary",friend)
	check(friend.affinity==aff_before+4 and int(game.social.state(friend).trust)==trust_before+8,"people_boundary applies distinct affinity(+4)/trust(+8)")

	# 5. Offline zero-barrier FreeChat fallback without API key
	game.story.start_new()
	var mentor: AutumnStoryPoint=game.story.points[0]
	game.player.position=mentor.position+Vector3(0,0,1.2)
	game.free_chat.endpoint=FreeChat.DEFAULT_ENDPOINT
	game.free_chat.api_key=""
	game.free_chat.open(mentor)
	check(game.free_chat.send("老师，实习和论文我想好好谈谈"),"Offline FreeChat replies seamlessly without cloud API key")
	check(game.free_chat.reply_text!="" and game.free_chat.notice.contains("本地角色回应"),"Offline reply populated with helpful notice")
	game.free_chat.close()

	# 6. WorkEvents weekly micro-events + epilogue paths + save/restore validity
	game.story.data.phase="internship"
	game.player.position=AutumnStory.STREET_SPAWN
	game.career.facts["a_join"]=true
	game.career.employer="a"
	game.story.data.started_at=game.payroll.minute
	game.story.data.review_at=game.story.data.started_at+28*Payroll.DAY
	game.advance_time(60*Payroll.DAY)
	var avail := WorkEvents.available(game)
	check(avail.size()==6,"All 6 internship micro-events unlock by week 9")
	var bal_before: int=game.payroll.balance
	var res := WorkEvents.resolve(game,"work_ev_side_gig","take")
	check(res!="" and game.payroll.balance==bal_before+60000,"Side gig micro-event awards 600 yuan")
	# Validate save/restore with WorkEvents active during internship
	var snap_work := SaveGame.snapshot(game)
	check(SaveGame.valid(snap_work,game),"Snapshot with WorkEvents passes strict SaveGame.valid")
	check(SaveGame.restore(game,JSON.parse_string(JSON.stringify(snap_work))),"JSON roundtrip restores WorkEvents")
	check(game.career.facts.get("work_ev_side_gig_take",false),"Restored work_ev_side_gig_take matches")
	check_events(game)
	# Validate epilogue selection + persistence
	var epi := WorkEvents.choose_epilogue(game,"freelance")
	check(epi.contains("600"),"Epilogue references prior side-gig collaboration")
	var snap_epi := SaveGame.snapshot(game)
	check(SaveGame.valid(snap_epi,game),"Snapshot with epilogue passes strict SaveGame.valid")
	check(SaveGame.restore(game,JSON.parse_string(JSON.stringify(snap_epi))),"JSON roundtrip restores epilogue")
	check(WorkEvents.chosen_epilogue(game)=="freelance","Restored epilogue_path matches")

	# 7. Incremental WalkingGrid region update
	var dirty_pts: Array[Vector3]=[Vector3(0,0,0)]
	game.walking.update_region(game,dirty_pts,3.0)

	game.queue_free()
	await process_frame
	print("DIAGNOSTIC_REMEDIATION_TEST failures=",failures)
	quit(failures)
