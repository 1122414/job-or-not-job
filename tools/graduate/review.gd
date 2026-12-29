extends SceneTree
## In-engine sample only. Does not change resource imports, the cast or its action library.
const CLIPS := ["idle","walk","run"]
const SHAPES := ["blink","brow_raise","brow_lower","mouth_open"]
var failed := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failed+=1
		push_error(message)

func hand_edges(mesh: MeshInstance3D) -> Array:
	var a := mesh.mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var hand := {}
	for i in mesh.skin.get_bind_count():
		var key := String(mesh.skin.get_bind_name(i))
		if key.begins_with("finger") or key.begins_with("metacarpal") or key.begins_with("wrist."):
			hand[i]=true
	var which := {}
	var source: Array[int] = []
	for i in p.size():
		var total := 0.
		for k in 4:
			if hand.has(a[Mesh.ARRAY_BONES][i*4+k]):
				total+=a[Mesh.ARRAY_WEIGHTS][i*4+k]
		if total>.5:
			which[i]=source.size()
			source.append(i)
	var edges := {}
	for j in range(0,ix.size(),3):
		for k in 3:
			var u := ix[j+k]
			var v := ix[j+(k+1)%3]
			if not which.has(u) or not which.has(v): continue
			var length := p[u].distance_to(p[v])
			if length<.001: continue
			edges[Vector2i(which[mini(u,v)],which[maxi(u,v)])]=length
	return [a,source,edges]

func sample(label: String, player: AnimationPlayer, sk: Skeleton3D, body: MeshInstance3D, clips: Array) -> void:
	var data := hand_edges(body)
	var a: Array = data[0]
	var source: Array = data[1]
	var edges: Dictionary = data[2]
	check(edges.size()>2000,"Both hands contain a useful edge sample")
	var binds: Array[int] = []
	for j in body.skin.get_bind_count():
		var i := sk.find_bone(body.skin.get_bind_name(j))
		if i<0:
			check(false,"Unmapped bind "+str(body.skin.get_bind_name(j)))
			return
		binds.append(i)
	var points := PackedVector3Array()
	points.resize(source.size())
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in clips:
		if not player.has_animation(clip):
			check(false,"Missing "+clip)
			continue
		var worst := 0.
		var phase := 0.
		var high := 0
		var before := 0.
		var after := 0.
		var joint_start := Vector3.ZERO
		var travel := 0.
		var wrist := sk.find_bone("wrist.R")
		player.stop()
		sk.reset_bone_poses()
		player.play(clip,0.)
		for index in 25:
			var t := float(index)/24. if index<24 else .31 if clip=="idle" else .24
			player.seek(player.get_animation(clip).length*t,true)
			player.advance(0)
			sk.force_update_all_bone_transforms()
			if clip=="Portrait" and index in [0,12]:
				# In the reference pose both eyes turn in the same direction.
				# Inspect their local rotations, separately from the head tilt.
				var left := sk.get_bone_pose_rotation(sk.find_bone("eye.L"))
				var right := sk.get_bone_pose_rotation(sk.find_bone("eye.R"))
				var tilt := sk.get_bone_pose_rotation(sk.find_bone("head")).get_euler().z
				var yaw := left.get_euler().y
				check(left.angle_to(right)<.01,"Both eyes track together")
				if index==0:
					check(absf(yaw)<.02 and absf(tilt)<.02,"Portrait starts facing forward")
				else:
					check(yaw>.14 and tilt>.09,"Portrait turns toward the reference camera")
				print("GAZE phase=",t," eye_yaw=",yaw," head_tilt=",tilt)
			var wrist_pos := sk.get_bone_global_pose(wrist).origin
			if index==0: joint_start=wrist_pos
			travel=maxf(travel,joint_start.distance_to(wrist_pos))
			var poses: Array[Transform3D] = []
			for k in binds.size():
				poses.append(sk.get_bone_global_pose(binds[k])*body.skin.get_bind_pose(k))
			for j in source.size():
				var i: int = source[j]
				var pos := Vector3.ZERO
				for k in 4:
					var slot := 4*i+k
					pos+=(poses[a[Mesh.ARRAY_BONES][slot]]*a[Mesh.ARRAY_VERTEX][i])*a[Mesh.ARRAY_WEIGHTS][slot]
				points[j]=pos
			var stretches := 0
			for edge: Vector2i in edges:
				var d := points[edge.x].distance_to(points[edge.y])
				var ratio: float = d/edges[edge]
				if ratio>worst:
					worst=ratio
					phase=t
					before=edges[edge]
					after=d
				if ratio>2.: stretches+=1
			high=maxi(high,stretches)
		print("HAND ",label," ",clip," phases=25 edges=",edges.size()," max_ratio=%.4f at=%.4f mm=%.3f->%.3f over2x=%d wrist_mm=%.1f"%[worst,phase,before*1000,after*1000,high,travel*1000])
		if clip in ["walk","run"]:
			check(travel>.075,"The sampled wrist must really swing")
		if label!="shipped":
			check(worst<2.,"Stretched hand edge in "+label+" / "+clip)
	player.stop()
	sk.reset_bone_poses()

func run() -> void:
	var file := "res://production/characters/graduate/graduate-v3.glb"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--model="): file=arg.trim_prefix("--model=")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var error := doc.append_from_file(file,state,16)
	if error!=OK:
		push_error("Cannot parse "+file+" ("+error_string(error)+")")
		quit(1)
		return
	var model := doc.generate_scene(state)
	var hero := HumanVisual.new()
	hero.cast_id="protagonist"
	root.add_child(hero)
	hero.set_process(false)
	var old := hero.get_node("Model")
	var source := hero.skeleton
	sample("shipped",hero.animation,source,old.find_child("body",true,false),CLIPS)
	var sk: Skeleton3D = model.find_children("*","Skeleton3D",true,false)[0]
	check(sk.get_bone_count()==163 and source.get_bone_count()==163,"Skeleton count")
	for i in source.get_bone_count():
		var joint := source.get_bone_name(i)
		var id := sk.find_bone(joint)
		check(id>=0 and sk.get_bone_rest(id).is_equal_approx(source.get_bone_rest(i)),"Rest pose "+joint)
		if id>=0 and source.get_bone_parent(i)>=0:
			check(sk.get_bone_parent(id)==sk.find_bone(source.get_bone_name(source.get_bone_parent(i))),"Parent "+joint)
	hero.remove_child(old)
	model.name="Model"
	hero.add_child(model)
	hero.skeleton=sk
	hero.contacts=HandContact.new(hero)
	hero.face_meshes.clear()
	hero.animation.clear_caches()
	old.free()
	var body: MeshInstance3D = model.find_child("body",true,false)
	var face: MeshInstance3D = model.find_child("Face",true,false)
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not mesh.get_blend_shape_count(): continue
		if String(mesh.mesh.get_blend_shape_name(0)) in SHAPES: hero.face_meshes.append(mesh)
	var playback := {}
	for name in SHAPES:
		check(face.find_blend_shape_by_name(name)>=0,"Facial shape "+name)
		hero.face_clock=1.
		hero.set_facial_expression({name:.72})
		hero.update_face(.01)
		playback[name]=0
		for part in hero.face_meshes:
			var id := part.find_blend_shape_by_name(name)
			if id<0: continue
			playback[name]+=1
			check(is_equal_approx(part.get_blend_shape_value(id),.72),"Expression playback "+name+" on "+str(part.name))
		check(playback[name]==4,"All expression surfaces play "+name)
	print("EXPRESSION_SURFACES ",playback)
	for side in ["L","R"]:
		var palm := hero.contacts.palm(side)
		check(palm.is_finite() and is_equal_approx(palm.basis.determinant(),1.),"Palm frame "+side)
	print("GRADUATE source=",FileAccess.get_sha256(file)," joints=",sk.get_bone_count()," face_shapes=",face.get_blend_shape_count())
	sample("same_game_clips",hero.animation,sk,body,CLIPS)
	var embedded: AnimationPlayer = model.find_children("*","AnimationPlayer",true,false)[0]
	sample("sample",embedded,sk,body,["Portrait","idle","walk","run","sit","work"])
	hero.free()
	HumanVisual.clear_cache()
	print("GRADUATE_REVIEW failures=",failed)
	quit(1 if failed else 0)
