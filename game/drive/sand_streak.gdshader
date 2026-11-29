shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, shadows_disabled;

void vertex() {
	// CPUParticles aligns the local Y axis to the instantaneous velocity.
	vec2 direction = (VIEW_MATRIX * MODEL_MATRIX[1]).xy;
	float projected = length(direction);
	vec2 axis = projected > 0.001 ? direction / projected : vec2(0.0, 1.0);
	MODELVIEW_MATRIX = mat4(vec4(axis.y, -axis.x, 0.0, 0.0),
		vec4(axis * max(0.2, projected), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0),
		VIEW_MATRIX * MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float grain = 1.0 - smoothstep(0.06, 1.0, dot(p, p));
	ALBEDO = vec3(0.79, 0.56, 0.32);
	ALPHA = 0.65 * grain * COLOR.a;
}
