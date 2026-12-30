class_name HumanVisual
extends Node3D

static var library_cache := {}
static var material_cache := {}

static func clear_cache() -> void:
	library_cache.clear()
	material_cache.clear()

var outfit := "casual"
const CAST_IDS := ["protagonist","lin_lan","a_cheng","xiao_xia","zhou_gong","a_le","fang_zong","xu_jie","zhao_zong"]
const STYLIZED_CAST := CAST_IDS

func is_stylized_cast() -> bool:
	return cast_id in STYLIZED_CAST

var cast_id := ""
var use_authored_motion := true
var carrying := false
var blocking := false
var scene_action := ""
var attack_style := "strike"
var personality := ""
var variation := 0
var resident_index := -1
var skeleton: Skeleton3D
var animation: AnimationPlayer
var current := ""
var grip: Node3D
var seated_offset := Vector3.ZERO
var seat_delta := 0.0
var seat_forward := 0.0
var planted_legs := {}
var standing_height := 1.8
var face_meshes: Array[MeshInstance3D]=[]
var facial_expression := {}
var attention_target := Vector3.ZERO
var attention_enabled := false
var face_clock := 0.0
var response_brow := 0.
var contacts: HandContact
var shirt_panels: Array[MeshInstance3D]=[]
var low_fold := 0.
const GraduatePose = preload("res://scripts/graduate_pose.gd")
const GraduateAppearance = preload("res://scripts/graduate_appearance.gd")

func _ready() -> void:
	var model_path := "res://assets/characters/"+outfit+".glb" if cast_id.is_empty() else "res://assets/characters/cast/"+cast_id+".glb"
	var model: Node3D = load(model_path).instantiate()
	model.name="Model"
	model.rotation.y=PI
	add_child(model)
	apply_character_materials(model)
	for node in model.find_children("*","Skeleton3D",true,false): skeleton=node
	collect_surfaces(model)
	face_clock=float(variation%17)*0.19
	process_priority=1
	set_process(not cast_id.is_empty())
	animation=AnimationPlayer.new()
	add_child(animation)
	var lib_key := (cast_id if not cast_id.is_empty() else outfit)+("|a" if use_authored_motion else "|p")
	var library: AnimationLibrary=library_cache.get(lib_key)
	if library==null:
		library=AnimationLibrary.new()
		for clip in ["idle","walk","run","strike","strike_left","push","kick","work","sit","fallen","recoil","talk","sit_talk","carry","carry_idle","block","read","write","message","pause","beckon","move_box","phone_reply","box_message","story_read","story_listen","story_present","terminal_work"]: library.add_animation(clip,make_clip(clip))
		if use_authored_motion:
			var path := "res://assets/animations/quaternius_upper_body.res" if cast_id.is_empty() else "res://assets/animations/cast/"+cast_id+".res"
			var authored: AnimationLibrary=load(path)
			for clip in authored.get_animation_list():
				library.remove_animation(clip)
				var baked := authored.get_animation(clip)
				library.add_animation(clip,relaxed_idle(baked) if clip=="idle" else baked)
		library_cache[lib_key]=library
	animation.add_animation_library("",library)
	animation.play("idle")
	var hip := skeleton.get_bone_global_rest(skeleton.find_bone("upperleg01.L")).origin
	# Retarget the hip joint to the seat, rather than an arbitrary visual-root drop.
	seated_offset=Vector3(0,0.53-hip.y,0)
	if is_stylized_cast(): animation.mixer_applied.connect(plant_seated_feet)
	contacts=GraduatePose.new(self) if cast_id=="protagonist" else HandContact.new(self)
	if skeleton:
		var attachment := BoneAttachment3D.new()
		attachment.bone_name="wrist.R"
		skeleton.add_child(attachment)
		grip=Node3D.new()
		attachment.add_child(grip)
		grip.transform=contacts.palms.R

func collect_surfaces(model: Node3D) -> void:
	face_meshes.clear()
	shirt_panels.clear()
	if is_stylized_cast(): standing_height=0.0
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		if mesh.find_blend_shape_by_name("seated_fold")>=0:
			shirt_panels.append(mesh)
		elif mesh.get_blend_shape_count()>0 and mesh.find_blend_shape_by_name("seated_support")<0:
			face_meshes.append(mesh)
		if is_stylized_cast():
			standing_height=maxf(standing_height,mesh.mesh.get_aabb().end.y)
		elif not cast_id.is_empty() and mesh.name=="body": standing_height=mesh.get_aabb().end.y

func fold_shirt(amount: float) -> void:
	for panel in shirt_panels:
		panel.set_blend_shape_value(0,amount*(1.-low_fold))
		panel.set_blend_shape_value(1,amount*low_fold)

const RESIDENT_PALETTE := [
	Color("d8ceb8"), Color("9eb4c4"), Color("b8c4ae"), Color("d1b19f"),
	Color("b5b2c9"), Color("c7bf9e"), Color("8ea8a6"), Color("c8a6a4"),
	Color("a3b5c7"), Color("d2c6b4"), Color("9cb09b"), Color("bfa9b8")
]
const ROLE_TINT := {"boss":Color("c9c0b6"),"hr":Color("d6c8b5"),"lead":Color("b3cbd6"),"friend":Color("c0d1c0"),"group":Color("c5b6ca"),"guard":Color("8293ad"),"medic":Color("72b7ba")}
const SKIN_TINT := Color("e6dcd3")
const COVERAGE_SHADER := preload("res://assets/materials/character_coverage.gdshader")
const STRIPE_SHADER := preload("res://assets/materials/character_striped_fabric.gdshader")

func apply_character_materials(model: Node3D) -> void:
	if cast_id=="protagonist":
		GraduateAppearance.apply(model)
		return
	if is_stylized_cast(): return # Authored complexion, iris and fabrics.
	var tint: Color=Color.WHITE if not cast_id.is_empty() else ROLE_TINT.get(personality,Color.WHITE)
	if resident_index>=0: tint=RESIDENT_PALETTE[resident_index%RESIDENT_PALETTE.size()]
	var sss := RenderingServer.get_current_rendering_method()=="forward_plus"
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		var part := str(mesh.name).to_lower()
		for surface in range(mesh.mesh.get_surface_count()):
			var source := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if not source: continue
			var key := [source,cast_id,outfit,tint]
			if material_cache.has(key):
				mesh.set_surface_override_material(surface,material_cache[key])
				continue
			var material: Material
			if part=="shoes01" and cast_id.is_empty() and outfit=="casual":
				# Both upper sock cuffs share this UV island. Keep ankles and shoes.
				material=covered_material(source,Vector4(.89,0,1,.265),Color.WHITE,.87,.32,0.0)
			elif part=="female_elegantsuit01":
				var cloth := ShaderMaterial.new()
				cloth.shader=STRIPE_SHADER
				cloth.set_shader_parameter("diffuse_map",source.albedo_texture)
				cloth.set_shader_parameter("fabric_tint",source.albedo_color*tint)
				if source.normal_texture: cloth.set_shader_parameter("normal_map",source.normal_texture)
				if source.ao_texture: cloth.set_shader_parameter("ao_map",source.ao_texture)
				cloth.set_shader_parameter("normal_strength",.35 if source.normal_enabled else 0.0)
				material=cloth
			elif part=="body" or part=="eyes" or part.begins_with("eyebrow") or part.contains("suit"):
				var adjusted := source.duplicate() as StandardMaterial3D
				if part=="body":
					adjusted.albedo_color*=SKIN_TINT
					adjusted.roughness=.72
					adjusted.metallic_specular=.23
					adjusted.subsurf_scatter_enabled=sss
					adjusted.subsurf_scatter_strength=.055
				elif part=="eyes":
					adjusted.roughness=.31
					adjusted.metallic_specular=.34
				elif part.begins_with("eyebrow"):
					adjusted.albedo_color=Color("675347")
					adjusted.alpha_scissor_threshold=.23
					adjusted.alpha_antialiasing_edge=.13
				else:
					adjusted.albedo_color*=tint
					adjusted.roughness=maxf(.82,adjusted.roughness)
					adjusted.normal_scale*=.45
				material=adjusted
			if material:
				material_cache[key]=material
				mesh.set_surface_override_material(surface,material)

func covered_material(source: StandardMaterial3D,uv_bounds: Vector4,tint: Color,roughness: float,specular: float,sss: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader=COVERAGE_SHADER
	material.set_shader_parameter("covered_uv",uv_bounds)
	material.set_shader_parameter("diffuse_map",source.albedo_texture)
	material.set_shader_parameter("tint",source.albedo_color*tint)
	material.set_shader_parameter("roughness",roughness)
	material.set_shader_parameter("specular",specular)
	material.set_shader_parameter("subsurface",sss)
	return material

# Adjust a private copy once per library. The baked assets and support tracks stay intact.
func relaxed_idle(source: Animation) -> Animation:
	var idle := source.duplicate() as Animation
	idle.set_meta(&"authored_idle_source",source)
	for track in range(idle.get_track_count()):
		if idle.track_get_type(track)!=Animation.TYPE_ROTATION_3D: continue
		var bone := str(idle.track_get_path(track).get_concatenated_subnames())
		var side := -1.0 if bone.ends_with(".L") else 1.0
		if not (bone.begins_with("finger") or bone.begins_with("clavicle.") or bone.begins_with("upperarm01.")): continue
		for key in range(idle.track_get_key_count(track)):
			var rotation: Quaternion=idle.track_get_key_value(track,key)
			if bone.begins_with("finger"):
				rotation=rotation.slerp(Quaternion.IDENTITY,.32 if bone.begins_with("finger1") else .48)
			else:
				var angle:=.023 if bone.begins_with("clavicle.") else .038
				if cast_id in ["a_cheng","fang_zong","zhao_zong","xu_jie"] and bone.begins_with("upperarm01."):
					angle-=.19 # Leave palm clearance beside the tailored hip.
				rotation=Quaternion(Vector3.BACK,side*angle)*rotation
			idle.track_set_key_value(track,key,rotation.normalized())
	return idle

func face_position() -> Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin+Vector3(0,0.08,0))

# Explicit mouth weights are reserved for a synchronized voice/performance driver.
# A text conversation alone must not produce a looping fake mouth animation.
func set_facial_expression(values: Dictionary) -> void:
	facial_expression.clear()
	for key in ["blink","brow_raise","brow_lower","mouth_open"]:
		var value := float(values.get(key,0.0))
		facial_expression[key]=clampf(value,0.0,1.0) if is_finite(value) else 0.0

func set_attention(target: Vector3,enabled: bool) -> void:
	attention_target=target
	attention_enabled=enabled and target.is_finite()

func _process(delta: float) -> void:
	update_face(delta)

func update_face(delta: float) -> void:
	if cast_id.is_empty(): return
	face_clock+=delta
	var resting := current=="fallen"
	var blink_phase := fposmod(face_clock,3.8+float(variation%5)*0.27)
	var blink := sin(blink_phase/0.18*PI) if blink_phase<0.18 and not resting else 0.0
	for mesh in face_meshes:
		for id in range(mesh.get_blend_shape_count()):
			var key := String(mesh.mesh.get_blend_shape_name(id))
			var weight := float(facial_expression.get(key,0.0)) if not resting else 0.0
			if key=="brow_raise" and not resting and not facial_expression.has(key): weight=response_brow
			mesh.set_blend_shape_value(id,maxf(weight,blink) if key=="blink" else weight)
	for side in ["L","R"]:
		var eye := skeleton.find_bone("eye."+side)
		if eye<0: continue
		var target := Quaternion.IDENTITY
		if attention_enabled and not resting:
			var rest := skeleton.get_bone_rest(eye)
			var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(eye))
			var eye_frame := parent*rest
			var direction := eye_frame.affine_inverse()*skeleton.to_local(attention_target)
			if direction.z>0.01:
				target=Quaternion.from_euler(Vector3(clampf(-atan2(direction.y,direction.z),-0.15,0.15),clampf(atan2(direction.x,direction.z),-0.25,0.25),0))
		skeleton.set_bone_pose_rotation(eye,skeleton.get_bone_pose_rotation(eye).slerp(target,1.0-exp(-delta*12)))

func make_clip(clip: String) -> Animation:
	var anim := Animation.new()
	anim.length=4.0 if clip=="box_message" else 3.2 if clip=="phone_reply" else 1.8 if clip=="beckon" else 1.4 if clip=="move_box" else 0.32 if clip=="recoil" else 0.45 if clip in ["strike","strike_left","push","kick"] else 4.0 if clip in ["idle","sit","talk","sit_talk","story_read","story_listen","story_present"] else 1.0
	anim.loop_mode=Animation.LOOP_NONE if clip in ["strike","strike_left","push","kick","recoil","beckon","move_box","phone_reply","box_message"] else Animation.LOOP_LINEAR
	var bones := ["upperarm01.L","upperarm01.R","lowerarm01.L","lowerarm01.R","upperleg01.L","upperleg01.R","lowerleg01.L","lowerleg01.R","spine02","head","wrist.L","wrist.R","foot.L","foot.R"]
	# Every clip owns the same bones so an interrupted authored gesture cannot linger.
	bones.append_array(["spine05","spine03","spine01","neck01","clavicle.L","clavicle.R"])
	for side in ["L","R"]:
		for finger in range(1,6):
			for joint in range(1,4): bones.append("finger%d-%d.%s"%[finger,joint,side])
	var root_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(root_track,NodePath(str(get_path_to(skeleton))+":root"))
	var root_rest := skeleton.get_bone_rest(skeleton.find_bone("root")).origin
	var gait_samples := 128 if not cast_id.is_empty() and clip in ["walk","run","carry"] else 32
	for i in range(gait_samples+1):
		var phase := float(i)/gait_samples
		anim.position_track_insert_key(root_track,phase*anim.length,root_rest+Vector3.UP*gait_drop("walk" if clip=="carry" else clip,phase))
	for bone in bones:
		if skeleton.find_bone(bone)<0: continue
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track,NodePath(str(get_path_to(skeleton))+":"+bone))
		var samples := gait_samples if bone.begins_with("upperleg") or bone.begins_with("lowerleg") or bone.begins_with("foot") else 32
		for i in range(samples+1):
			var phase := float(i)/samples
			var wave := sin(phase*TAU)
			var euler := Vector3.ZERO
			if bone.begins_with("finger") and not bone.begins_with("finger1-"):
				euler.x=0.22 if clip!="strike" else 0.85
				if clip=="work": euler.x=0.12+0.07*sin(phase*TAU*2+float(bone.unicode_at(6)))
			if bone=="upperarm01.L": euler.z=-0.62
			if bone=="upperarm01.R": euler.z=0.62
			if clip in ["walk","run","carry"]:
				var amount := 0.5 if clip=="walk" else 0.8
				var side := "L" if bone.ends_with("L") else "R"
				var leg := gait_angles("walk" if clip=="carry" else clip,phase,side)
				if bone.begins_with("upperleg"): euler.x=leg.x
				if bone.begins_with("lowerleg"): euler.x=leg.y
				if bone.begins_with("foot"): euler.x=leg.z
				if bone=="upperarm01.L": euler.x=cos(phase*TAU)*amount*0.85
				if bone=="upperarm01.R": euler.x=-cos(phase*TAU)*amount*0.85
				if bone.begins_with("lowerarm"): euler.x=-0.35 if clip=="run" else 0.25
				if bone=="spine02": euler=Vector3(0.12 if clip=="run" else 0.025,wave*0.07,wave*0.025)
			elif clip in ["work","sit","sit_talk","read","write","message","pause","move_box","phone_reply","box_message"]:
				if bone.begins_with("upperleg"): euler.x=-1.4
				if bone.begins_with("lowerleg"): euler.x=1.4
				if not cast_id.is_empty() and (bone.begins_with("upperleg") or bone.begins_with("lowerleg") or bone.begins_with("foot")):
					var leg := seated_leg_angles("L" if bone.ends_with("L") else "R")
					euler.x=leg.x if bone.begins_with("upperleg") else leg.y if bone.begins_with("lowerleg") else leg.z
				if bone.begins_with("upperarm"): euler.x=-1.05; euler.z*=0.65
				if bone.begins_with("lowerarm"): euler.x=0.45+wave*0.025
				if bone=="spine02": euler.x=0.06+wave*0.012
				if bone=="head": euler.y=wave*0.025
				if bone.begins_with("wrist"): euler.x=wave*0.025 if clip=="work" else 0.05
				if clip in ["sit","sit_talk"]:
					if bone.begins_with("upperarm"): euler.x=-0.4
					if bone.begins_with("lowerarm"): euler.x=-0.3
			elif clip=="terminal_work":
				if bone=="spine02": euler.x=.42
				if bone=="spine03": euler.x=.18
				if bone=="head": euler.x=.12
				if bone.begins_with("upperarm"): euler=Vector3(-.4,0,-.25 if bone.ends_with("L") else .25)
				if bone.begins_with("lowerarm"): euler.x=-.3
			elif clip in ["story_read","story_listen","story_present"]:
				if bone=="spine02": euler=Vector3(.015+wave*.008,wave*.018,0)
				if bone=="head": euler.x=.15 if clip=="story_read" else sin(phase*TAU*2)*.025
				if clip=="story_read":
					if bone.begins_with("upperarm"): euler=Vector3(-.65,0,-.3 if bone.ends_with("L") else .3)
					if bone.begins_with("lowerarm"): euler.x=-.7
				elif clip=="story_present":
					if bone=="upperarm01.L": euler.x=-.3-wave*.12
					if bone=="lowerarm01.L": euler.x=-.4-wave*.1
			elif clip=="recoil":
				var flinch := sin(phase*PI)
				if bone=="spine02": euler.x=-0.18*flinch
				if bone=="head": euler.x=-0.10*flinch
				if bone.begins_with("lowerarm"): euler.x=-0.4*flinch
			elif clip=="block":
				if bone.begins_with("upperarm"): euler=Vector3(-1.0,0,-0.25 if bone.ends_with("L") else 0.25)
				if bone.begins_with("lowerarm"): euler.x=-1.1
				if bone=="spine02": euler.x=-0.08
			elif clip=="fallen":
				if bone=="spine02": euler=Vector3(0.06,0.10,-0.12)
				if bone=="head": euler=Vector3(0.12,0.18,0.16)
				if bone=="upperarm01.L": euler=Vector3(-0.32,0.16,-1.14)
				if bone=="upperarm01.R": euler=Vector3(-0.18,-0.22,0.88)
				if bone=="lowerarm01.L": euler.x=0.38
				if bone=="lowerarm01.R": euler.x=0.58
				if bone=="lowerleg01.R": euler.x=0.34
				if bone=="lowerleg01.L": euler.x=0.14
				if bone.begins_with("foot"): euler.x=0.18
			elif clip in ["push","kick"]:
				var drive := sin(phase*PI)
				if clip=="push":
					if bone.begins_with("upperarm"): euler=Vector3(-1.35*drive,0,(-.25 if bone.ends_with("L") else .25)*(1-drive))
					if bone.begins_with("lowerarm"): euler.x=-.6*(1-drive)
					if bone=="spine02": euler.x=.22*drive
				else:
					if bone=="upperleg01.R": euler.x=-1.25*drive
					if bone=="lowerleg01.R": euler.x=.3*drive
					if bone=="foot.R": euler.x=.25*drive
					if bone=="spine02": euler.x=-.18*drive
					if bone.begins_with("lowerarm"): euler.x=-.7
			elif clip in ["strike","strike_left"]:
				var punch := sin(phase*PI)
				if bone==("upperarm01.L" if clip=="strike_left" else "upperarm01.R"): euler=Vector3(-1.5*punch,0.25*punch if clip=="strike_left" else -0.25*punch,(-.62 if clip=="strike_left" else .62)*(1-punch))
				if bone==("lowerarm01.L" if clip=="strike_left" else "lowerarm01.R"): euler.x=-0.3*punch
				if bone=="spine02": euler.y=(.3 if clip=="strike_left" else -.3)*punch
			else:
				if bone=="spine02": euler.x=wave*0.012
				if bone=="head": euler.y=wave*(0.07 if personality=="friend" else 0.025)
				if personality=="boss" and bone.begins_with("lowerarm"): euler.x=-0.35
				if personality=="hr" and bone=="head": euler.x=wave*0.03
			if clip in ["carry","carry_idle","block"]:
				if bone.begins_with("upperarm"): euler=Vector3(-0.25,0,-1.05 if bone.ends_with("L") else 1.05)
				if bone.begins_with("lowerarm"): euler.x=-0.25
			if clip in ["read","write","message","pause"]:
				if bone=="head": euler.x=0.18 if clip!="pause" else 0.0; euler.y=0.14 if clip=="message" else wave*0.025
				if clip=="write" and bone=="wrist.R": euler.y=wave*0.10
				if clip=="message" and bone=="upperarm01.R": euler.x=-0.75
				if clip=="message" and bone=="lowerarm01.R": euler.x=-0.70
				if clip=="pause" and bone.begins_with("upperarm"): euler.x=-0.35
			if clip=="move_box":
				var reach := sin(minf(1.0,phase*1.5)*PI)
				if bone=="spine02": euler.x=0.06+0.22*reach; euler.y=-0.18*reach
				if bone=="upperarm01.L": euler.x=-1.05-0.48*reach
				if bone=="lowerarm01.L": euler.x=0.45+0.35*reach
				if bone=="head": euler.x=0.18+0.13*reach; euler.y=-0.12*reach
			if clip=="phone_reply":
				var phone_reach := sin(phase*PI)
				if bone=="upperarm01.L": euler.x=-1.05-0.18*phone_reach
				if bone=="lowerarm01.L": euler.x=-0.50-0.28*phone_reach
				if bone=="head": euler.x=0.12; euler.y=-0.14*phone_reach
			if clip=="box_message":
				var push_box := sin(minf(1.0,phase/0.28)*PI)
				var record := smoothstep(0.28,0.42,phase)*(1.0-smoothstep(0.78,0.96,phase))
				if bone=="spine02": euler.x=0.06+0.25*push_box; euler.y=-0.14*push_box
				if bone=="upperarm01.L": euler.x=-1.05-0.62*push_box-0.12*record
				if bone=="lowerarm01.L": euler.x=0.45+0.22*push_box-0.75*record
				if bone=="head": euler.x=0.10+0.18*record; euler.y=-0.28*record
			if clip=="beckon":
				var gesture := sin(phase*PI)
				if bone=="spine02": euler.y=0.13*gesture
				if bone=="upperarm01.R": euler.x=-0.55-0.50*gesture
				if bone=="lowerarm01.R": euler.x=-0.35-0.45*gesture
				if bone=="head": euler.y=-0.25*gesture
			if clip in ["talk","sit_talk"]:
				var gesture := pow(maxf(0,wave),2)*(0.65 if personality=="boss" else 1.2 if personality=="friend" else 0.85)
				var hand := "L" if personality=="friend" else "R"
				if bone=="upperarm01."+hand: euler.x-=gesture*0.25
				if bone=="lowerarm01."+hand: euler.x-=gesture*0.40
				if bone=="head": euler.x=wave*0.035; euler.y=wave*0.045
			anim.rotation_track_insert_key(track,phase*anim.length,Quaternion.from_euler(euler))
	return anim

# Flat-ground two-bone solve. Stance feet travel backwards at the world speed;
# swing feet clear the floor. Use imported proportions instead of fixed joint angles.
func gait_drop(clip: String,phase: float) -> float:
	if clip not in ["walk","run"]: return 0.0
	if is_stylized_cast() and clip=="walk":
		# A support leg straightens as the pelvis passes above it. The former
		# full-stride clamp kept the hips crouched even when both legs had room.
		var drop := -.025+.008*cos(phase*TAU*2)
		for side in ["L","R"]:
			var hip := skeleton.get_bone_global_rest(skeleton.find_bone("upperleg01."+side)).origin
			var knee := skeleton.get_bone_global_rest(skeleton.find_bone("lowerleg01."+side)).origin
			var ankle := skeleton.get_bone_global_rest(skeleton.find_bone("foot."+side)).origin
			var length := Vector2(knee.y-hip.y,knee.z-hip.z).length()+Vector2(ankle.y-knee.y,ankle.z-knee.z).length()-.002
			var target := gait_target(clip,phase,side)
			var forward := ankle.z+target.x-hip.z
			var depth := sqrt(maxf(0,length*length-forward*forward))+target.y
			drop=minf(drop,depth-(hip.y-ankle.y))
		return drop
	var drop := -0.10+0.012*cos(phase*TAU*2) if clip=="walk" else -0.125+0.008*sin(phase*TAU*2)
	if not cast_id.is_empty():
		# Shorter bodies need a lower hip for the same world-speed stride. Otherwise
		# the IK distance clamp silently shortens the stance and slides the foot.
		for side in ["L","R"]:
			var hip := skeleton.get_bone_global_rest(skeleton.find_bone("upperleg01."+side)).origin
			var knee := skeleton.get_bone_global_rest(skeleton.find_bone("lowerleg01."+side)).origin
			var ankle := skeleton.get_bone_global_rest(skeleton.find_bone("foot."+side)).origin
			var length := Vector2(knee.y-hip.y,knee.z-hip.z).length()+Vector2(ankle.y-knee.y,ankle.z-knee.z).length()-0.002
			var reach := (0.43 if clip=="run" else 0.37)+absf(ankle.z-hip.z)
			var max_depth := sqrt(maxf(0.0,length*length-reach*reach))
			drop=minf(drop,max_depth-(hip.y-ankle.y))
	return drop

func gait_angles(clip: String,phase: float,side: String) -> Vector3:
	var hip := skeleton.get_bone_global_rest(skeleton.find_bone("upperleg01."+side)).origin
	var knee := skeleton.get_bone_global_rest(skeleton.find_bone("lowerleg01."+side)).origin
	var ankle := skeleton.get_bone_global_rest(skeleton.find_bone("foot."+side)).origin
	var upper := Vector2(knee.y-hip.y,knee.z-hip.z)
	var lower := Vector2(ankle.y-knee.y,ankle.z-knee.z)
	var target := gait_target(clip,phase,side)
	var depth := hip.y+gait_drop(clip,phase)-ankle.y-target.y
	var forward := ankle.z+target.x-hip.z
	return solve_leg(upper,lower,depth,forward)

func gait_target(clip: String,phase: float,side: String) -> Vector2:
	var t := fposmod(phase+(0.5 if side=="R" else 0.0),1.0)
	var stance := 0.25 if clip=="run" else 0.5
	var reach := 0.43 if clip=="run" else 0.37
	var lift := 0.0
	var stride: float
	if t<stance:
		stride=lerpf(reach,-reach,t/stance)
	else:
		var swing := (t-stance)/(1.0-stance)
		stride=lerpf(-reach,reach,swing*swing*(3.0-2.0*swing))
		lift=sin(swing*PI)*(0.20 if clip=="run" else 0.12)
	return Vector2(stride,lift)

# Solve only on seat entry. The rear panel and underside of the thigh both carry
# weight. Re-evaluate after planting the feet because knee angle moves that panel.
func fit_seat(height: float,front_edge: float=.275) -> void:
	planted_legs.clear()
	if not shirt_panels.is_empty():
		# The car cushion lies between the sofa and the reference chair.
		if height>0.: low_fold=1.-smoothstep(.40,.45,height)
		fold_shirt(1. if height>0. else 0.)
	seat_delta=0
	seat_forward=0
	if height<=0 or not is_stylized_cast(): return
	# On higher chairs sit nearer the front edge so the cushion ends before
	# the calf. Low sofa and vehicle cushions retain their original anchor.
	seat_forward=.15*smoothstep(.425,.58,height)
	var pants := get_node("Model").find_child("Charcoal_twill",true,false) as MeshInstance3D
	var arrays := pants.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array=arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
	var higher := smoothstep(.425,.55,height)
	var samples: Array[int]=[]
	for i in vertices.size():
		if vertices[i].y>lerpf(.68,.73,higher) and vertices[i].y<.96 and vertices[i].z<lerpf(-.015,-.025,higher): samples.append(i)
	for step in 7:
		set_seated_legs(.53+seat_delta)
		var transforms: Array[Transform3D]=[]
		for i in pants.skin.get_bind_count():
			var bone := skeleton.find_bone(pants.skin.get_bind_name(i))
			transforms.append(skeleton.get_bone_global_pose(bone)*pants.skin.get_bind_pose(i))
		var lowest := INF
		for i in samples:
			var point := Vector3.ZERO
			for k in 4:
				var at := i*4+k
				point+=(transforms[indices[at]]*vertices[i])*weights[at]
			if absf(point.x)<.25 and absf(point.z+seat_forward)<lerpf(.18,.25,higher): lowest=minf(lowest,point.y)
		if not is_finite(lowest): break
		var error := height-.002-(lowest+seated_offset.y+seat_delta)
		if absf(error)<.0005 or step==6:
			if seat_forward>0:
				# A high cushion can support the hips while its front edge cuts into
				# the sloping thigh. Find where the posed trouser clears that edge.
				var backmost := INF
				for i in vertices.size():
					var point := Vector3.ZERO
					for k in 4:
						var at := i*4+k
						point+=(transforms[indices[at]]*vertices[i])*weights[at]
					var y := point.y+seated_offset.y+seat_delta
					if y<height-.002 and y>height-.15 and absf(point.x)<.29:
						backmost=minf(backmost,point.z)
				if is_finite(backmost):
					seat_forward=maxf(seat_forward,clampf(front_edge-backmost,0,front_edge))
			break
		seat_delta+=error

func set_seated_legs(hip_height: float) -> void:
	for side in ["L","R"]:
		var angles := seated_leg_angles(side,hip_height)
		var k := 0
		for joint in ["upperleg01.","lowerleg01.","foot."]:
			planted_legs[skeleton.find_bone(joint+side)]=Quaternion(Vector3.RIGHT,angles[k])
			k+=1
	plant_seated_feet()

func plant_seated_feet() -> void:
	for id in planted_legs: skeleton.set_bone_pose_rotation(id,planted_legs[id])

func seated_leg_angles(side: String,hip_height: float=.53) -> Vector3:
	var hip := skeleton.get_bone_global_rest(skeleton.find_bone("upperleg01."+side)).origin
	var knee := skeleton.get_bone_global_rest(skeleton.find_bone("lowerleg01."+side)).origin
	var ankle := skeleton.get_bone_global_rest(skeleton.find_bone("foot."+side)).origin
	var upper := Vector2(knee.y-hip.y,knee.z-hip.z)
	var lower := Vector2(ankle.y-knee.y,ankle.z-knee.z)
	var drop := hip_height-ankle.y
	var reach := upper.length()+lower.length()-.002
	var stride := minf(upper.length(),sqrt(maxf(0,reach*reach-drop*drop)))
	return solve_leg(upper,lower,drop,stride)

func solve_leg(upper: Vector2,lower: Vector2,depth: float,forward: float) -> Vector3:
	var upper_length := upper.length()
	var lower_length := lower.length()
	var distance := minf(Vector2(depth,forward).length(),upper_length+lower_length-0.001)
	var direction := atan2(forward,depth)
	var upper_angle := direction+acos(clampf((upper_length*upper_length+distance*distance-lower_length*lower_length)/(2*upper_length*distance),-1,1))
	var lower_angle := direction-acos(clampf((lower_length*lower_length+distance*distance-upper_length*upper_length)/(2*lower_length*distance),-1,1))
	var thigh := atan2(upper.y,-upper.x)-upper_angle
	var shin := upper_angle-lower_angle+atan2(lower.y,-lower.x)-atan2(upper.y,-upper.x)
	return Vector3(thigh,shin,-thigh-shin)

func pose(speed: float, attacking: bool, fallen: bool, working: bool = false, talking: bool = false, stunned: bool = false, conversing: bool = false) -> void:
	if fallen:
		if current!="fallen":
			facial_expression.clear()
			# Discard queued locomotion blends; body-root motion supplies the fall transition.
			animation.stop()
			animation.speed_scale=1.0
			animation.play("fallen")
			animation.advance(0)
			current="fallen"
		return
	var next := ("carry" if speed>0.2 else "carry_idle") if carrying else "recoil" if stunned else "block" if blocking else ("sit_talk" if conversing else "sit") if talking else "talk" if conversing and speed<0.2 else "work" if working else attack_style if attacking else "run" if speed>3.2 else "walk" if speed>0.2 else "idle"
	if talking and not stunned and not blocking and not attacking and speed<0.2 and scene_action!="": next=scene_action
	if not talking and not working and not carrying and not stunned and not blocking and not attacking and speed<.2 and scene_action in ["story_read","story_listen","story_present","terminal_work"]: next=scene_action
	if next!=current:
		var moving_change := next in ["walk","run","carry"] and current in ["walk","run","carry"]
		var phase := fposmod(animation.current_animation_position/animation.current_animation_length,1.0) if moving_change else 0.0
		if contacts is GraduatePose and not contacts.seat_change and current in ["idle","walk","run"] and next in ["idle","walk","run"]:
			contacts.transition(.18)
		animation.play(next,0.04 if stunned else 0.20)
		current=next
		if moving_change:animation.seek(phase*animation.get_animation(next).length,false)
		if next in ["idle","work"]: animation.seek(float(variation%11)/11.0,true)
	animation.speed_scale=speed/3.44 if next=="run" else speed/1.48 if next in ["walk","carry"] else 0.85+float(variation%5)*0.06
