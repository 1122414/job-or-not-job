extends "res://tests/sprint3a_playability_test.gd"

const SHOTS := "res://build/sprint3b-review/"
var baseline: Dictionary

func photograph(file: String) -> void:
	if not review_view: return
	review_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	for i in range(5): await process_frame
	RenderingServer.force_draw()
	var frame := review_view.get_texture().get_image()
	check(frame.get_size()==Vector2i(1280,800) and frame.save_png(SHOTS+file+".png")==OK,"实机审图 "+file)
	review_view.render_target_update_mode=SubViewport.UPDATE_DISABLED

func reset_world() -> void:
	check(SaveGame.restore(game,baseline),"恢复独立分支起点")
	game.set_process(false)

func at_minute(minute: int) -> void:
	game.close_interaction()
	check(minute>=game.payroll.minute,"时间只向前")
	game.advance_time(minute-game.payroll.minute)

func cases() -> void:
	reset_world()
	for step in ["interview_b","join_b","help"]: game.career.apply(step)
	game.career.facts.welcome_b=true
	game.recruitment.work.account_b=true
	for key in [1,2,3,4,5,6,7]: game.projects.key(key)
	check(game.handover.data.get("sender")=="player","员工完成首单完整包，选择今晚亲自发送")
	check(not game.interface_review.eligible(game),"当日还没有第二单")
	game.advance_time(Payroll.DAY)
	var fork := disk("员工首单今晚代发")
	var terminal: WorkStation=game.handover.station()
	for route in ["risks","returned"]:
		check(SaveGame.restore(game,fork),"重载急包分支")
		enter(terminal,Vector3(0,0,1.2))
		game.projects.open(terminal)
		press("interface-review")
		check("负责人和重试上限空缺" in game.conversation.get("text",""),"急包缺项可读")
		if route=="risks": await photograph("01_company_b_second")
		choice("interface_"+route)
		check(not game.conversation.choices.any(func(c):return c[1]=="interface_confirm"),"工作台不能代发")
		var pending := disk("员工复核后尚未发出")
		var invalid := pending.duplicate(true)
		invalid.interface_review.route="signed"
		reject(invalid,"回执与首次选择冲突")
		var npc: OfficeNPC=game.npc_for_role("b_friend")
		enter(npc,Vector3(1.2,0,0))
		choice("interface_open");choice("interface_confirm")
		var saved := disk("员工回执 "+route)
		check(saved.interface_review.sender==npc.stable_id and saved.interface_review.route==route and saved.career.records[-1].contains("亲自发给陈工"),"实际负责人发送并记录")
		saved.interface_review.sender="player"
		reject(saved,"拒绝伪造玩家发送")
	reset_world()
	game.story.start_new();game.story.refuse()
	game.story.data.phase="early_autumn";game.story.sync_scene();game.story.offer("b")
	var ale: OfficeNPC=game.friend_handover.person()
	enter(ale,Vector3(1.2,0,0));choice("friend_open")
	for i in range(3): choice("friend_read_"+str(i))
	choice("friend_check")
	game.player.position=Vector3(0,0,23)
	for frame in range(3600):
		if game.friend_handover.data.get("phase")=="delivered": break
		await physics_frame
		game.friend_handover.tick(1.0/60)
	check(game.friend_handover.data.get("sender")=="b_friend","朋友核清首单，阿乐到终端亲自发送")
	game.advance_time(Payroll.DAY)
	disk("朋友线既有完整交接回执")
	enter(ale,Vector3(1.2,0,0));choice("interface_open")
	check("签认版 R3" in game.conversation.text,"朋友守界得到签认资料")
	choice("interface_signed")
	disk("朋友复核中断")
	enter(ale,Vector3(1.2,0,0));choice("interface_open");choice("interface_confirm")
	check(disk("朋友线完成").interface_review.sender=="b_friend" and game.career.employer=="","朋友没有取得员工或发送权限")

func purchases() -> void:
	reset_world();late_autumn()
	var counter: Node3D=game.city_life.point_for("paper")
	var desk: Node3D=game.home.point_for("home_memory")
	var liang: CityResident=game.city_life.walk.person_for("resident_liang_bo")
	game.payroll.balance=3799
	enter(counter);choice("home_shop");choice("home_hard_folder")
	check(game.payroll.balance==3799 and "余额不足" in game.conversation.text,"差一分钱拒绝扣款")
	check(not game.conversation.choices.any(func(c):return c[1]=="home_photo_frame"),"未辨认原片不给装框")
	game.payroll.balance=8300
	choice("home_hard_folder")
	check(game.payroll.balance==4500,"资料夹 ¥38")
	CityLife.Portfolio.shop(game,"home_hard_folder")
	check(game.payroll.balance==4500,"资料夹只能购买一次")
	var lost_folder := disk("购买后回家")
	lost_folder.career.facts.home_hard_folder="paid"
	reject(lost_folder,"拒绝伪造非布尔购买凭证")
	enter(desk);var t: int=game.payroll.minute
	check("早班车" in game.conversation.text,"东里书桌氛围")
	choice("home_assemble")
	check(game.payroll.minute==t+30 and "演示交付记录" in game.conversation.text and "现场恢复记录" in game.conversation.text,"归档已有证据并实际耗时")
	await photograph("02_home_portfolio")
	disk("已整理作品集");enter(desk)
	check(not game.conversation.choices.any(func(c):return c[1]=="home_assemble"),"不能重复耗时归档")
	var search: AutumnSearch=game.story.search
	game.panels.show_page("search");press("search-job-1");press("attach-home_portfolio");press("search-submit")
	check("自编秋招作品集" in search.state("experience").body,"作品集为独立投递附件")
	game.panels.show_page("");game.advance_time(Payroll.DAY)
	check("目录如何对应" in AutumnSearch.interview_materials(search.state("experience").materials,0)[0],"面试追问真实成册材料")
	search.answer(3);search.continue_interview();search.answer(0);search.continue_interview()
	check("自编作品集" in search.state("experience").body,"书面评价点名作品集")
	enter(liang);choice("neighbor_intro");choice("neighbor_invite")
	var topic: Dictionary=CityCommons.NEIGHBOR_GOALS[liang.stable_id]
	at_minute(int(game.commons.goals[liang.stable_id].due)*Payroll.DAY+topic.start)
	liang.position=CityPopulation.POINTS[topic.node];liang.destination=topic.node;liang.state="activity"
	enter(liang);choice("neighbor_meet")
	enter(counter);choice("home_shop");choice("home_photo_frame")
	check(game.payroll.balance==0,"照片 ¥45，正好结清")
	disk("照片待赠")
	enter(liang);choice("resident_give_photo")
	check("孙女" in game.conversation.text,"梁伯回应")
	check(game.career.facts.get("home_photo_returned",false),"已记下赠还")
	var count: int=game.career.records.size()
	CityLife.Portfolio.give(game,liang)
	check(game.career.records.size()==count,"回赠只记一次")
	disk("梁伯收到相框")

func talent_portfolio() -> void:
	reset_world();game.story.start_new();game.story.refuse()
	enter(game.story.points[1],Vector3(0,0,-1));game.choose(0)
	for point in game.rental.points:
		enter(point)
		if point.stable_id=="rental_river": choice("rental_register")
	check(game.rental.sign_lease(false),"签东里租约")
	game.advance_time(RentalSearch.MONTH)
	game.career.recruit.a=3;game.career.apply("join_a");game.story.joined()
	check(game.rental.move_to_talent(),"持实习资格真正搬家")
	enter(game.city_life.point_for("paper"));choice("home_shop");choice("home_hard_folder")
	var desk: Node3D=game.home.point_for("home_memory")
	enter(desk)
	check("园区小路" in game.conversation.text and "资料夹还是空的" in game.conversation.text,"公寓书桌与空资料夹")
	game.career.record("output_one","已交付演示")
	enter(desk);choice("home_assemble")
	check(disk("人才公寓书桌归档").career.facts.home_portfolio,"搬家后整理的附件能读回")

func night_story() -> void:
	reset_world()
	var life: CityLife=game.city_life
	var notice:=life.point_for("notice")
	var garden:=life.point_for("garden")
	var witness: CityResident=life.walk.person_for("resident_song_an")
	enter(notice)
	var start: int=life.photo.data.start
	at_minute(start-1);enter(notice)
	check(not game.conversation.choices.any(func(c):return c[1]=="photo_accept"),"18:59 尚未收摊")
	var unattended := disk("路过书屋但没有参与")
	at_minute(start);enter(notice);choice("photo_accept")
	var accepted := disk("第一晚接下寻访")
	game.panels.show_page("journal");press("freight-photo-guide")
	check(game.navigation_target().position==CityPopulation.POINTS.sea_west,"海风步道真实导航")
	at_minute(start+Payroll.DAY)
	var west: Vector3=CityPopulation.POINTS.sea_west
	witness.position=CityPopulation.POINTS.north_out
	witness.plan("sea_east")
	check(witness.position.distance_to(west)>10,"从海风步道另一端出发")
	# The witness takes their ordinary path and road crossings. Only the player is placed at the meeting.
	game.player.position=west+Vector3(2,0,-2)
	for frame in range(15000):
		if witness.position.distance_to(west)<1.15 and witness.crossing=="": break
		await physics_frame
	check(witness.position.distance_to(west)<1.15,"宋安自行步行抵达海风步道")
	enter(witness,Vector3(2.1,0,-1.55))
	game.player.yaw+=.23
	choice("photo_hear")
	check(life.guide!=life.photo.WEST,"见证后旧指路退场")
	check("1998" in game.conversation.text and "林师傅" in game.conversation.text,"次晚本人核实年份和作者")
	await photograph("03_night_encounter")
	disk("次晚带回口信")
	check(life.photo.edition(game.payroll.minute)=="","核实当晚尚未布展")
	at_minute((start/Payroll.DAY+2)*Payroll.DAY+480)
	enter(garden);choice("photo_read")
	check("玩家核实注记" in game.conversation.text and "箱号" in game.conversation.text,"次日花园完整展签")
	disk("玩家展签");enter(garden);choice("photo_read")
	for old in [accepted,unattended]:
		check(SaveGame.restore(game,old),"恢复逾期起点")
		at_minute(start+Payroll.DAY+181)
		check(not life.photo.hearing(game.payroll.minute),"次晚 22:01 截止")
		at_minute((start/Payroll.DAY+2)*Payroll.DAY+480)
		enter(garden);choice("photo_read")
		check("居民走访简记" in game.conversation.text,"居民自行布展")
		var bad := disk("简版展签")
		bad.city_life.freight_photo.heard=start-1
		reject(bad,"拒绝伪造见证时间")

func run() -> void:
	root.size=Vector2i(1280,800);root.set_disable_input(true)
	game=load("res://scenes/main.tscn").instantiate()
	if "--capture" in OS.get_cmdline_user_args():
		root.set_flag(Window.FLAG_NO_FOCUS,true);root.mode=Window.MODE_MINIMIZED
		review_view=SubViewport.new();review_view.size=root.size
		review_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		root.add_child(review_view);review_view.add_child(game)
		DirAccess.make_dir_recursive_absolute(SHOTS)
	else: root.add_child(game)
	for i in range(8): await physics_frame
	game.set_process(false);path="user://sprint3b-%d.json"%OS.get_process_id()
	baseline=snapshot();baseline.erase("interface_review");baseline.city_life.erase("freight_photo")
	await cases();await purchases();await talent_portfolio();await night_story()
	DirAccess.remove_absolute(path)
	game.queue_free();await process_frame
	print("SPRINT3B_PLAYABILITY_TEST checks=",checks," failures=",failures)
	quit(failures)
