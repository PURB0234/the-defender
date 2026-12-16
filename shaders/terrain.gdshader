shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform sampler2D tex_primary : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_secondary : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dark : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_mountain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_asphalt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_splat : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_beach_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cliff_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_macro_ao : filter_linear_mipmap, repeat_enable;

uniform float field_tile = 0.10;
uniform float rock_tile = 0.028;
uniform float road_enabled = 1.0;
uniform float has_ocean = 0.0;
uniform float water_level = 0.0;
uniform vec3 road_tint = vec3(0.92, 0.92, 0.90);
uniform vec3 shoulder_color = vec3(0.32, 0.29, 0.22);
uniform float normal_strength = 0.62;

varying vec3 world_pos;
varying vec3 world_norm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_norm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec3 triplanar_color(sampler2D tex, vec3 p, vec3 n, float scale) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	return texture(tex, p.zy * scale).rgb * w.x
		+ texture(tex, p.xz * scale).rgb * w.y
		+ texture(tex, p.xy * scale).rgb * w.z;
}

vec3 triplanar_normal(sampler2D tex, vec3 p, vec3 n, float scale) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 nx = texture(tex, p.zy * scale).rgb * 2.0 - 1.0;
	vec3 ny = texture(tex, p.xz * scale).rgb * 2.0 - 1.0;
	vec3 nz = texture(tex, p.xy * scale).rgb * 2.0 - 1.0;
	nx = vec3(nx.z * sign(n.x), nx.y, nx.x);
	ny = vec3(ny.x, ny.z * sign(n.y), ny.y);
	nz = vec3(nz.xy, nz.z * sign(n.z));
	return normalize(nx * w.x + ny * w.y + nz * w.z) * 0.5 + 0.5;
}

void fragment() {
	vec2 xz = world_pos.xz;
	vec3 macro_a = texture(tex_macro_ao, xz * 0.0045).rgb;
	vec3 macro_b = texture(tex_macro_ao, xz * 0.014 + vec2(0.37, 0.61)).rgb;
	vec3 macro_ao = mix(macro_a, macro_b, 0.38);
	vec3 splat_a = texture(tex_splat, xz * 0.0095).rgb;
	vec3 splat_b = texture(tex_splat, xz * 0.027 + vec2(0.37, 0.61)).rgb;
	vec3 splat = mix(splat_a, splat_b, 0.35);
	vec2 uv_a = xz * field_tile;
	vec2 uv_b = vec2(xz.x * 0.866 - xz.y * 0.5, xz.x * 0.5 + xz.y * 0.866) * (field_tile * 0.47);
	vec3 prim_col = mix(texture(tex_primary, uv_a).rgb, texture(tex_primary, uv_b).rgb, 0.35);
	vec3 sec_col = mix(texture(tex_secondary, uv_a * 1.08).rgb, texture(tex_secondary, uv_b * 0.94).rgb, 0.35);
	vec3 dark_col = texture(tex_dark, xz * (field_tile * 0.82)).rgb;
	float dirt_mask = smoothstep(0.28, 0.72, splat.r);
	float mud_mask = smoothstep(0.52, 0.84, splat.g) * 0.62;
	vec3 field_col = mix(prim_col, sec_col, dirt_mask);
	field_col = mix(field_col, dark_col, mud_mask);
	field_col *= mix(0.76, 1.10, splat.b) * mix(0.78, 1.06, macro_ao.g);

	float dist = length(xz);
	float bunker_wear = 1.0 - smoothstep(3.5, 19.0, dist);
	field_col = mix(field_col, mix(sec_col, dark_col, 0.42), bunker_wear * 0.55);
	float slope = 1.0 - clamp(world_norm.y, 0.0, 1.0);
	float hill_dist = has_ocean > 0.5 ? 0.0 : smoothstep(92.0, 126.0, dist);
	float hill_height = smoothstep(1.2, 11.0, world_pos.y);
	float scree = has_ocean > 0.5 ? 0.0 : smoothstep(0.14, 0.34, slope) * (1.0 - smoothstep(0.30, 0.46, slope));
	float inland_rock = smoothstep(0.32, 0.55, slope) * smoothstep(4.2, 7.5, world_pos.y);
	float rock_blend = has_ocean > 0.5
		? clamp(inland_rock, 0.0, 1.0)
		: clamp(max(hill_dist * 0.92, smoothstep(0.34, 0.52, slope) * hill_height), 0.0, 1.0);
	vec3 rock_col = triplanar_color(tex_mountain, world_pos, normalize(world_norm), rock_tile * 1.15);
	field_col = mix(field_col, mix(sec_col, rock_col, 0.24), scree * 0.76);
	rock_col *= mix(1.04, 0.66, smoothstep(0.12, 0.55, slope)) * mix(0.78, 1.05, smoothstep(0.0, 48.0, world_pos.y));
	rock_col *= mix(0.84, 1.08, macro_ao.b);
	vec3 col = mix(field_col, rock_col, rock_blend);

	if (road_enabled > 0.01) {
		float in_base = 1.0 - smoothstep(92.0, 106.0, dist);
		float road_x_dist = abs(xz.x + 28.0);
		float road_z_dist = abs(xz.y + 48.0);
		float road_x_mask = (1.0 - smoothstep(5.2, 7.6, road_x_dist)) * in_base;
		float road_z_mask = (1.0 - smoothstep(5.2, 7.6, road_z_dist)) * in_base;
		float road_mask = max(road_x_mask, road_z_mask) * road_enabled;
		float sh_x = (1.0 - smoothstep(6.6, 11.0, road_x_dist)) * in_base;
		float sh_z = (1.0 - smoothstep(6.6, 11.0, road_z_dist)) * in_base;
		col = mix(col, shoulder_color, max(sh_x, sh_z) * (1.0 - road_mask) * road_enabled * 0.52);
		if (road_mask > 0.005) {
			vec3 road_col = texture(tex_asphalt, xz * 0.16).rgb * road_tint;
			float track_x = 1.0 - smoothstep(0.6, 1.6, abs(road_x_dist - 2.3));
			float track_z = 1.0 - smoothstep(0.6, 1.6, abs(road_z_dist - 2.3));
			road_col *= mix(1.0, 0.78, max(track_x * road_x_mask, track_z * road_z_mask) * 0.55);
			if (road_enabled > 0.85) {
				float dash_x = (1.0 - smoothstep(0.14, 0.24, road_x_dist)) * step(0.46, fract(xz.y * 0.095));
				float dash_z = (1.0 - smoothstep(0.14, 0.24, road_z_dist)) * step(0.46, fract(xz.x * 0.095));
				float dash = max(dash_x * road_x_mask, dash_z * road_z_mask);
				if (road_x_dist < 6.0 && road_z_dist < 6.0) dash = 0.0;
				road_col = mix(road_col, vec3(0.62, 0.58, 0.44), dash * 0.48);
			}
			col = mix(col, road_col, road_mask * 0.92);
		}
	}

	vec3 detail_a = texture(tex_detail_normal, xz * 0.19).rgb * 2.0 - 1.0;
	vec3 detail_b = texture(tex_detail_normal, vec2(xz.x * 0.11 - xz.y * 0.07, xz.x * 0.07 + xz.y * 0.11)).rgb * 2.0 - 1.0;
	vec3 ground_n = normalize(mix(texture(tex_normal, xz * 0.18).rgb * 2.0 - 1.0, mix(detail_a, detail_b, 0.45), 0.72));
	vec3 cliff_n = triplanar_normal(tex_cliff_normal, world_pos, normalize(world_norm), rock_tile * 1.5);
	float beach_wet_mask = has_ocean > 0.5 ? 1.0 - smoothstep(water_level - 0.3, water_level + 0.75, world_pos.y) : 0.0;
	vec3 beach_n = texture(tex_beach_normal, xz * 0.16).rgb * 2.0 - 1.0;
	vec3 ground_mix_n = normalize(mix(ground_n, beach_n, beach_wet_mask * 0.72));
	NORMAL_MAP = mix(ground_mix_n, cliff_n, clamp(rock_blend + scree * 0.35, 0.0, 1.0));
	NORMAL_MAP_DEPTH = mix(0.85, 1.35, rock_blend);

	if (has_ocean > 0.5) {
		float wet_mask = beach_wet_mask;
		col *= mix(1.0, 0.58, wet_mask);
		float shoreline_z = 42.0 + sin(xz.x * 0.018) * 5.5 + cos(xz.x * 0.043) * 2.2;
		float foam_shift = sin(TIME * 1.6 + xz.x * 0.08) * 0.42;
		float foam_line = 1.0 - smoothstep(0.18, 1.15, abs(xz.y - shoreline_z - foam_shift));
		float foam_noise = 0.5 + 0.5 * sin(TIME * 1.6 + xz.x * 0.08);
		col = mix(col, vec3(0.91, 0.96, 0.96), foam_line * (0.62 + 0.22 * foam_noise));
		ROUGHNESS = mix(0.92, 0.24, wet_mask);
		SPECULAR = mix(0.12, 0.62, wet_mask);
	} else {
		ROUGHNESS = mix(0.92, 0.78, rock_blend);
		SPECULAR = mix(0.12, 0.28, rock_blend);
		ROUGHNESS = mix(ROUGHNESS, 0.42, mud_mask);
		SPECULAR = mix(SPECULAR, 0.45, mud_mask);
	}
	ALBEDO = col;
}
