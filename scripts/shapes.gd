class_name Shapes
extends RefCounted

static var material_cache := {}
static var box_mesh_cache := {}

static func clear_cache() -> void:
	material_cache.clear()
	box_mesh_cache.clear()

static func material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m

static func shared_material(color: Color) -> StandardMaterial3D:
	var key := color.to_rgba32()
	if not material_cache.has(key): material_cache[key]=material(color)
	return material_cache[key]

static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var key := "%d_%d_%d" % [roundi(size.x*1000.0),roundi(size.y*1000.0),roundi(size.z*1000.0)]
	if not box_mesh_cache.has(key):
		var shape := BoxMesh.new()
		shape.size = size
		box_mesh_cache[key]=shape
	mesh.mesh = box_mesh_cache[key]
	mesh.material_override = shared_material(color)
	parent.add_child(mesh)
	mesh.position = pos
	return mesh

static func collider(parent: CollisionObject3D, size: Vector3, pos: Vector3 = Vector3.ZERO) -> void:
	var c := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	c.shape = shape
	parent.add_child(c)
	c.position = pos

static func solid(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	parent.add_child(body)
	body.position = pos
	box(body, size, Vector3.ZERO, color)
	collider(body, size)
	return body

static func label(parent: Node3D, text: String, pos: Vector3, size: int = 40) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 8
	l.pixel_size = 0.008
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(l)
	l.position = pos
	return l
