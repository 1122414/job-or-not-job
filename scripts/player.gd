class_name OfficePlayer
extends CharacterBody3D

@export var walk_speed := 2.3
@export var run_speed := 5.5
@export var sensitivity := 0.0025
var game: Node3D
var frame_remaining := 0.0
var frame_yaw := 0.0
var yaw := 0.0
var pitch := -0.12
var camera: Camera3D
var pivot: Node3D
var spring: SpringArm3D
var visual: HumanVisual
var graduate: HumanVisual.GraduatePose
var passage := preload("res://scripts/graduate_boarding.gd").new()
var dialogue := preload("res://scripts/graduate_dialogue.gd").new()
var seat_from := Vector3.ZERO
var seat_yaw := 0.
var camera_from := Vector3.ZERO
var camera_shift := Vector3.ZERO
var seat_anchor := Vector3.ZERO
var seat_revision := -1
var presentation_revision := 0
var hand: Node3D
var held: OfficeProp
const GRASP := .16
const LIFT := .35
const LOW_GRIP := Vector3(.19,1.02,-.32)
var equip_time := LIFT
var inventory: Array[OfficeProp] = []
var bag_open := false
var bag_page := 0
var cooldown := 0.0
var swing := 0.0
var hit_pause := 0.0
var strike_action := -1
var strike_weapon: OfficeProp
var strike_dangerous := false
var strike_style := "strike"
var next_left := false
var strike_previous := Transform3D.IDENTITY
var strike_phase := 0.0
var strike_origin := Vector3.ZERO
var strike_yaw := 0.0
var strike_shape: Shape3D
var strike_parts: Array[CollisionShape3D]=[]
var hp := 100
var protection := 0.0
var dead := 0.0
var seated := false
var cushion_front := .275
var desk_keyboard: OfficeProp
var fitted_seat: Node3D
var fitting_active := false
var seat_body: PhysicsBody3D
var body_shape: CollisionShape3D

func _ready() -> void:
	body_shape=CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius=0.27
	capsule.height=1.75
	body_shape.shape=capsule
	body_shape.position.y=0.88
	add_child(body_shape)
	collision_mask=3
	visual = HumanVisual.new()
	visual.cast_id="protagonist"
	visual.outfit="casual"
	add_child(visual)
	hand=visual.grip
	graduate=visual.contacts as HumanVisual.GraduatePose
	graduate.player=self
	visual.animation.mixer_applied.connect(graduate.apply_pose)
	add_child(dialogue)
	dialogue.setup(self)
	visual.animation.mixer_applied.connect(sync_held.bind(true))
	visual.animation.mixer_applied.connect(graduate.finish_pose)
	pivot = Node3D.new()
	add_child(pivot)
	pivot.position.y = 1.6
	spring = SpringArm3D.new()
	pivot.add_child(spring)
	spring.spring_length = 3.1
	spring.position.x = 0.45
	spring.margin = 0.2
	# Keep the lens clear of window trim protruding beyond the wall collider.
	var camera_probe := SphereShape3D.new()
	camera_probe.radius = 0.25
	spring.shape = camera_probe
	spring.add_excluded_object(get_rid())
	camera = Camera3D.new()
	spring.add_child(camera)
	camera.current = true
	camera.fov = 65
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# A chapter cut skips months. The body and camera start facing the new
# location together, without carrying an empty-handed reading pose across.
func start_chapter(point: Vector3) -> void:
	position=point
	velocity=Vector3.ZERO
	yaw=0.
	pitch=-.08
	pivot.rotation=Vector3(pitch,yaw,0.)
	visual.rotation.y=yaw
	graduate.finish_transition()
	dialogue.clear_gesture()

func capture_permitted() -> bool:
	# Script fixtures and background windows must never own the desktop pointer.
	return game==get_tree().current_scene and not get_viewport().is_input_disabled() and DisplayServer.get_name()!="headless" and not "--no-mouse-capture" in OS.get_cmdline_user_args() and get_window().has_focus() and game.panels.page==""

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_EXIT_TREE]:
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		if is_instance_valid(game) and game.driving: game.driving.suspend_controls()

func forward() -> Vector3:
	return Vector3(-sin(yaw),0,-cos(yaw))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
		if event.pressed and event.button_index==MOUSE_BUTTON_LEFT and capture_permitted():
			Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		# The activation click must not also attack or throw an item.
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative)
	if dead > 0: return
	if game.in_vehicle():
		if event.is_action_pressed("interact"): game.interact()
		return
	if event.is_action_pressed("push") or event.is_action_pressed("kick"):
		game.close_interaction()
		attack("push" if event.is_action_pressed("push") else "kick")
	if event.is_action_pressed("attack"):
		if not stand_up(): return
		game.close_interaction()
		attack()
	if event.is_action_pressed("interact"): game.interact()
	if event.is_action_pressed("throw"):
		if not stand_up(): return
		release(true)
	if event.is_action_pressed("drop"): release(false)
	if event.is_action_pressed("store"): store_held()
	if event.is_action_pressed("cycle"): cycle_item()

func _physics_process(delta: float) -> void:
	pivot.position-=camera_shift
	camera_shift=Vector3.ZERO
	var restored: bool=presentation_revision!=game.restore_revision
	if restored:
		presentation_revision=game.restore_revision
		graduate.floor_lift=0.
		equip_time=LIFT
		if held: held.show()
		if not passage.vehicle and not graduate.seat_change: graduate.finish_transition()
	if graduate.seat_change and not passage.vehicle and (seat_revision!=game.restore_revision or position.distance_to(seat_anchor)>2.5 or game.in_vehicle()):
		graduate.finish_transition()
		if not game.in_vehicle(): visual.position=Vector3.ZERO
	passage.advance(self,delta)
	if restored and not passage.vehicle and not graduate.seat_change:
		# A save contains the authoritative location, never a half-played
		# approach to it. Do not interpolate from a different saved position.
		visual.animation.stop()
		visual.current=""
		visual.rotation.y=yaw
		fitting_active=false
		fitted_seat=null
		desk_keyboard=null
		visual.fit_seat(0.)
	graduate.advance(delta)
	if equip_time<LIFT:
		equip_time=minf(equip_time+delta,LIFT) if held and swing<=0. and dead<=0. else LIFT
		if held and equip_time>=GRASP: held.show()
	if game.driving.active and game.driving.active.boarding:
		pivot.rotation=Vector3(pitch,yaw,0)
		spring.spring_length=lerpf(spring.spring_length,6.4,1-exp(-delta*5))
		return
	if hit_pause>0:
		hit_pause=maxf(0,hit_pause-delta)
		visual.animation.speed_scale=0
		return
	cooldown = maxf(0,cooldown-delta)
	swing = maxf(0,swing-delta)
	if swing<=0 and (strike_action>=0 or strike_shape!=null or not strike_parts.is_empty()): cancel_strike()
	protection = maxf(0,protection-delta)
	if frame_remaining>0 and game.interviews.player_seated():
		frame_remaining=maxf(0,frame_remaining-delta)
		yaw=lerp_angle(yaw,frame_yaw,1-exp(-delta*7))
		pitch=lerpf(pitch,-0.06,1-exp(-delta*7))
	pivot.position.x=lerpf(pivot.position.x,0.48 if game.interviews.player_seated() else 0.0,1-exp(-delta*6))
	pivot.rotation = Vector3(pitch,yaw,0)
	pivot.position.y=lerpf(pivot.position.y,2.0 if game.driving.in_vehicle() else 1.32 if seated else 1.6,1.0-exp(-delta*5.0))
	if graduate.seat_change and not passage.vehicle:
		camera_shift=camera_from*(1.-graduate.blend_weight())
		pivot.position+=camera_shift
	spring.spring_length=lerpf(spring.spring_length,6.4 if game.driving.in_vehicle() else 2.15 if seated else 3.1,1.0-exp(-delta*5.0))
	# Camera-relative controls stay unchanged; feet follow the actual travel direction.
	var facing := atan2(-velocity.x,-velocity.z) if Vector2(velocity.x,velocity.z).length()>0.2 and swing<=0 and not seated else yaw
	if game.commons and game.commons.player_bench(): facing=game.commons.player_bench().rotation.y
	if game.home and game.home.sitting(): facing=0.0
	if game.meals:
		var meal_facing: Variant=game.meals.facing(self)
		if meal_facing!=null: facing=PI
	if passage.vehicle:
		visual.rotation.y=rotate_toward(visual.rotation.y,passage.facing,delta*12.)
	elif graduate.seat_change:
		visual.rotation.y=lerp_angle(seat_yaw,facing,graduate.blend_weight())
	else:
		var aim := lerp_angle(visual.rotation.y,facing,1.0-exp(-delta*14.0))
		visual.rotation.y=rotate_toward(visual.rotation.y,aim,delta*13.)
	var pose_speed: float=passage.WALK_SPEED if passage.walking else Vector2(velocity.x,velocity.z).length()
	var sitting := seated and not passage.walking
	var resting: bool=game.interviews.player_seated() or game.in_vehicle() or game.commons!=null and game.commons.player_bench()!=null or game.home!=null and game.home.sitting()
	visual.pose(pose_speed,swing>0,dead>0,sitting,resting and not passage.walking)
	if swing>0: visual.animation.speed_scale=1.0
	dialogue.update(delta)
	update_seat_fit(sitting)
	var seat_target := visual.seated_offset+Vector3.UP*visual.seat_delta+visual.basis*Vector3.FORWARD*visual.seat_forward
	var target := seat_target if seated else Vector3.UP*graduate.standing_lift()
	if passage.vehicle:
		passage.position_visual(self,seat_target)
	elif restored and not graduate.seat_change:
		visual.position=target
	else:
		visual.position=seat_from.lerp(target,graduate.blend_weight()) if graduate.seat_change else visual.position.move_toward(target,delta*2)
	body_shape.shape.height=1.3 if seated else 1.75
	body_shape.position.y=body_shape.shape.height*.5 if seated else 0.88
	sync_held()
	update_strike()
	if dead > 0:
		dead -= delta
		visual.rotation.z = 1.4
		if dead <= 0: respawn()
		return
	if game.in_vehicle():
		if game.driving.in_vehicle(): game.driving.sync_driver()
		else: game.transit.sync_passenger()
		return
	if not is_on_floor(): velocity.y -= 22 * delta
	var input := Input.get_vector("left","right","forward","back")
	if input.length()>0.1 or Input.is_action_just_pressed("jump"):
		if not stand_up(): return
	var direction := Vector3(input.x,0,input.y).rotated(Vector3.UP,yaw)
	var speed := run_speed if Input.is_action_pressed("run") else walk_speed
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if input.length() > 0.1: game.close_interaction()
	if Input.is_action_just_pressed("jump") and is_on_floor(): velocity.y = 7
	move_and_slide()
	if position.y < -8: hurt(100)

func attack(style: String="") -> void:
	if game.in_vehicle() or dead>0 or cooldown>0 or not stand_up(): return
	if style!="" and held: return
	cancel_strike()
	if held and equip_time<GRASP: finish_grasp()
	strike_style=style if style in ["push","kick"] else "strike" if held or not next_left else "strike_left"
	if style=="" and not held: next_left=not next_left
	visual.attack_style=strike_style
	cooldown = 0.5 if held and held.kind == "keyboard" else 0.7
	if strike_style=="kick": cooldown=.85
	swing = visual.animation.get_animation(strike_style).length+.03
	strike_action=game.next_action()
	strike_weapon=held
	strike_dangerous=held!=null and held.mass>=2.0 and Input.is_action_pressed("dangerous")
	strike_yaw=yaw
	strike_origin=global_position
	strike_phase=0.0
	if held:
		for child in held.get_children():
			if child is CollisionShape3D and not child.disabled: strike_parts.append(child)
	else:
		var fist := SphereShape3D.new()
		fist.radius=0.14 if strike_style=="kick" else .12 if strike_style=="push" else .10
		strike_shape=fist
	visual.current=strike_style
	visual.animation.play(strike_style,0.06)
	visual.animation.speed_scale=1.0
	strike_previous=strike_transform()

func cancel_strike() -> void:
	hit_pause=0
	visual.animation.speed_scale=1.0
	strike_action=-1
	strike_weapon=null
	strike_shape=null
	strike_parts.clear()
	swing=0.0

func strike_transform() -> Transform3D:
	if is_instance_valid(strike_weapon): return strike_weapon.global_transform
	if strike_style=="kick":
		var skeleton := visual.skeleton
		return skeleton.global_transform*skeleton.get_bone_global_pose(skeleton.find_bone("foot.R"))
	var palm := visual.contacts.palm("L" if strike_style=="strike_left" else "R")
	palm.origin+=palm.basis.y*0.04
	return palm

func update_strike() -> void:
	if strike_action<0: return
	if swing<=0 or dead>0 or seated or game.in_vehicle() or held!=strike_weapon or visual.current!=strike_style or absf(angle_difference(strike_yaw,yaw))>.6 or global_position.distance_to(strike_origin)>.75:
		cancel_strike()
		return
	visual.animation.speed_scale=1.0
	var phase := visual.animation.current_animation_position
	var current_transform := strike_transform()
	# Only the outward stroke can hit. Starting the sweep at the active boundary
	# prevents a wind-up overlap or the return stroke from damaging a target.
	var contact_start := .13 if strike_dangerous else .08
	if phase>=contact_start and phase<=(.32 if strike_dangerous else .28):
		var start := strike_previous if strike_phase>=contact_start else current_transform
		var distance := start.origin.distance_to(current_transform.origin)
		var angle := start.basis.get_rotation_quaternion().angle_to(current_transform.basis.get_rotation_quaternion())
		var steps := maxi(1,maxi(ceili(distance/.02),ceili(angle/.05)))
		var query := PhysicsShapeQueryParameters3D.new()
		query.margin=.01
		query.collision_mask=3
		var excluded: Array[RID]=[get_rid()]
		if is_instance_valid(held): excluded.append(held.get_rid())
		query.exclude=excluded
		for step in range(steps+1):
			var frame := start.interpolate_with(current_transform,float(step)/steps)
			var contacts: Array[Dictionary]=[]
			if strike_parts.is_empty():
				query.shape=strike_shape
				query.transform=frame
				contacts=get_world_3d().direct_space_state.intersect_shape(query,32)
			else:
				for part in strike_parts:
					query.shape=part.shape
					query.transform=frame*part.transform
					contacts.append_array(get_world_3d().direct_space_state.intersect_shape(query,32))
			if contacts.is_empty(): continue
			# Every solid blocks the stroke, including unavailable people and walls.
			var candidate: Node3D=contacts[0].collider
			var nearest := query.transform.origin.distance_squared_to(candidate.global_position)
			for contact in contacts:
				var node: Node3D=contact.collider
				if not (node is OfficeNPC or node is CityResident or node is OfficeProp or node is AutumnStoryPoint):
					if strike_dangerous: comic_contact(query.transform.origin,false)
					strike_action=-1
					return
				if node.global_position.distance_squared_to(query.transform.origin)<nearest:
					candidate=node
					nearest=node.global_position.distance_squared_to(query.transform.origin)
			apply_strike(candidate)
			strike_action=-1
			return
	strike_previous=current_transform
	strike_phase=phase
	strike_origin=global_position

func apply_strike(candidate: Node3D) -> void:
	var action := strike_action
	var dangerous := strike_dangerous
	var strength := 1.4 if dangerous else .25 if strike_style=="push" else .8 if strike_style=="kick" else .5
	if not candidate.visible or not game.can_see(self,candidate): return
	if candidate is AutumnStoryPoint:
		var before: int=candidate.hp
		candidate.hit(forward(),strength,action,dangerous)
		if candidate.hp<before: comic_contact(strike_transform().origin,candidate.down>0)
	elif candidate is OfficeNPC or candidate is CityResident:
		if not dangerous and not candidate.available(): return
		var before: int=candidate.hp
		candidate.hit(forward(),strength,action,dangerous)
		if strike_style in ["push","kick"] and candidate.down<=0: candidate.hit_push=forward()*3.0
		if candidate.hp<before: comic_contact(strike_transform().origin,candidate.hp==1 and candidate.down>0)
	elif candidate is OfficeProp:
		var prop_strength := 4.0 if held and held.kind=="monitor" else 2.5 if held else 0.4
		if candidate.strike(forward(),action,prop_strength): game.on_property_hit(candidate,action)
		else: game.say("徒手只能推撞，坚固家具需要重物或明确掀翻。")
		comic_contact(strike_transform().origin,false)

func comic_contact(point: Vector3,ko: bool) -> void:
	ComicImpact.show_hit(game,point,ko,strike_dangerous)
	hit_pause=.085 if strike_dangerous or ko else .045
	visual.animation.speed_scale=0
	game.impact()

func pick(prop: OfficeProp) -> void:
	if game.in_vehicle(): return
	cancel_strike()
	if not prop.portable():
		if prop.tip(forward(),game.next_action()):
			game.on_property_hit(prop,game.action_counter)
			game.say("已推掀 "+prop.title)
		return
	if held: store_held()
	# E stores the item. Reaching down and lifting it happens on equip.
	equip_time=0. if inventory.has(prop) and not seated and swing<=0. else LIFT
	inventory.erase(prop)
	prop.visible=equip_time>=GRASP
	held = prop
	prop.freeze = true
	prop.collision_layer = 0
	prop.collision_mask = 0
	prop.thrown = false
	prop.linear_velocity=Vector3.ZERO
	prop.angular_velocity=Vector3.ZERO
	sync_held()
	game.queue_save()

func type_at_keyboard() -> void:
	if not seated or visual.current!="work" or not is_instance_valid(desk_keyboard): return
	if not desk_keyboard.visible or desk_keyboard.position.distance_to(global_position+Vector3.UP*.8)>.8: return
	# Lean from the lower trunk to reach the physical keyboard with bent elbows.
	var sk := visual.skeleton
	sk.set_bone_pose_rotation(sk.find_bone("spine03"),Quaternion(Vector3.RIGHT,.075))
	sk.set_bone_pose_rotation(sk.find_bone("spine02"),Quaternion(Vector3.RIGHT,.04))
	for side in ["L","R"]:
		var left: bool=side=="L"
		var phase := visual.animation.current_animation_position*TAU*2+(.0 if left else PI)
		var palm := Transform3D(Basis(Vector3.LEFT,Vector3.FORWARD,Vector3.DOWN),Vector3(-.135 if left else .135,.044+.004*sin(phase),.008))
		visual.contacts.reach(side,desk_keyboard.global_transform*palm)
		visual.contacts.fingers(side,.16+.05*sin(phase))

func rest_hands_on_lap() -> void:
	if not seated or visual.current!="sit" or game.driving.in_vehicle(): return
	for side in ["L","R"]:
		var sk := visual.skeleton
		var hip := sk.get_bone_global_pose(sk.find_bone("upperleg01."+side)).origin
		var knee := sk.get_bone_global_pose(sk.find_bone("lowerleg01."+side)).origin
		var palm := hip.lerp(knee,.59)+Vector3(0,.095,0)
		var frame := Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
		visual.contacts.reach(side,sk.global_transform*Transform3D(frame,palm))
		visual.contacts.fingers(side,.12)

# The stylized thenar pad stands proud of the skeleton's metacarpal plane.
# Tilt the load-bearing surface toward the little finger on each mirrored hand.
func carry_plane(side: String) -> Basis:
	if swing>0 or not visual.is_stylized_cast(): return Basis.IDENTITY
	return Basis(Vector3.UP,-.4 if side=="R" else .4)

func sync_held(from_mixer := false) -> void:
	if not from_mixer and (graduate.seat_change or passage.walking) and not held: return
	if not from_mixer and held and equip_time<GRASP and swing<=0.: return
	type_at_keyboard()
	rest_hands_on_lap()
	if game.meals: game.meals.scene.apply(self)
	if game.driving and game.driving.active and not game.driving.active.boarding: game.driving.active.pose_driver(visual)
	if swing>0 and visual.current==strike_style and dead<=0 and strike_style!="kick":
		var phase := visual.animation.current_animation_position
		var extension := smoothstep(.04,.18,phase)*(1.0-smoothstep(.24,.42,phase))
		var palm_basis := Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP) if held else Basis(Vector3.UP,Vector3.FORWARD,Vector3.LEFT)
		var side := "L" if strike_style=="strike_left" else "R"
		var point := Vector3(-.20 if side=="L" else .20,visual.standing_height*.66,lerpf(-.26,-.70,extension))
		if strike_dangerous:
			# Two-handed lift, descending contact, then recovery; the held collider
			# follows this same evaluated palm path used by the damage sweep.
			var lift := smoothstep(0,.08,phase)*(1.0-smoothstep(.08,.24,phase))
			var descent := smoothstep(.08,.24,phase)*(1.0-smoothstep(.28,.45,phase))
			point=Vector3(.18,visual.standing_height*.66+lift*.50-descent*.42,-.30-descent*.43)
			palm_basis=Basis(Vector3.RIGHT,-.55*lift+.65*descent)*palm_basis
		visual.contacts.reach(side,visual.global_transform*Transform3D(palm_basis,point),smoothstep(0,.06,phase))
		if strike_style=="push":
			point.x=-.2
			visual.contacts.reach("L",visual.global_transform*Transform3D(palm_basis,point),smoothstep(0,.06,phase))
		visual.contacts.fingers(side,-.3 if held or strike_style=="push" else 1.8)
		if not held and side=="R" and strike_style!="push":
			var skeleton := visual.skeleton
			var thumb := skeleton.find_bone("finger1-1.R")
			var tip := skeleton.find_bone("finger1-3.R")
			var base := skeleton.get_bone_global_pose(thumb).origin
			var end := skeleton.get_bone_global_pose(tip).origin
			var target := skeleton.to_local(visual.contacts.palm("R")*Vector3(.035,.045,.045))
			visual.contacts.align_bone(thumb,end-base,target-base)
	if not is_instance_valid(held): return
	var grasp := smoothstep(0.,GRASP,equip_time)
	var palm := visual.contacts.palm("R")
	if swing<=0 and dead<=0:
		var frame := Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP)
		var support := Vector3(.20,visual.standing_height*.64,-.38)
		if visual.is_stylized_cast(): support=Vector3(.20,visual.standing_height*.71,-.39)
		support=LOW_GRIP.lerp(support,smoothstep(GRASP,LIFT,equip_time))
		var target := visual.global_transform*Transform3D(frame*carry_plane("R").inverse(),support)
		visual.contacts.reach("R",target,grasp)
		visual.contacts.fingers("R",-0.3,grasp)
		palm=target if grasp<1. else visual.contacts.palm("R")
	# Use the evaluated bone pose directly; BoneAttachment updates later in the
	# frame and otherwise leaves the rigid prop one frame behind the hand.
	var clearance := .0085 if swing<=0 and held.kind in ["keyboard","monitor"] else .006 if swing<=0 else OfficeProp.HAND_CLEARANCE
	var grip := held.in_palm()
	grip.origin+=Vector3.BACK*(clearance-OfficeProp.HAND_CLEARANCE)
	held.global_transform=palm*Transform3D(carry_plane("R"),Vector3.ZERO)*grip
	if held.kind in ["keyboard","monitor"]:
		var support := held.support_point()
		support.x=-support.x
		var target := Transform3D(held.global_basis*grip.basis.inverse()*carry_plane("L").inverse(),held.to_global(support)-held.global_basis.y*clearance)
		visual.contacts.reach("L",target,grasp)
		visual.contacts.fingers("L",-0.3,grasp)

func finish_grasp() -> void:
	if equip_time<GRASP: equip_time=GRASP
	held.show()
	sync_held()

func release(throwing: bool) -> void:
	if game.in_vehicle(): return
	if not held: return
	cancel_strike()
	finish_grasp()
	var prop := held
	graduate.transition(.18)
	held = null
	prop.freeze = false
	prop.collision_layer = prop.world_layer()
	prop.collision_mask = 3
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	game.queue_save()
	if throwing:
		prop.attack_id = game.next_action()
		prop.hits.clear()
		prop.thrown = true
		prop.flight_time = 3
		prop.apply_central_impulse((forward() * 14 + Vector3.UP * 3) * prop.mass)

func hurt(amount: int) -> void:
	stand_up()
	if protection > 0: return
	cancel_strike()
	hp = maxi(0,hp-amount)
	game.impact()

	if hp == 0:
		if game.commons: game.commons.player_slot=""
		seated=false
		game.driving.detach()
		game.transit.detach()
		dead = 2.0
		cooldown = 0
		swing = 0
		bag_open = false
		game.close_interaction()
		game.say("你倒下了。附近复活中，装备保留。")

func collect(prop: OfficeProp) -> void:
	if not prop.portable() or inventory.has(prop) or held==prop: return
	prop.freeze=true
	prop.collision_layer=0
	prop.collision_mask=0
	prop.thrown=false
	prop.hide()
	inventory.append(prop)
	game.say("已收纳 "+prop.title)
	game.queue_save()

func store_held() -> void:
	cancel_strike()
	if not held: return
	if not inventory.has(held): inventory.append(held)
	graduate.transition(.18)
	held.hide()
	held = null
	game.queue_save()

func cycle_item() -> void:
	if inventory.is_empty(): return
	var item := inventory[0]
	pick(item)
	game.queue_save()

func respawn() -> void:
	cancel_strike()
	if seat_body: remove_collision_exception_with(seat_body)
	seat_body=null
	seated=false
	if game.commons: game.commons.player_slot=""
	game.driving.detach()
	game.transit.detach()
	position = game.safe_spawn(global_position)
	velocity = Vector3.ZERO
	hp = 100
	protection = 5.0
	visual.rotation.z = 0
	game.say("已在附近复活 · 5 秒保护 · 装备与世界后果保留")

# Sample visible upholstery under both sit bones once on entry. Benches batch their
# slats into the streetscape, so their matching seat collider supplies the surface.
static func seat_surface(actor: CharacterBody3D,support: Node3D,facing: float) -> Vector2:
	var front := .275
	if not support:
		for furnishing: Node3D in actor.get_tree().get_nodes_in_group("seat_upholstery"):
			if furnishing.global_position.distance_to(actor.global_position)<.15:
				support=furnishing
				break
	var height := -INF
	for dx in [-.08,.08]:
		var origin := actor.global_position+Basis(Vector3.UP,facing)*Vector3(dx,.67,0)
		var ray := PhysicsRayQueryParameters3D.create(origin,origin+Vector3.DOWN*.42,3,[actor.get_rid()])
		var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and (support==null or hit.collider==support):
			height=maxf(height,hit.position.y-actor.global_position.y)
		if not support: continue
		for part: MeshInstance3D in support.find_children("*","MeshInstance3D",true,false):
			if part.skin or not part.mesh or not part.is_visible_in_tree(): continue
			var local := part.to_local(origin)
			var dir := part.global_basis.inverse()*Vector3.DOWN
			if not part.get_aabb().intersects_segment(local,local+dir*.42): continue
			var bounds := part.get_aabb()
			if part.mesh is BoxMesh and bounds.size.x>.5 and bounds.size.z>.4 and bounds.size.y<.18:
				var forward := Vector3.FORWARD.rotated(Vector3.UP,facing)
				var edge := 0.
				for corner in 8:
					edge=maxf(edge,(part.to_global(bounds.get_endpoint(corner))-actor.global_position).dot(forward))
				front=clampf(edge,.16,.38)
			var faces := part.mesh.get_faces()
			for i in range(0,faces.size(),3):
				var point: Variant=Geometry3D.ray_intersects_triangle(local,dir,faces[i],faces[i+1],faces[i+2])
				if point!=null:
					var y: float=part.to_global(point).y-actor.global_position.y
					if y>=.25 and y<=.67: height=maxf(height,y)
	return Vector2(height if is_finite(height) else .40,front)

func support_height(support: Node3D) -> float:
	var surface := seat_surface(self,support,yaw)
	cushion_front=surface.y
	return surface.x

func update_seat_fit(sitting: bool) -> void:
	var support: Node3D=seat_body
	if game.driving.active: support=game.driving.active
	elif game.transit.riding: support=game.transit.bus
	if sitting==fitting_active and (not sitting or support==fitted_seat): return
	fitted_seat=support if sitting else null
	fitting_active=sitting
	desk_keyboard=null
	if fitted_seat is OfficeProp and fitted_seat.stable_id.ends_with("_seat"):
		var id: String=fitted_seat.stable_id.trim_suffix("_seat")+"_keyboard"
		for prop in game.props:
			if prop.stable_id==id: desk_keyboard=prop; break
	var height := support_height(support) if sitting else 0.
	visual.fit_seat(height,cushion_front)

# Keep interaction, saves and collision queries at the authoritative seat or
# clear exit. Only the visible body and the camera travel the short approach.
func move_to_seat_or_exit(point: Vector3) -> void:
	var shift := position-point
	if shift.length()<=2.5:
		graduate.transition(.48,true)
		seat_from=visual.position+shift
		seat_yaw=visual.rotation.y
		seat_anchor=point
		seat_revision=game.restore_revision
		visual.position=seat_from
		camera_shift+=shift
		camera_from=camera_shift
		pivot.position+=shift
	else:
		graduate.finish_transition()
	position=point

func sit_at(point: Vector3,seat: PhysicsBody3D=null,facing: float=0) -> void:
	store_held()
	if seat_body: remove_collision_exception_with(seat_body)
	seat_body=seat
	if seat: add_collision_exception_with(seat)
	for prop in ([] if seat else game.props):
		if prop.stable_id.ends_with("_seat") and Vector2(prop.position.x-point.x,prop.position.z-point.z).length()<0.5:
			seat_body=prop
			add_collision_exception_with(prop)
			break
	fitting_active=false
	move_to_seat_or_exit(point)
	velocity=Vector3.ZERO
	yaw=facing
	seated=true

func stand_up() -> bool:
	if game.in_vehicle(): return false
	if not seated: return true
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius=0.28
	capsule.height=1.75
	query.shape=capsule
	query.margin=0.005
	query.collision_mask=3
	query.exclude=[get_rid()]
	var facing: float=game.commons.player_bench().rotation.y if game.commons and game.commons.player_bench() else yaw
	if game.home and game.home.sitting(): facing=0.0
	var offsets := [Vector3(0,0,0.85),Vector3(0.85,0,0),Vector3(-0.85,0,0),Vector3(0,0,1.5)]
	if game.commons and game.commons.player_bench(): offsets.push_front(Vector3(0,0,-.95))
	if game.home and game.home.sitting(): offsets.push_front(Vector3(0,0,-.95))
	for offset in offsets:
		var point: Vector3=position+offset.rotated(Vector3.UP,facing)
		query.transform.origin=point+Vector3.UP*0.94
		if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
			move_to_seat_or_exit(point)
			seated=false
			if seat_body: remove_collision_exception_with(seat_body)
			seat_body=null
			if game.commons: game.commons.player_slot=""
			if game.home: game.home.seat_owned=false
			game.queue_save()
			return true
	game.say("起身空间被挡住了，请先挪开周围物品。")
	return false

func frame_conversation(person: Node3D) -> void:
	var direction := person.position-position
	frame_yaw=atan2(-direction.x,-direction.z)
	frame_remaining=0.7

func look(relative: Vector2) -> void:
	frame_remaining=0
	yaw-=relative.x*sensitivity
	pitch=clampf(pitch-relative.y*sensitivity,-0.9,0.5)
