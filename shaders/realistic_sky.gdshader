shader_type sky;

uniform float day_factor : hint_range(0.0, 1.0) = 1.0;
uniform float cloud_speed = 0.012;
uniform vec3 sun_direction = vec3(-0.4, 0.65, -0.3);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 3; i++) {
		value += noise2(p) * amplitude;
		p = p * 2.03 + 13.7;
		amplitude *= 0.5;
	}
	return value;
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float horizon = smoothstep(-0.12, 0.72, direction.y);
	vec3 day_top = vec3(0.12, 0.34, 0.66);
	vec3 day_horizon = vec3(0.66, 0.78, 0.88);
	vec3 dusk_top = vec3(0.16, 0.18, 0.38);
	vec3 dusk_horizon = vec3(0.92, 0.42, 0.24);
	vec3 night_top = vec3(0.008, 0.018, 0.055);
	vec3 night_horizon = vec3(0.035, 0.065, 0.11);
	vec3 sky_day = mix(day_horizon, day_top, horizon);
	vec3 sky_dusk = mix(dusk_horizon, dusk_top, horizon);
	vec3 sky_night = mix(night_horizon, night_top, horizon);
	vec3 sky_color = mix(sky_night, sky_day, day_factor);
	float dusk_amount = 1.0 - smoothstep(0.0, 0.22, abs(day_factor - 0.5));
	sky_color = mix(sky_color, sky_dusk, dusk_amount * 0.68);
	vec2 cloud_uv = direction.xz / max(direction.y + 0.24, 0.18);
	cloud_uv = cloud_uv * 0.55 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.31);
	float clouds = fbm(cloud_uv * 1.65);
	float cloud_mask = smoothstep(0.48, 0.70, clouds) * smoothstep(-0.08, 0.16, direction.y);
	float sun_light = max(dot(direction, normalize(sun_direction)), 0.0);
	vec3 cloud_tint = mix(vec3(0.24, 0.29, 0.39), vec3(1.0, 0.96, 0.88), day_factor);
	cloud_tint += vec3(1.0, 0.32, 0.12) * dusk_amount * 0.28;
	cloud_tint += sun_light * vec3(0.20, 0.18, 0.13);
	sky_color = mix(sky_color, cloud_tint, cloud_mask * 0.88);
	float stars = step(0.9975, hash21(floor(direction.xz * 850.0))) * (1.0 - day_factor);
	sky_color += stars * 0.7;
	float sun_disc = pow(sun_light, 420.0);
	sky_color += vec3(1.0, 0.84, 0.58) * sun_disc * day_factor;
	COLOR = sky_color;
}
