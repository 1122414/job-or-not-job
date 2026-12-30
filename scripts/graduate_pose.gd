extends HandContact
## Retarget only the graduate. Share joint targets between the portable
## clips and the live player without modifying the shared animation library.

var player: Node3D
var floor_lift := 0.
var source_rotations := {}
var source_root := Vector3.ZERO
var source_feet: Array[Transform3D]=[]
var duration := 0.
var elapsed := 0.
var seat_change := false
var from_fold := 0.

# The mixer fades its tracks before we solve the arms and legs. Capture the
# displayed pose, including those corrections, even if a fade is interrupted.
func transition(seconds: float, seat := false) -> void:
	if not player: return
	duration=seconds
	elapsed=0.
	seat_change=seat
	var human: HumanVisual=player.visual
	if seat and not human.shirt_panels.is_empty():
		from_fold=human.shirt_panels[0].get_blend_shape_value(0)+human.shirt_panels[0].get_blend_shape_value(1)
	var idle := human.animation.get_animation("idle")
	source_rotations.clear()
	for track in idle.get_track_count():
		if idle.track_get_type(track)!=Animation.TYPE_ROTATION_3D: continue
		var id := skeleton.find_bone(idle.track_get_path(track).get_concatenated_subnames())
		if id>=0: source_rotations[id]=skeleton.get_bone_pose_rotation(id)
	for joint in ["root","lowerarm02.L","lowerarm02.R"]:
		var id := skeleton.find_bone(joint)
		source_rotations[id]=skeleton.get_bone_pose_rotation(id)
	source_root=skeleton.get_bone_pose_position(skeleton.find_bone("root"))
	source_feet.clear()
	for joint in ["foot.L","foot.R"]:
		source_feet.append(skeleton.get_bone_global_pose(skeleton.find_bone(joint)))

func advance(delta: float) -> void:
	if duration<=0.: return
	elapsed=minf(duration,elapsed+delta)
	if elapsed>=duration or player.dead>0. or player.swing>0. or player.game.in_vehicle() and not player.passage.vehicle:
		finish_transition()

func finish_transition() -> void:
	if seat_change: player.visual.fold_shirt(1. if player.seated else 0.)
	seat_change=false
	duration=0.

func blend_weight() -> float:
	return smoothstep(0.,duration,elapsed) if duration>0. else 1.

func blend_pose() -> void:
	if duration<=0.: return
	var weight := blend_weight()
	if seat_change: player.visual.fold_shirt(lerpf(from_fold,1. if player.seated else 0.,weight))
	var feet: Array[Transform3D]=[]
	for joint in ["foot.L","foot.R"]:
		feet.append(skeleton.get_bone_global_pose(skeleton.find_bone(joint)))
	var root := skeleton.find_bone("root")
	skeleton.set_bone_pose_position(root,source_root.lerp(skeleton.get_bone_pose_position(root),weight))
	for id in source_rotations:
		var rot: Quaternion=source_rotations[id]
		skeleton.set_bone_pose_rotation(id,rot.slerp(skeleton.get_bone_pose_rotation(id),weight).normalized())
	# Interpolating joint angles alone extends the shin through the floor.
	# Match the ankle arc and the changing contact point of the rolling sole.
	for i in 2:
		var a := source_feet[i]
		var b := feet[i]
		var foot := a.interpolate_with(b,weight)
		foot.origin.y+=support(foot.basis)-lerpf(support(a.basis),support(b.basis),weight)
		solve_foot(".L" if i==0 else ".R",foot.origin,foot.basis,.085)

func support(basis: Basis) -> float:
	return sole_height(atan2(-basis.z.y,basis.y.y))

# Evaluate after the animation tracks and planted legs, before attaching props.
func apply_pose() -> void:
	var human: HumanVisual=player.visual
	var clip := human.current
	for joint in ["root","lowerarm02.L","lowerarm02.R"]:
		skeleton.set_bone_pose_rotation(skeleton.find_bone(joint),Quaternion.IDENTITY)
	align_upper_body(clip)
	if player.seated and not player.passage.walking:
		if driving():
			# Rest against the seat, keeping the eyes level with the road.
			skeleton.set_bone_pose_rotation(skeleton.find_bone("spine02"),Quaternion(Vector3.RIGHT,-.25))
			skeleton.set_bone_pose_rotation(skeleton.find_bone("neck01"),Quaternion(Vector3.RIGHT,.17))
		if at_home() and floor_lift==0.:
			var rug: MeshInstance3D=player.game.home.room.rug
			fit_rug(rug.to_global(rug.get_aabb().end).y-player.global_position.y)
		return
	floor_lift=0.
	if human.animation.current_animation_length<=0. or clip not in ["idle","walk","run","carry","carry_idle"]: return
	var phase := human.animation.current_animation_position/human.animation.current_animation_length
	var gait := "walk" if clip=="carry" else "idle" if clip=="carry_idle" else clip
	stride(gait,phase)
	relaxed_hands(clip,phase)
	if player.held: blend_pose()

# Props, the steering wheel and the desk use the resolved hand positions.
# A carried object must be attached after the torso has finished blending.
func finish_pose() -> void:
	if not player.held: blend_pose()

# The rug has a visible top but shares the room's floor collider. Carry the
# same lift across standing, sitting and leaving the cushion, including the
# small separation margin of the character capsule.
func standing_lift() -> float:
	if not player.game.home or not player.is_on_floor(): return 0.
	var rug: MeshInstance3D=player.game.home.room.rug
	if not rug or not rug.is_visible_in_tree(): return 0.
	var at := rug.to_local(player.global_position)
	var half := rug.get_aabb().size*.5
	if absf(at.x)>half.x or absf(at.z)>half.z: return 0.
	return clampf(half.y-at.y,0.,.06)

func at_home() -> bool:
	return player!=null and player.seated and player.game.home.sitting()

func at_desk() -> bool:
	return player!=null and player.seated and player.visual.current=="work" and is_instance_valid(player.desk_keyboard)

func passenger() -> bool:
	return player!=null and player.game.transit and player.game.transit.riding

func driving() -> bool:
	return player!=null and player.game.driving and player.game.driving.active and not player.game.driving.active.boarding

func elbow_pole(side: String) -> Vector3:
	if driving(): return Vector3(.21 if side=="L" else -.21,-1.,-.30)
	return super.elbow_pole(side)

func contact_frame(side: String) -> Transform3D:
	if not driving(): return super.contact_frame(side)
	# The wheel bears on the pad below the knuckles. Rotate the palm so
	# the fingers wrap across the rim instead of pointing up its tangent.
	var mirror := 1. if side=="R" else -1.
	var pad := Vector3(-0.0069527*mirror,0.0409679,0.0039432)
	var turn := Basis(Vector3.BACK,mirror*PI/2.)*Basis(Vector3.UP,-mirror*0.180562)
	turn*=Basis(Vector3.BACK,-mirror*1.177779)*Basis(Vector3.RIGHT,-0.633636)
	return palms[side]*Transform3D(turn.inverse(),pad)

# Opposition of the thumb and the four distinct finger arcs for the shared
# 40 mm steering rim. Radians in the palm frame, from knuckle to fingertip.
const WHEEL_CURL := [
	[Vector3(-0.14815,-0.95228,-0.69709),Vector3(-0.11047,-0.48397,0.23063),Vector3(0.00515,-0.16132,0.19151)],
	[Vector3(0.81707,0,0.26),Vector3(0.05579,0,0),Vector3(0.31561,0,0)],
	[Vector3(0.55612,0,-0.012),Vector3(0.24621,0,0),Vector3(0.43052,0,0)],
	[Vector3(0.68023,0,-0.16567),Vector3(0.39379,0,0),Vector3(0.34126,0,0)],
	[Vector3(0.88,0,-0.393),Vector3(0.37946,0,0),Vector3(0.33711,0,0)]]

const PHONE_CURL := [
	[Vector3(.365,.864,.201),Vector3(.519,-.001,1.174),Vector3(-.092,-.069,.442)],
	[Vector3(-.23,0,.242),Vector3(.223,0,0),Vector3(.931,0,0)],
	[Vector3(-.228,0,-.099),Vector3(.769,0,0),Vector3(1.05,0,0)],
	[Vector3(-.053,0,-.305),Vector3(.371,0,0),Vector3(1.009,0,0)],
	[Vector3(.08,0,-.259),Vector3.ZERO,Vector3(.006,0,0)]]

func curl_phone(weight: float,lift: float) -> void:
	if weight>=1.:
		var basis := skeleton.get_bone_global_pose(skeleton.find_bone("wrist.R")).basis
		guide_elbow(".R",basis,.52,lerpf(-.24,.58,lift))
	close_grip("R",PHONE_CURL,weight)

func close_grip(side: String, angles: Array, weight := 1.) -> void:
	var palm: Basis=palms[side].basis
	var mirror := 1. if side=="R" else -1.
	for i in 5:
		for j in 3:
			var a: Vector3=angles[i][j]
			var q := Quaternion(palm.x,a.x)*Quaternion(palm.y,a.y*mirror)*Quaternion(palm.z,a.z*mirror)
			var id := skeleton.find_bone("finger%d-%d.%s"%[i+1,j+1,side])
			skeleton.set_bone_pose_rotation(id,skeleton.get_bone_pose_rotation(id).slerp(q.normalized(),weight).normalized())

func reach(side: String, target: Transform3D, weight: float=1.) -> void:
	if driving():
		# Steering can be updated by the vehicle and the mixer on the same
		# tick. Solve from rest so repeated calls cannot accumulate twist.
		for joint in ["upperarm01.","lowerarm01.","lowerarm02.","wrist."]:
			skeleton.set_bone_pose_rotation(skeleton.find_bone(joint+side),Quaternion.IDENTITY)
		super.reach(side,target)
		distribute_twist("."+side)
		return
	if at_home() or passenger():
		rest_on_lap(side)
		return
	if not at_desk():
		super.reach(side,target,weight)
		return
	var animation: AnimationPlayer=player.visual.animation
	var phase := animation.current_animation_position/animation.current_animation_length
	type_at(side,player.desk_keyboard.global_transform,phase)

func fingers(side: String, curl: float, weight: float=1.) -> void:
	if driving():
		close_grip(side,WHEEL_CURL)
	elif at_home() or passenger():
		super.fingers(side,.047)
	elif not at_desk():
		super.fingers(side,curl,weight)

# Share the relaxed finger poses between the portable takes and the live
# sample. Active grips and keyboard strokes use their own targets.
func shape_fingers(side: String, palm: Basis, grip: float) -> void:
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
				# Leave room for the web between the first metacarpal and the thumb.
				target=palm*Vector3(.624*spread,.82,.552) if joint==1 else palm*Vector3((.021+.369*grip)*spread,.876,.438-.105*grip)
			else:
				var yaw: float = [.0,.0,.051,.003,-.028,-.051][finger]*spread
				var bend: float = [.0,.0,.242,.323,.381,.425][finger]
				if joint==2: bend+=[.0,.0,.683,.746,.824,.894][finger]
				if side=="R": bend+=.031
				bend+=grip*(1. if joint==1 else 1.49)
				# Ease the little finger at the middle joint in a loose running fist.
				if joint==2 and finger==5: bend-=maxf(grip-.4,0.)*.31
				target=palm*Vector3(yaw,cos(bend),sin(bend))
			var turn := Quaternion(section,target.normalized())
			var rot := accumulated.inverse()*turn*accumulated
			skeleton.set_bone_pose_rotation(skeleton.find_bone(key),rot.normalized())
			accumulated=(turn*accumulated).normalized()
		var outer := skeleton.find_bone("finger%d-3%s"%[finger,ext])
		skeleton.set_bone_pose_rotation(outer,Quaternion(palm.x,.144 if finger==1 else .29+grip*.67))

# Use the same stride phase as the legs. The elbow leads, the relaxed wrist
# follows, and the hand comes in towards the sternum without crossing it.
func running_arm(ext: String, palm: Basis, t: float) -> void:
	var side := 1. if ext==".L" else -1.
	var drive := -cos(TAU*(t+.091))
	var reach := -cos(TAU*(t+.064))
	var angle := -.237+.705*drive
	var slope := 1.405+.74*reach
	var upper := Vector3(side*(.327-.089*drive-.041*drive*drive),-cos(angle),sin(angle)).normalized()
	var lower := Vector3(-side*(.168+.148*reach),-cos(slope),sin(slope)).normalized()
	var u := rest("lowerarm01"+ext)-rest("upperarm01"+ext)
	var v := rest("wrist"+ext)-rest("lowerarm01"+ext)
	var shoulder := Basis(Quaternion(u.normalized(),upper))
	var turn := (shoulder*v).slide(upper).signed_angle_to(lower.slide(upper),upper)
	shoulder=Basis(upper,turn*.68)*shoulder
	orient_bone("upperarm01"+ext,shoulder)
	var elbow := Basis(Quaternion((shoulder*v).normalized(),lower))*shoulder
	orient_bone("lowerarm01"+ext,elbow)
	var along := (Basis(Vector3.RIGHT,.049)*lower).normalized()
	var across := along.cross(Vector3(-side,-.194,-.157)).normalized()
	orient_bone("wrist"+ext,Basis(across,along,across.cross(along))*palm.inverse())
	distribute_twist(ext)

# Walking retains its authored shoulder motion.
func walking_arm(ext: String, palm: Basis) -> void:
	var s := 1. if ext==".L" else -1.
	var elbow := skeleton.find_bone("lowerarm01"+ext)
	var arm := skeleton.get_bone_global_pose(elbow)
	var basis := Basis(Vector3.BACK,-.009*s)*Basis(Vector3.RIGHT,.299)*arm.basis
	orient_bone("lowerarm01"+ext,basis)
	var along := (skeleton.get_bone_global_pose(skeleton.find_bone("wrist"+ext)).origin-arm.origin).normalized()
	along = Basis(Vector3.RIGHT,.107)*along
	along.x*=.42
	along=along.normalized()
	var across := along.cross(Vector3(-s,0.,-.49)).normalized()
	orient_bone("wrist"+ext,Basis(across,along,across.cross(along))*palm.inverse())
	distribute_twist(ext)

func relaxed_hands(clip: String, phase: float) -> void:
	if clip=="work": return
	for side in ["L","R"]:
		var ext: String = "."+side
		var palm: Basis = palms[side].basis
		if clip!="sit":
			# The locomotion tracks do not key the twist segment. Start from
			# rest after a reach and before solving each new arm swing.
			if clip in ["idle","walk","run"]:
				skeleton.reset_bone_pose(skeleton.find_bone("lowerarm02"+ext))
			var grip := 0.
			if clip=="run":
				var t := phase+(.5 if side=="R" else 0.)
				running_arm(ext,palm,t)
				grip=.695+.016*cos(TAU*(t+.062))
			elif clip=="walk":
				walking_arm(ext,palm)
				grip=.04+.026*sin(TAU*phase)
			shape_fingers(side,palm,grip)
			continue
		for finger in range(1,6):
			var curl: float = [.0,.0,.071,.128,.175,.216][finger]
			for joint in range(1,4):
				var key := "finger%d-%d%s"%[finger,joint,ext]
				var id := skeleton.find_bone(key)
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
						var target := (palm.y*.82+palm.x*spread*.604+palm.z*.548).normalized()
						rot=Quaternion(direction,target)
					else:
						var amount := .105 if joint==2 else .092
						rot=Quaternion(palm.x,amount)
				skeleton.set_bone_pose_rotation(id,rot.normalized())

func type_at(side: String, keyboard: Transform3D, phase: float) -> void:
	var left := side=="L"
	var ext := "."+side
	# Origin is the centre of the 35 mm keyboard body. Unlike the palm pad,
	# the rest wrist is invariant between the production and fitted skins.
	var near_board := skeleton.to_local(keyboard.origin).z<.40
	var wrist := Vector3(-.142 if left else .142,.0868,.149)
	if near_board:
		# A high seat puts the desk edge close to the hips. Unwind the
		# production keyboard lean to leave space at the inside of the elbow.
		skeleton.set_bone_pose_rotation(skeleton.find_bone("spine03"),Quaternion(Vector3.RIGHT,-.065))
		skeleton.set_bone_pose_rotation(skeleton.find_bone("spine02"),Quaternion(Vector3.RIGHT,-.035))
		skeleton.set_bone_pose_rotation(skeleton.find_bone("neck01"),Quaternion(Vector3.RIGHT,.128))
		skeleton.set_bone_pose_rotation(skeleton.find_bone("head"),Quaternion(Vector3.RIGHT,.103))
		wrist=Vector3(-.172 if left else .172,.0868,.110)
	var palm: Transform3D=palms[side]
	var down := Basis(Vector3.UP,-.195 if left else .195)*Basis(Vector3.LEFT,Vector3.FORWARD,Vector3.DOWN)
	var goal := keyboard*Transform3D(down*palm.basis.inverse(),wrist)
	skeleton.set_bone_pose_rotation(skeleton.find_bone("lowerarm02"+ext),Quaternion.IDENTITY)
	super.reach(side,goal*palm)
	guide_elbow(ext,skeleton.global_basis.inverse()*goal.basis,.63 if near_board else .535)
	# The thumb is already opposed on hm08. Lifting it off the keybed and
	# flexing one digit at a time prevents dragging the whole hand through it.
	for finger in range(1,6):
		var home: float=[0.,-.246,.018,.023,.103,.157][finger]
		var stroke: float=[0.,.0,.126,.101,.122,.08][finger]
		var time: float=[0.,.0,.0,.5,.25,.75][finger]+(.0 if left else .125)
		var press := pow(maxf(0.,cos(TAU*(phase-time))),9.)
		var angles := Vector3(home+stroke*press,.12,.08)
		if finger==1: angles=Vector3(home,-.10,-.075)
		for k in 3:
			var id := skeleton.find_bone("finger%d-%d%s"%[finger,k+1,ext])
			skeleton.set_bone_pose_rotation(id,Quaternion(palm.basis.x,angles[k]))

func guide_elbow(ext: String, basis: Basis, flare: float, forward := -.66) -> void:
	# Rotate around the shoulder-to-wrist line, keeping the reached hand still.
	var upper := skeleton.get_bone_global_pose(skeleton.find_bone("upperarm01"+ext))
	var axis := (skeleton.get_bone_global_pose(skeleton.find_bone("wrist"+ext)).origin-upper.origin).normalized()
	var elbow := skeleton.get_bone_global_pose(skeleton.find_bone("lowerarm01"+ext)).origin-upper.origin
	var pole := Vector3(flare if ext==".L" else -flare,-.86,forward)
	var angle := elbow.slide(axis).signed_angle_to(pole.slide(axis),axis)
	orient_bone("upperarm01"+ext,Basis(axis,angle)*upper.basis)
	orient_bone("wrist"+ext,basis)
	distribute_twist(ext)

func orient_bone(name: String,basis: Basis) -> void:
	var id := skeleton.find_bone(name)
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(id)).basis
	skeleton.set_bone_pose_rotation(id,(parent.inverse()*basis).get_rotation_quaternion().normalized())

func distribute_twist(ext: String) -> void:
	# Spread pronation along the forearm, preserving the reached hand orientation.
	var wrist := skeleton.find_bone("wrist"+ext)
	var elbow := skeleton.find_bone("lowerarm01"+ext)
	var hand := skeleton.get_bone_global_pose(wrist).basis
	var axis := (skeleton.get_bone_global_rest(wrist).origin-skeleton.get_bone_global_rest(elbow).origin).normalized()
	var q := skeleton.get_bone_pose_rotation(wrist)
	if q.w<0: q=-q
	var twist := 2.*atan2(Vector3(q.x,q.y,q.z).dot(axis),q.w)
	var arm := skeleton.get_bone_global_pose(elbow).basis
	orient_bone("lowerarm01"+ext,arm*Basis(axis,twist*.23))
	orient_bone("lowerarm02"+ext,arm*Basis(axis,twist*.84))
	orient_bone("wrist"+ext,hand)

func rest_on_lap(side: String) -> void:
	var ext := "."+side
	var hip := skeleton.get_bone_global_pose(skeleton.find_bone("upperleg01"+ext)).origin
	var knee := skeleton.get_bone_global_pose(skeleton.find_bone("lowerleg01"+ext)).origin
	var incline := atan2(hip.y-knee.y,knee.z-hip.z)
	var low := at_home() or passenger()
	var height := .1284 if side=="L" else .1308
	if low: height=.099 if side=="L" else .100
	var contact := hip.lerp(knee,.68 if low else .675)+Vector3.UP*height
	var basis := Basis(Vector3.RIGHT,incline+(.060 if low else .01775))*Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
	skeleton.set_bone_pose_rotation(skeleton.find_bone("lowerarm02"+ext),Quaternion.IDENTITY)
	super.reach(side,skeleton.global_transform*Transform3D(basis,contact))
	if low: guide_elbow(ext,basis*palms[side].basis.inverse(),1.07)
	else: distribute_twist(ext)

func fit_rug(height: float) -> void:
	# The game solves for the underlying floor. The home carpet is a second,
	# raised surface. Keep the pelvis fixed while raising the shoe soles.
	if not at_home() or height<=0: return
	var visual: HumanVisual=player.visual
	floor_lift=height
	visual.set_seated_legs(.53+visual.seat_delta-height)

func align_upper_body(clip: String) -> void:
	if clip not in ["idle","walk"]: return
	var idle := clip=="idle"
	var blend := {"spine01":.71 if idle else .52,"spine05":.51 if idle else .17,
		"neck01":.33 if idle else .22,"head":.59 if idle else .38}
	for joint in blend:
		var id := skeleton.find_bone(joint)
		var q := skeleton.get_bone_pose_rotation(id)
		skeleton.set_bone_pose_rotation(id,q.slerp(Quaternion.IDENTITY,blend[joint]).normalized())
	for side in [".L",".R"]:
		var clavicle := skeleton.find_bone("clavicle"+side)
		var upper := skeleton.find_bone("upperarm01"+side)
		var basis := skeleton.get_bone_global_pose(upper).basis
		var shoulder := skeleton.get_bone_pose_rotation(clavicle)
		skeleton.set_bone_pose_rotation(clavicle,shoulder.slerp(Quaternion.IDENTITY,.62).normalized())
		orient_bone("upperarm01"+side,basis)
		if clip=="walk":
			var ease := Quaternion(Vector3.BACK,.028 if side==".L" else -.028)
			skeleton.set_bone_pose_rotation(upper,ease*skeleton.get_bone_pose_rotation(upper))

func rest(joint: String) -> Vector3:
	return skeleton.get_bone_global_rest(skeleton.find_bone(joint)).origin

# The sole rolls from the rubber heel through the tread to the rounded toe.
# These are support points (depth, height below ankle) on the shoe in shoes.py.
const TOE_OUT := .107
const SOLE := [Vector2(-.07839,.06845),Vector2(-.035,.0703),Vector2(-.027,.07045),
	Vector2(.137,.07045),Vector2(.150,.06974),Vector2(.21445,.06245)]

func sole_height(roll: float) -> float:
	var up := Vector2(sin(roll),cos(roll))
	var height := 0.
	for point: Vector2 in SOLE: height=maxf(height,point.dot(up))
	return height

# The portable loop covers 2.408 m at 3.44 m/s. HumanVisual already applies
# speed / 3.44 to a 1 s source in game. The live preview therefore needs a
# longer stride, not another playback multiplier.
const RUN_PERIOD := .7
const RUN_SPEED := 3.44
const RUN_TOE_OUT := .062

# Swing after push-off. Each knot gives cycle phase, (forward, height,
# toe-down pitch) in m/m/rad and its tangent per cycle. The end tangents
# match the rolling support curve. Slow the shin before loading the heel.
const RUN_RECOVERY := [
	[0.35, Vector3(-0.497075, 0.203998, 0.868), Vector3(-0.697085, 0.762864, 8.386909)],
	[0.49, Vector3(-0.425703, 0.339275, 1.391268), Vector3(1.267783, 0.779923, -0.026897)],
	[0.65, Vector3(-0.181442, 0.341891, 0.964164), Vector3(1.691097, -0.85241, -4.663249)],
	[0.8, Vector3(0.094913, 0.166481, 0.187579), Vector3(2.079203, -0.890306, -4.94407)],
	[0.9, Vector3(0.273908, 0.11869, -0.195963), Vector3(0.996522, -0.23658, -2.271661)],
	[0.958, Vector3(0.279023, 0.100726, -0.249607), Vector3(-0.975888, -0.496782, 0.597711)],
	[1, Vector3(0.210075, 0.080065, -0.16), Vector3(-2.089731, -0.264282, 3.975155)],
]
const FAST_RECOVERY := [
	[32./120., Vector3(-0.52383, 0.213021, 0.982), Vector3(-1.036731, 0.757722, 11.281841)],
	[0.49, Vector3(-0.407986, 0.430157, 1.402728), Vector3(1.263482, 0.465778, -1.898411)],
	[0.65, Vector3(-0.18023, 0.374743, 1.055383), Vector3(1.79065, -1.091185, -4.029405)],
	[0.8, Vector3(0.142356, 0.189348, 0.201176), Vector3(2.331967, -0.890296, -5.796107)],
	[0.9, Vector3(0.328661, 0.135282, -0.227635), Vector3(0.923316, -0.398804, -2.247129)],
	[0.958, Vector3(0.325757, 0.105249, -0.256814), Vector3(-1.178721, -0.717602, 1.492122)],
	[1, Vector3(0.236288, 0.078172, -0.132), Vector3(-3.103521, -0.295704, 4.304348)],
]

func recover(knots: Array, t: float) -> Vector3:
	var i := 1
	while i<knots.size()-1 and t>knots[i][0]: i+=1
	var a: Array = knots[i-1]
	var b: Array = knots[i]
	var span: float = b[0]-a[0]
	var start: Vector3 = a[1]
	var finish: Vector3 = b[1]
	return start.bezier_interpolate(start+a[2]*span/3.,finish-b[2]*span/3.,finish,(t-a[0])/span)

func run_target(t: float, side: float, fast: bool) -> Vector4:
	var knots := FAST_RECOVERY if fast else RUN_RECOVERY
	var stance: float = knots[0][0]
	var path: Vector3
	if t<stance:
		# Continuous ground speed through heel contact, flat support and toe-off.
		var u := t/stance
		var drive := maxf(0.,(u-.45)/.55)
		var ramp := 1.685 if fast else 1.86
		var roll: float = knots[-1][1].z*pow(maxf(0.,1.-u/.23),2.)
		roll+=knots[0][1].z*drive*drive*(3.-ramp+(ramp-2.)*drive)
		var travel := RUN_SPEED*(1. if fast else RUN_PERIOD)
		path=Vector3((.246 if fast else .222)-t*travel,sole_height(roll),roll)
	else:
		path=recover(knots,t)
	var offset := sole_travel(path.z)
	# The free-swing keys already include the longitudinal roll offset.
	if t<stance: path.x+=cos(RUN_TOE_OUT)*offset
	return Vector4(side*(.058+sin(RUN_TOE_OUT)*offset),path.y,path.x,path.z)

func running_body(phase: float, fast: bool) -> void:
	# Rotate about the hip midpoint, not the offset root. Land into flexion,
	# rise through push-off and let the upper back counter the pelvis.
	var stance: float = FAST_RECOVERY[0][0] if fast else RUN_RECOVERY[0][0]
	var swing := cos(TAU*(phase+.086))
	var bank := sin(TAU*(phase+.094))
	var wave := cos(2.*TAU*(phase-stance*.5))
	var height := (.844 if fast else .849)-(.034 if fast else .030)*wave
	var center := (rest("upperleg01.L")+rest("upperleg01.R"))*.5
	var hips := Basis.from_euler(Vector3(0.,-(.127 if fast else .093)*swing,(.024 if fast else .018)*bank))
	var sway := .017*cos(TAU*(phase-.085))
	var root := skeleton.find_bone("root")
	skeleton.set_bone_pose_rotation(root,hips.get_rotation_quaternion())
	skeleton.set_bone_pose_position(root,Vector3(sway,height,center.z)-hips*(center-rest("root")))
	var turn := (.178 if fast else .145)*swing
	var lean := (.192 if fast else .149)+.013*wave
	orient_bone("spine05",Basis.from_euler(Vector3(lean*.66,-.21*turn,.008*bank)))
	orient_bone("spine03",Basis.from_euler(Vector3(lean*.92,.25*turn,-.012*bank)))
	orient_bone("spine02",Basis.from_euler(Vector3(lean,.52*turn,-.021*bank)))
	orient_bone("spine01",Basis.from_euler(Vector3(lean,turn,-.030*bank)))
	orient_bone("neck01",Basis.from_euler(Vector3(.092,.47*turn,-.012*bank)))
	orient_bone("head",Basis.from_euler(Vector3(.035+.008*wave,.13*turn,-.008*bank)))
	for side in [1.,-1.]:
		var ext := ".L" if side>0 else ".R"
		var joint := skeleton.find_bone("clavicle"+ext)
		skeleton.set_bone_pose_rotation(joint,Quaternion.from_euler(Vector3(0.,.045*swing,-side*.034)))

func sole_travel(roll: float) -> float:
	var travel := 0.
	for i in 8: travel+=sole_height(roll*(i+.5)/8.)*roll/8.
	return travel

func step_target(clip: String, t: float, side: float) -> Vector4:
	if clip=="run": return run_target(t,side,player!=null)
	if clip=="idle":
		return Vector4(side*.137,.0704476,.014+side*.037,0.)
	var speed := 1.48
	var stance := .53333333
	var strike := -.215
	var release := .376
	var advance := .317
	var lift := 0.
	var roll: float
	if t<stance:
		advance-=speed*t
		roll=strike*(1.-smoothstep(0.,.22,t/stance))+release*smoothstep(.61,1.,t/stance)
	else:
		var swing := (t-stance)/(1.-stance)
		# Match the speed at toe-off and heel-strike. Lift the trailing
		# heel, then extend the shin before loading it on the next step.
		var blend := smoothstep(0.,1.,swing)
		var coast := swing*(1.-swing)
		var overshoot := (1.-stance)*coast*(1.-2.*swing)*exp(-8.*coast)
		advance-=speed*(stance*(1.-blend)+overshoot)
		var crest := .55
		roll=lerpf(release,crest,smoothstep(0.,.25,swing))
		roll=lerpf(roll,strike,smoothstep(.25,.93,swing))
		lift=pow(sin(PI*swing),2.)*.054
	# Integrate the sole's instantaneous radius as the contact patch
	# moves along the tread. Apply that offset along the turned shoe.
	var travel := sole_travel(roll)
	var x := side*(.087+sin(TOE_OUT)*travel)
	return Vector4(x,sole_height(roll)+lift,advance+cos(TOE_OUT)*travel,roll)

func stride(clip: String, phase: float) -> void:
	if clip not in ["idle","walk","run"]: return
	var pelvis := rest("upperleg01.L")
	var thigh := pelvis.distance_to(rest("lowerleg01.L"))
	var shin := rest("lowerleg01.L").distance_to(rest("foot.L"))
	var run := clip=="run"
	var feet: Array[Vector4]=[]
	for side in [1.,-1.]:
		var t := fposmod(phase+(.5 if side<0. else 0.),1.)
		feet.append(step_target(clip,t,side))
	if run:
		# Both run curves stay within reach, so the knees never snap to
		# full extension and the root can follow a smooth vertical arc.
		running_body(phase,player!=null)
	else:
		var height := pelvis.y+.001 if clip=="idle" else .875-.017*cos(2.*TAU*(phase-.023))
		var sway := .005+.002*sin(phase*TAU) if clip=="idle" else .019*sin(phase*TAU)
		for step in feet:
			var lateral := step.x-signf(step.x)*pelvis.x-sway
			var span := pow(thigh+shin-.0012,2.)-lateral*lateral-pow(step.z-pelvis.z,2.)
			height=minf(height,step.y+sqrt(maxf(0.,span)))
		var offset := Vector3.ZERO if clip=="idle" and player else Vector3(sway,height-pelvis.y,0.)
		skeleton.set_bone_pose_position(skeleton.find_bone("root"),rest("root")+offset)
	for i in 2:
		var step := feet[i]
		var ext := ".L" if i==0 else ".R"
		var sign_x := signf(step.x)
		var spread := RUN_TOE_OUT if run else TOE_OUT
		if clip=="idle": spread=.22+.048*sign_x
		var basis := Basis(Vector3.UP,sign_x*spread)*Basis(Vector3.RIGHT,step.w)
		solve_foot(ext,Vector3(step.x,step.y,step.z),basis,.027 if run else .108)

func solve_foot(ext: String, point: Vector3, basis: Basis, outward: float) -> void:
	var hip := skeleton.get_bone_global_pose(skeleton.find_bone("upperleg01"+ext)).origin
	var a := rest("lowerleg01"+ext)-rest("upperleg01"+ext)
	var b := rest("foot"+ext)-rest("lowerleg01"+ext)
	var line := point-hip
	var axis := line.normalized()
	var bend := Vector3(outward if ext==".L" else -outward,0.,1.).slide(axis).normalized()
	# Keep the same mirrored lengths and precision as the portable walk/run.
	var thigh := rest("upperleg01.L").distance_to(rest("lowerleg01.L"))
	var shin := rest("lowerleg01.L").distance_to(rest("foot.L"))
	var d := (thigh*thigh-shin*shin+line.length_squared())/(2.*line.length())
	var knee := axis*d+bend*sqrt(maxf(0.,thigh*thigh-d*d))
	orient_bone("upperleg01"+ext,Basis(Quaternion(a.normalized(),knee.normalized())))
	orient_bone("lowerleg01"+ext,Basis(Quaternion(b.normalized(),(line-knee).normalized())))
	orient_bone("foot"+ext,basis)
