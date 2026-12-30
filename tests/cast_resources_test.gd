extends SceneTree

var failures := 0
func check(value: bool,message: String) -> void:
	if not value: push_error(message); failures+=1

func check_hair(part: MeshInstance3D, data: Dictionary) -> void:
	if part.name=="Fine hair":
		check(is_equal_approx(part.lod_bias,.055),"Flyaway LOD bias")
	if part.name not in ["Short hair","Soft fringe"]: return
	var uv: PackedVector2Array=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var ends:=PackedInt32Array()
	for v in uv.size():
		# The first half of the atlas contains the main locks and their ridges.
		if uv[v].x<.5 and (uv[v].y<.01 or uv[v].y>.99): ends.append(v)
	check(ends.size()==(4002 if part.name=="Short hair" else 948),"Full root and tip coverage: "+part.name)
	check(data.vertex_count<65536 and data.lods.size()==3,"Three hair detail levels: "+part.name)
	for level in data.lods:
		var bytes: PackedByteArray=level.index_data
		var used:=PackedByteArray()
		used.resize(uv.size())
		for offset in range(0,bytes.size(),2):
			var id:=bytes.decode_u16(offset)
			if id>=uv.size():
				check(false,"Hair LOD index out of bounds")
				return
			used[id]=1
		for id in ends:
			if not used[id]:
				check(false,"Hair LOD lost the root or tip of "+part.name)
				return
	print("HAIR_ENDPOINTS ",part.name," main_vertices=",ends.size()," levels=",data.lods.size())

func _initialize() -> void:
	var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/cast/provenance.json"))
	var ids:=[]
	for person in manifest.characters: ids.append(person.id)
	ids.sort()
	var expected:=HumanVisual.CAST_IDS.duplicate()
	expected.sort()
	check(ids==expected and ids.size()==9,"Manifest and runtime contain all nine named actors")
	for person in manifest.characters:
		var path := "res://assets/characters/cast/"+str(person.id)+".glb"
		check(FileAccess.get_sha256(path)==person.sha256,"Cast checksum: "+person.id)
		check(FileAccess.get_file_as_bytes(path).size()==person.bytes,"Cast source bytes: "+person.id)
		var model: Node=load(path).instantiate()
		var textures := {}
		var memory := 0
		for node in model.find_children("*","MeshInstance3D",true,false):
			for surface in range(node.mesh.get_surface_count()):
				var data := RenderingServer.mesh_get_surface(node.mesh.get_rid(),surface)
				check(not data.get("lods",[]).is_empty(),"Real LOD indices: "+person.id+"/"+str(node.name))
				if person.id=="protagonist": check_hair(node,data)
				var previous: int=data.index_count*(2 if data.vertex_count<65536 else 4)
				for lod in data.get("lods",[]):
					check(lod.index_data.size()>0 and lod.index_data.size()<previous,"LOD reduces indices")
					previous=lod.index_data.size()
				var material: StandardMaterial3D=node.mesh.surface_get_material(surface)
				if material.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
					check(material.alpha_antialiasing_mode==BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE,"Cutout edge coverage")
					check(material.alpha_antialiasing_edge<material.alpha_scissor_threshold,"Coverage edge precedes cutoff")
				for property in material.get_property_list():
					if not property.name.ends_with("_texture"): continue
					var texture: Variant=material.get(property.name)
					if not texture is Texture2D or textures.has(texture.resource_path): continue
					textures[texture.resource_path]=true
					var picture: Image=texture.get_image()
					check(picture.is_compressed() and picture.has_mipmaps(),"Real compressed mip chain: "+texture.resource_path)
					memory+=picture.get_data_size()
		if person.id in HumanVisual.STYLIZED_CAST:
			var count := 22 if person.id=="protagonist" else 5 if person.id in ["lin_lan","xu_jie"] else 6
			check(textures.size()==count and model.find_children("*","Skeleton3D",true,false)[0].get_bone_count()==163,"Expected garment maps and complete original rig: "+person.id)
			if person.id=="protagonist":
				check(person.textures.size()==count,"All graduate texture sources accounted for")
				for path_key in person.import_scripts:
					check(FileAccess.get_sha256("res://"+path_key)==person.import_scripts[path_key],"Graduate importer: "+path_key)
				for file in person.textures:
					var texture := "res://assets/characters/cast/"+str(file)
					check(textures.has(texture) and FileAccess.get_sha256(texture)==person.textures[file],"Imported graduate map: "+texture)
		check(memory<36*1024*1024,"Per-person texture budget 36 MiB: "+person.id)
		print("CAST_RESOURCE ",person.id," textures=",textures.size()," texture_bytes=",memory)
		model.free()
	print("CAST_RESOURCES_TEST failures=",failures)
	quit(failures)
