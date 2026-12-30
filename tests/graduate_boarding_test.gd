extends SceneTree
var game: Node3D
var player: OfficePlayer
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool,detail: String) -> void:
	if not ok:
		failures+=1
		push_error(detail)

func frames(n: int) -> void:
	for i in n: await physics_frame

func travel(vehicle: CityCar,enter: bool) -> void:
	var face := player.visual.face_position()
	var pivot := player.pivot.global_position
	var doorway := false
	var step := 0.
	var camera := 0.
	if vehicle.bus_mode:
		check(game.transit.board(0) if enter else game.transit.leave(),"Bus passage available")
	else:
		check(game.driving.enter(vehicle) if enter else game.driving.leave(),"Car passage available")
	check(game.in_vehicle()==enter and player.seated==enter,"Ownership is not deferred")
	var first := player.visual.face_position().distance_to(face)
	var last := vehicle.to_local(player.visual.global_position)
	for i in 172 if vehicle.bus_mode else 37:
		await physics_frame
		var now := player.visual.face_position()
		var current := vehicle.to_local(player.visual.global_position)
		step=maxf(step,now.distance_to(face))
		camera=maxf(camera,pivot.distance_to(player.pivot.global_position))
		if vehicle.bus_mode:
			if absf(current.x+1.255)<.04 and absf(current.z+1.34)<.18 and player.visual.current=="walk": doorway=true
			if (current.x+1.255)*(last.x+1.255)<0.:
				check(absf(current.z+1.34)<.24,"Cross the actual sliding-door aperture")
		elif absf(vehicle.visual.doors[0].rotation.y)>.65: doorway=true
		face=now
		pivot=player.pivot.global_position
		last=current
	check(first<.02 and step<.15 and camera<.15,"No pre-draw, body or pivot teleport")
	check(doorway,"Open door in use")
	check(not player.passage.vehicle and player.visual.current==("sit" if enter else "idle"),"Settles to correct clip")
	if not enter: check(player.visual.position.length()<.005,"Offset cleared on exit")
	print("PASSAGE ",vehicle.stable_id," enter=",enter," trigger_m=",first," peak_m=",step," camera_m=",camera)

func run() -> void:
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	player=game.player
	game.set_process(false)
	game.transit.set_physics_process(false)
	await frames(7)
	var car: CityCar=game.driving.car_for("car_office")
	player.position=car.to_global(Vector3(-1.65,0,0))
	player.yaw=car.rotation.y-PI/2.
	await frames(31)
	await travel(car,true)
	await travel(car,false)
	player.position=CityLayout.STOPS[0].platform
	player.yaw=0.
	await frames(31)
	await travel(game.transit.bus,true)
	await travel(game.transit.bus,false)
	var saved := SaveGame.snapshot(game)
	check(game.transit.board(0),"Board before save recovery")
	await frames(18)
	check(player.passage.walking,"Crossing the platform")
	var on_bus := SaveGame.snapshot(game)
	check(SaveGame.restore(game,on_bus),"Reload in the middle of boarding")
	await frames(2)
	var fitted := player.visual.seated_offset+Vector3.UP*player.visual.seat_delta+player.visual.basis*Vector3.FORWARD*player.visual.seat_forward
	check(game.transit.riding and not player.passage.vehicle and player.visual.position.distance_to(fitted)<.002 and player.camera_shift.length()<.001,"Restore on board without walking from the old platform")
	check(SaveGame.restore(game,saved),"Return to stop")
	await frames(3)
	check(game.transit.board(0),"Start a second trip")
	await frames(18)
	var before := player.visual.face_position()
	check(game.transit.leave(),"Reverse during boarding")
	await frames(2)
	check(before.distance_to(player.visual.face_position())<.15,"Retrace the interrupted route")
	await frames(35)
	check(not game.in_vehicle() and not player.passage.vehicle and player.visual.position.length()<.005,"Reverse ends on platform")
	check(game.transit.board(0),"Board again")
	await frames(18)
	check(SaveGame.restore(game,saved),"Load outside stop during trip")
	await frames(5)
	check(not player.passage.vehicle and not game.in_vehicle() and player.visual.position.length()<.005 and player.camera_shift.length()<.001,"Loading removes transient offsets")
	game.queue_free()
	await process_frame
	print("GRADUATE_BOARDING_TEST failures=",failures)
	quit(failures)
