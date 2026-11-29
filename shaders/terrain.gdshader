shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform sampler2D grass_albedo : source_color, repeat_enable;
uniform sampler2D dirt_albedo : source_color, repeat_enable;
uniform sampler2D rock_albedo : source_color, repeat_enable;
uniform sampler2D asphalt_albedo : source_color, repeat_enable;
uniform float texture_scale = 0.075;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 uv = world_position.xz * texture_scale;
	vec3 grass_color = texture(grass_albedo, uv).rgb;
	vec3 dirt_color = texture(dirt_albedo, uv * 1.13).rgb;
	vec3 rock_color = texture(rock_albedo, uv * 0.82).rgb;
	vec3 asphalt_color = texture(asphalt_albedo, uv * 0.72).rgb;

	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float rock_mask = smoothstep(0.20, 0.52, slope) * smoothstep(12.0, 24.0, world_position.y);
	float dirt_mask = clamp(0.18 + (1.0 - grass_color.r) * 0.20 + dirt_color.g * 0.22, 0.0, 0.52);
	float road_x = 1.0 - smoothstep(6.0, 9.5, abs(world_position.x + 28.0));
	float road_z = 1.0 - smoothstep(6.0, 9.5, abs(world_position.z + 46.0));
	float road_mask = max(road_x, road_z);

	vec3 base_color = mix(grass_color, dirt_color, dirt_mask);
	base_color = mix(base_color, rock_color, rock_mask);
	base_color = mix(base_color, asphalt_color, road_mask);
	ALBEDO = base_color;
	ROUGHNESS = 0.92;
}
