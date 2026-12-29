extends HandContact
## Retarget only the graduate. Share joint targets between the portable
## clips and the in-memory preview without modifying the cast library.

var player: Node3D
var floor_lift := 0.

func at_home() -> bool:
	return player!=null and player.seated and player.game.home.sitting()

func at_desk() -> bool:
	return player!=null and player.seated and player.visual.current=="work" and is_instance_valid(player.desk_keyboard)

func reach(side: String, target: Transform3D, weight: float=1.) -> void:
	if at_home():
		rest_on_lap(side)
		return
	if not at_desk():
		super.reach(side,target,weight)
		return
	var animation: AnimationPlayer=player.visual.animation
	var phase := animation.current_animation_position/animation.current_animation_length
	type_at(side,player.desk_keyboard.global_transform,phase)

func fingers(side: String, curl: float, weight: float=1.) -> void:
	if at_home():
		super.fingers(side,.047)
	elif not at_desk():
		super.fingers(side,curl,weight)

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

func guide_elbow(ext: String, basis: Basis, flare: float) -> void:
	# Rotate around the shoulder-to-wrist line, keeping the reached hand still.
	var upper := skeleton.get_bone_global_pose(skeleton.find_bone("upperarm01"+ext))
	var axis := (skeleton.get_bone_global_pose(skeleton.find_bone("wrist"+ext)).origin-upper.origin).normalized()
	var elbow := skeleton.get_bone_global_pose(skeleton.find_bone("lowerarm01"+ext)).origin-upper.origin
	var pole := Vector3(flare if ext==".L" else -flare,-.86,-.66)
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
	var low := at_home()
	var height := .1284 if side=="L" else .1308
	if low: height=.099 if side=="L" else .100
	var contact := hip.lerp(knee,.68 if low else .675)+Vector3.UP*height
	var basis := Basis(Vector3.RIGHT,incline+(.060 if low else .01775))*Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
	skeleton.set_bone_pose_rotation(skeleton.find_bone("lowerarm02"+ext),Quaternion.IDENTITY)
	super.reach(side,skeleton.global_transform*Transform3D(basis,contact))
	if low: guide_elbow(ext,basis*palms[side].basis.inverse(),.765)
	else: distribute_twist(ext)

func fit_rug(height: float) -> void:
	# The game solves for the underlying floor. The home carpet is a second,
	# raised surface. Keep the pelvis fixed while raising the shoe soles.
	if not at_home() or height<=0: return
	var visual: HumanVisual=player.visual
	floor_lift=height
	for side in ["L","R"]:
		var rotations := visual.seated_leg_angles(side,.53+visual.seat_delta-height)
		for i in 3:
			var id := skeleton.find_bone(["upperleg01.","lowerleg01.","foot."][i]+side)
			visual.planted_legs[id]=Quaternion(Vector3.RIGHT,rotations[i])
	visual.plant_seated_feet()

func align_upper_body(clip: String) -> void:
	# The source has a pronounced forward hunch. Relax the chest and bring the
	# shoulders back without losing the original swing of either arm.
	if clip=="run":
		# Preserve the counter-rotation between shoulders and hips while
		# reducing the large torso twist of the stylised sprint.
		for key in ["spine01","spine02","spine03","spine05","neck01","head","clavicle.L","clavicle.R"]:
			var idx := skeleton.find_bone(key)
			var pose := skeleton.get_bone_pose_rotation(idx)
			skeleton.set_bone_pose_rotation(idx,pose.slerp(Quaternion.IDENTITY,.57).normalized())
		return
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

func step_target(clip: String, t: float, side: float) -> Vector4:
	if clip=="idle":
		return Vector4(side*.137,.0704476,.014+side*.037,0.)
	var run := clip=="run"
	var speed := 3.44 if run else 1.48
	var stance := .25 if run else .53333333
	var strike := -.08 if run else -.215
	var release := .69 if run else .376
	var advance := .33 if run else .317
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
		var crest := .95 if run else .55
		roll=lerpf(release,crest,smoothstep(0.,.25,swing))
		roll=lerpf(roll,strike,smoothstep(.25,.93,swing))
		lift=pow(sin(PI*swing),2.)*(.168 if run else .054)
	# Integrate the sole's instantaneous radius as the contact patch
	# moves along the tread. Apply that offset along the turned shoe.
	var travel := 0.
	for i in 8: travel+=sole_height(roll*(i+.5)/8.)*roll/8.
	var x := side*((.083 if run else .087)+sin(TOE_OUT)*travel)
	return Vector4(x,sole_height(roll)+lift,advance+cos(TOE_OUT)*travel,roll)

func stride(clip: String, phase: float) -> void:
	if clip not in ["idle","walk","run"]: return
	var root := rest("root")
	var pelvis := rest("upperleg01.L")
	var thigh := pelvis.distance_to(rest("lowerleg01.L"))
	var shin := rest("lowerleg01.L").distance_to(rest("foot.L"))
	var run := clip=="run"
	var height := .875-.017*cos(2.*TAU*(phase-.023))
	if run: height=.834-.043*cos(2.*TAU*(phase-.123))
	if clip=="idle": height=pelvis.y+.001
	var sway := (.012 if run else .019)*sin(phase*TAU)
	if clip=="idle": sway=.005+.002*sin(phase*TAU)
	var feet: Array[Vector4]=[]
	for side in [1.,-1.]:
		var t := fposmod(phase+(.5 if side<0. else 0.),1.)
		var step := step_target(clip,t,side)
		feet.append(step)
		var lateral: float=step.x-side*pelvis.x-sway
		var span := pow(thigh+shin-.0012,2.)-lateral*lateral-pow(step.z-pelvis.z,2.)
		height=minf(height,step.y+sqrt(maxf(0.,span)))
	skeleton.set_bone_pose_position(skeleton.find_bone("root"),root+Vector3(sway,height-pelvis.y,0.))
	for i in 2:
		var step := feet[i]
		var ext := ".L" if i==0 else ".R"
		var sign_x := signf(step.x)
		var hip := skeleton.get_bone_global_pose(skeleton.find_bone("upperleg01"+ext)).origin
		var line := Vector3(step.x,step.y,step.z)-hip
		var axis := line.normalized()
		var bend := Vector3(sign_x*.108,0.,1.).slide(axis).normalized()
		var d := (thigh*thigh-shin*shin+line.length_squared())/(2.*line.length())
		var knee := axis*d+bend*sqrt(maxf(0.,thigh*thigh-d*d))
		var a := rest("lowerleg01"+ext)-rest("upperleg01"+ext)
		var b := rest("foot"+ext)-rest("lowerleg01"+ext)
		orient_bone("upperleg01"+ext,Basis(Quaternion(a.normalized(),knee.normalized())))
		orient_bone("lowerleg01"+ext,Basis(Quaternion(b.normalized(),(line-knee).normalized())))
		var spread := .22+.048*sign_x if clip=="idle" else TOE_OUT
		orient_bone("foot"+ext,Basis(Vector3.UP,sign_x*spread)*Basis(Vector3.RIGHT,step.w))
