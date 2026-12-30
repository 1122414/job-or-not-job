extends Node3D
## Transient performance for existing story choices. The phone and papers have
## no physics bodies, inventory IDs or save state. Equipped props take priority.
var player: Node3D
var human: HumanVisual
var listener: HumanVisual
var phone: Node3D
var folder: Node3D
var heading: Label3D
var action := ""
var time := 0.
var response := 0.
var revision := -1
var look := Vector2.ZERO

func setup(actor: Node3D) -> void:
	player=actor
	human=actor.visual
	human.animation.mixer_applied.connect(apply)

func make_phone() -> void:
	phone=Node3D.new()
	phone.name="Handset"
	add_child(phone)
	Shapes.box(phone,Vector3(.150,.074,.010),Vector3.ZERO,Color("20232b"))
	Shapes.box(phone,Vector3(.145,.069,.001),Vector3(0,0,.0052),Color("14262c"))
	Shapes.box(phone,Vector3(.028,.029,.002),Vector3(-.057,-.019,-.0057),Color("424551"))
	for x in [-.051,-.063]:
		Shapes.box(phone,Vector3(.009,.009,.002),Vector3(x,-.024,-.007),Color("111821"))

func make_folder() -> void:
	folder=Node3D.new()
	folder.name="Paperwork"
	add_child(folder)
	Shapes.box(folder,Vector3(.236,.318,.009),Vector3.ZERO,Color("26534e"))
	Shapes.box(folder,Vector3(.212,.297,.004),Vector3(0,0,.006),Color("f7f2e8"))
	Shapes.box(folder,Vector3(.006,.282,.001),Vector3(-.098,0,.0085),Color("338c7b"))
	Shapes.box(folder,Vector3(.071,.018,.005),Vector3(0,.15,.008),Color("b9c4c0"))
	for i in 12:
		var width := .171 if i%4!=3 else .115
		var y := .076-i*.016-floori(i/4.)*.014
		Shapes.box(folder,Vector3(width,.003,.001),Vector3(-.081+width*.5,y,.0085),Color("839193"))
	heading=Label3D.new()
	heading.font_size=36
	heading.pixel_size=.0005
	heading.outline_size=0
	heading.modulate=Color("183c38")
	heading.position=Vector3(0,.108,.009)
	folder.add_child(heading)

func clear_gesture() -> void:
	look=Vector2.ZERO
	action=""
	time=0.
	if phone: phone.hide()
	if folder: folder.hide()

func update(delta: float) -> void:
	var game: Node3D=player.game
	var free: bool=player.dead<=0. and player.swing<=0. and not game.in_vehicle()
	var target: Node3D=game.speaker
	if game.interviews.player_seated():
		var session: Dictionary=game.interviews.sessions[game.interviews.active_firm()]
		target=game.npc_for_role(InterviewFlow.HOSTS[session.action])
	var face: HumanVisual
	if free and (target is OfficeNPC or target is CityResident or target is AutumnStoryPoint):
		face=target.visual
	if revision!=game.restore_revision:
		clear_gesture()
	if face!=listener or revision!=game.restore_revision:
		listener=face
		response=0.
		revision=game.restore_revision
	response+=delta
	var available: bool=free and not player.held and not player.seated and human.current=="idle"
	var next: String=game.conversation.get("gesture","") if available else ""
	# Return the prop to waist level unless a move or real item takes over.
	var lowering := available and not action.is_empty() and next=="" and time>.18
	if lowering:
		next=action
		time=maxf(.18,time-1.5*delta)
	if next!=action:
		if action!="" and available: player.graduate.transition(.22)
		action=next
		time=0.
		if action=="phone" and not phone: make_phone()
		if action in ["resume","offer","portfolio"]:
			if not folder: make_folder()
			heading.text={"resume":"个人简历","offer":"接收通知","portfolio":"交付回执"}[action]
	if not lowering: time=minf(.59,time+delta)
	var reading := action in ["resume","offer","portfolio"]
	if folder: folder.visible=reading and time>=.18
	if phone: phone.visible=action=="phone" and time>=.18
	var goal := Vector2.ZERO
	var focus := Vector3.ZERO
	if is_instance_valid(listener):
		focus=listener.face_position()
		var vector := human.skeleton.global_basis.inverse()*(focus-human.face_position())
		if vector.z>.01:
			goal.x=clampf(-atan2(vector.y,vector.z),-.13,.13)
			goal.y=clampf(atan2(vector.x,vector.z),-.32,.32)
		# A single nod acknowledges the speaker. Mouth motion remains
		# reserved for synchronized facial cues.
		goal.x+=.085*smoothstep(.16,.36,response)*(1.-smoothstep(.36,.66,response))
	human.response_brow=.11*smoothstep(0.,.14,response)*(1.-smoothstep(.23,.66,response)) if listener else 0.
	if reading:
		goal=Vector2(.27,0.)
		focus=human.to_global(Vector3(0,1.27,-.41))
	human.set_attention(focus,reading or is_instance_valid(listener))
	look=look.lerp(goal,1.-exp(-delta*14.))

func apply() -> void:
	if player.dead>0. or player.swing>0. or player.game.in_vehicle(): return
	var sk := human.skeleton
	if look.length_squared()>.000001:
		for joint in ["neck01","head"]:
			var id := sk.find_bone(joint)
			var ratio := .38 if joint=="neck01" else .62
			var q := Quaternion.from_euler(Vector3(look.x,look.y,0.)*ratio)
			sk.set_bone_pose_rotation(id,(q*sk.get_bone_pose_rotation(id)).normalized())
	if action.is_empty() or player.held or player.seated: return
	var reach := smoothstep(0.,.18,time)
	var lift := smoothstep(.18,.59,time)
	if action=="phone":
		var low := Vector3(0.,.64,.768).normalized()
		var base := Transform3D(Basis(Vector3.RIGHT.cross(low),Vector3.RIGHT,low),Vector3(.235,1.10,-.37))
		# Keep the earpiece at the moving ear, with the microphone toward the jaw.
		var head := sk.get_bone_global_pose(sk.find_bone("head"))
		var outer := human.to_local(sk.to_global(head*Vector3(-.098,.043,-.015)))
		var up := Basis(Vector3.RIGHT,.56)*Vector3.UP
		var normal := Vector3.LEFT
		var ear := Transform3D(Basis(-up,normal.cross(-up),normal),outer+Vector3.RIGHT*.014-up*.044)
		var pose := base.interpolate_with(ear,lift)
		pose.origin+=Vector3(.072,0.,-.087)*sin(lift*PI)
		pose=human.global_transform*pose
		var turn := Basis(Vector3.BACK,1.3831)*Basis(Vector3.RIGHT,.1472)
		var offset := Vector3(-.00687,.05134,.00488)+turn.inverse()*Vector3(.02,.035,.008)
		var grip := Transform3D(turn.inverse(),offset)
		human.contacts.reach("R",pose*grip.affine_inverse(),reach)
		player.graduate.curl_phone(reach,lift)
		phone.global_transform=human.contacts.palm("R")*grip
	elif folder:
		var tilt := lerpf(-1.32,-.83,lift)
		var at := Vector3(0,1.02,-.32).lerp(Vector3(0,1.21,-.39),lift)
		folder.global_transform=human.global_transform*Transform3D(Basis(Vector3.RIGHT,tilt),at)
		for side in ["L","R"]:
			var sign_x := 1. if side=="R" else -1.
			var contact := Transform3D(Basis(Vector3.BACK,sign_x*.31),Vector3(sign_x*.087,-.052,-.0056))
			human.contacts.reach(side,folder.global_transform*contact,reach)
			human.contacts.fingers(side,-.30,reach)
