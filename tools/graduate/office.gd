extends "res://tests/review_live_protagonist.gd"
## Same recruitment, assigned workstation, sofa and street checks as the live
## protagonist. Substitute an in-memory model only inside the isolated test.

const SamplePose = preload("res://tools/graduate/sample_pose.gd")

var controls: SamplePose
var loaded := false
var cycles := false
var folds: Array[MeshInstance3D] = []
var directory := "res://build/graduate-20261230-run/game"
var file := "res://production/characters/graduate/graduate-v3.glb"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	cycles="--motion-cycles" in args
	if "--sample-motion" in args:
		push_error("Use motions.gd to sample the graduate without writing the production capture.")
		quit(1)
		return
	if not ("--no-mouse-capture" in args and "--isolated-startup" in args):
		push_error("Use --isolated-startup --no-mouse-capture")
		quit(1)
		return
	for arg in args:
		if arg.begins_with("--model="): file=arg.trim_prefix("--model=")
		if arg.begins_with("--output="): directory=arg.trim_prefix("--output=")
	keep_background()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	super._initialize()

func keep_background() -> void:
	if DisplayServer.get_name()=="headless": return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	root.set_flag(Window.FLAG_NO_FOCUS,true)
	root.mode=Window.MODE_MINIMIZED
	root.set_disable_input(true)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func run() -> void:
	# The platform may have applied startup window flags after _initialize.
	keep_background()
	await super.run()
	folds.clear()
	HumanVisual.clear_cache()

func check(ok: bool, detail: String) -> void:
	super.check(ok,detail)
	# A missing desk also invalidates the following keyboard queries in the base test.
	if not ok: quit(1)

func frames(count: int) -> void:
	if not loaded:
		# The player polls Input even when the window ignores events. Keep
		# scripted action_press("forward") for the street walk in the base test.
		for action in ["left","right","forward","back","jump","run"]:
			InputMap.action_erase_events(action)
			Input.action_release(action)
	await super.frames(count)
	if loaded: return
	var background := root.mode==Window.MODE_MINIMIZED and root.get_flag(Window.FLAG_NO_FOCUS) and not root.has_focus()
	var pointer_free := root.is_input_disabled() and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE
	print("CAPTURE_BACKGROUND minimized_unfocused=",background," pointer_free=",pointer_free)
	check(background and pointer_free,"Background window and pointer state")
	if not background or not pointer_free: return
	loaded=true
	var human: HumanVisual = game.player.visual
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	if doc.append_from_file(file,state,16)!=OK:
		push_error("Cannot parse "+file)
		quit(1)
		return
	var model := doc.generate_scene(state)
	var old := human.get_node("Model")
	var attachment := human.grip.get_parent()
	attachment.get_parent().remove_child(attachment)
	human.remove_child(old)
	model.name="Model"
	model.transform=old.transform
	human.add_child(model)
	human.skeleton=model.find_children("*","Skeleton3D",true,false)[0]
	human.skeleton.add_child(attachment)
	human.face_meshes.clear()
	var filtered := {}
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var mat := mesh.mesh.surface_get_material(0) as StandardMaterial3D
		if mat and mat.albedo_texture and not filtered.has(mat):
			# Runtime GLB parsing bypasses the editor's texture import. Without
			# mipmaps the fine strands and weave flicker in the game camera.
			var image := mat.albedo_texture.get_image()
			if not image.has_mipmaps() and image.generate_mipmaps()==OK:
				mat.albedo_texture=ImageTexture.create_from_image(image)
			if mat.normal_texture:
				var detail := mat.normal_texture.get_image()
				if not detail.has_mipmaps() and detail.generate_mipmaps(true)==OK:
					mat.normal_texture=ImageTexture.create_from_image(detail)
			if mat.roughness_texture:
				var finish := mat.roughness_texture.get_image()
				if not finish.has_mipmaps() and finish.generate_mipmaps()==OK:
					mat.roughness_texture=ImageTexture.create_from_image(finish)
			mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if mesh.name=="Soft fringe":
				mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color=Color(mat.albedo_color,.735)
				mat.normal_scale=.38
				mat.metallic_specular=.138
				mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				mat.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
				mat.alpha_scissor_threshold=.365
				mat.alpha_antialiasing_edge=.16
			if mesh.name=="Face":
				# Soften the transition into shadow at grazing angles without
				# changing the environment or adding a camera light.
				mat.diffuse_mode=BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
				mat.albedo_color*=Color(1.081,1.085,1.094,1.)
				mat.normal_scale=.42
				mat.metallic_specular=.30
				mat.subsurf_scatter_enabled=RenderingServer.get_current_rendering_method()=="forward_plus"
				mat.subsurf_scatter_strength=.109
			elif mesh.name=="Eyes":
				# In the shadow of the upper lid the street light contributes
				# almost no specular response. Keep a faint reflected sky
				# confined to the iris texture, including its catchlight.
				mat.emission_enabled=true
				mat.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
				mat.emission=Color(1.,.97,.94)
				mat.emission_texture=mat.albedo_texture
				mat.emission_energy_multiplier=.274
				mat.roughness=.275
				mat.metallic_specular=.22
			elif String(mesh.name).begins_with("Short hair"):
				mat.albedo_color*=Color(1.20,1.20,1.22,1.)
				mat.metallic_specular=.20
				mat.normal_scale=.42
				mat.rim_enabled=true
				mat.rim=.084
				mat.rim_tint=.78
			filtered[mat]=true
		# Let the fine strands blend over the clipped base. A depth pre-pass
		# over the dense cards exposes background colours at the part.
		if mesh.name=="Fine hair":
			mat.albedo_color=Color(mat.albedo_color,.497)
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh.name in ["teeth_base","tongue01","Mouth"]:
			mat.metallic_specular=.025
		if mesh.get_blend_shape_count()==0: continue
		# The game fits the feet and pelvis to each real seat. The GLB-only
		# 460 mm reference correction would intersect the higher office chair.
		if mesh.find_blend_shape_by_name("seated_support")>=0: continue
		if mesh.find_blend_shape_by_name("seated_fold")>=0:
			check(mesh.find_blend_shape_by_name("low_seat")==1,"Sofa shape "+str(mesh.name))
			folds.append(mesh)
		else: human.face_meshes.append(mesh)
	check(folds.size()==11,"Seated shirt panels")
	controls=SamplePose.new(human)
	controls.player=game.player
	human.contacts=controls
	human.grip.transform=human.contacts.palms.R
	human.animation.clear_caches()
	human.animation.mixer_applied.connect(update_hems)
	old.free()
	print("IN_MEMORY_GRADUATE ",FileAccess.get_sha256(file)," seat_panels=",folds.size())

func update_hems() -> void:
	var seated: bool = game.player.seated
	var home := controls.at_home()
	var human: HumanVisual=game.player.visual
	controls.align_upper_body(human.current)
	if not seated and human.animation.current_animation_length>0:
		var phase := human.animation.current_animation_position/human.animation.current_animation_length
		controls.stride(human.current,phase)
		if human.current in ["idle","walk","run"]:
			controls.relaxed_hands(human.current,phase)
	if home and controls.floor_lift==0.:
		var room: Node3D=game.home.room
		for surface: MeshInstance3D in room.get_children().filter(func(node): return node is MeshInstance3D):
			if surface.mesh is BoxMesh and surface.mesh.size.is_equal_approx(Vector3(4.3,.012,3.8)):
				var top := surface.to_global(surface.get_aabb().end).y
				controls.fit_rug(top-game.player.global_position.y)
				break
	elif not seated:
		controls.floor_lift=0.
	for mesh in folds:
		mesh.set_blend_shape_value(0,1. if seated and not home else 0.)
		mesh.set_blend_shape_value(1,1. if home else 0.)

func shot(filename: String,target: Vector3,offset: Vector3,fov: float) -> void:
	if filename=="02_home_sofa.png":
		var sk: Skeleton3D=game.player.visual.skeleton
		check(controls.floor_lift>0.,"Home carpet found")
		for side in ["L","R"]:
			var foot := sk.find_bone("foot."+side)
			var ankle := sk.get_bone_global_rest(foot).origin
			var sole := sk.get_bone_global_pose(foot)*(Vector3.DOWN*ankle.y)
			var gap: float = sk.to_global(sole).y-game.player.global_position.y-controls.floor_lift
			print("SOLE_RUG ",side," carpet=",controls.floor_lift," gap_mm=",gap*1000.)
			check(absf(gap)<.002,"Sofa shoes rest on carpet "+side)
	if filename=="04_closeup_talk.png":
		# Keep the whole chin in frame while the player turns toward the resident.
		target=game.player.visual.face_position()-Vector3.UP*.066
		offset=offset.normalized()*1.12
		fov=30.
	camera.global_position=target+offset
	camera.fov=fov
	camera.look_at(target)
	camera.make_current()
	await process_frame
	# A minimized window may skip draws while physics continues. A zero timer
	# runs after the mixer. Deferring directly from process_frame can capture
	# the previous pose. Finish the draw before another physics step.
	var tick := Engine.get_physics_frames()
	await create_timer(0.0).timeout
	RenderingServer.force_draw.call_deferred(false)
	await RenderingServer.frame_post_draw
	check(Engine.get_physics_frames()==tick,"Pose advanced during "+filename)
	if filename=="03_street_walk.png": check(game.player.visual.current=="walk","Walking at readback")
	if filename=="06_street_run.png": check(game.player.visual.current=="run","Running at readback")
	var im := view.get_texture().get_image()
	check(im.save_png(directory.path_join(filename))==OK,"Write "+filename)
	print("GRADUATE_FRAME ",filename," state=",game.player.visual.current)
	if cycles or "--surfaces" in OS.get_cmdline_user_args():
		capture_fit(filename.left(2))

# Optional input for audit.py --live. Save the same posed vertices as the shot,
# including active morphs. Positions are player-relative, in world axes (Y up).
func capture_fit(frame: String) -> void:
	var path := directory.path_join("geometry")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	var human: HumanVisual=game.player.visual
	var sk := human.skeleton
	var space := sk.global_transform
	space.origin-=game.player.global_position
	var panels := ["body","Charcoal_twill","Jersey","Oxford","Sleeves","Rolled cuffs","Face","Collar","Jersey neckline"]
	for name in panels:
		var part: MeshInstance3D=human.get_node("Model").find_child(name,true,false)
		var bones: Array[Transform3D]=[]
		for i in part.skin.get_bind_count():
			var id := sk.find_bone(part.skin.get_bind_name(i))
			bones.append(space*sk.get_bone_global_pose(id)*part.skin.get_bind_pose(i))
		var data := part.mesh.surface_get_arrays(0)
		var rest: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
		var points := rest.duplicate()
		var indices: PackedInt32Array=data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array=data[Mesh.ARRAY_WEIGHTS]
		var shapes := part.mesh.surface_get_blend_shape_arrays(0)
		for k in part.get_blend_shape_count():
			var weight := part.get_blend_shape_value(k)
			if is_zero_approx(weight): continue
			var shape: PackedVector3Array=shapes[k][Mesh.ARRAY_VERTEX]
			var absolute: bool = part.mesh.blend_shape_mode==Mesh.BLEND_SHAPE_MODE_NORMALIZED
			for i in points.size():
				points[i]+=weight*(shape[i]-rest[i] if absolute else shape[i])
		for i in points.size():
			var pos := Vector3.ZERO
			for k in 4:
				var j := i*4+k
				if weights[j]>0.: pos+=weights[j]*(bones[indices[j]]*points[i])
			points[i]=pos
		var output := FileAccess.open(path.path_join(frame+"-"+name+".dat"),FileAccess.WRITE)
		if output==null:
			check(false,"Write live surface "+name)
			return
		output.store_32(points.size())
		output.store_buffer(rest.to_byte_array())
		output.store_buffer(points.to_byte_array())
		output.store_buffer(data[Mesh.ARRAY_INDEX].to_byte_array())
		output.close()
		if name=="Charcoal_twill" and frame=="02" and controls.at_home():
			sofa_support(points)

func sofa_support(pants: PackedVector3Array) -> void:
	var sofa: StaticBody3D=game.home.room.sofa
	var gaps := []
	for part: MeshInstance3D in sofa.find_children("*","MeshInstance3D",true,false):
		if not (part.mesh is BoxMesh and part.mesh.size.is_equal_approx(Vector3(1.34,.115,.88))): continue
		var box := part.global_transform*part.get_aabb()
		box.position-=game.player.global_position
		var gap := INF
		for p in pants:
			if p.x>box.position.x and p.x<box.end.x and p.z>box.position.z and p.z<box.end.z:
				gap=minf(gap,p.y-box.end.y)
		gaps.append(gap*1000.)
		check(gap>-.015 and gap<.025,"Trousers on the actual sofa cushion")
	check(gaps.size()==2,"Both sofa cushions present")
	print("SOFA_SUPPORT signed_mm=",JSON.stringify(gaps))

# Keep the five normal captures on their original timeline. An opt-in
# second run checks the mixer after each seat, including unkeyed joints
# that retain corrections between clips but start at rest in the GLB.
func capture_cycle(clip: String) -> void:
	var human: HumanVisual=game.player.visual
	await frames(15) # clear the 0.20 s animation blend at 60 Hz
	var previous := -1.
	var elapsed := 0.
	var phases: Array[float] = []
	var stride_points := []
	for tick in 540:
		await physics_frame
		if human.current!=clip:
			check(false,"Expected "+clip+", got "+human.current)
			return
		var phase := human.animation.current_animation_position/human.animation.current_animation_length
		if previous>=0.: elapsed+=fposmod(phase-previous,1.)
		previous=phase
		if elapsed*30.>=phases.size():
			capture_fit("%s%03d"%[clip,phases.size()])
			phases.append(phase)
			if clip=="run": stride_points.append(run_joints(human.skeleton))
		if elapsed>=1.: break
	check(elapsed>=1. and phases.size()>=30,"Full animation cycle for "+clip)
	var file_out := FileAccess.open(directory.path_join(clip+".json"),FileAccess.WRITE)
	if file_out==null:
		check(false,"Write animation times for "+clip)
		return
	var timing := {"cycle":elapsed,"phases":phases}
	if clip=="run":
		timing["joints"]=stride_points
		timing["seconds"]=human.animation.current_animation_length / human.animation.get_playing_speed()
		check(is_equal_approx(timing.seconds*game.player.run_speed,SamplePose.RUN_SPEED),"Run speed matches stride")
	file_out.store_string(JSON.stringify(timing,"\t"))
	file_out.close()
	print("GRADUATE_CYCLE ",clip," frames=",phases.size()," loops=",elapsed)

# Keep joint locations in skeleton space so a camera turn cannot be
# mistaken for a change in the runner's form.
func run_joints(sk: Skeleton3D) -> Array:
	var points := []
	for side in [".L",".R"]:
		for joint in ["upperleg01","lowerleg01","foot","upperarm01","lowerarm01","wrist"]:
			var p := sk.get_bone_global_pose(sk.find_bone(joint+side)).origin
			points.append([p.x,p.y,p.z])
	return points

func sample(clip: String, _stride: int) -> void:
	if cycles:
		var start: Vector3=game.player.position
		await capture_cycle(clip)
		if clip=="walk":
			# Return to the street conversation mark after each stride.
			game.player.position=start
			Input.action_press("run")
			await capture_cycle("run")
			game.player.position=start
			await shot("06_street_run.png",start+Vector3.UP*.88,Vector3(-1.9,.15,-2.57),39)
			Input.action_release("run")
			game.player.position=start
	if clip!="work": return
	var board: OfficeProp=game.player.desk_keyboard
	var human: HumanVisual=game.player.visual
	var keys: MultiMeshInstance3D=board.find_children("*","MultiMeshInstance3D",true,false)[0]
	var set_of_keys := keys.multimesh
	var key := set_of_keys.mesh as BoxMesh
	var half := .5*key.size
	var centers := PackedVector3Array()
	for i in set_of_keys.instance_count:
		centers.append(set_of_keys.get_instance_transform(i).origin)
	var body: MeshInstance3D=human.get_node("Model").find_child("body",true,false)
	var sk := human.skeleton
	var arrays := body.mesh.surface_get_arrays(0)
	var v: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var bone: PackedInt32Array=arrays[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
	var indices := PackedInt32Array()
	var labels := PackedStringArray()
	for i in body.skin.get_bind_count():
		var joint:=String(body.skin.get_bind_name(i))
		indices.append(sk.find_bone(joint))
		labels.append(joint.right(1)+joint.substr(6,1) if "-3." in joint and joint.begins_with("finger") else "other")
	var phases := []
	var last := -1.
	var elapsed := 0.
	var least := {}
	# Sample a full mixer cycle, not a posed frame. Use the visible box tops,
	# excluding gaps between adjacent keys. All units in the report are mm.
	for frame in 128:
		await physics_frame
		var phase := human.animation.current_animation_position/human.animation.current_animation_length
		if last>=0.: elapsed+=fposmod(phase-last,1.)
		last=phase
		var to_keys := keys.global_transform.affine_inverse()*sk.global_transform
		var poses: Array[Transform3D]=[]
		for k in indices.size():
			poses.append(to_keys*sk.get_bone_global_pose(indices[k])*body.skin.get_bind_pose(k))
		var row := {}
		for i in v.size():
			var p := Vector3.ZERO
			for k in 4:
				var j:=i*4+k
				if w[j]>0: p+=(poses[bone[j]]*v[i])*w[j]
			if p.y>.12: continue
			for center in centers:
				if absf(center.x-p.x)>half.x or absf(center.z-p.z)>half.z: continue
				var gap := (p.y-center.y-half.y)*1000.
				var label := labels[bone[i*4]]
				row[label]=minf(row.get(label,INF),gap)
				least[label]=minf(least.get(label,INF),gap)
				break
		phases.append({"phase":phase,"gaps_mm":row})
		if elapsed>=.999: break
	check(elapsed>=.999 and phases.size()>=24,"Full keyboard motion")
	for label in least:
		check(least[label]>=-.2,"Keyboard penetration "+label)
	for side in ["L","R"]:
		for digit in ["2","3","4"]:
			check(least.get(side+digit,INF)<1.5,"Typing fingertip over keys "+side+digit)
	print("KEYBOARD_FIT frames=",phases.size()," keys=",centers.size()," cycle=",elapsed," nearest_mm=",JSON.stringify(least))
	var out := FileAccess.open(directory.path_join("keyboard.json"),FileAccess.WRITE)
	if out==null:
		check(false,"Write keyboard measurements")
		return
	out.store_string(JSON.stringify({"keys":centers.size(),"cycle":elapsed,"nearest_mm":least,"frames":phases},"\t"))
	out.close()
	await shot("05_keyboard.png",board.global_position,board.global_basis*Vector3(.51,.26,-.24),31.)
	# Let the subsequent sofa shot settle past the automatic blink.
	await frames(11)
