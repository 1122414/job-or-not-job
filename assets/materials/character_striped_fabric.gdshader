shader_type spatial;
render_mode cull_disabled;

uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D ao_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 fabric_tint : source_color = vec4(1.0);
uniform float normal_strength = 0.35;

void fragment() {
	vec3 dyed = texture(diffuse_map, UV).rgb;
	float value = dot(dyed, vec3(0.2126, 0.7152, 0.0722));
	// Lift black fabric and temper the red/white threads in linear light.
	ALBEDO = (mix(vec3(value), dyed, 0.48) * 0.60 + vec3(0.038)) * fabric_tint.rgb;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	AO = texture(ao_map, UV).r;
	ROUGHNESS = 0.86;
	SPECULAR = 0.22;
}
