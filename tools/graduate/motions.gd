extends SceneTree
## Bake a relaxed presentation pose and a few representative game motions.
## Sampling uses a temporary HumanVisual. No AnimationLibrary resources are saved.

const SamplePose = preload("res://scripts/graduate_pose.gd")
# The portable clips and seated_support shape share a fixed reference chair.
# Deriving these again from the installed trousers would feed the last build
# back into the next bake. In-game seats still use their own measured surface.
const REFERENCE_RISE := .07731982636451723
const REFERENCE_FORWARD := .17584735304117205
# Wrist-local contact centres of the same reference rig, before fitting
# the new skin. In-game hands always measure the actual palm instead.
const REFERENCE_PALM := {
	"L":Vector3(.01336169243,-.03796863556,.01773922145),
	"R":Vector3(-.01348006725,-.03808701038,.01771290600)}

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
	sk.set_bone_pose_rotation(sk.find_bone("neck01"),Quaternion(Vector3.RIGHT,-.084))
	sk.set_bone_pose_rotation(sk.find_bone("neck02"),Quaternion(Vector3.UP,turn))
	sk.set_bone_pose_rotation(sk.find_bone("head"),Quaternion.from_euler(Vector3(.079+breath*.004,turn+.007+.057*glance,.004+.109*glance)))
	for side in ["L","R"]:
		var gaze := Quaternion.from_euler(Vector3(.048*attention,.153*attention,0))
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
		# Lower the shoulder and let the forearm return towards the hip.
		orient("clavicle"+ext,Basis(Vector3.BACK,-s*(.057+.008*s)))
		aim("upperarm01"+ext,"lowerarm01"+ext,Vector3(s*(.224+.004*s+.003*breath),-1,-.19+s*.027))
		var arm := aim("lowerarm01"+ext,"wrist"+ext,Vector3(s*(.125-.013*s),-1,.376-s*.016))
		var palm: Basis = human.contacts.palms[side].basis
		var along := Vector3(s*(.045+.004*s),-1,.08+s*.017).normalized()
		var facing := Vector3(-s,0,-.774+s*.068)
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
	var output := "res://build/graduate-20261230-run/motion.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
	human=HumanVisual.new()
	human.cast_id="protagonist"
	root.add_child(human)
	human.set_process(false)
	contact_solver=SamplePose.new(human)
	for side in REFERENCE_PALM:
		contact_solver.palms[side].origin=REFERENCE_PALM[side]
	sk=human.skeleton
	var player := human.animation
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clips := []
	for key in ["Portrait","idle","walk","run","sit","work"]:
		player.stop()
		sk.reset_bone_poses()
		var seated: bool = key in ["work","sit"]
		human.fit_seat(0.)
		if seated: human.set_seated_legs(.53+REFERENCE_RISE)
		var duration := 4.0
		if key!="Portrait":
			player.play(key,0.)
			duration=player.get_animation(key).length
		var count := 120 if key=="walk" else maxi(24,ceili(duration*24))
		# A rolling toe moves quickly between keys even on a short loop.
		if key=="run": count=240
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
			contact_solver.relaxed_hands(key,phase)
			for id in sk.get_bone_count():
				var q := sk.get_bone_pose_rotation(id).normalized()
				tracks[sk.get_bone_name(id)].append([q.x,q.y,q.z,q.w])
			var p := sk.get_bone_pose_position(sk.find_bone("root"))
			if seated:
				p+=human.seated_offset+Vector3(0,REFERENCE_RISE,REFERENCE_FORWARD)
			origins.append([p.x,p.y,p.z])
		for bone in tracks.keys():
			var used := false
			for q in tracks[bone]:
				if absf(q[0])+absf(q[1])+absf(q[2])>.00001:
					used=true
					break
			if not used: tracks.erase(bone)
		if key=="run": duration=SamplePose.RUN_PERIOD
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
