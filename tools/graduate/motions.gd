extends SceneTree
## Bake a relaxed presentation pose and a few representative game motions.
## Sampling uses a temporary HumanVisual. No AnimationLibrary resources are saved.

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
	sk.set_bone_pose_rotation(sk.find_bone("spine01"),Quaternion(Vector3.RIGHT,breath*.006))
	sk.set_bone_pose_rotation(sk.find_bone("neck02"),Quaternion(Vector3.UP,turn))
	sk.set_bone_pose_rotation(sk.find_bone("head"),Quaternion.from_euler(Vector3(-.035+breath*.004,turn,-.019)))
	for s in [-1,1]:
		var side := "L" if s==1 else "R"
		var ext := "."+side
		aim("upperleg01"+ext,"lowerleg01"+ext,Vector3(s*.027,-1,.068+s*.038))
		aim("lowerleg01"+ext,"foot"+ext,Vector3(s*.035,-1,-.030))
		orient("foot"+ext,Basis(Vector3.UP,s*.295))
		aim("upperarm01"+ext,"lowerarm01"+ext,Vector3(s*(.227+.006*breath),-1,-.14+s*.033))
		var arm := aim("lowerarm01"+ext,"wrist"+ext,Vector3(s*.083,-1,.262+s*.04))
		var palm: Basis = human.contacts.palms[side].basis
		var along := Vector3(s*.012,-1,.052+s*.03).normalized()
		var facing := Vector3(-s,0,-.28)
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
	var delta := rest("foot.L").y-sk.get_bone_global_pose(sk.find_bone("foot.L")).origin.y
	sk.set_bone_pose_position(root_id,rest("root")+Vector3.UP*delta)

func fingers(clip: String, phase: float) -> void:
	for side in ["L","R"]:
		var ext: String = "."+side
		var palm: Basis = human.contacts.palms[side].basis
		for finger in range(1,6):
			var curl: float = [.0,.0,.071,.128,.175,.216][finger]
			if clip=="Portrait": curl+=.21
			if clip=="run": curl+=.51
			if clip=="walk": curl+=.034+.03*sin(TAU*phase)
			if clip=="work": curl+=.035*sin(TAU*(phase*3+finger*.24))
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
		var knee := sk.get_bone_global_pose(sk.find_bone("lowerleg01."+side)).origin
		var contact := hip.lerp(knee,.675)+Vector3.UP*(.1284 if side=="L" else .1308)
		if clip=="work":
			var sign_x := 1. if side=="L" else -1.
			var bob := .004*sign_x*sin(phase*TAU*2.)
			contact=Vector3(sign_x*.135,hip.y+.197+bob,hip.z+.418)
		var basis := Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
		if clip=="sit": basis=Basis(Vector3.RIGHT,.314)*basis
		var ext := "."+String(side)
		sk.set_bone_pose_rotation(sk.find_bone("lowerarm02"+ext),Quaternion.IDENTITY)
		human.contacts.reach(side,sk.global_transform*Transform3D(basis,contact))
		# Project the local wrist rotation onto the forearm axis. The axial
		# component belongs to pronation, leaving the wrist to flex and bend.
		var wrist := sk.find_bone("wrist"+ext)
		var hand := sk.get_bone_global_pose(wrist).basis
		var axis := (rest("wrist"+ext)-rest("lowerarm01"+ext)).normalized()
		var q := sk.get_bone_pose_rotation(wrist)
		if q.w<0: q=-q
		var twist := 2.*atan2(Vector3(q.x,q.y,q.z).dot(axis),q.w)
		var arm := sk.get_bone_global_pose(sk.find_bone("lowerarm01"+ext)).basis
		orient("lowerarm01"+ext,arm*Basis(axis,twist*.23))
		orient("lowerarm02"+ext,arm*Basis(axis,twist*.84))
		orient("wrist"+ext,hand)

func sample() -> void:
	var output := "res://build/graduate-20261229/motion.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
	human=HumanVisual.new()
	human.cast_id="protagonist"
	root.add_child(human)
	human.set_process(false)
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
		var count := maxi(24,ceili(duration*24))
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
			if key in ["idle","walk"]:
				# The original motion brushes the wider untucked outfit at the hip.
				var clearance := .082 if key=="idle" else .05
				for side in ["L","R"]:
					var arm := sk.find_bone("upperarm01."+side)
					var ease := Quaternion(Vector3.BACK,clearance if side=="L" else -clearance)
					sk.set_bone_pose_rotation(arm,ease*sk.get_bone_pose_rotation(arm))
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
