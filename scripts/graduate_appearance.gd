extends RefCounted
## Keep the imported base materials immutable. Only the following parts need
## per-character lighting and alpha settings beyond the cast importer.

static func apply(model: Node3D) -> void:
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if mesh.name not in ["Face","Eyes","Soft fringe","Short hair","Fine hair","teeth_base","tongue01","Mouth"]: continue
		var mat := mesh.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		mesh.set_surface_override_material(0,mat)
		if mesh.name=="Soft fringe":
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color=Color(mat.albedo_color,.735)
			mat.normal_scale=.38
			mat.metallic_specular=.138
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			mat.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
			mat.alpha_scissor_threshold=.365
			mat.alpha_antialiasing_edge=.16
		if mesh.name=="Face":
			# Soften the transition into shadow at grazing angles without
			# changing the environment or adding a camera light.
			mat.diffuse_mode=BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			mat.albedo_color*=Color(1.081,1.085,1.094,1.)
			mat.normal_scale=.42
			mat.metallic_specular=.30
			mat.subsurf_scatter_enabled=RenderingServer.get_current_rendering_method()=="forward_plus"
			mat.subsurf_scatter_strength=.109
		elif mesh.name=="Eyes":
			# In the shadow of the upper lid the street light contributes
			# almost no specular response. Keep a faint reflected sky
			# confined to the iris texture, including its catchlight.
			mat.emission_enabled=true
			mat.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission=Color(1.,.97,.94)
			mat.emission_texture=mat.albedo_texture
			mat.emission_energy_multiplier=.274
			mat.roughness=.275
			mat.metallic_specular=.22
		elif String(mesh.name).begins_with("Short hair"):
			mat.albedo_color*=Color(1.20,1.20,1.22,1.)
			mat.metallic_specular=.20
			mat.normal_scale=.42
			mat.rim_enabled=true
			mat.rim=.084
			mat.rim_tint=.78
		# Let the fine strands blend over the clipped base. A depth pre-pass
		# over the dense cards exposes background colours at the part.
		if mesh.name=="Fine hair":
			mat.albedo_color=Color(mat.albedo_color,.497)
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh.name in ["teeth_base","tongue01","Mouth"]:
			mat.metallic_specular=.025
