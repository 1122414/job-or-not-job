class_name OfficeDress
extends RefCounted

static var cylinder_cache := {}
static var fabric_noise: NoiseTexture2D
static var fabric_cache := {}
static var wood_cache := {}
static var leaf_mesh: SphereMesh
static var leaf_mat: StandardMaterial3D

static func clear_cache() -> void:
	cylinder_cache.clear()
	fabric_cache.clear()
	wood_cache.clear()
	fabric_noise=null
	leaf_mesh=null
	leaf_mat=null

static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var key := "%d_%d" % [roundi(radius*1000.0),roundi(height*1000.0)]
	if not cylinder_cache.has(key):
		var shape := CylinderMesh.new()
		shape.top_radius=radius
		shape.bottom_radius=radius
		shape.height=height
		shape.radial_segments=16
		cylinder_cache[key]=shape
	mesh.mesh=cylinder_cache[key]
	mesh.material_override=Shapes.shared_material(color)
	parent.add_child(mesh)
	mesh.position=pos
	return mesh

static func fabric(color: Color) -> StandardMaterial3D:
	var key := color.to_rgba32()
	if fabric_cache.has(key): return fabric_cache[key]
	if fabric_noise==null:
		var noise := FastNoiseLite.new()
		noise.seed=17
		noise.frequency=0.28
		fabric_noise=NoiseTexture2D.new()
		fabric_noise.width=128
		fabric_noise.height=128
		fabric_noise.noise=noise
		var gradient := Gradient.new()
		gradient.set_color(0,Color(0.65,0.65,0.65))
		gradient.set_color(1,Color(1,1,1))
		fabric_noise.color_ramp=gradient
	var mat := Shapes.material(color)
	mat.albedo_texture=fabric_noise
	mat.uv1_triplanar=true
	mat.uv1_scale=Vector3(2,2,2)
	fabric_cache[key]=mat
	return mat

static func wood(color: Color) -> StandardMaterial3D:
	var key := color.to_rgba32()
	if wood_cache.has(key): return wood_cache[key]
	var base: StandardMaterial3D=load("res://assets/materials/office_wood.tres")
	var mat: StandardMaterial3D=base.duplicate() if base else Shapes.material(color)
	mat.albedo_color=color
	mat.uv1_triplanar=true
	mat.uv1_scale=Vector3(0.65,0.65,0.65)
	mat.roughness=0.52
	wood_cache[key]=mat
	return mat

static func chair(parent: Node3D, pos: Vector3) -> void:
	var group := Node3D.new()
	parent.add_child(group)
	group.position=pos
	group.add_to_group("seat_upholstery",true)
	var black := Color("20252a")
	Shapes.box(group,Vector3(0.62,0.12,0.55),Vector3(0,0.52,0),black)
	var back := Shapes.box(group,Vector3(0.6,0.46,0.09),Vector3(0,0.78,0.23),Color("30353a"))
	back.rotation.x=-0.12
	cylinder(group,0.055,0.38,Vector3(0,0.27,0),Color("838a90"))
	for angle in range(5):
		var limb := Shapes.box(group,Vector3(0.065,0.045,0.42),Vector3.ZERO,black)
		limb.rotation.y=angle*TAU/5
		limb.position=Vector3(sin(limb.rotation.y)*0.16,0.1,cos(limb.rotation.y)*0.16)
		cylinder(group,0.055,0.065,limb.position*Vector3(1.8,1,1.8),black)
	for side in [-1,1]:
		Shapes.box(group,Vector3(0.045,0.3,0.045),Vector3(side*0.32,0.67,0),black)
		Shapes.box(group,Vector3(0.075,0.055,0.36),Vector3(side*0.32,0.82,0),black)

static func plant(parent: Node3D, pos: Vector3) -> void:
	cylinder(parent,0.22,0.4,pos+Vector3.UP*0.2,Color("d2d0c5"))
	if leaf_mesh==null:
		leaf_mesh=SphereMesh.new()
		leaf_mesh.radius=0.13
		leaf_mesh.height=0.7
		leaf_mat=Shapes.material(Color("3b5e3d"))
		leaf_mat.roughness=0.68
	for i in range(7):
		var angle := i*2.4
		var leaf := MeshInstance3D.new()
		leaf.mesh=leaf_mesh
		leaf.material_override=leaf_mat
		parent.add_child(leaf)
		leaf.position=pos+Vector3(sin(angle)*0.13,0.65+i*0.05,cos(angle)*0.13)
		leaf.rotation=Vector3(cos(angle)*0.45,angle,sin(angle)*0.45)
