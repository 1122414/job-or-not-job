extends "res://tests/review_stylized_protagonist.gd"
## godot --path . --script tests/review_rigged_protagonist.gd -- --isolated-startup --no-mouse-capture
## The animation player advances in manual mode so every screenshot can be reproduced.

const DIR := "res://build/protagonist-semi-stylized/rigged"
const FILE := DIR + "/protagonist_semi_stylized_rigged.glb"
const CONTACT := preload("res://tests/hand_contact_test.gd")
const VERIFY := preload("res://tools/verify_macos.gd")
var candidate := HumanVisual.new()
var original: HumanVisual
var stats := {}
var poses := {}
var furnishing: Node3D

func require(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		errors += 1

func configure() -> bool:
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	if doc.append_from_file(ProjectSettings.globalize_path(FILE),state,16)!=OK: return false
	var model := doc.generate_scene(state)
	# Reuse the actual runtime driver and its complete animation library; only the model child changes.
	candidate.cast_id="protagonist"
	game.add_child(candidate)
	candidate.set_process(false)
	var old := candidate.get_node("Model")
	candidate.remove_child(old)
	old.free()
	model.name="Model"
	model.rotation.y=PI
	candidate.add_child(model)
	candidate.skeleton=model.find_children("*","Skeleton3D",true,false)[0]
	candidate.face_meshes.clear()
	for part in model.find_children("*","MeshInstance3D",true,false):
		if part.get_blend_shape_count()>0: candidate.face_meshes.append(part)
	candidate.contacts=HandContact.new(candidate)
	var attachment := BoneAttachment3D.new()
	attachment.bone_name="wrist.R"
	candidate.skeleton.add_child(attachment)
	candidate.grip=Node3D.new()
	attachment.add_child(candidate.grip)
	candidate.grip.transform=candidate.contacts.palms.R
	candidate.animation.clear_caches()
	candidate.animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return true

func bone_origin(h: HumanVisual, bone: String) -> Vector3:
	return h.skeleton.get_bone_global_pose(h.skeleton.find_bone(bone)).origin

func play(h: HumanVisual,clip: String,time: float) -> void:
	h.animation.stop()
	h.skeleton.reset_bone_poses()
	h.animation.play(clip,0)
	h.animation.advance(0)
	h.animation.advance(time)
	h.current=clip
	if h==candidate and lift!=0. and clip in ["sit","work"]:
		plant_seated_feet()
		if clip=="work": type_at_keyboard(time)

func facial(h: HumanVisual,expression: Dictionary,blink: bool=false) -> void:
	h.set_facial_expression(expression)
	h.face_clock=.09 if blink else 1.
	h.update_face(0)
	for mesh in h.face_meshes:
		for index in mesh.get_blend_shape_count():
			var key := String(mesh.mesh.get_blend_shape_name(index))
			var expected := 1. if blink and key=="blink" else float(expression.get(key,0.))
			require(absf(mesh.get_blend_shape_value(index)-expected)<.001,"face "+key)

func interfaces() -> void:
	var sk := candidate.skeleton
	var orig := original.skeleton
	var rest_error := 0.
	require(sk.get_bone_count()==163,"joint count")
	for i in sk.get_bone_count():
		var j := orig.find_bone(sk.get_bone_name(i))
		require(j>=0,"missing joint "+sk.get_bone_name(i))
		if j<0: continue
		var parent := sk.get_bone_parent(i)
		var old_parent := orig.get_bone_parent(j)
		require(parent==-1 and old_parent==-1 or parent>=0 and old_parent>=0 and sk.get_bone_name(parent)==orig.get_bone_name(old_parent),"parent")
		var a := sk.get_bone_rest(i)
		var b := orig.get_bone_rest(j)
		rest_error=maxf(rest_error,a.origin.distance_to(b.origin))
		require(a.is_equal_approx(b),"rest "+sk.get_bone_name(i))
	var sole := INF
	var crown := -INF
	for part in candidate.get_node("Model").find_children("*","MeshInstance3D",true,false):
		var bounds: AABB=part.mesh.get_aabb()
		sole=minf(sole,bounds.position.y)
		crown=maxf(crown,bounds.end.y)
	stats.rest_height_m=crown-sole
	stats.shoulder_joint_span_m=sk.get_bone_global_rest(sk.find_bone("upperarm01.L")).origin.distance_to(sk.get_bone_global_rest(sk.find_bone("upperarm01.R")).origin)
	require(absf(stats.rest_height_m-1.78)<.003,"standing height on imported mesh")
	stats.bones=sk.get_bone_count()
	stats.max_rest_error_m=rest_error
	var lib: AnimationLibrary=load("res://assets/animations/cast/protagonist.res")
	for clip in ["idle","walk","run","talk"]:
		require(VERIFY.matches_authored(candidate.animation.get_animation(clip),lib,clip),"source "+clip)
	var sample_path := candidate.animation.get_animation("walk").track_get_path(0)
	require(candidate.get_node_or_null(NodePath(str(sample_path).get_slice(":",0)))==sk,"authored tracks must resolve to candidate")
	var body: MeshInstance3D=candidate.find_children("body","MeshInstance3D",true,false)[0]
	var ref_body: MeshInstance3D=original.find_children("body","MeshInstance3D",true,false)[0]
	var shape_names := []
	for i in ref_body.get_blend_shape_count():
		var key := String(ref_body.mesh.get_blend_shape_name(i))
		require(body.find_blend_shape_by_name(key)>=0,key)
		shape_names.append(key)
		facial(candidate,{key:1.0})
		facial(candidate,{})
	stats.shapes=shape_names
	var tester=CONTACT.new()
	stats.palms={}
	for side in ["L","R"]:
		var samples: Array=tester.skin_samples(candidate,side)
		var rest := sk.get_bone_global_rest(sk.find_bone("wrist."+side))
		var contact: Vector3=(rest*candidate.contacts.palms[side]).origin
		var coords: PackedVector3Array=body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var nearest := INF
		for v in coords: nearest=minf(nearest,v.distance_to(contact))
		var target := candidate.contacts.palm(side)
		target.origin+=candidate.global_basis*Vector3(0,.025,.018)
		candidate.contacts.reach(side,target)
		var residual := candidate.contacts.palm(side).origin.distance_to(target.origin)
		var driven_surface: float=tester.surface_distance(candidate,samples,candidate.contacts.palm(side).origin)
		require(driven_surface<.003 and samples.size()>0 and nearest<.0001 and residual<.01,"palm skin and IK "+side+" "+str([nearest,residual]))
		stats.palms[side]={"nearby_vertices":samples.size(),"rest_surface_error_m":nearest,"reach_error_m":residual,"posed_surface_error_m":driven_surface}
	tester.free()
	require(candidate.grip.get_parent().bone_name=="wrist.R","grip")
	sk.reset_bone_poses()

# Evaluate actual rear trouser vertices inside the office seat footprint.
func seat_clearance() -> float:
	var pants: MeshInstance3D=candidate.find_children("Charcoal_twill","MeshInstance3D",true,false)[0]
	var a := pants.mesh.surface_get_arrays(0)
	var tr: Array[Transform3D]=[]
	for i in pants.skin.get_bind_count():
		var id := candidate.skeleton.find_bone(pants.skin.get_bind_name(i))
		tr.append(candidate.skeleton.get_bone_global_pose(id)*pants.skin.get_bind_pose(i))
	var lowest := INF
	for v in a[Mesh.ARRAY_VERTEX].size():
		var p: Vector3=a[Mesh.ARRAY_VERTEX][v]
		if p.y<.73 or p.y>.96 or p.z>-.025: continue
		var posed := Vector3.ZERO
		for k in 4:
			posed+=(tr[a[Mesh.ARRAY_BONES][4*v+k]]*p)*a[Mesh.ARRAY_WEIGHTS][4*v+k]
		if absf(posed.x)<.28 and absf(posed.z)<.25: lowest=minf(lowest,posed.y)
	return lowest

# Probe the visible cushion below both sit bones, independently of its simpler collision box.
func cushion_height() -> float:
	var chair: Node3D=furnishing.get_node("WaitingChair")
	var hits: Array[float]=[]
	for dx in [-.078,.078]:
		var high := -INF
		var origin := Vector3(dx,.89,.085)
		for part in chair.find_children("*","MeshInstance3D",true,false):
			var tris: PackedVector3Array=part.mesh.get_faces()
			var transform: Transform3D=chair.global_transform.affine_inverse()*part.global_transform
			for i in range(0,tris.size(),3):
				var hit=Geometry3D.ray_intersects_triangle(origin,Vector3.DOWN,transform*tris[i],transform*tris[i+1],transform*tris[i+2])
				if hit!=null: high=maxf(high,hit.y)
		hits.append(high)
	return (hits[0]+hits[1])*.5

func type_at_keyboard(t: float) -> void:
	for side in ["L","R"]:
		var target := candidate.contacts.palm(side)
		var px := .12 if side=="L" else -.12
		var motion := sin(t*TAU*2+(0. if side=="L" else PI))
		target.origin=candidate.skeleton.to_global(Vector3(px,.793+.004*motion-candidate.seated_offset.y-lift,.45+.010*motion))
		candidate.contacts.reach(side,target)

var lift := 0.
func plant_seated_feet() -> void:
	for side in ["L","R"]:
		var sk := candidate.skeleton
		var hip := sk.get_bone_global_rest(sk.find_bone("upperleg01."+side)).origin
		var knee := sk.get_bone_global_rest(sk.find_bone("lowerleg01."+side)).origin
		var ankle := sk.get_bone_global_rest(sk.find_bone("foot."+side)).origin
		var upper := Vector2(knee.y-hip.y,knee.z-hip.z)
		var lower := Vector2(ankle.y-knee.y,ankle.z-knee.z)
		var angles := candidate.solve_leg(upper,lower,.53+lift-ankle.y,upper.length())
		var i := 0
		for joint in ["upperleg01.","lowerleg01.","foot."]:
			sk.set_bone_pose_rotation(sk.find_bone(joint+side),Quaternion(Vector3.RIGHT,angles[i]))
			i+=1

func fit_chair() -> void:
	play(candidate,"sit",.48)
	var top := cushion_height()
	require(top>.38 and top<.55,"visible chair height "+str(top))
	var original_clearance := seat_clearance()+candidate.seated_offset.y-top
	for i in 7:
		plant_seated_feet()
		lift+=top-.002-(seat_clearance()+candidate.seated_offset.y+lift)
	plant_seated_feet()
	var actual := seat_clearance()+candidate.seated_offset.y+lift
	require(absf(actual-top)<.005,"visible trouser/seat "+str(actual))
	stats.chair={"seat_top_m":top,"stock_clearance_m":original_clearance,"lift_m":lift,"posed_trouser_m":actual}

func collect(clip: String) -> void:
	var duration := candidate.animation.get_animation(clip).length
	var frames := []
	for f in 25:
		play(candidate,clip,duration*(f+.29)/25.)
		var transforms := {}
		for i in candidate.skeleton.get_bone_count():
			var t := candidate.skeleton.get_bone_global_pose(i)*candidate.skeleton.get_bone_global_rest(i).affine_inverse()
			transforms[candidate.skeleton.get_bone_name(i)]=[t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x,t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y,t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z]
		frames.append(transforms)
	poses[clip]=frames
	play(candidate,clip,.06)
	var early := bone_origin(candidate,"wrist.R")
	play(candidate,clip,.43)
	var motion := bone_origin(candidate,"wrist.R").distance_to(early)
	if clip=="walk" or clip=="idle": require(motion>.0001,"live wrist "+clip)
	stats[clip]={"wrist_travel_m":motion}
	if clip in ["sit","work"]:
		var hip := (bone_origin(candidate,"upperleg01.L")+candidate.seated_offset).y
		var ankle := (bone_origin(candidate,"foot.L")+candidate.seated_offset).y
		hip+=lift
		ankle+=lift
		require(absf(hip-(.53+lift))<.005 and absf(ankle-.07045)<.012,"seat hip/ankle")
		stats[clip].hip_m=hip
		stats[clip].ankle_m=ankle

func camera_frame(size_m: float, at: Vector3, angle: float=0.) -> Image:
	camera.size=size_m
	camera.global_position=at+Vector3(sin(angle)*4.4,.03,cos(angle)*4.4)
	camera.look_at(at)
	camera.make_current()
	for f in 4: await process_frame
	RenderingServer.force_draw(false)
	var frame := viewport.get_texture().get_image()
	frame.convert(Image.FORMAT_RGB8)
	return frame

func save_strip(frames: Array, filename: String) -> void:
	var dims: Vector2i=frames[0].get_size()
	var img := Image.create_empty(dims.x*frames.size(),dims.y,false,Image.FORMAT_RGB8)
	for i in frames.size(): img.blit_rect(frames[i],Rect2i(Vector2i.ZERO,dims),Vector2i(i*dims.x,0))
	write_png(img,filename)

func pictures() -> void:
	var center := Vector3(FLOOR_MARK.x,0,FLOOR_MARK.z)
	var frames := []
	viewport.size=Vector2i(1120,1380)
	for yaw in [0.,.52]:
		original.global_position=center+Vector3.LEFT*.36
		candidate.global_position=center+Vector3.RIGHT*.36
		for h in [original,candidate]:
			h.rotation.y=PI+yaw
			play(h,"idle",.38)
			facial(h,{})
		frames.append(await camera_frame(2.04,center+Vector3.UP*.91))
	save_strip(frames,"godot_compare_full.png")
	frames.clear()
	viewport.size=Vector2i(1024,920)
	for expression in [{},{"mouth_open":.86,"brow_raise":.56},{"blink":1.}]:
		for h in [original,candidate]:
			h.global_position=center+Vector3.RIGHT*(.137 if h==candidate else -.137)
			h.rotation.y=PI
			play(h,"talk" if expression.has("mouth_open") else "idle",.38)
			facial(h,expression,expression.has("blink"))
		frames.append(await camera_frame(.53,center+Vector3.UP*1.586))
	save_strip(frames,"godot_compare_face.png")
	original.hide()
	facial(candidate,{})
	frames.clear()
	viewport.size=Vector2i(810,1240)
	for clip in ["idle","walk","sit","work"]:
		var seated: bool=clip in ["sit","work"]
		var yaw := .50 if seated else .84 if clip=="walk" else .32
		furnishing.visible=seated
		furnishing.rotation.y=PI+yaw
		furnishing.position=center
		furnishing.get_node("Table").visible=clip=="work"
		candidate.global_position=center+(candidate.seated_offset+Vector3.UP*lift if seated else Vector3.ZERO)
		candidate.rotation.y=PI+yaw
		play(candidate,clip,.445 if clip=="walk" else .48)
		frames.append(await camera_frame(1.96 if not seated else 1.84,center+Vector3.UP*(.90 if not seated else .79)+(Vector3(.09,0,.08) if seated else Vector3.ZERO),-.24 if seated else 0.))
	save_strip(frames,"godot_motion_poses.png")

func run() -> void:
	output_dir=DIR
	viewport=SubViewport.new()
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d=Viewport.MSAA_2X
	root.add_child(viewport)
	game=load("res://scenes/main.tscn").instantiate()
	viewport.add_child(game)
	for f in 10: await physics_frame
	require(not game.persistence_enabled and game.payroll.minute/60%24==9,"isolated 09:00 scene")
	for canvas in game.find_children("*","CanvasLayer",true,false): canvas.hide()
	original=game.player.visual
	original.reparent(game)
	game.process_mode=Node.PROCESS_MODE_DISABLED
	original.animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if not configure(): quit(2);return
	camera=Camera3D.new()
	game.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	furnishing=Node3D.new()
	game.add_child(furnishing)
	var chair: Node3D=preload("res://scenes/props/waiting_chair.tscn").instantiate()
	furnishing.add_child(chair)
	chair.rotation.y=PI
	chair.position.z=.12
	var table := Node3D.new()
	table.name="Table"
	furnishing.add_child(table)
	Shapes.box(table,Vector3(1.05,.055,.52),Vector3(0,.73,-.61),Color("968067"))
	for x in [-.46,.46]:
		for z in [-.83,-.40]:
			Shapes.box(table,Vector3(.045,.70,.045),Vector3(x,.35,z),Color("505557"))
	Shapes.box(table,Vector3(.43,.018,.15),Vector3(0,.771,-.45),Color("333941"))
	furnishing.hide()
	interfaces()
	fit_chair()
	for clip in ["idle","walk","sit","work"]: collect(clip)
	stats.engine=Engine.get_version_info().string
	stats.minute=game.payroll.minute
	stats.seated_offset_m=candidate.seated_offset.y
	stats.sha256=FileAccess.get_sha256(FILE)
	if errors==0 and DisplayServer.get_name()!="headless": await pictures()
	stats.failures=errors
	for pair in [["motion_samples.json",poses],["godot_review.json",stats]]:
		var file := FileAccess.open(DIR.path_join(pair[0]),FileAccess.WRITE)
		file.store_string(JSON.stringify(pair[1],"",true,true))
		file.close()
	print("RIGGED_GODOT_REVIEW ",stats)
	viewport.queue_free()
	for f in 4: await process_frame
	quit(errors)
