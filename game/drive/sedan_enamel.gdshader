shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The original atlas contains panels, lamps, trim, seats and badging on one
// surface. Its blue paint islands provide a mask for the new enamel finish.
uniform sampler2D body_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D body_orm : filter_linear_mipmap_anisotropic;
uniform sampler2D body_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 enamel : source_color = vec4(0.12, 0.38, 0.40, 1.0);
uniform vec4 sill_dust : source_color = vec4(0.55, 0.39, 0.26, 1.0);
varying vec3 local_p;

void vertex() {
	local_p = VERTEX;
}

void fragment() {
	vec3 baked = texture(body_albedo, UV).rgb;
	vec3 orm = texture(body_orm, UV).rgb;
	float blue = (baked.b - baked.r) / max(0.05, baked.b);
	float paint = smoothstep(0.21, 0.34, blue) * smoothstep(0.22, 0.52, baked.b);
	vec3 color = mix(baked, enamel.rgb * (0.68 + 0.45 * baked.b), paint);
	float dust_edge = local_p.y + 0.034 * sin(local_p.z * 3.6 + local_p.x * 2.2);
	float dust = 0.25 * (1.0 - smoothstep(0.20, 0.54, dust_edge));
	ALBEDO = mix(color, sill_dust.rgb, dust);
	METALLIC = mix(orm.b, 0.38, paint) * (1.0 - dust);
	ROUGHNESS = mix(mix(orm.g, max(0.25, orm.g * 0.72), paint), 0.81, dust);
	CLEARCOAT = paint * (1.0 - dust) * 0.75;
	CLEARCOAT_ROUGHNESS = 0.22;
	NORMAL_MAP = texture(body_normal, UV).rgb;
	AO = orm.r;
}
