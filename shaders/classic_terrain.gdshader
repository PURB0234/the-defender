shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform sampler2D ground_field : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D ground_macro : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D mountain_rock : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec4 baked_color;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	baked_color = COLOR;
}

void fragment() {
	vec2 field_uv = world_pos.xz * 0.12;
	vec2 macro_uv = world_pos.xz * 0.006;
	vec3 field_color = texture(ground_field, field_uv).rgb;
	vec3 macro_color = texture(ground_macro, macro_uv).rgb;
	vec3 rock_color = texture(mountain_rock, world_pos.xz * 0.035).rgb;

	vec3 ground_color = field_color * mix(vec3(0.82), macro_color * 1.32, 0.48);
	float slope_mask = smoothstep(0.12, 0.42, 1.0 - clamp(world_normal.y, 0.0, 1.0));
	float mountain_mask = max(baked_color.a, slope_mask * smoothstep(108.0, 145.0, length(world_pos.xz)));
	vec3 surface_color = mix(ground_color, rock_color, clamp(mountain_mask, 0.0, 1.0));
	surface_color *= baked_color.rgb;

	ALBEDO = surface_color;
	ROUGHNESS = 0.94;
	SPECULAR = 0.05;
}
