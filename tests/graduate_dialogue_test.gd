extends SceneTree
const Posed = preload("res://tests/posed_vertices.gd")
var failures := 0
var game: Node3D
var player: OfficePlayer
var human: HumanVisual
var samples := []

func _initialize() -> void: call_deferred("run")

func check(ok: bool,detail: String) -> void:
	if not ok:
		push_error(detail)
		failures+=1

func frames(count: int) -> void:
	for i in count: await physics_frame

func contact(item: Node3D,call: bool) -> void:
	var mesh: MeshInstance3D=item.get_child(0)
	var half := mesh.get_aabb().size*.5
	var sk := human.skeleton
	var frame := item.global_transform.affine_inverse()*sk.global_transform
	var gaps := {}
	var depth := 0.
	for vertex in samples:
		var key: String=vertex[0]
		var p: Vector3=frame*Posed.skin(sk,vertex)
		var edge := p.abs()-half
		var gap := edge.max(Vector3.ZERO).length()+minf(0.,edge[edge.max_axis_index()])
		depth=maxf(depth,-gap)
		var digit := key.get_slice("-",0)+key.right(1)
		gaps[digit]=minf(gap,gaps.get(digit,INF))
	print("GESTURE ",item.name," penetration_mm=",depth*1000.," gaps_m=",gaps)
	check(depth<.002,"Hand skin clear of "+item.name)
	if call:
		for i in range(1,6):
			check(gaps.get("finger%dR"%i,INF)<.005,"Phone held by digit "+str(i))
		var head := sk.get_bone_global_pose(sk.find_bone("head"))
		var ear := sk.to_global(head*Vector3(-.098,.043,-.015))
		var gap := ear.distance_to(item.to_global(Vector3(-.044,0,.005)))
		var elbow := sk.get_bone_global_pose(sk.find_bone("lowerarm01.R")).origin
		var shoulder := sk.get_bone_global_pose(sk.find_bone("upperarm01.R")).origin
		check(gap<.014 and elbow.y<shoulder.y-.04,"Receiver at ear with lowered elbow")
		print("EAR_GAP_MM ",gap*1000.," ELBOW_DROP_MM ",(shoulder.y-elbow.y)*1000.)
	else:
		for side in ["L","R"]:
			check(minf(gaps.get("finger3"+side,INF),gaps.get("finger4"+side,INF))<.002,"Paper rests on "+side)

func run() -> void:
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	player=game.player
	human=player.visual
	samples=Posed.hand_vertices(human)
	await frames(10)
	var base := SaveGame.snapshot(game)
	game.story.start_new()
	var mentor: AutumnStoryPoint=game.story.points[0]
	player.position=mentor.position+Vector3.BACK*1.48
	game.interact(mentor)
	await frames(13)
	check(human.attention_enabled and human.attention_target.distance_to(mentor.visual.face_position())<.05,"Look at mentor")
	check(human.response_brow>0.,"Single acknowledgement")
	await frames(40)
	check(is_zero_approx(human.response_brow),"Nod ends while conversation stays open")
	for mesh in human.face_meshes:
		var index := mesh.find_blend_shape_by_name("mouth_open")
		if index>=0: check(mesh.get_blend_shape_value(index)==0.,"Silent dialogue has no looping mouth")
	game.story.refuse()
	var exit: AutumnStoryPoint=game.story.points[1]
	player.position=exit.position-Vector3.BACK*1.1
	player.yaw=PI
	await frames(28)
	game.interact(exit)
	await frames(42)
	check(player.dialogue.folder and player.dialogue.folder.visible,"Read resume at campus exit")
	if player.dialogue.folder:
		contact(player.dialogue.folder,false)
		var lifted := player.dialogue.folder.global_position.y
		game.choose(1)
		await frames(9)
		check(player.dialogue.folder.visible and player.dialogue.folder.global_position.y<lifted-.05,"Lower resume on pause")
		await frames(22)
		check(not player.dialogue.folder.visible and game.story.campus(),"Return to campus controls")
		game.interact(exit)
		await frames(42)
		check(player.dialogue.folder.visible,"Read again before leaving")
	game.choose(0)
	# Leaving campus cuts forward by months. Check the visible pose from
	# the first street frame, before a normal crossfade would settle.
	var max_yaw := 0.
	var max_palm := 0.
	for tick in 5:
		await physics_frame
		max_yaw=maxf(max_yaw,absf(angle_difference(human.rotation.y,player.yaw)))
		for side in ["L","R"]:
			max_palm=maxf(max_palm,human.to_local(human.contacts.palm(side).origin).y)
	print("STREET_CUT yaw_deg=",rad_to_deg(max_yaw)," palm_m=",max_palm)
	check(max_yaw<.01 and max_palm<.96,"Street starts facing forward, arms lowered")
	check(game.story.data.phase=="early_autumn" and not player.dialogue.folder.visible,"Leaving campus removes only presentation copy")
	game.story.accepted()
	var stop: WorkStation=game.stations.filter(func(w):return w.stable_id=="rest")[0]
	player.position=stop.position+Vector3.BACK*1.2
	player.yaw=0.
	await frames(28)
	game.story.open_call(stop)
	await frames(44)
	check(player.dialogue.phone and player.dialogue.phone.visible,"Handset during call")
	if player.dialogue.phone: contact(player.dialogue.phone,true)
	game.choose(1)
	await frames(4)
	check(game.conversation.get("gesture","")=="phone" and player.dialogue.phone.visible,"Answer keeps phone at ear")
	var ear := player.dialogue.phone.global_position
	game.choose(0)
	await frames(11)
	check(player.dialogue.phone.visible and player.dialogue.phone.global_position.y<ear.y-.10,"Lower phone before stowing it")
	await frames(22)
	check(game.story.data.call_done and not player.dialogue.phone.visible,"Hang up")
	var item: OfficeProp=game.props.filter(func(p):return p.kind=="keyboard")[0]
	player.pick(item)
	game.story.open_call(stop)
	await frames(17)
	check(not player.dialogue.phone.visible and player.held==item,"Handheld gameplay takes priority")
	player.store_held()
	game.close_interaction()
	check(SaveGame.restore(game,base),"Restore game")
	var resident: CityResident=game.population.residents[1]
	player.position=resident.position+Vector3.BACK*1.1
	game.interact(resident)
	await frames(10)
	check(human.attention_enabled and game.speaker==resident,"Look at resident")
	game.close_interaction()
	await frames(30)
	check(not human.attention_enabled and not player.dialogue.phone.visible and not player.dialogue.folder.visible,"Clear gaze and props")
	game.queue_free()
	await process_frame
	print("GRADUATE_DIALOGUE_TEST failures=",failures)
	quit(failures)
