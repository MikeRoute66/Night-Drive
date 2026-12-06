shader_type spatial;

uniform sampler2D face_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec3 portrait = texture(face_texture, UV).rgb;
	float hairline = 1.0 - smoothstep(0.24, 0.48, UV.y);
	vec3 profile = mix(vec3(0.50, 0.32, 0.24), vec3(0.12, 0.09, 0.075), hairline);
	ALBEDO = mix(profile, portrait, UV2.x);
	ROUGHNESS = 0.78;
	SPECULAR = 0.27;
	EMISSION = ALBEDO * 0.08;
}
