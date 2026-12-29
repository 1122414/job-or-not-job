extends SceneTree
## Bake a relaxed presentation pose and a few representative game motions.
## Sampling uses a temporary HumanVisual. No AnimationLibrary resources are saved.

const SamplePose = preload("res://tools/graduate/sample_pose.gd")

var contact_solver: SamplePose
var human: HumanVisual
var sk: Skeleton3D

func _initialize() -> void:
	call_deferred("sample")

func rest(name: String) -> Vector3:
	return sk.get_bone_global_rest(sk.find_bone(name)).origin

func orient(name: String, target: Basis) -> void:
	var id := sk.find_bone(name)
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(id)).basis
	sk.set_bone_pose_rotation(id,(parent.inverse()*target).get_rotation_quaternion().normalized())

func aim(start: String, end: String, direction: Vector3) -> Basis:
	var turn := Quaternion((rest(end)-rest(start)).normalized(),direction.normalized())
	orient(start,Basis(turn))
	return Basis(turn)

func portrait(phase: float) -> void:
	var breath := sin(TAU*phase)
	var turn := sin(TAU*phase)*.030
	# A brief glance to one side and a small tilt, returning to the
	# same pose at the loop seam. Gaze leads the head by a few frames.
	var glance := .5-.5*cos(TAU*phase)
	var attention := .5-.5*cos(TAU*(phase+.042))
	sk.set_bone_pose_rotation(sk.find_bone("spine01"),Quaternion(Vector3.RIGHT,breath*.006))
	sk.set_bone_pose_rotation(sk.find_bone("neck01"),Quaternion(Vector3.RIGHT,-.109))
	sk.set_bone_pose_rotation(sk.find_bone("neck02"),Quaternion(Vector3.UP,turn))
	sk.set_bone_pose_rotation(sk.find_bone("head"),Quaternion.from_euler(Vector3(.096+breath*.004,turn+.018+.037*glance,.005+.114*glance)))
	for side in ["L","R"]:
		var gaze := Quaternion.from_euler(Vector3(.041*attention,.167*attention,0))
		sk.set_bone_pose_rotation(sk.find_bone("eye."+side),gaze)
	for s in [-1,1]:
		var side := "L" if s==1 else "R"
		var ext := "."+side
		# Split the step between the hip and shin without locking the knees.
		# Solve the vertical reach so both soles land on the same plane.
		var upper := rest("upperleg01"+ext).distance_to(rest("lowerleg01"+ext))
		var lower := rest("lowerleg01"+ext).distance_to(rest("foot"+ext))
		var hip := Vector3(s*.036,-1,.078+s*.042).normalized()
		var drop := (upper+lower-.00385+upper*hip.y)/lower
		var dz := sqrt(maxf(0.,1.-drop*drop-.027*.027))
		aim("upperleg01"+ext,"lowerleg01"+ext,hip)
		aim("lowerleg01"+ext,"foot"+ext,Vector3(s*.027,-drop,-dz))
		orient("foot"+ext,Basis(Vector3.UP,s*(.374+.018*s)))
		aim("upperarm01"+ext,"lowerarm01"+ext,Vector3(s*(.229+.004*s+.005*breath),-1,-.127+s*.042))
		var arm := aim("lowerarm01"+ext,"wrist"+ext,Vector3(s*(.128-.021*s),-1,.253-s*.018))
		var palm: Basis = human.contacts.palms[side].basis
		var along := Vector3(s*(.067+.035*s),-1,.009+s*.042).normalized()
		var facing := Vector3(-s,0,-1.147+s*.091)
		var across := along.cross(facing).normalized()
		var hand := Basis(across,along,across.cross(along))*palm.inverse()
		# Split pronation over the forearm so the wrist does not twist into a knot.
		var axis := (rest("wrist"+ext)-rest("lowerarm01"+ext)).normalized()
		var normal := axis.cross(Vector3.UP).normalized()
		var twist := (arm*normal).signed_angle_to(hand*normal,arm*axis)
		orient("lowerarm01"+ext,arm*Basis(axis,twist*.30))
		orient("lowerarm02"+ext,arm*Basis(axis,twist*.80))
		orient("wrist"+ext,hand)
	# The source A-pose has splayed feet, so a narrower stance needs a small lift.
	var root_id := sk.find_bone("root")
	# Always measure from the bind height. Reusing the previous sample's
	# lift causes alternating high and low frames in the portrait take.
	sk.set_bone_pose_position(root_id,rest("root"))
	var delta := rest("foot.L").y-sk.get_bone_global_pose(sk.find_bone("foot.L")).origin.y
	sk.set_bone_pose_position(root_id,rest("root")+Vector3.UP*delta)

func portrait_fingers(side: String, palm: Basis) -> void:
	# The rest hand is already cupped. Aim the first two segments of each
	# finger in the palm frame instead of adding the same curl to every joint.
	var ext := "."+side
	var spread := signf((rest("finger2-1"+ext)-rest("finger5-1"+ext)).dot(palm.x))
	for finger in range(1,6):
		var accumulated := Quaternion.IDENTITY
		for joint in range(1,3):
			var key := "finger%d-%d%s"%[finger,joint,ext]
			var end := "finger%d-%d%s"%[finger,joint+1,ext]
			var section := accumulated*(rest(end)-rest(key)).normalized()
			var target: Vector3
			if finger==1:
				target=palm*Vector3(.52*spread,.825,.298) if joint==1 else palm*Vector3(.212*spread,.881,.384)
			else:
				var yaw: float = [.0,.0,.098,.017,-.039,-.073][finger]*spread
				var bend: float = [.0,.0,.221,.264,.328,.375][finger]
				if joint==2: bend+=[.0,.0,.576,.671,.768,.843][finger]
				if side=="R": bend+=.031
				target=palm*Vector3(yaw,cos(bend),sin(bend))
			var turn := Quaternion(section,target.normalized())
			var rot := accumulated.inverse()*turn*accumulated
			sk.set_bone_pose_rotation(sk.find_bone(key),rot.normalized())
			accumulated=(turn*accumulated).normalized()
		var outer := sk.find_bone("finger%d-3%s"%[finger,ext])
		sk.set_bone_pose_rotation(outer,Quaternion(palm.x,.172 if finger==1 else .308))

func fingers(clip: String, phase: float) -> void:
	if clip=="work": return
	for side in ["L","R"]:
		var ext: String = "."+side
		var palm: Basis = human.contacts.palms[side].basis
		if clip in ["Portrait","idle"]:
			portrait_fingers(side,palm)
			continue
		for finger in range(1,6):
			var curl: float = [.0,.0,.071,.128,.175,.216][finger]
			if clip=="run": curl+=.51
			if clip=="walk": curl+=.034+.03*sin(TAU*phase)
			for joint in range(1,4):
				var key := "finger%d-%d%s"%[finger,joint,ext]
				var id := sk.find_bone(key)
				var flex: float = curl*[.0,.52,1.,.58][joint]
				var rot := Quaternion(palm.x,flex)
				if joint==1 and finger>=2:
					var segment := (rest("finger%d-2%s"%[finger,ext])-rest(key)).normalized()
					var angle := atan2(segment.dot(palm.x),segment.dot(palm.y))
					rot=Quaternion(palm.z,angle*.66)*rot
				if finger==1:
					if joint==1:
						var direction := (rest("finger1-2"+ext)-rest(key)).normalized()
						var spread := signf(direction.dot(palm.x))
						var target := (palm.y*.76+palm.x*spread*.42+palm.z*.46).normalized()
						rot=Quaternion(direction,target)
					else:
						var amount := .105 if joint==2 else .092
						rot=Quaternion(palm.x,amount)
				sk.set_bone_pose_rotation(id,rot.normalized())

func seated_hands(clip: String, phase: float) -> void:
	# Same palm basis and reach solver as the live player, in skeleton space.
	# The portable file has no desk object, so use a virtual keyboard plane.
	if clip=="work":
		sk.set_bone_pose_rotation(sk.find_bone("spine03"),Quaternion(Vector3.RIGHT,.075))
		sk.set_bone_pose_rotation(sk.find_bone("spine02"),Quaternion(Vector3.RIGHT,.04))
	for side in ["L","R"]:
		var hip := sk.get_bone_global_pose(sk.find_bone("upperleg01."+side)).origin
		if clip=="work":
			var keyboard := Transform3D(Basis(Vector3.UP,PI),Vector3(0.,hip.y+.153,hip.z+.522))
			contact_solver.type_at(side,sk.global_transform*keyboard,phase)
			continue
		contact_solver.rest_on_lap(side)

func sample() -> void:
	var output := "res://build/graduate-20261229-v2/motion.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
	human=HumanVisual.new()
	human.cast_id="protagonist"
	root.add_child(human)
	human.set_process(false)
	contact_solver=SamplePose.new(human)
	sk=human.skeleton
	var player := human.animation
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clips := []
	for key in ["Portrait","idle","walk","run","sit","work"]:
		player.stop()
		sk.reset_bone_poses()
		var seated: bool = key in ["work","sit"]
		human.fit_seat(.46 if seated else 0.)
		var duration := 4.0
		if key!="Portrait":
			player.play(key,0.)
			duration=player.get_animation(key).length
		var count := 120 if key in ["walk","run"] else maxi(24,ceili(duration*24))
		var tracks := {}
		var origins := []
		for i in sk.get_bone_count():
			tracks[sk.get_bone_name(i)]=[]
		for f in range(count+1):
			var phase := float(f)/count
			if key=="Portrait":
				portrait(phase)
			else:
				player.seek(duration*phase,true)
				player.advance(0.)
			contact_solver.align_upper_body(key)
			contact_solver.stride(key,phase)
			if seated: seated_hands(key,phase)
			fingers(key,phase)
			for id in sk.get_bone_count():
				var q := sk.get_bone_pose_rotation(id).normalized()
				tracks[sk.get_bone_name(id)].append([q.x,q.y,q.z,q.w])
			var p := sk.get_bone_pose_position(sk.find_bone("root"))
			if seated:
				p+=human.seated_offset+Vector3(0,human.seat_delta,human.seat_forward)
			origins.append([p.x,p.y,p.z])
		for bone in tracks.keys():
			var used := false
			for q in tracks[bone]:
				if absf(q[0])+absf(q[1])+absf(q[2])>.00001:
					used=true
					break
			if not used: tracks.erase(bone)
		clips.append({"name":key,"seconds":duration,"rotations":tracks,"root":origins})
		print("GRADUATE_MOTION ",key," poses=",count+1," active rotations=",tracks.size())
	var dir := ProjectSettings.globalize_path(output).get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var file := FileAccess.open(output,FileAccess.WRITE)
	if file==null:
		push_error("Cannot write motion samples to "+output)
		quit(1)
		return
	file.store_string(JSON.stringify(clips))
	file.close()
	human.free()
	HumanVisual.clear_cache()
	quit()
