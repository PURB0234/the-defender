shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform sampler2D grass_albedo : source_color, repeat_enable;
uniform sampler2D dirt_albedo : source_color, repeat_enable;
uniform sampler2D rock_albedo : source_color, repeat_enable;
uniform sampler2D asphalt_albedo : source_color, repeat_enable;
uniform float texture_scale = 0.075;

varying vec3 world_position;
varying vec3 world_normal;

float ground_grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 world_uv = world_position.xz * texture_scale;
	vec3 grass_color = texture(grass_albedo, world_uv).rgb;
	vec3 dirt_color = texture(dirt_albedo, world_uv * 1.13).rgb;
	vec3 rock_color = texture(rock_albedo, world_uv * 0.82).rgb;
	vec3 asphalt_color = texture(asphalt_albedo, world_uv * 0.72).rgb;

	// Variasi warna murah berbasis world position agar permukaan tidak terlihat rata.
	float broad_grain = ground_grain(floor(world_position.xz * 0.42));
	float fine_grain = ground_grain(floor(world_position.xz * 2.8));
	float surface_variation = (broad_grain - 0.5) * 0.075 + (fine_grain - 0.5) * 0.035;
	grass_color *= 1.0 + surface_variation;
	dirt_color *= 1.0 + surface_variation * 1.35;
	asphalt_color *= 1.0 + surface_variation * 0.45;

	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float rock_mask = smoothstep(0.20, 0.52, slope) * smoothstep(12.0, 24.0, world_position.y);
	float dirt_mask = clamp(0.16 + (1.0 - grass_color.r) * 0.18 + dirt_color.g * 0.18, 0.0, 0.48);

	// Dua koridor jalan: bahu tanah bertransisi lebih halus ke aspal.
	float road_x_distance = abs(world_position.x + 28.0);
	float road_z_distance = abs(world_position.z + 46.0);
	float road_x = 1.0 - smoothstep(6.7, 7.5, road_x_distance);
	float road_z = 1.0 - smoothstep(6.7, 7.5, road_z_distance);
	float road_mask = max(road_x, road_z);
	float shoulder_x = (1.0 - smoothstep(7.2, 10.5, road_x_distance)) * (1.0 - road_x);
	float shoulder_z = (1.0 - smoothstep(7.2, 10.5, road_z_distance)) * (1.0 - road_z);
	float shoulder_mask = max(shoulder_x, shoulder_z);

	vec3 base_color = mix(grass_color, dirt_color, dirt_mask);
	base_color = mix(base_color, rock_color, rock_mask);
	base_color = mix(base_color, dirt_color * 0.88, shoulder_mask * 0.58);
	base_color = mix(base_color, asphalt_color, road_mask);

	// Marka tepi jalan yang pudar, tanpa menambah mesh atau draw call.
	float edge_x = 1.0 - smoothstep(0.10, 0.28, abs(road_x_distance - 6.25));
	float edge_z = 1.0 - smoothstep(0.10, 0.28, abs(road_z_distance - 6.25));
	float road_edge = max(edge_x * road_x, edge_z * road_z);
	base_color = mix(base_color, vec3(0.48, 0.47, 0.40), road_edge * 0.24);

	ALBEDO = base_color;
	ROUGHNESS = 0.94;
}
