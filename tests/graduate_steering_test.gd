extends SceneTree
## Test actual skinned fingertips against the steering rim. A correct wrist
## attachment alone can still leave the fingers pointing along the wheel.
var failures := 0
const Posed = preload("res://tests/posed_vertices.gd")
var samples := []
var peak_gap := 0.
var deepest := 0.
var checks := 0
var bend := 0.
var palm_error := 0.
var clearance := INF
var checked_sleeves := 0

func _initialize() -> void: call_deferred("run")

func window_clearance(human: HumanVisual, car: CityCar) -> float:
	# The side glass slopes inward from the sill to the roof. Measure the
	# full posed sleeves and cuffs in the same frame as the steering wheel.
	var glass: MeshInstance3D=car.visual.doors[0].get_node("DoorLeftGlass")
	var bounds := glass.mesh.get_aabb()
	var relative := car.global_transform.affine_inverse()*human.skeleton.global_transform
	var margin := INF
	for part in human.find_children("*","MeshInstance3D",true,false):
		if not part.name.begins_with("Sleeves") and not part.name.begins_with("Rolled") and not part.name.begins_with("Turnback"): continue
		var matrices: Array[Transform3D]=[]
		for i in part.skin.get_bind_count():
			var id := human.skeleton.find_bone(part.skin.get_bind_name(i))
			matrices.append(relative*human.skeleton.get_bone_global_pose(id)*part.skin.get_bind_pose(i))
		for surface in part.mesh.get_surface_count():
			var data: Array=part.mesh.surface_get_arrays(surface)
			var points := Posed.positions(part,surface,data[Mesh.ARRAY_VERTEX])
			for i in points.size():
				var v := Vector3.ZERO
				for k in 4:
					var n := i*4+k
					v+=(matrices[data[Mesh.ARRAY_BONES][n]]*points[i])*data[Mesh.ARRAY_WEIGHTS][n]
				var window := lerpf(bounds.position.x,bounds.end.x,clampf((v.y-bounds.position.y)/bounds.size.y,0.,1.))
				margin=minf(margin,v.x-window)
				checked_sleeves+=1
	return margin

func measure(human: HumanVisual,wheel: MeshInstance3D) -> void:
	var torus := wheel.mesh as TorusMesh
	var radius := (torus.outer_radius+torus.inner_radius)*.5
	var tube := (torus.outer_radius-torus.inner_radius)*.5
	var sk := human.skeleton
	var relative := wheel.global_transform.affine_inverse()*sk.global_transform
	var gaps := {}
	for vertex in samples:
		var point: Vector3=relative*Posed.skin(sk,vertex)
		var gap := Vector2(Vector2(point.x,point.z).length()-radius,point.y).length()-tube
		deepest=maxf(deepest,-gap)
		gaps[vertex[0]]=minf(gap,gaps.get(vertex[0],INF))
	for side in ["L","R"]:
		var elbow := sk.get_bone_global_pose(sk.find_bone("lowerarm01."+side)).origin
		var wrist := sk.get_bone_global_pose(sk.find_bone("wrist."+side)).origin
		var middle := sk.get_bone_global_pose(sk.find_bone("finger3-1."+side)).origin
		bend=maxf(bend,rad_to_deg((wrist-elbow).angle_to(middle-wrist)))
		for digit in range(1,6):
			var key := "finger%d-3.%s"%[digit,side]
			peak_gap=maxf(peak_gap,gaps.get(key,INF))
			checks+=1

func run() -> void:
	var game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 6: await physics_frame
	var baseline := SaveGame.snapshot(game)
	var car: CityCar=game.driving.car_for("car_office")
	var p: OfficePlayer=game.player
	p.position=car.to_global(Vector3(-1.65,0,0))
	if not game.driving.enter(car): push_error("Enter parked car"); quit(1); return
	for i in 40: await physics_frame
	samples=Posed.hand_vertices(p.visual)
	sweep(p,car)
	if checked_sleeves==0 or clearance<.005:
		failures+=1
		push_error("Sleeves stay inside the closed driver's window")
	print("SLEEVE_WINDOW vertices=",checked_sleeves," clearance_mm=",clearance*1000.)
	if not SaveGame.restore(game,baseline): push_error("Restore bus stop"); quit(1); return
	game.transit.set_physics_process(false)
	p.position=CityLayout.STOPS[0].platform
	if not game.transit.board(0) or not game.driving.enter(game.transit.bus):
		push_error("Passenger to driver"); quit(1); return
	for i in 242: await physics_frame
	if game.driving.active!=game.transit.bus or game.transit.bus.boarding:
		push_error("Bus driver seated"); quit(1); return
	sweep(p,game.transit.bus)
	print("GRADUATE_STEERING_TEST failures=",failures)
	game.queue_free()
	await process_frame
	quit(failures)

func sweep(p: OfficePlayer,car: CityCar) -> void:
	peak_gap=0.
	deepest=0.
	checks=0
	bend=0.
	palm_error=0.
	for i in range(-8,9):
		car.steering=.58*i/8.
		car.animate_wheels(0.,false)
		car.pose_driver(p.visual)
		var wheel := car.bus_visual.steering_wheel if car.bus_mode else car.steering_wheel
		measure(p.visual,wheel)
		for side in ["L","R"]:
			palm_error=maxf(palm_error,p.visual.contacts.palm(side).origin.distance_to(car.palm_target(side).origin))
		if not car.bus_mode: clearance=minf(clearance,window_clearance(p.visual,car))
	if checks!=170 or peak_gap>.005 or deepest>.002 or palm_error>.01 or bend>45.:
		failures+=1
		push_error("Check finger contact, arm reach and wrist alignment for "+car.stable_id)
	print("GRIP ",car.stable_id," fingertips=",checks," gap_mm=",peak_gap*1000.," depth_mm=",deepest*1000.," palm_mm=",palm_error*1000.," bend_degrees=",bend)
