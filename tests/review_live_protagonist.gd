extends SceneTree
## Run with Godot --path . --script tests/review_live_protagonist.gd -- --isolated-startup --no-mouse-capture
const OUTPUT := "res://build/wave7-live-protagonist"
var view: SubViewport
var game: Node3D
var camera: Camera3D
var errors := 0
var motions := {}
var offsets := {}

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i in count: await physics_frame

func check(ok: bool, detail: String) -> void:
	if not ok:
		errors+=1
		push_error(detail)

# The office cushion is a box; measure actual posed cloth inside its footprint,
# including the front edge at the calf, not just the nominal seat/hip heights.
func desk_contact(player: Node3D) -> void:
	var human: HumanVisual=player.visual
	var pants := human.get_node("Model").find_child("Charcoal_twill",true,false) as MeshInstance3D
	var cushion: MeshInstance3D
	for part: MeshInstance3D in player.seat_body.find_children("*","MeshInstance3D",true,false):
		if part.is_visible_in_tree() and part.mesh is BoxMesh and part.get_aabb().size.is_equal_approx(Vector3(.62,.12,.55)): cushion=part;break
	check(cushion!=null,"Actual visible office cushion")
	if not cushion: return
	var box := cushion.get_aabb()
	var transforms: Array[Transform3D]=[]
	for i in pants.skin.get_bind_count():
		var bone := human.skeleton.find_bone(pants.skin.get_bind_name(i))
		transforms.append(cushion.global_transform.affine_inverse()*human.skeleton.global_transform*human.skeleton.get_bone_global_pose(bone)*pants.skin.get_bind_pose(i))
	var a := pants.mesh.surface_get_arrays(0)
	var depth := 0.
	var gap := INF
	for i in a[Mesh.ARRAY_VERTEX].size():
		var p := Vector3.ZERO
		for k in 4:
			p+=(transforms[a[Mesh.ARRAY_BONES][i*4+k]]*a[Mesh.ARRAY_VERTEX][i])*a[Mesh.ARRAY_WEIGHTS][i*4+k]
		var inside := box.size*.5-(p-box.get_center()).abs()
		depth=maxf(depth,minf(inside.x,minf(inside.y,inside.z)))
		if inside.x>0 and inside.z>0: gap=minf(gap,absf(p.y-box.end.y))
	print("OFFICE_CUSHION penetration_m=",depth," gap_m=",gap," hip_lift=",human.seat_delta," forward=",human.seat_forward)
	check(depth<.015 and gap<.025,"Office cushion supports posed trousers")

func shot(file: String,target: Vector3,offset: Vector3,fov: float) -> void:
	camera.global_position=target+offset
	camera.fov=fov
	camera.look_at(target)
	camera.make_current()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	check(image.save_png(OUTPUT.path_join(file))==OK,"Write "+file)
	print(file," state=",game.player.visual.current," seat=",game.player.seated," player=",game.player.global_position," camera=",camera.global_position)

# Record the same production skeleton rendered in the shots, after the animation
# mixer, keyboard reach and seat support have run. No manually assigned bone poses.
func sample(clip: String, stride: int) -> void:
	if not "--sample-motion" in OS.get_cmdline_user_args(): return
	var human: HumanVisual=game.player.visual
	var sk := human.skeleton
	var samples := []
	var heights := []
	for f in 25:
		await frames(stride)
		check(human.current==clip,"Runtime clip "+clip)
		var frame := {}
		for i in sk.get_bone_count():
			var t := sk.get_bone_global_pose(i)*sk.get_bone_global_rest(i).affine_inverse()
			frame[sk.get_bone_name(i)]=[t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x,t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y,t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z]
		samples.append(frame)
		heights.append(human.position.y)
	motions[clip]=samples
	offsets[clip]=heights

func run() -> void:
	if DisplayServer.get_name()=="headless" or not "--isolated-startup" in OS.get_cmdline_user_args():
		push_error("Run with a graphics device and --isolated-startup")
		quit(1);return
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	view=SubViewport.new()
	view.size=Vector2i(1920,1200)
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_2X
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	game=preload("res://scenes/main.tscn").instantiate()
	view.add_child(game)
	await frames(8)
	# Hold the real resident on her garden mark across optional sampling and GPU
	# readbacks. Other actors, player physics and the world continue normally.
	var resident: CityResident=game.population.residents[1]
	resident.set_physics_process(false)
	for layer in game.find_children("*","CanvasLayer",true,false): layer.hide()
	camera=Camera3D.new()
	view.add_child(camera)
	camera.make_current()
	var player: Node3D=game.player
	check(player.visual.cast_id=="protagonist" and player.visual.skeleton.get_bone_count()==163,"Production player")
	for action in ["interview_hr","interview_lead","interview_boss","join_a"]: game.career.apply(action)
	var desk: WorkStation=game.stations.filter(func(s):return s.stable_id==game.office.assigned_desk())[0]
	player.position=desk.position
	game.office.open_desk(desk)
	await frames(75)
	check(player.seated and player.visual.current=="work","Actual assigned desk")
	desk_contact(player)
	check(player.desk_keyboard!=null,"Real keyboard at the assigned seat")
	for side in ["L","R"]:
		var local: Vector3=player.desk_keyboard.to_local(player.visual.contacts.palm(side).origin)
		print("KEYBOARD ",side," palm=",local)
		check(absf(local.x)<.26 and local.y>.015 and local.y<.09 and absf(local.z)<.14,"Palm over keys "+side)
	await shot("01_office_desk.png",player.position+Vector3(0,.92,-.19),Vector3(1.62,.43,-.60),60)
	await sample("work",3)
	player.stand_up()
	player.position=game.home.seat_position()+Vector3(0,0,-1.35)
	await frames(6)
	game.home.use_sofa()
	await frames(70)
	check(game.home.sitting() and player.visual.current=="sit","Home sofa")
	await shot("02_home_sofa.png",player.position+Vector3(0,.78,-.14),Vector3(1.36,.28,-1.93),46)
	await sample("sit",9)
	player.stand_up()
	player.position=resident.position+Vector3(-.94,0,.65)
	player.yaw=0
	await frames(9)
	await sample("idle",6)
	# Return to the same starting mark after optional idle sampling.
	player.position=resident.position+Vector3(-1.05,0,.55)
	Input.action_press("forward")
	await frames(20)
	check(player.visual.current=="walk","Player input drives walking")
	var midpoint: Vector3=(player.position+resident.position)*.5
	await shot("03_street_walk.png",midpoint+Vector3.UP*.89,Vector3(-1.05,.30,-3.3),39)
	await sample("walk",2)
	Input.action_release("forward")
	if not motions.is_empty(): player.position=resident.position+Vector3(-.94,0,-.1)
	await frames(5)
	game.interact(resident)
	check(game.speaker==resident and not game.conversation.is_empty(),"Real street conversation")
	var facing: Vector3=(resident.position-player.position).slide(Vector3.UP).normalized()
	player.yaw=atan2(-facing.x,-facing.z)
	await frames(30)
	# Text dialogue has no voice track. Exercise the production performance interface
	# for one spoken vowel while the real conversation and scene lighting are active.
	player.visual.set_facial_expression({"mouth_open":.48,"brow_raise":.12})
	await frames(2)
	var face: Vector3=player.position+Vector3.UP*1.617
	await shot("04_closeup_talk.png",face,facing*.69+Vector3.UP*.026+facing.cross(Vector3.UP)*.19,32)
	player.visual.set_facial_expression({})
	if not motions.is_empty():
		var data := {"motions":motions,"offsets":offsets,"sha256":FileAccess.get_sha256("res://assets/characters/cast/protagonist.glb")}
		FileAccess.open(OUTPUT.path_join("live-motion.json"),FileAccess.WRITE).store_string(JSON.stringify(data,"",true,true))
	view.queue_free()
	await frames(4)
	print("LIVE_PROTAGONIST errors=",errors)
	quit(errors)
