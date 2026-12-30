@tool
extends "res://tools/import_cast.gd"
## Imported hair cards are separate strips. Mesh-wide simplification can
## remove the entire fringe before it removes a single row from other locks.

func _post_import(scene: Node) -> Object:
	super._post_import(scene)
	for part: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		if part.name in ["Short hair","Soft fringe"]:
			part.mesh=hair_mesh(part.mesh)
		elif part.name=="Fine hair":
			# The independent flyaways can use the ordinary generated levels.
			part.lod_bias=.055
	return scene

static func hair_mesh(source: ArrayMesh) -> ArrayMesh:
	var data:=source.surface_get_arrays(0)
	var uv: PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array=data[Mesh.ARRAY_INDEX]
	# Recover the grid from its UV edges, independent of importer index order.
	# U runs across the lock and V from root (.002) to tip (.998).
	var down:=PackedInt32Array()
	var across:=PackedInt32Array()
	for edges in [down,across]:
		edges.resize(uv.size())
		edges.fill(-1)
	for i in range(0,indices.size(),3):
		for j in 3:
			var a:=indices[i+j]
			var b:=indices[i+(j+1)%3]
			if uv[a].x==uv[b].x:
				if uv[a].y<uv[b].y: down[a]=b
				else: down[b]=a
			elif uv[a].y==uv[b].y:
				if uv[a].x<uv[b].x: across[a]=b
				else: across[b]=a

	# Screen-space error thresholds. Keep every broad lock, including the
	# centre ridge. Thin only the wisps in the last two atlas columns.
	var middle:=PackedInt32Array()
	var distant:=PackedInt32Array()
	var farthest:=PackedInt32Array()
	var cells:=0
	var strip:=0
	for root in uv.size():
		if uv[root].y>.01 or across[root]<0: continue
		var line:=PackedInt32Array([root])
		var row:=root
		while down[row]>=0:
			row=down[row]
			line.append(row)
		if uv[row].y<.99:
			push_error("Graduate hair strip no longer reaches its tip")
			return source
		cells+=line.size()-1
		strip+=1
		if uv[root].x>.5 and strip%2!=0: continue
		connect_rows(line,across,6,middle)
		if uv[root].x>.5 and strip%4!=0: continue
		connect_rows(line,across,4,distant)
		connect_rows(line,across,3,farthest)
	if cells*6!=indices.size():
		push_error("Graduate hair topology differs from groom.py")
		return source
	var result:=ArrayMesh.new()
	result.resource_name=source.resource_name
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{.0038:middle,.007:distant,.014:farthest})
	result.surface_set_material(0,source.surface_get_material(0))
	return result

static func connect_rows(line: PackedInt32Array,across: PackedInt32Array,steps: int,out: PackedInt32Array) -> void:
	var a:=line[0]
	var count:=mini(steps,line.size()-1)
	for i in range(1,count+1):
		var b:=line[roundi(float(i)*(line.size()-1)/count)]
		out.append_array(PackedInt32Array([a,b,across[a],across[a],b,across[b]]))
		a=b
