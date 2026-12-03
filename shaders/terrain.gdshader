shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform sampler2D tex_primary : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_secondary : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dark : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_mountain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_asphalt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_splat : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float field_tile = 0.10;
uniform float rock_tile = 0.028;
uniform float road_enabled = 1.0;
uniform vec3 road_tint = vec3(0.92, 0.92, 0.90);
uniform vec3 shoulder_color = vec3(0.32, 0.29, 0.22);
uniform float normal_strength = 0.55;

varying vec3 world_pos;
varying vec3 world_norm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_norm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 xz = world_pos.xz;

	// Multi-channel macro splat map (R=dirt/grass blend, G=dark mud pockets, B=macro shade)
	vec3 splat_a = texture(tex_splat, xz * 0.0095).rgb;
	vec3 splat_b = texture(tex_splat, xz * 0.027 + vec2(0.37, 0.61)).rgb;
	vec3 splat = mix(splat_a, splat_b, 0.35);

	// Dual-scale rotated anti-tiling for primary grass/sand & secondary worn dirt
	vec2 uv_a = xz * field_tile;
	vec2 uv_b = vec2(xz.x * 0.866 - xz.y * 0.5, xz.x * 0.5 + xz.y * 0.866) * (field_tile * 0.47);
	vec3 prim_col = mix(texture(tex_primary, uv_a).rgb, texture(tex_primary, uv_b).rgb, 0.35);
	vec3 sec_col = mix(texture(tex_secondary, uv_a * 1.08).rgb, texture(tex_secondary, uv_b * 0.94).rgb, 0.35);
	vec3 dark_col = texture(tex_dark, xz * (field_tile * 0.82)).rgb;

	// Organic high-contrast battlefield mixture (grass + dusty dirt + dark grime/mud pockets)
	float dirt_mask = smoothstep(0.28, 0.72, splat.r);
	float mud_mask = smoothstep(0.52, 0.84, splat.g) * 0.62;
	vec3 field_col = mix(prim_col, sec_col, dirt_mask);
	field_col = mix(field_col, dark_col, mud_mask);

	// Broad natural light/dark variation so ground never looks uniformly bright
	field_col *= mix(0.76, 1.10, splat.b);

	// Worn dirt & scorched earth ring around the bunker (radius < 18m)
	float dist = length(xz);
	float bunker_wear = 1.0 - smoothstep(3.5, 19.0, dist);
	field_col = mix(field_col, mix(sec_col, dark_col, 0.42), bunker_wear * 0.55);

	// Craggy mountain slopes & dark shadowed ridges (radius > 96m or steep slopes)
	float slope = 1.0 - clamp(world_norm.y, 0.0, 1.0);
	float hill_dist = smoothstep(95.0, 126.0, dist);
	float hill_height = smoothstep(1.2, 11.0, world_pos.y);
	float rock_blend = clamp(max(hill_dist * 0.92, smoothstep(0.12, 0.38, slope) * hill_height), 0.0, 1.0);

	// Triplanar-style blend on steeper cliffs so vertical faces stay sharp and rocky
	vec2 rock_uv_a = xz * rock_tile;
	vec2 rock_uv_b = vec2(xz.x + world_pos.y * 0.65, xz.y - world_pos.y * 0.65) * (rock_tile * 1.15);
	vec3 rock_col = mix(texture(tex_mountain, rock_uv_a).rgb, texture(tex_mountain, rock_uv_b).rgb, smoothstep(0.18, 0.52, slope) * 0.55);

	// Strong classic depth darkening in gullies and steeper faces so mountains look dramatic, NOT pastel!
	float slope_ao = mix(1.04, 0.66, smoothstep(0.12, 0.55, slope));
	float elev_shade = mix(0.78, 1.05, smoothstep(0.0, 48.0, world_pos.y));
	rock_col *= slope_ao * elev_shade * mix(0.84, 1.08, splat.b);

	vec3 col = mix(field_col, rock_col, rock_blend);

	// Weathered cracked airfield asphalt road with dusty shoulders & worn tire tracks
	if (road_enabled > 0.01) {
		float in_base = 1.0 - smoothstep(92.0, 106.0, dist);
		float road_x_dist = abs(xz.x + 28.0);
		float road_z_dist = abs(xz.y + 48.0);
		float road_x_mask = (1.0 - smoothstep(5.2, 7.6, road_x_dist)) * in_base;
		float road_z_mask = (1.0 - smoothstep(5.2, 7.6, road_z_dist)) * in_base;
		float road_mask = max(road_x_mask, road_z_mask) * road_enabled;

		// Gritty dusty road shoulder
		float sh_x = (1.0 - smoothstep(6.6, 11.0, road_x_dist)) * in_base;
		float sh_z = (1.0 - smoothstep(6.6, 11.0, road_z_dist)) * in_base;
		float shoulder = max(sh_x, sh_z) * (1.0 - road_mask) * road_enabled;
		col = mix(col, shoulder_color, shoulder * 0.52);

		if (road_mask > 0.005) {
			vec3 road_col = texture(tex_asphalt, xz * 0.16).rgb * road_tint;
			// Dusty worn tank/wheel tracks slightly darker along both lanes
			float track_x = 1.0 - smoothstep(0.6, 1.6, abs(road_x_dist - 2.3));
			float track_z = 1.0 - smoothstep(0.6, 1.6, abs(road_z_dist - 2.3));
			float track = max(track_x * road_x_mask, track_z * road_z_mask);
			road_col *= mix(1.0, 0.78, track * 0.55);

			// Weathered dashed center line (only on full asphalt maps)
			if (road_enabled > 0.85) {
				float dash_x = (1.0 - smoothstep(0.14, 0.24, road_x_dist)) * step(0.46, fract(xz.y * 0.095));
				float dash_z = (1.0 - smoothstep(0.14, 0.24, road_z_dist)) * step(0.46, fract(xz.x * 0.095));
				float dash = max(dash_x * road_x_mask, dash_z * road_z_mask);
				if (road_x_dist < 6.0 && road_z_dist < 6.0) {
					dash = 0.0;
				}
				road_col = mix(road_col, vec3(0.62, 0.58, 0.44), dash * 0.48);
			}
			// Dusty edges on tarmac
			float edge_dust = (1.0 - smoothstep(3.8, 6.2, min(road_x_dist, road_z_dist)));
			road_col = mix(shoulder_color, road_col, clamp(edge_dust + 0.35, 0.0, 1.0));
			col = mix(col, road_col, road_mask * 0.92);
		}
	}

	ALBEDO = col;
	NORMAL_MAP = texture(tex_normal, xz * 0.18).rgb;
	NORMAL_MAP_DEPTH = normal_strength * (1.0 - rock_blend * 0.35);
	ROUGHNESS = 0.95;
	SPECULAR = 0.05;
}
