shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

// A bounded density volume: overlapping radial fields become one connected
// cloud. Light along the sun direction is attenuated by the same density.
uniform vec4 bubbles[12]; // world centre xyz, radius w
uniform int bubble_count = 0;
uniform vec3 toward_sun = vec3(0.0, 1.0, 0.0);
uniform vec4 sun_color : source_color = vec4(0.84, 0.61, 0.40, 1.0);
uniform vec4 shade_color : source_color = vec4(0.40, 0.25, 0.17, 1.0);
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;

varying vec3 surface_world;

void vertex() {
	surface_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float density_at(vec3 p) {
	float sum = 0.0;
	for (int i = 0; i < 12; i++) {
		if (i >= bubble_count) { break; }
		vec4 b = bubbles[i];
		float q = length(p - b.xyz) / max(b.w, 0.01);
		float lobe = max(0.0, 1.0 - q * q);
		sum += lobe * lobe;
	}
	return sum;
}

void fragment() {
	if (bubble_count == 0) { discard; }
	vec3 origin = CAMERA_POSITION_WORLD;
	vec3 direction = normalize(surface_world - origin);
	// The BoxMesh is rotated but never scaled, so the inverse basis is its
	// transpose. Intersect the view ray with the small proxy volume.
	mat3 inverse_basis = transpose(mat3(MODEL_MATRIX));
	vec3 local_origin = inverse_basis * (origin - MODEL_MATRIX[3].xyz);
	vec3 local_direction = inverse_basis * direction;
	vec3 inv_direction = 1.0 / (local_direction + vec3(0.00001));
	vec3 t0 = (-vec3(4.0, 3.5, 13.0) - local_origin) * inv_direction;
	vec3 t1 = ( vec3(4.0, 3.5, 13.0) - local_origin) * inv_direction;
	vec3 near_faces = min(t0, t1);
	vec3 far_faces = max(t0, t1);
	float entry = max(0.0, max(near_faces.x, max(near_faces.y, near_faces.z)));
	float exit = min(far_faces.x, min(far_faces.y, far_faces.z));
	// The proxy face can be in front of the car while the density is behind
	// it. End the ray at the actual opaque scene depth to preserve occlusion.
	float depth = texture(scene_depth, SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	#endif
	vec4 view_position = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_position /= view_position.w;
	vec3 world_position = (INV_VIEW_MATRIX * vec4(view_position.xyz, 1.0)).xyz;
	exit = min(exit, distance(world_position, origin) - 0.04);
	if (exit <= entry) { discard; }

	float step_length = (exit - entry) / 16.0;
	float alpha = 0.0;
	float peak_field = 0.0;
	vec3 light_sum = vec3(0.0);
	for (int j = 0; j < 16; j++) {
		vec3 p = origin + direction * (entry + (float(j) + 0.5) * step_length);
		float field = density_at(p);
		peak_field = max(peak_field, field);
		float density = smoothstep(0.04, 0.35, field) * min(field * 1.7, 1.5);
		if (density < 0.01) { continue; }
		float sun_occlusion = density_at(p + toward_sun * 1.1) * 1.35;
		float light_through = exp(-1.2 * sun_occlusion);
		vec3 color = mix(shade_color.rgb, sun_color.rgb,
			0.25 + 0.75 * light_through);
		float sample_alpha = 1.0 - exp(-density * step_length * 0.55);
		light_sum += (1.0 - alpha) * sample_alpha * color;
		alpha += (1.0 - alpha) * sample_alpha;
		if (alpha > 0.92) { break; }
	}
	if (alpha < 0.012 && peak_field < 0.04) { discard; }
	ALBEDO = light_sum / max(alpha, 0.001);
	// Preserve each lobe's readable silhouette even when integration takes
	// only a few steps through a moving, isolated bubble.
	ALPHA = min(max(alpha * 0.55, smoothstep(0.04, 0.35, peak_field) * 0.24), 0.4);
}
