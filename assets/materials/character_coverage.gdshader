shader_type spatial;

// Bounds are in the original MakeHuman UV atlas for this specific outfit.
uniform vec4 covered_uv;
uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float specular : hint_range(0.0, 1.0) = 0.25;
uniform float subsurface : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	if (all(greaterThanEqual(UV, covered_uv.xy)) && all(lessThanEqual(UV, covered_uv.zw))) {
		discard;
	}
	ALBEDO = texture(diffuse_map, UV).rgb * tint.rgb;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	SSS_STRENGTH = subsurface;
}
