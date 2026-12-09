extends SceneTree
## Run with the graphical renderer. The main scene supplies the original player,
## office, sunlight and exposure. No review-only lights are added.
## godot --path . --script tests/review_stylized_protagonist.gd -- --isolated-startup --no-mouse-capture

const DEFAULT_DIR := "res://build/protagonist-semi-stylized"
const FLOOR_MARK := Vector3(-14, 0.015, 5)
const FULL_SPACING := 0.373
const PORTRAIT_SPACING := 0.28

var output_dir := DEFAULT_DIR
var viewport: SubViewport
var game: Node3D
var camera: Camera3D
var legacy: Node3D
var prototype: Node3D
var ground_marks := {}
var errors := 0

func _initialize() -> void:
	if get_script().resource_path.get_file() == "compare.gd":
		output_dir = get_script().resource_path.get_base_dir()
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	root.mode = Window.MODE_MINIMIZED
	root.set_disable_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	call_deferred("run")

func photograph(height: float, target: Vector3) -> Image:
	camera.size = height
	camera.global_position = target + Vector3(0, 0.025, 4.4)
	camera.look_at(target)
	camera.make_current()
	for frame in range(5):
		await process_frame
	RenderingServer.force_draw(false)
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image

func measure_ground(separation: float) -> void:
	# Freezing the main scene also disables its colliders. Sample both marks first.
	var positions: Array[Vector3] = []
	for direction in [Vector3.LEFT, Vector3.RIGHT]:
		var p: Vector3 = FLOOR_MARK + direction * separation
		var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.2, p + Vector3.DOWN)
		query.exclude = [game.player.get_rid()]
		var hit := game.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			push_error("Missing ground at comparison mark")
			errors += 1
			return
		p.y = hit.position.y
		positions.append(p)
	ground_marks[separation] = positions

func layout(yaw: float, separation: float) -> void:
	var marks: Array = ground_marks[separation]
	legacy.global_position = marks[0]
	prototype.global_position = marks[1]
	legacy.rotation.y = PI + yaw
	prototype.rotation.y = yaw

func eye_pixels(image: Image) -> Array:
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(output_dir.path_join("build.json")))
	var samples := []
	for side in [-1, 1]:
		var pigments := []
		for offset in [0.0, 0.0087, 0.018]:
			# Same eye projection as the GLB builder, measured from pupil towards the temple.
			var local_point := Vector3(side * (0.043 + offset), 1.62745, 0.122)
			var pixel := Vector2i(camera.unproject_position(prototype.to_global(local_point * float(stats.scale))))
			pigments.append(image.get_pixelv(pixel).to_html(false))
		var pupil := Color(pigments[0]).get_luminance()
		var iris := Color(pigments[1]).get_luminance()
		var sclera := Color(pigments[2]).get_luminance()
		if pupil >= iris or iris >= sclera:
			push_error("Portrait eye pigments failed: " + str(pigments))
			errors += 1
		samples.append(pigments)
	return samples

func write_png(image: Image, filename: String) -> void:
	if image.save_png(output_dir.path_join(filename)) != OK:
		push_error("Cannot save " + filename)
		errors += 1

func run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(1110, 1380)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_2X
	root.add_child(viewport)
	game = load("res://scenes/main.tscn").instantiate()
	viewport.add_child(game)
	for frame in range(10):
		await physics_frame
	if game.persistence_enabled:
		push_error("Comparison requires isolated startup")
		quit(1)
		return
	for canvas in game.find_children("*", "CanvasLayer", true, false):
		canvas.visible = false
	measure_ground(FULL_SPACING)
	measure_ground(PORTRAIT_SPACING)
	if errors:
		quit(errors)
		return
	game.process_mode = Node.PROCESS_MODE_DISABLED
	legacy = game.player.visual
	legacy.reparent(game)
	legacy.animation.play("idle")
	legacy.animation.seek(0.35, true)
	legacy.animation.pause()

	var document := GLTFDocument.new()
	var data := GLTFState.new()
	var path := output_dir.path_join("protagonist_semi_stylized.glb")
	if document.append_from_file(ProjectSettings.globalize_path(path), data) != OK:
		push_error("Cannot open " + path)
		quit(2)
		return
	prototype = document.generate_scene(data)
	game.add_child(prototype)
	camera = Camera3D.new()
	game.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT

	var full := Image.create_empty(2220, 1380, false, Image.FORMAT_RGB8)
	var angles := [0.0, 0.52]
	for i in range(angles.size()):
		layout(angles[i], FULL_SPACING)
		var view := await photograph(2.04, FLOOR_MARK + Vector3.UP * 0.91)
		full.blit_rect(view, Rect2i(Vector2i.ZERO, viewport.size), Vector2i(i * viewport.size.x, 0))
	write_png(full, "godot_compare_full.png")
	layout(0, PORTRAIT_SPACING)
	viewport.size = Vector2i(2160, 1080)
	var portrait := await photograph(0.51, FLOOR_MARK + Vector3.UP * 1.59)
	write_png(portrait, "godot_compare_face.png")
	var ground_levels := []
	for spacing in [FULL_SPACING, PORTRAIT_SPACING]:
		var marks: Array = ground_marks[spacing]
		ground_levels.append([marks[0].y, marks[1].y])
	var summary := {
		"engine": Engine.get_version_info().string, "scene": game.scene_file_path,
		"minute": game.payroll.minute, "sun_energy": game.sun.light_energy,
		"renderer": RenderingServer.get_current_rendering_method(), "glb_sha256": FileAccess.get_sha256(path),
		"legacy_cast": legacy.cast_id, "legacy_animation": "idle @ 0.35s", "ground_levels": ground_levels,
		"full_yaw_rad": angles, "full_size": [full.get_width(), full.get_height()],
		"portrait_size": [portrait.get_width(), portrait.get_height()], "pupil_iris_sclera_srgb": eye_pixels(portrait),
	}
	var report := FileAccess.open(output_dir.path_join("godot_review.json"), FileAccess.WRITE)
	if report:
		report.store_string(JSON.stringify(summary, "\t") + "\n")
		report.close()
	else:
		push_error("Cannot save Godot review report")
		errors += 1
	print("STYLIZED_GODOT_REVIEW ", summary)
	viewport.queue_free()
	for frame in range(3):
		await process_frame
	quit(errors)
