extends "res://tests/sprint2b_living_city_test.gd"

const PackageChecks=preload("res://tools/verify_macos.gd")
const PROOF := "representative_4_evidence"
const REFERRAL := "representative_8_contact"
const CARD := "neighbor_keepsake_resident_chen_yu"
const REVIEW := "res://build/sprint3a-review/"

func press(id: String) -> void:
	var buttons: Dictionary=game.panels.view.buttons
	check(buttons.has(id),"页面入口 "+id)
	if buttons.has(id): buttons[id].pressed.emit()

func photograph(file: String) -> void:
	if not review_view: return
	review_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	for i in range(4): await process_frame
	RenderingServer.force_draw()
	check(review_view.get_texture().get_image().save_png(REVIEW+file+".png")==OK,"实机截图 "+file)
	review_view.render_target_update_mode=SubViewport.UPDATE_DISABLED

func map_and_journal() -> void:
	game.panels.show_page("journal")
	check(page_has("同桌") and page_has("帮工告示"),"新玩家一张卡能发现面摊与书屋")
	var life: CityLife=game.city_life
	var expected := {"home":game.home.entrance,"bookshop":life.point_for("notice"),"garden_board":life.point_for("garden"),"meal_counter":game.meals.points[0],"talent_desk":game.rental.points[1]}
	for id in CityCommons.NEIGHBOR_GOALS:
		enter(life.walk.person_for(id))
		choice("neighbor_intro");choice("neighbor_invite")
		game.close_interaction()
		game.panels.show_page("journal");press("meet-"+id)
		check(game.panels.page=="" and game.navigation_target().position==CityPopulation.POINTS[CityCommons.NEIGHBOR_GOALS[id].node],"J 一键挂真实步行目标 "+id)
		disk("赴约导航 "+id)
		expected[id]=life.street_target(id)
	for id in expected:
		game.panels.show_page("city")
		await process_frame
		var map: CityMapView=game.panels.view.body.find_children("*","CityMapView",true,false)[0]
		check(map._hotspots()[0].id=="home","地图零号热点仍为家")
		var matches := map._hotspots().filter(func(pin): return pin.id==id)
		check(matches.size()==1,"地点可点击 "+id)
		if matches.is_empty(): continue
		if CityLife.STREET_PLACES.has(id) or CityCommons.NEIGHBOR_GOALS.has(id):
			check(map.hotspot_at(map.label_rect(id).get_center())==id,"图例标签也可点击 "+id)
		if id=="resident_liang_bo":
			game.panels.view.scroll.ensure_control_visible(map)
			await photograph("01_district_map")
		var click := InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT;click.pressed=true;click.position=matches[0].pos
		map._gui_input(click)
		check(game.navigation_target()==expected[id] and game.panels.page=="","选择正确终点并回到街道 "+id)
	game.meals.finish_table_meal()
	enter(life.point_for("notice"));choice("shift_board");game.close_interaction()
	game.panels.show_page("journal")
	check(not page_has("唐可或同桌") and not page_has("帮工告示"),"已经听闻和读过的消息退场")
	game.panels.show_page("")

func late_autumn() -> void:
	game.story.start_new();game.story.refuse()
	game.story.data.phase="late_autumn";game.story.data.placement=InternshipArc.blank()
	game.career.facts.erase("internship_extended")
	game.story.sync_scene();game.player.position=AutumnStory.STREET_SPAWN
	game.career.stage=6;game.career.grade="未转正 · 应届求职者"
	for key in ["conversion_failed","internship_certificate","output_one","output_two"]:
		game.career.facts[key]=true

func applications() -> void:
	late_autumn()
	var search: AutumnSearch=game.story.search
	var bare := snapshot()
	game.panels.show_page("search");press("search-job-1")
	check(not game.panels.view.buttons.has("attach-"+PROOF),"未取得的材料不能勾选")
	search.toggle_material(PROOF);press("search-submit")
	check(not search.state("experience").has("materials"),"原版投递摘要")
	game.panels.show_page("");game.advance_time(Payroll.DAY)
	search.answer(3);check(search.state("experience").reply==-1,"无材料不能绕过 UI 作扩展回复")
	for step in range(2):
		search.answer(0);search.continue_interview()
	check(search.state("experience").status=="rejected" and not search.state("experience").has("callback_at") and not game.career.facts.has("qiheng_written_review"),"原两轮拒信，无额外复核")

	check(SaveGame.restore(game,bare),"恢复投递前旧 v31")
	game.advance_time(Payroll.DAY)
	game.city_life.walk.person_for("resident_chen_yu").met=true
	game.commons.goals.resident_chen_yu={"intro":0,"due":1,"done":1}
	for key in [PROOF,REFERRAL,CARD]: game.career.record(key,"已取得："+str(AutumnSearch.MATERIALS[key].label))
	game.panels.show_page("search");press("search-job-1")
	var earned := snapshot()
	for key in [PROOF,REFERRAL,CARD]: press("attach-"+key)
	press("attach-"+REFERRAL);check(not search.draft().has(REFERRAL),"可撤下私人推荐人")
	press("attach-"+REFERRAL)
	disk("材料草稿")
	game.panels.show_page("search");press("search-job-1");press("search-submit")
	check(search.state("experience").body.contains("验收回执") and search.state("experience").body.contains("周工") and search.state("experience").body.contains("陈雨"),"投递摘要保存三项真实材料")
	search.toggle_material(PROOF)
	var submitted := disk("投递快照")
	check(search.state("experience").materials.size()==3,"寄出后材料固定")
	var forged := submitted.duplicate(true)
	forged.autumn_story.search.experience.materials.append("representative_12_evidence")
	reject(forged,"拒绝从未取得的附件")
	game.panels.show_page("");game.advance_time(Payroll.DAY)
	game.panels.show_page("search");press("search-job-1")
	check(page_has("谁签收") and game.panels.view.buttons.has("search-answer-3"),"面试官据回执追问")
	press("search-answer-3");check(page_has("版本可追溯"),"展示附件获得逐项回复")
	press("search-next")
	await process_frame
	game.panels.view.scroll.ensure_control_visible(game.panels.view.buttons["search-answer-4"])
	await photograph("02_interview_options")
	check(game.panels.view.buttons["search-answer-3"].text.contains("周工") and game.panels.view.buttons["search-answer-4"].text.contains("陈雨"),"推荐与提词分别解锁新回应")
	var fork := disk("扩展应答选择前")
	game.panels.show_page("search");press("search-job-1");press("search-answer-3");press("search-next")
	check(search.state("experience").body.contains("核验范围限定"),"推荐分支得到有边界的书面核验意见")
	check(SaveGame.restore(game,fork),"恢复相同材料改选答复")
	game.panels.show_page("search");press("search-job-1");press("search-answer-4")
	disk("专属答复游标")
	game.panels.show_page("search");press("search-job-1");press("search-next")
	check(search.state("experience").status=="rejected" and game.career.records.any(func(line):return line.contains("需求变更由业务负责人确认")),"职责边界单独写入职业经历")
	game.panels.show_page("")
	game.advance_time(119);check(not game.career.facts.has("qiheng_callback"),"复核不会提前到")
	disk("业务回电前一分")
	game.advance_time(1);disk("技术岗回电")
	var count: int=game.career.records.size();game.advance_time(1440)
	check(game.career.records.size()==count and search.state("experience").body.contains("技术岗复核回电") and game.career.employer=="","一次真实回电、无录用")
	for single in [PROOF,REFERRAL,CARD]:
		check(SaveGame.restore(game,earned),"单份附件真实投递起点")
		search.select(1);search.toggle_material(single);search.submit()
		game.advance_time(Payroll.DAY)
		var item := search.state("experience")
		check(item.materials==[single],"只寄出勾选的材料")
		for stage in range(2):
			var options: Array=AutumnSearch.interview_materials(item.materials,stage)[1]
			search.answer(options.size()-1)
			search.continue_interview()
		var phrase: String={PROOF:"签收人",REFERRAL:"周工",CARD:"需求变更由业务负责人确认"}[single]
		check(item.has("callback_at")==(single==PROOF) and item.body.contains(phrase),"单份材料的评价和回电资格 "+single)
		disk("单份材料的反馈 "+single)
	for key in AutumnSearch.MATERIALS:
		var step := 0 if AutumnSearch.MATERIALS[key].kind=="proof" else 1
		check(AutumnSearch.interview_materials([key],step)[1].size()==4,"该附件可单独解锁答复 "+key)

func shifts() -> void:
	var life: CityLife=game.city_life
	var board := life.point_for("notice")
	var shelf := life.point_for("paper")
	game.advance_time(Payroll.DAY)
	life.method="paper";life.prepared=true;life.joined=true;life.elapsed=18;life.result="paper"
	life.participants.assign(["resident_zhou_ning","resident_lin_qiao"])
	var exhibit := {"schema":1,"stage":5,"partner":"resident_liang_bo","meeting":false,"paused":false,"guiding":false,"notes":["daily","named","wall"],"authors":["resident_lin_qiao","resident_liang_bo","resident_liang_bo"],"ready_day":1}
	life.walk.restore(exhibit)
	enter(board);choice("shift_board");choice("shift_enroll")
	var clues := ["A12","R27","S21","A12"]
	var corrections := ["没有旧站","同名读者周二","只许保管","没有旧站"]
	var receipts := ["旧站图册","R27","S21","旧站图册"]
	for i in range(4):
		enter(board);choice("shift_board");choice("shift_wait");choice("shift_sign")
		enter(shelf);choice("shift_shelf")
		check(clues[i] in game.conversation.text,"本周工单 "+str(i+1))
		if i==1: check(game.conversation.choices[0][1]=="shift_wrong","照搬上周按钮顺序会选错")
		choice("shift_wrong")
		check(life.shift.data.stage=="signed" and corrections[i] in game.conversation.text,"错选有针对性理由 "+str(i+1))
		game.close_interaction();disk("三班读档 "+str(i+1))
		enter(shelf);choice("shift_shelf")
		if i==2: await photograph("03_exhibition_permission")
		choice("shift_found")
		check(life.shift.data.stage=="shelved","核对通过")
		var cash: int=game.payroll.balance
		enter(board);choice("shift_board");choice("shift_pay")
		check(game.payroll.balance==cash+16000 and receipts[i] in game.career.records.back(),"实发工资和具体经历 "+str(i+1))
		check(life.walk.snapshot()==exhibit and life.walk.board.visible,"墙展与署名完整")
		disk("第%d班结薪"%(i+1))

func source_contract() -> void:
	for h in [game.player.visual,game.npc_for_role("a_hr").visual,game.population.residents[0].visual]:
		var lib: AnimationLibrary=load("res://assets/animations/quaternius_upper_body.res" if h.cast_id=="" else "res://assets/animations/cast/"+str(h.cast_id)+".res")
		for clip in ["idle","talk","walk","run"]:
			check(PackageChecks.matches_authored(h.animation.get_animation(clip),lib,clip),"包验收实际片段 "+str(h.cast_id)+"/"+clip)
			check(not PackageChecks.matches_authored(h.make_clip(clip),lib,clip),"拒绝程序降级 "+clip)
		var idle: Animation=h.animation.get_animation("idle")
		var baked := lib.get_animation("idle")
		var track := baked.find_track(NodePath(str(h.get_path_to(h.skeleton))+":finger3-2.R"),Animation.TYPE_ROTATION_3D)
		check(idle!=baked and idle.track_get_key_value(track,0).angle_to(Quaternion.IDENTITY)<baked.track_get_key_value(track,0).angle_to(Quaternion.IDENTITY),"保持放松手指")
	var wrong: AnimationLibrary=load("res://assets/animations/cast/lin_lan.res")
	check(not PackageChecks.matches_authored(game.player.visual.animation.get_animation("idle"),wrong,"idle"),"其他人物的动作库不能充当来源")

func run() -> void:
	root.size=Vector2i(1280,800);root.set_disable_input(true)
	game=load("res://scenes/main.tscn").instantiate()
	if "--capture" in OS.get_cmdline_user_args():
		root.set_flag(Window.FLAG_NO_FOCUS,true);root.mode=Window.MODE_MINIMIZED
		review_view=SubViewport.new();review_view.size=root.size;root.add_child(review_view);review_view.add_child(game)
	else: root.add_child(game)
	for i in range(8): await physics_frame
	game.set_process(false);path="user://sprint3a-%d.json"%OS.get_process_id()
	var original := snapshot()
	await map_and_journal()
	check(SaveGame.restore(game,original),"恢复求职起点")
	await applications()
	check(SaveGame.restore(game,original),"恢复轮班起点")
	await shifts()
	source_contract()
	DirAccess.remove_absolute(path)
	game.queue_free();await process_frame
	print("SPRINT3A_PLAYABILITY_TEST checks=",checks," failures=",failures)
	quit(failures)
