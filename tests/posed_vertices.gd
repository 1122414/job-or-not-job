extends RefCounted
## Evaluate the same morph-before-skin order as the visible animation.
static func positions(part: MeshInstance3D, surface: int, rest: PackedVector3Array) -> PackedVector3Array:
	var points := rest.duplicate()
	if not part.get_blend_shape_count(): return points
	var shapes := part.mesh.surface_get_blend_shape_arrays(surface)
	var absolute: bool=part.mesh.blend_shape_mode==Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for k in part.get_blend_shape_count():
		var weight := part.get_blend_shape_value(k)
		if is_zero_approx(weight): continue
		var shape: PackedVector3Array=shapes[k][Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i]+=weight*(shape[i]-rest[i] if absolute else shape[i])
	return points

# Cache bind-space hand samples once per character. Classify by the strongest
# joint, but include all weights when measuring the deformed skin.
static func hand_vertices(human: HumanVisual) -> Array:
	var samples := []
	var body: MeshInstance3D=human.find_children("body","MeshInstance3D",true,false)[0]
	var arrays := body.mesh.surface_get_arrays(0)
	var sk := human.skeleton
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var point: Vector3=arrays[Mesh.ARRAY_VERTEX][i]
		var strongest := 0.
		var name := ""
		for k in 4:
			var weight: float=arrays[Mesh.ARRAY_WEIGHTS][i*4+k]
			if weight>strongest:
				name=body.skin.get_bind_name(arrays[Mesh.ARRAY_BONES][i*4+k])
				strongest=weight
		if not name.begins_with("finger") and not name.begins_with("wrist"): continue
		var data := []
		for k in 4:
			var weight: float=arrays[Mesh.ARRAY_WEIGHTS][i*4+k]
			if weight<=0.: continue
			var bind: int=arrays[Mesh.ARRAY_BONES][i*4+k]
			data.append([sk.find_bone(body.skin.get_bind_name(bind)),body.skin.get_bind_pose(bind)*point,weight])
		samples.append([name,data])

	return samples

static func skin(sk: Skeleton3D, vertex: Array) -> Vector3:
	var point := Vector3.ZERO
	for influence in vertex[1]:
		point+=(sk.get_bone_global_pose(influence[0])*influence[1])*influence[2]
	return point
