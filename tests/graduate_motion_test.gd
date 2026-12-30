extends SceneTree
## The cast library mixer can pass its phase checks while the subsequent
## character-specific corrections still pop at the first displayed frame.
var game: Node3D
var player: OfficePlayer
var previous := {}
var peaks := {}
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures+=1

func measure(stage: String, frames: int, seated := false) -> void:
	var human := player.visual
	var rig := human.skeleton
	var peak := {"wrist":0., "foot":0., "head":0., "camera":0., "turn":0., "floor":0.}
	for frame in frames:
		await physics_frame
		var pivot := player.pivot.global_position
		if previous.has("camera"):
			peak.camera=maxf(peak.camera,previous.camera.distance_to(pivot))
			peak.turn=maxf(peak.turn,absf(angle_difference(previous.angle,human.rotation.y)))
		previous.camera=pivot
		previous.angle=human.rotation.y
		for joint in ["wrist.L","wrist.R","foot.L","foot.R","head"]:
			var bone := rig.get_bone_global_pose(rig.find_bone(joint))
			var at := bone.origin
			if joint.begins_with("foot."):
				var gap := rig.to_global(at).y-player.global_position.y-player.graduate.support(bone.basis)
				peak.floor=minf(peak.floor,gap)
			if seated: at=rig.to_global(at)
			var part: String=joint.get_slice(".",0)
			check(at.is_finite(),"Finite "+joint)
			if previous.has(joint): peak[part]=maxf(peak[part],previous[joint].distance_to(at))
			previous[joint]=at
		if player.held and player.held.visible:
			for side in ["L","R"]:
				var pad := player.held.support_point()
				if side=="L": pad.x=-pad.x
				check(player.held.to_global(pad).distance_to(human.contacts.palm(side).origin)<.01,"Both hands on the keyboard during "+stage)
	peaks[stage]=peak
	print("MOTION_STEP ",stage," ",peak," ",human.current)

func run() -> void:
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	player=game.player
	game.set_process(false)
	player.position=Vector3(0,0,21)
	player.yaw=0.
	await measure("rest",25)
	Input.action_press("forward")
	await measure("start",24)
	check(player.visual.current=="walk","Walk through real movement input")
	Input.action_press("run")
	await measure("accelerate",33)
	check(player.visual.current=="run","Shift enters run")
	Input.action_release("run")
	await measure("coast",19)
	Input.action_press("run")
	await measure("accelerate_again",16)
	Input.action_release("forward")
	Input.action_release("run")
	await measure("stop",25)
	check(player.visual.current=="idle","Stop returns to idle")
	Input.action_press("back")
	await measure("reverse",30)
	check(absf(angle_difference(player.visual.rotation.y,PI))<.03,"Turn finishes facing movement direction")
	Input.action_release("back")
	await measure("face_forward",30)
	var item: OfficeProp=game.props.filter(func(p):return p.kind=="keyboard")[0]
	item.position=player.position+Vector3(.06,.92,-.43)
	game.interact(item)
	check(player.inventory.has(item) and not item.visible,"E stores the actual keyboard")
	player.cycle_item()
	check(player.held==item and not player.inventory.has(item),"Single owner on equip")
	await measure("lift",25)
	check(item.visible and item.global_position.y>1.23,"Keyboard raised to carrying height")
	Input.action_press("forward")
	Input.action_press("run")
	await measure("held_run",24)
	Input.action_release("forward")
	Input.action_release("run")
	await measure("held_stop",18)
	player.release(true)
	check(not item.freeze and player.held==null,"Throw releases the same prop")
	await measure("release",16)
	player.position=game.home.seat_position()+Vector3(0,0,-1.35)
	previous.clear()
	await measure("approach",20,true)
	check(player.graduate.standing_lift()>.03,"Standing shoes rest on the rug")
	game.home.use_sofa()
	await measure("sit",40,true)
	check(game.home.sitting() and player.visual.current=="sit","Settle on actual sofa")
	check(player.visual.shirt_panels.all(func(p):return p.get_blend_shape_value(1)>.999),"Low-seat clothing settled")
	check(player.stand_up(),"Clear seat exit")
	await measure("stand",44,true)
	check(not player.seated and player.visual.position.distance_to(Vector3.UP*player.graduate.standing_lift())<.001,"Visual returns to movement origin")
	check(player.visual.shirt_panels.all(func(p):return p.get_blend_shape_value(0)==0. and p.get_blend_shape_value(1)==0.),"Standing clears the seat folds")
	for stage in ["start","accelerate","coast","accelerate_again","stop","reverse","face_forward","lift","held_run","held_stop","release"]:
		check(peaks[stage].foot<.26 and peaks[stage].wrist<.125 and peaks[stage].head<.065,"No single-frame gait jump "+stage)
		check(peaks[stage].turn<.25 and peaks[stage].floor>-.004,"Turn smoothly with soles clear of floor "+stage)
	for stage in ["sit","stand"]:
		check(peaks[stage].head<.13 and peaks[stage].foot<.19 and peaks[stage].wrist<.18,"Continuous visible seat transition "+stage)
		check(peaks[stage].camera<.13 and peaks[stage].floor>-.004,"Seat camera follows and shoes stay above floor "+stage)
	var second: OfficeProp=game.props.filter(func(p):return p.kind=="keyboard" and p!=item)[0]
	second.position=player.position+Vector3(.06,.92,-.43)
	game.interact(second)
	player.cycle_item()
	check(player.held==second and not second.visible,"Equip starts below the grasp point")
	player.attack()
	check(second.visible and player.strike_weapon==second and player.strike_previous==second.global_transform,"Immediate swing starts at the displayed keyboard")
	check(second.to_global(second.support_point()).distance_to(player.visual.contacts.palm("R").origin)<.01,"Swing starts at the actual palm")
	game.queue_free()
	await process_frame
	print("GRADUATE_MOTION_TEST failures=",failures)
	quit(mini(1,failures))
