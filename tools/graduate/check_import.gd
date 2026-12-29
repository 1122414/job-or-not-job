extends SceneTree
## Run in a blank project containing graduate.glb after the default editor import.
## Loading the resulting PackedScene also exercises tangent generation on trims.

const CLIPS := ["Portrait", "idle", "walk", "run", "sit", "work"]

func _initialize() -> void:
	call_deferred("review")

func valid_surface(arrays: Array) -> bool:
	if arrays[Mesh.ARRAY_TEX_UV] == null or arrays[Mesh.ARRAY_TANGENT] == null:
		return false
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	if vertices.is_empty() or uv.size() != vertices.size() or tangents.size() != vertices.size() * 4:
		return false
	for i in vertices.size():
		var j := i * 4
		var axis := Vector3(tangents[j], tangents[j + 1], tangents[j + 2])
		if not vertices[i].is_finite() or not uv[i].is_finite() or not axis.is_finite():
			return false
		if absf(axis.length() - 1.) > .1 or not is_equal_approx(absf(tangents[j + 3]), 1.):
			return false
	return true

func review() -> void:
	var packed := load("res://graduate.glb") as PackedScene
	if not packed:
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	var rigs := scene.find_children("*", "Skeleton3D", true, false)
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	var parts := scene.find_children("*", "MeshInstance3D", true, false)
	if rigs.size() != 1 or players.size() != 1 or parts.size() != 49:
		push_error("Expected one skeleton, one animation player and 49 skinned meshes")
		scene.free()
		quit(1)
		return
	var rig: Skeleton3D = rigs[0]
	var player: AnimationPlayer = players[0]
	var failures := int(rig.get_bone_count() != 163)
	var vertices := 0
	for part: MeshInstance3D in parts:
		if not part.mesh or not part.skin or part.mesh.get_surface_count() == 0:
			push_error("Missing skin or mesh on " + str(part.name))
			failures += 1
			continue
		for index in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(index)
			vertices += arrays[Mesh.ARRAY_VERTEX].size()
			if not valid_surface(arrays):
				push_error("Missing or invalid geometry, UVs or tangents on " + str(part.name))
				failures += 1
	for clip in CLIPS:
		if not player.has_animation(clip) or player.get_animation(clip).length <= 0.:
			push_error("Missing or empty take " + clip)
			failures += 1
			continue
		player.play(clip, 0.)
		player.advance(0.)
		player.seek(player.current_animation_length * .48, true)
		rig.force_update_all_bone_transforms()
		for i in rig.get_bone_count():
			if not rig.get_bone_global_pose(i).is_finite():
				push_error("Non-finite bone pose in " + clip)
				failures += 1
	print("GRADUATE_IMPORT meshes=", parts.size(), " vertices=", vertices, " joints=", rig.get_bone_count(),
			" animations=", player.get_animation_list(), " failures=", failures)
	scene.free()
	quit(0 if failures == 0 else 1)
