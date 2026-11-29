shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, shadows_disabled;

uniform vec4 lit : source_color = vec4(0.85, 0.65, 0.48, 1.0);
uniform vec4 shade : source_color = vec4(0.67, 0.46, 0.32, 1.0);

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * scale,
		INV_VIEW_MATRIX[1] * scale, INV_VIEW_MATRIX[2] * scale, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float density = max(1.0 - dot(p, p), 0.0);
	ALBEDO = mix(lit.rgb, shade.rgb, UV.y);
	ALPHA = 0.20 * COLOR.a * density * density;
}
