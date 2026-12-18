shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;

uniform vec3 deep_color : source_color = vec3(0.032, 0.088, 0.132);
uniform vec3 shallow_color : source_color = vec3(0.088, 0.215, 0.210);
uniform vec3 foam_color : source_color = vec3(0.80, 0.84, 0.83);
uniform vec3 sky_reflect_color : source_color = vec3(0.18, 0.28, 0.36);
uniform bool use_uv2_depth = false;

uniform float wave_height : hint_range(0.0, 0.65) = 0.24;
uniform float wave_steepness : hint_range(0.0, 0.85) = 0.42;
uniform float wave_speed : hint_range(0.1, 3.0) = 1.15;
uniform float uv_tile_meters : hint_range(12.0, 96.0) = 56.0;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.90;
uniform float foam_intensity : hint_range(0.0, 1.5) = 1.0;

varying float v_depth;
varying float v_crest;
varying vec3 v_world_pos;

vec3 gerstner_wave(
	vec2 pos_xz,
	vec2 dir,
	float wavelength,
	float amp,
	float steepness,
	float speed_scale,
	float t,
	inout vec3 tangent,
	inout vec3 binormal
) {
	vec2 d = normalize(dir);
	float k = 6.2831853 / max(wavelength, 1.0);
	float c = sqrt(9.8 / k) * speed_scale;
	float f = k * (dot(d, pos_xz) - c * t);
	float sf = sin(f);
	float cf = cos(f);
	float q = clamp(steepness, 0.0, 0.85) / max(k * amp * 3.0, 0.001);
	float qa = q * amp;

	tangent += vec3(
		-d.x * d.x * (qa * k * sf),
		d.x * (amp * k * cf),
		-d.x * d.y * (qa * k * sf)
	);
	binormal += vec3(
		-d.x * d.y * (qa * k * sf),
		d.y * (amp * k * cf),
		-d.y * d.y * (qa * k * sf)
	);

	return vec3(
		d.x * (qa * cf),
		amp * sf,
		d.y * (qa * cf)
	);
}

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_depth = use_uv2_depth ? clamp(UV2.x, 0.0, 1.0) : 1.0;

	// UV2.x stores normalized seabed depth; UV2.y stores bay-to-horizon fade.
	float shore_damp = smoothstep(0.04, 0.42, v_depth);
	float far_damp = use_uv2_depth ? clamp(UV2.y, 0.0, 1.0) : clamp(1.0 - (wpos.z - 320.0) / 720.0, 0.0, 1.0);
	float amp_scale = wave_height * shore_damp * far_damp;
	float t = TIME * wave_speed;

	vec3 tangent = vec3(1.0, 0.0, 0.0);
	vec3 binormal = vec3(0.0, 0.0, 1.0);
	vec3 disp = vec3(0.0);

	// 3 layered Gerstner swells rolling from +Z ocean toward -Z beach
	disp += gerstner_wave(wpos.xz, vec2( 0.10, -1.00), 34.0, amp_scale * 0.54, wave_steepness,        0.85, t, tangent, binormal);
	disp += gerstner_wave(wpos.xz, vec2(-0.34, -0.94), 21.0, amp_scale * 0.29, wave_steepness * 0.85, 1.00, t, tangent, binormal);
	disp += gerstner_wave(wpos.xz, vec2( 0.42, -0.91), 13.5, amp_scale * 0.17, wave_steepness * 0.70, 1.15, t, tangent, binormal);

	// Subtle shoreline swash pulse in very shallow surf without poking through dry beach
	float swash = sin(wpos.x * 0.09 + t * 1.9) * 0.025 * smoothstep(0.02, 0.14, v_depth) * (1.0 - smoothstep(0.14, 0.35, v_depth));
	VERTEX += disp + vec3(0.0, swash, 0.0);
	NORMAL = normalize(cross(binormal, tangent));

	v_crest = clamp((disp.y / max(amp_scale, 0.001)) * 0.5 + 0.5, 0.0, 1.0) * shore_damp;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 base_uv = v_world_pos.xz / max(uv_tile_meters, 1.0);

	// Dual cross-scrolling surface ripples moving toward -Z beach
	vec2 uv1 = base_uv + vec2( 0.012, 0.062) * t;
	vec2 uv2 = base_uv * 1.62 + vec2(-0.024, 0.044) * t;

	vec3 tex_a1 = texture(albedo_tex, uv1).rgb;
	vec3 tex_a2 = texture(albedo_tex, uv2).rgb;
	vec3 tex_blend = mix(tex_a1, tex_a2, 0.48);
	float tex_luma = clamp(dot(tex_blend, vec3(0.299, 0.587, 0.114)) * 2.8, 0.0, 1.0);

	// Shallow turquoise-teal near beach -> deep cold North-Atlantic slate blue
	vec3 water_base = mix(shallow_color, deep_color, smoothstep(0.04, 0.70, v_depth));
	water_base = mix(water_base, tex_blend, 0.36);

	// Rolling shoreline surf bands approaching the beach + breaking wave-crest whitecaps
	float shore_zone = 1.0 - smoothstep(0.0, 0.34, v_depth);
	float surf_roll = sin(v_depth * 26.0 + t * 2.6 + tex_luma * 3.4);
	float shore_foam = shore_zone * smoothstep(0.24, 0.82, surf_roll) * 0.78
		+ (1.0 - smoothstep(0.0, 0.08, v_depth)) * 0.80;
	float crest_foam = smoothstep(0.70, 0.95, v_crest + (tex_luma - 0.5) * 0.25) * 0.42;
	float total_foam = clamp((shore_foam + crest_foam) * foam_intensity, 0.0, 0.90);

	// Restrained atmospheric tint prevents the built-in PBR sky reflection from whitening the sea.
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float grazing = pow(1.0 - ndotv, 3.0);
	vec3 wave_water = water_base * mix(0.78, 1.18, v_crest);
	vec3 lit_water = mix(wave_water, sky_reflect_color, grazing * 0.14);

	ALBEDO = mix(lit_water, foam_color, total_foam);
	ROUGHNESS = mix(mix(0.36, 0.56, grazing), 0.82, total_foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.34, 0.16, grazing);

	vec3 n1 = texture(normal_tex, uv1).rgb;
	vec3 n2 = texture(normal_tex, uv2).rgb;
	NORMAL_MAP = mix(n1, n2, 0.5);
	NORMAL_MAP_DEPTH = normal_strength * (1.0 - total_foam * 0.45);
}
