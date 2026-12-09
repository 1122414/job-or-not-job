extends SceneTree

const OUT := "res://build/sprint2b-review/"
var game: Node3D
var checks := 0
var failures := 0
var path: String
var review_view: SubViewport

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func snapshot() -> Dictionary:
	return JSON.parse_string(JSON.stringify(SaveGame.snapshot(game)))

func disk(label: String) -> Dictionary:
	check(SaveGame.write(game,path)==OK,label+" 写盘")
	var saved := SaveGame.read(path,game)
	check(not saved.is_empty() and SaveGame.restore(game,saved),label+" 恢复")
	return saved

func reject(bad: Dictionary,label: String) -> void:
	var before := snapshot()
	check(not SaveGame.restore(game,bad) and before==snapshot(),label+" 原子拒绝")

func enter(point: Node3D, offset := Vector3(0,0,1.55)) -> void:
	game.close_interaction()
	game.panels.show_page("")
	game.player.position=point.position+offset
	game.player.yaw=atan2(offset.x,offset.z)
	game.interact(point)
	check(game.speaker==point,"现场互动 "+point.stable_id)

func choice(action: String) -> bool:
	for i in range(game.conversation.get("choices",[]).size()):
		if game.conversation.choices[i][1]==action:
			game.choose(i)
			return true
	check(false,"应显示选项 "+action+" 实际 "+str(game.conversation))
	return false

func page_has(fragment: String) -> bool:
	for label in game.panels.view.body.find_children("*","Label",true,false):
		if fragment in label.text: return true
	return false

func shot(file: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args(): return
	review_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	for i in range(4): await process_frame
	RenderingServer.force_draw()
	check(review_view.get_texture().get_image().save_png(OUT+file+".png")==OK,"保存审图 "+file)
	review_view.render_target_update_mode=SubViewport.UPDATE_DISABLED

func route_length(door: Vector3, destination: Vector3) -> float:
	var route: PackedVector3Array=game.walking.route(door,destination)
	check(not route.is_empty(),"通勤人行路网有路线")
	var previous := door
	var distance := 0.0
	for step in route:
		distance+=previous.distance_to(step)
		previous=step
	return distance

func housing() -> void:
	var rental: RentalSearch=game.rental
	game.story.start_new()
	game.story.refuse()
	enter(game.story.points[1],Vector3(0,0,-1))
	game.choose(0)
	check(rental.required() and game.payroll.balance==1800000,"OW-04 旧找房与起始储蓄")
	for point in rental.points:
		enter(point)
		if point.stable_id=="rental_river":
			var balance: int=game.payroll.balance
			choice("rental_register")
			check(rental.state().queued_at==game.payroll.minute and game.payroll.balance==balance and not rental.register_talent(),"OW-04 现场免费登记一次")
	var before_signup := snapshot()
	before_signup.autumn_story.rental.erase("queued_at")
	check(SaveGame.restore(game,before_signup),"OW-04 旧 v31 找房档无候补字段")
	game.panels.show_page("rental")
	game.panels.view.buttons["talent-register"].pressed.emit()
	var registered: int=rental.state().queued_at
	check(registered==game.payroll.minute and not rental.register_talent(),"OW-04 房源页也可登记")
	check(rental.sign_lease(false) and game.payroll.balance==120000,"OW-04 旧单间押三付一")
	var east := disk("OW-04 旧住址与候补时间")
	game.advance_time(RentalSearch.MONTH-1)
	game.career.recruit.a=3
	game.career.apply("join_a")
	game.story.joined()
	check(not rental.move_to_talent(),"OW-04 差一分钟不可提前")
	game.advance_time(1)
	check(rental.can_move() and registered==rental.state().queued_at,"OW-04 满30天在职开放")
	game.panels.show_page("journal")
	check(page_has("空房通知"),"OW-04 J 显示到房")
	await shot("01_talent_offer")
	var due := int(rental.state().arrears)
	var old_deposit := int(rental.state().deposit)
	var old_paid := int(rental.state().paid)
	var cash: int=game.payroll.balance
	game.panels.show_page("rental")
	game.panels.view.buttons["talent-move"].pressed.emit()
	check(game.payroll.balance==cash+old_deposit-due-560000 and rental.state().arrears==0 and rental.state().paid==old_paid+due+280000,"OW-04 退押、结欠、新押与首月")
	check(rental.state().lease=="talent" and rental.state().deposit==280000 and rental.state().rent==280000 and rental.state().next_due==game.payroll.minute+RentalSearch.MONTH and not rental.move_to_talent(),"OW-04 租约与幂等")
	var new_door: Vector3=game.home.entrance.position
	var old_door := CityHome.CENTER+Vector3(0,0,8.5)
	for firm in ["a","b"]:
		var reception := OfficeRooms.point(game,firm,"reception")
		var old_distance := route_length(old_door,reception)
		var new_distance := route_length(new_door,reception)
		print("OW04_WALK_METRES ",firm," east=",snappedf(old_distance,0.1)," talent=",snappedf(new_distance,0.1))
		check(new_distance<old_distance,"OW-04 实际步行通勤缩短 "+firm)
	check(game.walking.clear_segment(new_door,new_door+Vector3(0,0,-4)),"OW-04 可步行穿过新家门槛")
	game.panels.show_page("city")
	var map: CityMapView=game.panels.view.body.find_children("*","CityMapView",true,false)[0]
	var marker: Dictionary=map._hotspots()[0]
	check(marker.label.contains("人才公寓") and marker.pos==map.point(new_door),"OW-04 M 图名称与投影落点")
	game.panels.view.buttons["city-home"].pressed.emit()
	check(game.navigation_target()==game.home.entrance and not game.home.inside(CityHome.CENTER),"OW-04 回家导航更新")
	var bed: CityHomePoint=game.home.point_for("home_bed")
	enter(bed,Vector3(0,0,1.3))
	choice("home_morning")
	game.rest_transition.finish()
	check(game.home.inside(game.player.position) and game.location_name().contains("人才公寓"),"OW-04 次日起床仍在新居")
	var saved := disk("OW-04 新家床与账目")
	var next_rent: int=rental.state().next_due
	var paid_before: int=rental.state().paid
	game.advance_time(next_rent-game.payroll.minute-1)
	check(rental.state().paid==paid_before,"OW-04 新房续租前不多扣")
	game.advance_time(1)
	rental.tick()
	check(rental.state().paid==paid_before+280000 and rental.state().deposit==280000 and rental.state().next_due==next_rent+RentalSearch.MONTH,"OW-04 新周期只收一次2800元租金并保留押金")
	check(SaveGame.restore(game,saved),"OW-04 恢复搬家首月账目")
	game.player.position=game.home.seat_position()+Vector3(0,0,-1.4)
	game.home.use_sofa()
	var seated := disk("OW-04 新公寓沙发坐姿")
	check(game.home.sitting() and seated.city_home.seated,"OW-04 沙发所有权恢复到新公寓")
	var wrong_seat := seated.duplicate(true)
	wrong_seat.player.position=SaveGame.vector(CityHome.SEAT)
	reject(wrong_seat,"OW-04 新租约不能坐旧沙发")
	check(game.home.inside(game.player.position) and game.home.room.address=="园区人才公寓","OW-04 磁盘后住址")
	for field in ["queued_at","moved_at","deposit","rent","next_due"]:
		var bad: Dictionary=saved.duplicate(true)
		bad.autumn_story.rental[field]=bad.payroll.minute+1 if field in ["queued_at","moved_at"] else 1
		reject(bad,"OW-04 坏租约 "+field)
	check(SaveGame.restore(game,east) and game.home.entrance.position==old_door,"OW-04 从新家恢复旧家")
	check(SaveGame.restore(game,seated) and game.home.sitting(),"OW-04 在旧地址读入新家坐姿，以档内租约定位")
	check(SaveGame.restore(game,east),"OW-04 恢复未就业候补档")
	game.advance_time(RentalSearch.MONTH)
	check(not rental.move_to_talent(),"OW-04 满30天无在职资格")
	check(SaveGame.restore(game,before_signup) and rental.sign_lease(true),"OW-04 原押一付一合同")
	rental.register_talent()
	game.advance_time(RentalSearch.MONTH)
	game.career.recruit.a=3
	game.career.apply("join_a")
	game.story.joined()
	game.payroll.balance=0
	var before := snapshot()
	check(not rental.move_to_talent() and before==snapshot(),"OW-04 退押后仍缺钱保留原合同")

func neighbors() -> void:
	for id in ["resident_liang_bo","resident_chen_yu"]:
		var person: CityResident=game.city_life.walk.person_for(id)
		enter(person)
		choice("neighbor_intro")
		check(game.commons.goals[id].has("intro") and not game.commons.goals[id].has("due"),"OW-05 初识 "+id)
		disk("OW-05 初识可中断 "+id)
		enter(person)
		choice("neighbor_invite")
		check(game.commons.goals[id].due==int(game.payroll.minute/Payroll.DAY)+1 and not game.commons.at_meeting(person),"OW-05 当天不能交差 "+id)
		game.close_interaction()
	var saved := disk("OW-05 两人约定")
	game.panels.show_page("journal")
	check(page_has("榕树街社区书屋正门") and page_has("东里社区花园展示架旁"),"OW-05 J 页分别列明两人时地")
	await shot("02_neighbors_journal")
	game.panels.show_page("")
	for id in ["resident_liang_bo","resident_chen_yu"]:
		var person: CityResident=game.city_life.walk.person_for(id)
		var topic: Dictionary=CityCommons.NEIGHBOR_GOALS[id]
		var appointment := int(game.commons.goals[id].due)*Payroll.DAY+int(topic.start)
		game.advance_time(appointment-game.payroll.minute)
		check(game.commons.meeting_window(id) and not game.commons.at_meeting(person),"OW-05 到点尚未到场 "+id)
		var destination: Vector3=CityPopulation.POINTS[topic.node]
		game.player.position=destination+Vector3(0,0,2)
		for frame in range(18000):
			if game.commons.at_meeting(person): break
			await physics_frame
		check(game.commons.at_meeting(person),"OW-05 本人真实走到约定地点 "+id+" pos="+str(person.position))
		game.interact(person)
		choice("neighbor_meet")
		var key: String="neighbor_keepsake_"+id
		check(game.commons.goals[id].has("done") and game.career.facts.get(key,false) and game.conversation.get("text","").contains(topic.reward),"OW-05 兑现独有线索 "+id)
		var count: int=game.career.records.size()
		game.commons.goal_answer(person,"neighbor_meet")
		check(game.career.records.size()==count,"OW-05 奖励只发一次 "+id)
		game.close_interaction()
		disk("OW-05 赴约留念 "+id)
	var bad: Dictionary=saved.duplicate(true)
	bad.city_commons.goals.resident_liang_bo.due=0
	reject(bad,"OW-05 非跨日约定")
	check(SaveGame.restore(game,saved),"OW-05 过期重约起点")
	game.advance_time(3*Payroll.DAY)
	check(game.commons.meeting_window("resident_liang_bo") and "第4天" in game.commons.goal_status("resident_liang_bo"),"OW-05 错过可在随后同一时段补约")

func bookshop() -> void:
	var life: CityLife=game.city_life
	var board := life.point_for("notice")
	var shelf := life.point_for("paper")
	WorkEvents.choose_epilogue(game,"bookshop")
	check(life.shift.data.day==5,"OW-07 尾声接入同一排班")
	var legacy := snapshot()
	legacy.city_life.erase("shift")
	check(SaveGame.restore(game,legacy) and life.shift.data.day==5,"OW-07 旧尾声无排班字段读档补排班")
	# A published player-authored wall exhibit, using the existing walk-save fixture shape.
	game.advance_time(Payroll.DAY)
	life.method="paper";life.prepared=true;life.joined=true;life.elapsed=18;life.result="paper"
	life.participants.assign(["resident_zhou_ning","resident_lin_qiao"])
	var exhibit := {"schema":1,"stage":5,"partner":"resident_liang_bo","meeting":false,"paused":false,"guiding":false,"notes":["daily","named","wall"],"authors":["resident_lin_qiao","resident_liang_bo","resident_liang_bo"],"ready_day":1}
	life.walk.restore(exhibit)
	var clean := snapshot()
	clean.city_life.erase("shift")
	clean.career.facts.erase("epilogue_bookshop")
	check(SaveGame.restore(game,clean) and life.shift.data.is_empty(),"OW-07 从公告入职的独立旧档")
	enter(board)
	choice("shift_board");choice("shift_enroll")
	life.sync_scene()
	check(life.shift.data.day==5 and game.conversation.text.contains("周六") and board.poster.text.contains("第6天"),"OW-07 对话与现场公告同时公布排班")
	choice("shift_wait")
	check(game.payroll.minute==5*Payroll.DAY+540,"OW-07 快进到第一个周六 09:00")
	choice("shift_sign")
	check(game.payroll.minute==5*Payroll.DAY+555 and life.shift.data.stage=="signed","OW-07 签到用时")
	disk("OW-07 当班读档")
	enter(shelf);choice("shift_shelf");choice("shift_wrong")
	check(life.shift.data.stage=="signed" and game.conversation.text.contains("没有旧站"),"OW-07 拿错书得到线索")
	choice("shift_found")
	check(life.shift.data.stage=="shelved" and game.payroll.minute==5*Payroll.DAY+600,"OW-07 正确归架用时")
	var mid := disk("OW-07 待交班")
	var cash: int=game.payroll.balance
	enter(board);choice("shift_board");choice("shift_pay")
	check(game.payroll.balance==cash+16000 and game.payroll.minute==5*Payroll.DAY+855 and life.shift.data.day==12,"OW-07 实发工资、午后交班与下周排班")
	await shot("03_paid_shift")
	life.shift.handle(game,board,"shift_pay")
	check(game.payroll.balance==cash+16000 and game.career.facts.get("bookshop_pay_5",false),"OW-07 防重复发薪并留经历")
	disk("OW-07 薪资与排班")
	check(life.walk.board.visible and life.walk.snapshot()==exhibit and life.result=="paper","OW-07 不覆盖原墙展、口述与署名")
	var lost_receipt := snapshot()
	lost_receipt.city_life.shift.last_paid=-1
	reject(lost_receipt,"OW-07 支薪经历与周次必须匹配")
	for field in ["day","stage","last_paid"]:
		var bad: Dictionary=mid.duplicate(true)
		bad.city_life.shift[field]="paid" if field=="stage" else 4
		reject(bad,"OW-07 非法排班 "+field)
	enter(board);choice("shift_board");choice("shift_wait");choice("shift_sign")
	enter(shelf);choice("shift_shelf");choice("shift_found")
	enter(board);choice("shift_board");choice("shift_pay")
	check(game.payroll.balance==cash+32000 and life.shift.data.day==19 and game.career.facts.get("bookshop_pay_12",false),"OW-07 第二周独立薪资")
	check(SaveGame.restore(game,mid),"OW-07 未交班跨周起点")
	game.advance_time(9*Payroll.DAY)
	check(life.shift.data.stage=="scheduled" and game.payroll.balance==cash,"OW-07 逾期不冒领，下一班可接")

func run() -> void:
	root.size=Vector2i(1280,800)
	root.set_disable_input(true)
	game=load("res://scenes/main.tscn").instantiate()
	if "--capture" in OS.get_cmdline_user_args():
		root.set_flag(Window.FLAG_NO_FOCUS,true)
		root.mode=Window.MODE_MINIMIZED
		review_view=SubViewport.new()
		review_view.size=Vector2i(1280,800)
		review_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		root.add_child(review_view)
		review_view.add_child(game)
	else: root.add_child(game)
	for i in range(8): await physics_frame
	game.set_process(false)
	path="user://sprint2b-%d.json"%OS.get_process_id()
	var original := snapshot()
	original.city_commons.erase("goals")
	original.city_life.erase("shift")
	check(original.version==31 and SaveGame.restore(game,original),"无新增字段的 v31 存档恢复")
	await housing()
	check(SaveGame.restore(game,original),"恢复市民测试起点")
	await neighbors()
	check(SaveGame.restore(game,original),"恢复书屋测试起点")
	await bookshop()
	DirAccess.remove_absolute(path)
	game.queue_free()
	await process_frame
	print("SPRINT2B_LIVING_CITY_TEST checks=",checks," failures=",failures)
	quit(failures)
