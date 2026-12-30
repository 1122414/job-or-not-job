extends RefCounted
## Presentation only. The passenger and driver systems still own the player's
## physics position, occupancy, usable exits, controls and persistence.
const SIT_TIME := .46
const WALK_SPEED := 2.75
var vehicle: CityCar
var entering := false
var walking := false
var route: Curve3D
var elapsed := 0.
var walk_time := 0.
var revision := -1
var side := -1.
var outside := Vector3.ZERO
var boarding_transform: Transform3D
var seat := Vector3.ZERO
var stance := Vector3.ZERO
var point := Vector3.ZERO
var facing := 0.
var weight := 0.

func begin(actor: Node3D, car: CityCar, pavement: Vector3, boarding: bool) -> void:
	var before: Vector3=actor.visual.position
	var reverse := vehicle==car and entering!=boarding and outside.distance_to(pavement)<.3
	var backtrack := maxf(0.,walk_time+SIT_TIME-elapsed) if reverse else 0.
	if vehicle: finish(actor)
	if car.boarding or car.bus_mode and (car.taken or car.crashed): return
	var start := car.to_local(pavement)
	if car.bus_mode and start.x>-.9: return
	vehicle=car
	entering=boarding
	revision=actor.game.restore_revision
	elapsed=backtrack
	outside=pavement
	boarding_transform=car.global_transform
	side=signf(start.x)
	seat=Vector3(.65,.40,-.4) if car.bus_mode else car.seat()
	stance=start
	walk_time=0.
	if car.bus_mode:
		# Cross the centre of the sliding doors before traversing the aisle.
		# Offset the final standing point to the front of the reserved seat.
		route=Curve3D.new()
		stance=seat+Vector3.FORWARD*.82
		for p in [start,Vector3(-1.81,0,-1.34),Vector3(-1.42,.08,-1.34),Vector3(-1.03,.40,-1.34),stance]:
			route.add_point(p)
		walk_time=route.get_baked_length()/WALK_SPEED
	walking=(elapsed if entering else walk_time+SIT_TIME-elapsed)<walk_time
	# The interaction relocates the collider synchronously. Preserve this
	# frame, including redraws before the next physics tick.
	var shift := (pavement-car.to_global(seat))*(1. if entering else -1.)
	actor.visual.position=before+shift
	actor.camera_shift+=shift
	actor.pivot.position+=shift
	actor.graduate.transition(.18 if walking else SIT_TIME,not walking)

func finish(actor: Node3D) -> void:
	if vehicle and not vehicle.bus_mode: vehicle.visual.set_door(side,0.)
	vehicle=null
	route=null
	walking=false
	actor.graduate.finish_transition()
	if not actor.seated: actor.visual.position=Vector3.ZERO

func advance(actor: Node3D, delta: float) -> void:
	if not vehicle: return
	elapsed+=delta
	var duration := walk_time+SIT_TIME
	var moved: bool=not entering and (actor.global_position.distance_to(outside)>.18 or actor.held or actor.swing>0.)
	if elapsed>=duration or revision!=actor.game.restore_revision or moved or entering!=actor.game.in_vehicle() or actor.dead>0. or vehicle.boarding:
		finish(actor)
		return
	var t := elapsed if entering else duration-elapsed
	var riding: bool=t>=walk_time
	if walking and riding: actor.graduate.transition(SIT_TIME,true)
	walking=not riding
	var frame := boarding_transform if not entering or vehicle.bus_mode else vehicle.global_transform
	if walking:
		var length := t*WALK_SPEED
		point=frame*route.sample_baked(length)
		var direction := frame.basis*(route.sample_baked(length+.20)-route.sample_baked(maxf(0.,length-.20)))
		if not entering: direction=-direction
		facing=atan2(-direction.x,-direction.z)
		weight=0.
	else:
		weight=smoothstep(walk_time,duration,t)
		facing=frame.basis.get_euler().y
		point=frame*stance.lerp(seat,weight)
		if not vehicle.bus_mode:
			var door := smoothstep(0.,.13,t)*(1.-smoothstep(.31,SIT_TIME,t))
			vehicle.visual.set_door(side,door)

func position_visual(actor: Node3D,seat_offset: Vector3) -> void:
	var offset: Vector3=point-actor.global_position
	actor.visual.position=offset+seat_offset*weight
	if vehicle and not vehicle.bus_mode:
		# Duck below the roof while crossing the sill.
		actor.visual.position.y-=sin(PI*weight)*.13
	actor.camera_shift=offset
	actor.pivot.position+=offset
