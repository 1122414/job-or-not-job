extends "res://tests/review_live_protagonist.gd"
## Same recruitment, assigned workstation, sofa and street checks as the live
## protagonist. Substitute an in-memory model only inside the isolated test.

var loaded := false
var folds: Array[MeshInstance3D] = []
var directory := "res://build/graduate-20261229/game"
var file := "res://production/characters/graduate/graduate.glb"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--sample-motion" in args:
		push_error("Use motions.gd to sample the graduate without writing the production capture.")
		quit(1)
		return
	if not ("--no-mouse-capture" in args and "--isolated-startup" in args):
		push_error("Use --isolated-startup --no-mouse-capture")
		quit(1)
		return
	for arg in args:
		if arg.begins_with("--model="): file=arg.trim_prefix("--model=")
		if arg.begins_with("--output="): directory=arg.trim_prefix("--output=")
	root.set_flag(Window.FLAG_NO_FOCUS,true)
	root.mode=Window.MODE_MINIMIZED
	root.set_disable_input(true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	super._initialize()

func run() -> void:
	await super.run()
	folds.clear()
	HumanVisual.clear_cache()

func check(ok: bool, detail: String) -> void:
	super.check(ok,detail)
	# A missing desk also invalidates the following keyboard queries in the base test.
	if not ok: quit(1)

func frames(count: int) -> void:
	await super.frames(count)
	if loaded: return
	loaded=true
	var human: HumanVisual = game.player.visual
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	if doc.append_from_file(file,state,16)!=OK:
		push_error("Cannot parse "+file)
		quit(1)
		return
	var model := doc.generate_scene(state)
	var old := human.get_node("Model")
	var attachment := human.grip.get_parent()
	attachment.get_parent().remove_child(attachment)
	human.remove_child(old)
	model.name="Model"
	model.transform=old.transform
	human.add_child(model)
	human.skeleton=model.find_children("*","Skeleton3D",true,false)[0]
	human.skeleton.add_child(attachment)
	human.face_meshes.clear()
	var filtered := {}
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var mat := mesh.mesh.surface_get_material(0) as StandardMaterial3D
		if mat and mat.albedo_texture and not filtered.has(mat):
			# Runtime GLB parsing bypasses the editor's texture import. Without
			# mipmaps the fine strands and weave flicker in the game camera.
			var image := mat.albedo_texture.get_image()
			if not image.has_mipmaps() and image.generate_mipmaps()==OK:
				mat.albedo_texture=ImageTexture.create_from_image(image)
			mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				mat.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
				mat.alpha_antialiasing_edge=.025
			filtered[mat]=true
		if mesh.get_blend_shape_count()==0: continue
		# The game fits the feet and pelvis to each real seat. The GLB-only
		# 460 mm reference correction would intersect the higher office chair.
		if mesh.find_blend_shape_by_name("seated_support")>=0: continue
		if mesh.find_blend_shape_by_name("seated_fold")>=0: folds.append(mesh)
		else: human.face_meshes.append(mesh)
	check(folds.size()==11,"Seated shirt panels")
	human.contacts=HandContact.new(human)
	human.grip.transform=human.contacts.palms.R
	human.animation.clear_caches()
	human.animation.mixer_applied.connect(update_hems)
	old.free()
	print("IN_MEMORY_GRADUATE ",FileAccess.get_sha256(file)," seat_panels=",folds.size())

func update_hems() -> void:
	var seated: bool = game.player.seated
	for mesh in folds:
		mesh.set_blend_shape_value(0,1. if seated else 0.)

func shot(filename: String,target: Vector3,offset: Vector3,fov: float) -> void:
	if filename=="04_closeup_talk.png":
		# Keep the whole chin in frame while the player turns toward the resident.
		target=game.player.visual.face_position()-Vector3.UP*.066
		offset=offset.normalized()*1.12
		fov=30.
	camera.global_position=target+offset
	camera.fov=fov
	camera.look_at(target)
	camera.make_current()
	await process_frame
	await RenderingServer.frame_post_draw
	var im := view.get_texture().get_image()
	check(im.save_png(directory.path_join(filename))==OK,"Write "+filename)
	print("GRADUATE_FRAME ",filename," state=",game.player.visual.current)
