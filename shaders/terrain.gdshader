shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D grass_albedo : source_color, repeat_enable;
uniform sampler2D grass_normal : hint_normal, repeat_enable;
uniform sampler2D grass_roughness : repeat_enable;
uniform sampler2D dirt_albedo : source_color, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, repeat_enable;
uniform sampler2D dirt_roughness : repeat_enable;
uniform sampler2D rock_albedo : source_color, repeat_enable;
uniform sampler2D rock_normal : hint_normal, repeat_enable;
uniform sampler2D rock_roughness : repeat_enable;
uniform sampler2D asphalt_albedo : source_color, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, repeat_enable;
uniform sampler2D asphalt_roughness : repeat_enable;
uniform float texture_scale = 0.075;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 uv = world_position.xz * texture_scale;
	float macro_noise = texture(grass_albedo, uv * 0.075).r;
	float dirt_noise = texture(dirt_albedo, uv * 0.19 + vec2(0.31, 0.17)).g;
	float distance_from_base = length(world_position.xz);
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float rock_mask = smoothstep(0.18, 0.48, slope) * smoothstep(12.0, 24.0, world_position.y);
	float dirt_mask = clamp(0.20 + dirt_noise * 0.30 + (1.0 - macro_noise) * 0.18, 0.0, 0.62);
	float road_x = 1.0 - smoothstep(6.0, 9.5, abs(world_position.x + 28.0));
	float road_z = 1.0 - smoothstep(6.0, 9.5, abs(world_position.z + 46.0));
	float road_mask = max(road_x, road_z);
	vec3 grass_color = texture(grass_albedo, uv).rgb;
	vec3 dirt_color = texture(dirt_albedo, uv * 1.13).rgb;
	vec3 rock_color = texture(rock_albedo, uv * 0.82).rgb;
	vec3 asphalt_color = texture(asphalt_albedo, uv * 0.72).rgb;
	vec3 base_color = mix(grass_color, dirt_color, dirt_mask);
	base_color = mix(base_color, rock_color, rock_mask);
	base_color = mix(base_color, asphalt_color, road_mask);
	vec3 grass_n = texture(grass_normal, uv).rgb * 2.0 - 1.0;
	vec3 dirt_n = texture(dirt_normal, uv * 1.13).rgb * 2.0 - 1.0;
	vec3 rock_n = texture(rock_normal, uv * 0.82).rgb * 2.0 - 1.0;
	vec3 asphalt_n = texture(asphalt_normal, uv * 0.72).rgb * 2.0 - 1.0;
	vec3 terrain_n = mix(grass_n, dirt_n, dirt_mask);
	terrain_n = mix(terrain_n, rock_n, rock_mask);
	terrain_n = mix(terrain_n, asphalt_n, road_mask);
	ALBEDO = base_color * (0.96 + macro_noise * 0.10);
	NORMAL_MAP = normalize(terrain_n) * 0.5 + 0.5;
	float rough_grass = texture(grass_roughness, uv).r;
	float rough_dirt = texture(dirt_roughness, uv * 1.13).r;
	float rough_rock = texture(rock_roughness, uv * 0.82).r;
	float rough_asphalt = texture(asphalt_roughness, uv * 0.72).r;
	ROUGHNESS = mix(mix(rough_grass, rough_dirt, dirt_mask), mix(rough_rock, rough_asphalt, road_mask), max(rock_mask, road_mask));
}
