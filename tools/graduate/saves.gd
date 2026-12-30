extends SceneTree
## Run this external script against the previous app, then the target app.
## Each writer invocation requires a new directory. The reader never writes.
const CASES := ["start","a","b","held","car","home","bus"]
var writing := false
var game: Node3D
var p: OfficePlayer
var folder := ""
var issues := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--fixtures="): folder=arg.trim_prefix("--fixtures=")
	if "--isolated-startup" not in args or "--no-mouse-capture" not in args or not folder.begins_with("/"):
		push_error("Pass --isolated-startup --no-mouse-capture --fixtures=/absolute/path")
		quit(2)
		return
	writing="--make-fixtures" in args
	if writing and DirAccess.make_dir_absolute(folder)!=OK:
		push_error("Refusing to reuse a fixture directory. Choose a new folder under an existing directory.")
		quit(2)
		return
	call_deferred("run")

func check(condition: bool,details: String) -> void:
	if not condition:
		push_error(details)
		issues+=1

func ticks(count: int) -> void:
	for i in count: await physics_frame

func fixture(key: String) -> void:
	var path:=folder.path_join(key+".json")
	if writing:
		if key in ["a","b"]:
			var route := ["interview_hr","interview_lead","interview_boss","join_a"] if key=="a" else ["interview_b","join_b"]
			for action in route: game.career.apply(action)
			check(game.office.assigned_desk()=="desk_"+key,"Old assignment "+key)
		elif key=="held":
			var item: OfficeProp=game.props.filter(func(obj):return obj.kind=="keyboard")[0]
			p.pick(item)
		elif key=="bus":
			p.position=CityLayout.STOPS[0].platform
			check(game.transit.board(0),"Old passenger")
		elif key=="car":
			var car: CityCar=game.driving.car_for("car_office")
			p.position=car.to_global(Vector3(-1.65,0,0))
			check(game.driving.enter(car),"Old driver")
		elif key=="home":
			p.position=game.home.seat_position()+Vector3(0.,0.,-1.35)
			game.home.use_sofa()
			check(game.home.sitting(),"Old sofa")
		await ticks(5)
		check(SaveGame.write(game,path)==OK,"Write old "+key)
	var source:=SaveGame.read(path,game)
	if source.is_empty() or not SaveGame.restore(game,source):
		check(false,"Load old file "+key)
		return
	check(source.version==31 and SaveGame.VERSION==31 and p.hp==source.player.hp,"Version/health "+key)
	check(game.payroll.minute==source.payroll.minute and game.payroll.balance==source.payroll.balance,"Pay "+key)
	check(game.career.employer==source.career.employer and source.career.employer==(key if key in ["a","b"] else ""),"Employer "+key)
	check(game.office.assigned_desk()==("desk_"+key if key in ["a","b"] else ""),"Assignment "+key)
	check(p.visual.cast_id=="protagonist" and p.visual.skeleton.get_bone_count()==163,"Rig "+key)
	await ticks(5)
	if key=="held":
		if not p.held:
			check(false,"Keyboard missing after restore")
			return
		check(p.held.kind=="keyboard" and p.held.visible and not p.inventory.has(p.held),"Keyboard in hand")
		check(source.props[p.held.stable_id].location=="held","Held ID")
	if key=="bus":
		check(game.transit.riding and p.seated,"Riding")
		check(p.position.distance_to(game.transit.bus.to_global(Vector3(.65,.4,-.4)))<.002,"Reserved seat")
	if key=="car":
		var car: CityCar=game.driving.car_for("car_office")
		check(game.driving.active==car and game.driving.suspended and p.seated,"Parked car, input released")
		for side in ["L","R"]:
			check(p.visual.contacts.palm(side).origin.distance_to(car.palm_target(side).origin)<.01,"Driver grip "+side)
	if key=="home": check(game.home.sitting(),"Sofa is occupied")
	check(SaveGame.valid(SaveGame.snapshot(game),game),"Round trip "+key)
	print("CROSS_SAVE ",key," v",int(source.version)," model=",p.visual.cast_id," rig=",p.visual.skeleton.get_bone_count()," desk=",game.office.assigned_desk()," seated=",p.seated," owns=",is_instance_valid(p.held)," failures=",issues)

func run() -> void:
	root.set_disable_input(true)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	if game.persistence_enabled: push_error("Not isolated");quit(2);return
	p=game.player
	game.set_process(false)
	game.transit.set_physics_process(false)
	await ticks(10)
	var base:=SaveGame.snapshot(game)
	for key in CASES:
		if not SaveGame.restore(game,base):
			check(false,"Reset "+key)
			break
		await ticks(4)
		await fixture(key)
	game.queue_free()
	await ticks(4)
	print("CROSS_DONE failures=",issues)
	quit(mini(issues,1))
