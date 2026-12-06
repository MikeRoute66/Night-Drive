shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform vec4 paint : source_color;
uniform bool lamp = false;
varying float shade;

void vertex() {
	vec3 normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec3 moonward = normalize(vec3(-0.28, 0.70, 0.45));
	shade = 0.25 + 0.31 * max(0.0, dot(normal, moonward));
}

void fragment() {
	ALBEDO = paint.rgb * (lamp ? 1.0 : shade);
}
