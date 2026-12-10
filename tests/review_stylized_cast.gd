extends SceneTree
## Real office actors, production animation libraries and the actual B terminal.
const OUT := "res://build/wave9a-core-male-cast/"
const ROLES := ["a_friend","a_lead","b_friend"]
var view: SubViewport
var game: Node3D
var camera: Camera3D
var errors := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		errors+=1

func animate(h: HumanVisual, clip: String, phase: float) -> void:
	h.animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if h.current!=clip or h.animation.current_animation!=clip:
		h.animation.stop()
		h.skeleton.reset_bone_poses()
		h.animation.play(clip,0)
	h.current=clip
	h.animation.seek(phase*h.animation.get_animation(clip).length,true)
	h.animation.advance(0)

func place(actor: Node3D, point: Vector3, yaw: float, clip: String="idle", phase: float=.31) -> void:
	actor.global_position=point
	actor.visual.position=Vector3.ZERO
	actor.visual.rotation.y=yaw
	actor.visual.fit_seat(0)
	actor.visual.face_clock=1.
	actor.visual.update_face(0)
	animate(actor.visual,clip,phase)

func sample(actor: OfficeNPC) -> void:
	var h := actor.visual
	var sk := h.skeleton
	var motions := {}
	var offsets := {}
	var max_contact := 0.
	for clip: String in ["idle","walk","sit","terminal_work"]:
		place(actor,actor.home if clip=="sit" else game.handover.point(),0,clip,0)
		if clip=="sit":
			actor.fit_office_seat(false)
			h.position=h.seated_offset+Vector3.UP*h.seat_delta+Vector3.FORWARD*h.seat_forward
		var poses := []
		var heights := []
		for f in 25:
			var phase := float(f)/25.
			animate(h,clip,phase)
			if clip=="terminal_work":
				game.handover.contact_at_terminal(actor,phase)
				for side in ["L","R"]:
					var target: Vector3=game.handover.station().global_position+Vector3(-.17 if side=="L" else .17,.965,.24)
					max_contact=maxf(max_contact,h.contacts.palm(side).origin.distance_to(target))
			var bones := {}
			for i in sk.get_bone_count():
				var t := sk.get_bone_global_pose(i)*sk.get_bone_global_rest(i).affine_inverse()
				bones[sk.get_bone_name(i)]=[t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x,t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y,t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z]
			poses.append(bones)
			heights.append(h.position.y)
		motions[clip]=poses
		offsets[clip]=heights
	check(max_contact<.03 and sk.get_bone_count()==163,"Terminal contact and skeleton "+h.cast_id)
	var result := {"motions":motions,"offsets":offsets,"terminal_palm_m":max_contact,"sha256":FileAccess.get_sha256("res://assets/characters/cast/"+h.cast_id+".glb")}
	DirAccess.make_dir_recursive_absolute(OUT+h.cast_id)
	FileAccess.open(OUT+h.cast_id+"/motion.json",FileAccess.WRITE).store_string(JSON.stringify(result,"",true,true))
	print(h.cast_id," terminal palm error m=",max_contact)

func frame(target: Vector3,offset: Vector3,fov: float) -> Image:
	camera.global_position=target+offset
	camera.fov=fov
	camera.look_at(target)
	camera.make_current()
	await process_frame
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()

func save(image: Image,file: String) -> void:
	check(image.get_size()==Vector2i(1920,1200) and image.save_png(OUT+file)==OK,file)

func desk_contact(player: OfficeNPC) -> void:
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
	print("OFFICE_CUSHION ",player.stable_id," penetration_m=",depth," gap_m=",gap," hip_lift=",human.seat_delta," forward=",human.seat_forward)
	check(depth<.015 and gap<.025,"Office cushion supports posed trousers")


func run() -> void:
	var only := "--sample-only" in OS.get_cmdline_user_args()
	if not "--isolated-startup" in OS.get_cmdline_user_args() or not only and DisplayServer.get_name()=="headless":
		quit(2);return
	view=SubViewport.new()
	view.size=Vector2i(1920,1200)
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_2X
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	game=preload("res://scenes/main.tscn").instantiate()
	view.add_child(game)
	for i in 12: await physics_frame
	game.payroll.minute=540
	game.update_daylight()
	game.process_mode=Node.PROCESS_MODE_DISABLED
	for layer in game.find_children("*","CanvasLayer",true,false): layer.hide()
	for label in game.find_children("*","Label3D",true,false): label.hide()
	camera=Camera3D.new()
	view.add_child(camera)
	var x: OfficeNPC=game.npc_for_role(ROLES[0])
	var z: OfficeNPC=game.npc_for_role(ROLES[1])
	var a: OfficeNPC=game.npc_for_role(ROLES[2])
	var hero: Node3D=game.player
	for actor: OfficeNPC in [x,z,a]: sample(actor)
	if not only:
		var center := OfficeRooms.space(game,"a").to_global(Vector3(0,0,-4))
		place(hero,center,PI)
		place(x,center+Vector3(-.77,0,.06),PI-.15)
		place(z,center+Vector3(.78,0,-.02),PI+.16)
		save(await frame(center+Vector3.UP*.96,Vector3(.09,.09,3.55),34),"01_company_a_group.png")
		var b := OfficeRooms.space(game,"b").to_global(Vector3(0,0,-4))
		place(hero,b+Vector3(-.37,0,0),PI-.22)
		place(a,b+Vector3(.37,0,0),PI+.22)
		save(await frame(b+Vector3.UP*1.30,Vector3(0,.09,2.19),30),"02_company_b_ale.png")
		place(x,center+Vector3(-.50,0,0),PI-.29)
		place(z,center,PI-.24)
		place(a,center+Vector3(.50,0,0),PI-.30)
		save(await frame(center+Vector3.UP*1.42,Vector3(.06,.04,2.00),31),"03_closeups_trio.png")
		var sheet := Image.create_empty(1920,1200,false,Image.FORMAT_RGB8)
		place(x,x.home,0,"sit")
		x.fit_office_seat(false)
		x.visual.position=x.visual.seated_offset+Vector3.UP*x.visual.seat_delta+Vector3.FORWARD*x.visual.seat_forward
		desk_contact(x)
		place(z,center,PI-.45,"walk",.24)
		place(a,game.handover.point(),0,"terminal_work",.35)
		game.handover.contact_at_terminal(a,.35)
		var setups := [[x.position+Vector3(0,.77,-.26),Vector3(2.72,.24,.63),38],[z.position+Vector3.UP*.91,Vector3(.24,.10,3.06),37],[a.position+Vector3(0,.98,-.25),Vector3(1.54,.56,-.96),47]]
		for i in 3:
			var panel := await frame(setups[i][0],setups[i][1],setups[i][2])
			panel.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(panel,Rect2i(640,0,640,1200),Vector2i(i*640,0))
		save(sheet,"04_motion_contacts.png")
	view.queue_free()
	await process_frame
	print("STYLIZED_CAST_REVIEW failures=",errors)
	quit(errors)
