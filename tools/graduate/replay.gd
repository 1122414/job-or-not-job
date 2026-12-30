extends SceneTree
## Capture the installed player with ordinary game input and post-mixer poses.
## Run minimized at --fixed-fps 60 --disable-render-loop. --preview samples
## representative frames instead of every other tick. No project save is used.
var view: SubViewport
var game: Node3D
var player: OfficePlayer
var camera: Camera3D
var directory := ""
var preview := false
var frame := 0
var failures := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--output="): directory=arg.trim_prefix("--output=")
	if directory.is_empty() or "--isolated-startup" not in args or "--no-mouse-capture" not in args:
		push_error("Pass --output=... --isolated-startup --no-mouse-capture")
		quit(1)
		return
	preview="--preview" in args
	background()
	call_deferred("run")

func background() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	root.set_flag(Window.FLAG_NO_FOCUS,true)
	root.mode=Window.MODE_MINIMIZED
	root.set_disable_input(true)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func check(ok: bool,detail: String) -> void:
	if not ok:
		push_error(detail)
		failures+=1

func ticks(count: int) -> void:
	for i in count: await physics_frame

func draw() -> void:
	await process_frame
	var tick := Engine.get_physics_frames()
	await create_timer(0.).timeout
	RenderingServer.force_draw.call_deferred(false)
	await RenderingServer.frame_post_draw
	check(Engine.get_physics_frames()==tick,"Gameplay continued during readback")

func measure_lod() -> void:
	# Isolate a single production instance. No other geometry or shadow pass
	# contributes to the viewport's visible primitive counter.
	var human := HumanVisual.new()
	human.cast_id="protagonist"
	view.add_child(human)
	human.pose(0.,false,false)
	camera.fov=65.
	var counts := []
	for distance in [1.8,2.15,3.1,5.,8.,14.]:
		camera.position=Vector3(0.,.9,-distance)
		camera.look_at(Vector3.UP*.9)
		await draw()
		await draw()
		var n := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		check(n>0 and (counts.is_empty() or n<counts.back()),"Detail falls at increasing distances")
		counts.append(n)
		print("VISIBLE_PRIMITIVES distance=",distance," count=",n)
	check(counts[0]>240000 and counts[2]<140000 and counts[-1]<40000,"Graduate near and far geometry")
	if "--check-hair" in OS.get_cmdline_user_args(): await sweep_hair(human)
	human.queue_free()
	await ticks(2)

# Inspect one layer at a time, then check that the bob of a sprint alone
# does not repeatedly cross a detail threshold at either camera distance.
func sweep_hair(human: HumanVisual) -> void:
	human.process_mode=Node.PROCESS_MODE_DISABLED
	var layers: Array[MeshInstance3D]=[]
	for mesh: MeshInstance3D in human.find_children("*","MeshInstance3D",true,false):
		mesh.hide()
		if mesh.name in ["Soft fringe","Short hair","Fine hair"]:layers.append(mesh)
	check(layers.size()==3,"All hair layers")
	for node in layers:
		node.show()
		var samples: Array=[]
		var prev := 2147483647
		for i in range(147):
			var step:=73-absi(73-i)
			var dist:=1.8+.1*step
			camera.position=Vector3(0,.9,-dist)
			camera.look_at(Vector3.UP*.9)
			await draw()
			var n := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			check(n>0 and (n<=prev if i<=73 else n>=prev),"LOD gap at %.2f "%dist+node.name+" "+str(n))
			if i>73:check(n==samples[step],"Out/back mismatched "+str(i)+" "+node.name)
			if n!=prev:print("LAYER_CHANGE ",node.name," ",snappedf(dist,.01)," ",n)
			samples.append(n)
			prev=n
		node.hide()
	for node in layers: node.show()
	human.process_mode=Node.PROCESS_MODE_INHERIT
	for distance in [2.15,3.1]:
		camera.position=Vector3(.45,1.44,distance)
		camera.look_at(Vector3.UP*1.1)
		var levels: Dictionary={}
		for i in range(134):
			human.pose(5.5,false,false)
			await draw()
			var n := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			if i>=14: levels[n]=levels.get(n,0)+1
		print("RUN_LEVELS ",distance," ",levels)
		check(levels.size()==1,"Running caused the active hair level to oscillate at "+str(distance))

func take(label: String, count: int, target: Vector3, offset: Vector3, fov: float, follow := false) -> void:
	print("TAKE ",label," start=",frame)
	camera.fov=fov
	for i in count:
		await ticks(2)
		if preview and i%6!=0 and i!=count-1: continue
		var centre := target+player.global_position if follow else target
		camera.global_position=centre+offset
		camera.look_at(centre)
		await draw()
		var path := directory.path_join("%05d.jpg"%frame)
		check(view.get_texture().get_image().save_jpg(path,.97)==OK,"Frame "+path)
		frame+=1
	print("POSE ",label," clip=",player.visual.current," position=",player.position)

func run() -> void:
	background()
	DirAccess.make_dir_recursive_absolute(directory)
	view=SubViewport.new()
	view.size=Vector2i(1280,800)
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_2X
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	view.set_disable_input(true)
	root.add_child(view)
	camera=Camera3D.new()
	view.add_child(camera)
	camera.make_current()
	await ticks(5)
	check(not root.has_focus() and root.mode==Window.MODE_MINIMIZED and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"Unfocused capture")
	if failures: quit(failures); return
	await measure_lod()
	if "--check-hair" in OS.get_cmdline_user_args():
		await finish()
		return
	game=load("res://scenes/main.tscn").instantiate()
	view.add_child(game)
	player=game.player
	game.transit.set_physics_process(false)
	for action in ["left","right","forward","back","jump","run"]:
		InputMap.action_erase_events(action)
		Input.action_release(action)
	await ticks(9)
	player.camera.make_current()
	await ticks(25)
	await draw()
	check(view.get_texture().get_image().save_png(directory.path_join("hud.png"))==OK,"Actual player camera")
	for layer in game.find_children("*","CanvasLayer",true,false): layer.hide()
	camera.make_current()
	var resident: CityResident=game.population.residents[1]
	resident.set_physics_process(false)
	var plaza := resident.position+Vector3(-9.5,0,1.9)
	if "--interview" in OS.get_cmdline_user_args():
		await interview()
		await finish()
		return
	if "--vehicles" in OS.get_cmdline_user_args():
		await vehicles()
		await finish()
		return
	if "--portraits" in OS.get_cmdline_user_args():
		await portraits(plaza)
		await finish()
		return
	player.position=plaza+Vector3(0,0,8.5)
	player.yaw=0.
	await ticks(24)
	Input.action_press("forward")
	await take("walk",32,Vector3.UP*.91,Vector3(1.34,.20,-3.2),37.,true)
	Input.action_press("run")
	await take("run",47,Vector3.UP*.93,Vector3(2.93,.19,-2.48),34.,true)
	check(player.visual.current=="run","Run")
	Input.action_release("run")
	Input.action_release("forward")
	await take("stop",19,Vector3.UP*.93,Vector3(2.93,.19,-2.48),34.,true)
	check(player.visual.current=="idle","Stop")
	var keyboard: OfficeProp=game.props.filter(func(p):return p.kind=="keyboard")[0]
	player.position=plaza
	keyboard.position=plaza+Vector3(.06,.92,-.43)
	game.interact(keyboard)
	await ticks(12)
	player.cycle_item()
	check(player.held==keyboard,"Equip stored keyboard")
	await take("lift",24,Vector3.UP*1.12,Vector3(.99,.15,-2.04),38.,true)
	Input.action_press("forward")
	Input.action_press("run")
	await take("carry",25,Vector3.UP*.91,Vector3(3.2,.38,-2.24),35.,true)
	player.release(true)
	Input.action_release("forward")
	Input.action_release("run")
	await take("release",19,Vector3.UP*.91,Vector3(3.2,.38,-2.24),35.,true)
	check(keyboard.thrown and not keyboard.freeze,"Release into physics")
	var sofa: Vector3=game.home.seat_position()
	player.position=sofa+Vector3(0,0,-1.35)
	await ticks(25)
	game.home.use_sofa()
	await take("sit",35,sofa+Vector3(0,.89,-.66),Vector3(2.5,.21,-2.32),41.)
	check(game.home.sitting(),"Sofa")
	check(player.stand_up(),"Sofa exit")
	await take("stand",24,sofa+Vector3(0,.89,-.66),Vector3(2.5,.21,-2.32),41.)
	await ticks(10)
	await interview()
	for action in ["interview_hr","interview_lead","interview_boss","join_a"]: game.career.apply(action)
	var desk: WorkStation=game.stations.filter(func(s):return s.stable_id==game.office.assigned_desk())[0]
	player.position=desk.position+Vector3(-.88,0,.14)
	player.yaw=0.
	await ticks(16)
	game.office.open_desk(desk)
	await take("desk",45,desk.position+Vector3(0,1.,-.36),Vector3(1.66,.25,.03),54.)
	check(player.seated and player.visual.current=="work","Assigned keyboard")
	await take("keys",38,player.desk_keyboard.global_position,player.desk_keyboard.global_basis*Vector3(.51,.26,-.24),31.)
	check(player.stand_up(),"Desk exit")
	await vehicles()
	await portraits(plaza)
	await finish()

func interview() -> void:
	var original := SaveGame.snapshot(game)
	var seat := OfficeRooms.point(game,"a","interview_seat")
	var host: OfficeNPC=game.npc_for_role("a_hr")
	game.interviews.schedule("interview_hr")
	game.interviews.sessions.a.call_stage="room"
	host.position=OfficeRooms.point(game,"a","interview_host")
	player.position=seat+Vector3(.69,0,.02)
	player.yaw=0.
	await ticks(24)
	game.interviews.handle("interview_seat_a")
	await take("interview",33,seat+Vector3(0,1.15,-.81),Vector3(2.39,.38,.43),50.)
	check(game.interviews.player_seated() and player.visual.attention_enabled,"Interview attention")
	check(player.visual.attention_target.distance_to(host.visual.face_position())<.065,"Facing the interviewer")
	await take("listen",36,player.visual.face_position()+Vector3(.065,-.105,-.048),Vector3(-.62,.095,-1.18),30.)
	check(SaveGame.restore(game,original),"Restore before the office cut")
	await ticks(12)

func vehicles() -> void:
	var car: CityCar=game.driving.car_for("car_office")
	player.position=car.to_global(Vector3(-1.65,0,0))
	player.yaw=car.rotation.y
	await ticks(25)
	check(game.driving.enter(car),"Driver seat")
	await take("enter",22,car.to_global(Vector3(-.72,1.,0)),car.global_basis*Vector3(-2.7,.47,1.82),39.)
	var target := car.to_global(Vector3(-.44,1.12,-.1))
	var inside := car.global_basis*Vector3(.77,.18,-.32)
	game.driving.suspended=false
	game.driving.controls.right=true
	await take("wheel_right",14,target,inside,61.)
	check(car.steering>.4,"Turn to the right at rest")
	game.driving.controls.right=false
	game.driving.controls.left=true
	await take("wheel_left",24,target,inside,61.)
	check(car.steering<-.4,"Turn to the left at rest")
	game.driving.suspend_controls()
	await take("wheel_centre",13,target,inside,61.)
	check(game.driving.leave(),"Leave vehicle")
	await take("exit",20,car.to_global(Vector3(-.72,1.,0)),car.global_basis*Vector3(-2.7,.47,1.82),39.)
	player.position=Vector3(-6,0,12.5)
	player.yaw=0.
	await ticks(22)
	var bus: CityCar=game.transit.bus
	check(game.transit.board(0),"Bus stop")
	await take("platform",38,bus.to_global(Vector3(-2.75,1.,-.8)),bus.global_basis*Vector3(-2.25,.78,-3.8),37.)
	await take("aisle",42,bus.to_global(Vector3(-.04,1.38,-.95)),bus.global_basis*Vector3(.38,.21,-1.89),68.)
	await take("bus",25,player.position+Vector3.UP*.93,bus.global_basis*Vector3(-1.34,.11,-.64),61.)
	check(game.transit.leave(),"Exit bus")
	await ticks(170)

func portraits(plaza: Vector3) -> void:
	player.position=plaza
	player.yaw=0.
	await ticks(28)
	var stop: WorkStation=game.stations.filter(func(w):return w.stable_id=="rest")[0]
	game.story.open_call(stop)
	await take("handset",43,plaza+Vector3.UP*1.32,Vector3(1.17,.23,-1.2),38.)
	check(player.dialogue.phone.visible,"Handset for call")
	await take("ear",16,plaza+Vector3.UP*1.57,Vector3(.91,.07,-.48),30.)
	game.close_interaction()
	await take("hangup",16,plaza+Vector3.UP*1.31,Vector3(1.17,.23,-1.2),38.)
	game.story.start_new()
	await ticks(30)
	game.story.refuse()
	var exit: AutumnStoryPoint=game.story.points[1]
	player.position=exit.position-Vector3.BACK*1.1
	player.yaw=PI
	await ticks(32)
	game.interact(exit)
	await take("resume",46,player.position+Vector3(0,1.32,.2),Vector3(-1.34,.24,.67),40.)
	check(player.dialogue.folder.visible,"Resume during departure")
	await take("page",19,player.position+Vector3(0,1.23,.39),Vector3(-.43,.50,-.26),40.)

func finish() -> void:
	view.queue_free()
	await ticks(3)
	HumanVisual.clear_cache()
	print("REVIEW frames=",frame," errors=",failures)
	quit(failures)
