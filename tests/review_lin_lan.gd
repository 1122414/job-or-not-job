extends "res://tests/review_stylized_cast.gd"
## Capture the primary office scene, or use --candidate to check the file before installation.
const DIR := "res://build/wave9b-lin-lan/"
const LIVE := "res://assets/characters/cast/lin_lan.glb"
var source := LIVE
var preview: PackedScene

func sit_host(person: OfficeNPC,clip: String,phase: float) -> void:
	place(person,OfficeRooms.point(game,person.company,"interview_host"),PI,clip,phase)
	person.fit_office_seat(true)
	person.visual.position=person.visual.seated_offset+Vector3.UP*person.visual.seat_delta+person.visual.basis*Vector3.FORWARD*person.visual.seat_forward

func sample_cast(person: OfficeNPC,model_path:String,motion_path:String) -> void:
	var h:=person.visual
	var sk:=h.skeleton
	var motions:={}
	var offsets:={}
	var error_m:=0.
	for clip in ["idle","walk","run","sit","work"]:
		if clip in ["sit","work"]: sit_host(person,clip,0)
		else: place(person,person.home,0,clip)
		var poses:=[]
		var heights:=[]
		for f in 20:
			animate(h,clip,f/20.)
			var palette:={}
			for i in sk.get_bone_count():
				var t:=sk.get_bone_global_pose(i)*sk.get_bone_global_rest(i).affine_inverse()
				palette[sk.get_bone_name(i)]=[t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x,t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y,t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z]
			poses.append(palette)
			heights.append(h.position.y)
		motions[clip]=poses
		offsets[clip]=heights
	# Exercise both palms against reachable, measured contact frames.
	place(person,person.home,0)
	for side in ["L","R"]:
		var target:=h.global_transform*Transform3D(Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP),Vector3(-.17 if side=="L" else .17,1.05,-.30))
		h.contacts.reach(side,target)
		error_m=maxf(error_m,h.contacts.palm(side).origin.distance_to(target.origin))
	check(error_m<.02 and sk.get_bone_count()==163,person.visual.cast_id+" palm reach and 163 joints")
	var data:={"sha256":FileAccess.get_sha256(model_path),"motions":motions,"offsets":offsets,"palm_error_m":error_m}
	FileAccess.open(motion_path,FileAccess.WRITE).store_string(JSON.stringify(data,"",true,true))

func write_frame(im:Image,path:String)->void:
	check(im.get_size()==Vector2i(1920,1200) and im.save_png(DIR+path)==OK,path)

func panels(images:Array,file:String)->void:
	var sheet:=Image.create_empty(1920,1200,false,Image.FORMAT_RGB8)
	var width:=1920/images.size()
	for i in images.size():
		images[i].convert(Image.FORMAT_RGB8)
		sheet.blit_rect(images[i],Rect2i((1920-width)/2,0,width,1200),Vector2i(i*width,0))
	write_frame(sheet,file)

func run() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR+"lin_lan"))!=OK:
		push_error("Cannot open Lin Lan review directory");quit(2);return
	var only:="--sample-only" in OS.get_cmdline_user_args()
	if not "--isolated-startup" in OS.get_cmdline_user_args() or not only and DisplayServer.get_name()=="headless":
		quit(2);return
	if "--candidate" in OS.get_cmdline_user_args():
		source=DIR+"lin_lan/lin_lan.glb"
		var doc:=GLTFDocument.new()
		var state:=GLTFState.new()
		check(doc.append_from_file(ProjectSettings.globalize_path(source),state,16)==OK,"Read candidate")
		var model:=doc.generate_scene(state)
		preview=PackedScene.new()
		check(preview.pack(model)==OK,"Pack candidate")
		model.free()
		preview.take_over_path(LIVE)
	view=SubViewport.new()
	view.size=Vector2i(1920,1200)
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_2X
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	game=preload("res://scenes/main.tscn").instantiate()
	view.add_child(game)
	for i in 10:await physics_frame
	game.payroll.minute=540
	game.update_daylight()
	game.process_mode=Node.PROCESS_MODE_DISABLED
	for layer in game.find_children("*","CanvasLayer",true,false):layer.hide()
	for label in game.find_children("*","Label3D",true,false):label.hide()
	camera=Camera3D.new()
	view.add_child(camera)
	var lin:OfficeNPC=game.npc_for_role("a_hr")
	check(lin.visual.get_node("Model").find_child("Charcoal_twill",true,false)!=null,"Real female skirt")
	if errors: quit(1);return
	sample_cast(lin,source,DIR+"lin_lan/motion.json")
	if not only:
		var center:=OfficeRooms.space(game,"a").to_global(Vector3(0,0,-4))
		var images:=[]
		for yaw:float in [PI-.14,.47]:
			place(lin,center,yaw)
			images.append(await frame(center+Vector3.UP*.85,Vector3(0,.08,3.28),32))
		panels(images,"01_lin_lan_front_back.png")
		place(lin,center,PI-.28)
		write_frame(await frame(center+Vector3.UP*1.432,Vector3(.015,.036,.89),32),"02_lin_lan_closeup.png")
		for entry in [[game.player,-1.07,PI-.12],[lin,-.32,PI-.04],[game.npc_for_role("a_friend"),.40,PI+.05],[game.npc_for_role("a_lead"),1.14,PI+.14]]:
			place(entry[0],center+Vector3.RIGHT*entry[1],entry[2])
		write_frame(await frame(center+Vector3.UP*.92,Vector3(0,.15,3.90),33),"03_company_a_quartet.png")
		images.clear()
		for role in ["a_friend","a_lead"]:
			var coworker:OfficeNPC=game.npc_for_role(role)
			coworker.global_position=coworker.home
		game.player.position=OfficeRooms.point(game,"a","reception")
		place(lin,center,PI-.50,"walk",.25)
		images.append(await frame(center+Vector3.UP*.84,Vector3(.10,.09,3.15),34))
		var desk_owner:OfficeNPC=game.npc_for_role("a_friend")
		desk_owner.global_position=center+Vector3.LEFT*3.
		place(lin,desk_owner.home,0,"sit",.32)
		var surface:=OfficePlayer.seat_surface(lin,desk_owner.seat_body,0)
		lin.visual.fit_seat(surface.x,surface.y)
		lin.visual.position=lin.visual.seated_offset+Vector3.UP*lin.visual.seat_delta+Vector3.FORWARD*lin.visual.seat_forward
		images.append(await frame(lin.position+Vector3(0,.74,-.30),Vector3(3.05,.23,.70),38))
		place(lin,center,PI-.36,"talk",.32)
		lin.visual.set_facial_expression({"mouth_open":.32,"brow_raise":.10})
		images.append(await frame(center+Vector3.UP*1.29,Vector3(.12,.09,1.78),33))
		panels(images,"04_lin_lan_motion.png")
	view.queue_free()
	await process_frame
	print("LIN_LAN_REVIEW failures=",errors)
	quit(errors)
