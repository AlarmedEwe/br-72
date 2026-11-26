shader_type canvas_item;
render_mode blend_mix, unshaded;

// Lightweight procedural windshield rain overlay for CarExpeditionMenu (D0 late afternoon / storm).
// 100% compatible with Godot 4.6 GL Compatibility. Requires no external textures or screen reads.

uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float rain_speed : hint_range(0.1, 3.0) = 0.95;
uniform float wind_slant : hint_range(-0.5, 0.5) = 0.14;
uniform float drop_scale : hint_range(4.0, 24.0) = 11.0;
uniform vec4 drop_color : source_color = vec4(0.76, 0.84, 0.92, 0.55);
uniform vec4 mist_color : source_color = vec4(0.12, 0.16, 0.22, 0.26);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Evaluates one procedural layer of sliding raindrops and vertical trails.
float rain_layer(vec2 uv, float t, float scale) {
	vec2 aspect = vec2(2.0, 1.0);
	vec2 st = uv * scale * aspect;
	st.y += t * 0.28;

	vec2 cell_id = floor(st);
	vec2 gv = fract(st) - 0.5;

	float n = hash21(cell_id);
	// Randomly disable cells when rain_intensity is low.
	if (n > rain_intensity) {
		return 0.0;
	}

	float local_t = t + n * 6.28318;
	// Slight horizontal wiggle as drop slides down glass.
	float x = (n - 0.5) * 0.55 + sin(local_t * 1.4 + uv.y * 8.0) * 0.08;
	// Drop falls smoothly with periodic stick-slip hesitation.
	float y = -sin(local_t + sin(local_t + sin(local_t) * 0.5)) * 0.38;

	vec2 drop_pos = (gv - vec2(x, y)) / aspect;
	float main_drop = smoothstep(0.055, 0.018, length(drop_pos));

	// Thin wet trail above the sliding drop.
	vec2 trail_pos = (gv - vec2(x, y)) / aspect;
	trail_pos.y = (fract(trail_pos.y * 8.0) - 0.5) / 8.0;
	float trail_dots = smoothstep(0.024, 0.008, length(trail_pos));
	float trail_mask = smoothstep(-0.02, 0.04, gv.y - y) * smoothstep(0.48, 0.05, gv.y - y);

	return clamp(main_drop + trail_dots * trail_mask * 0.55, 0.0, 1.0);
}

void fragment() {
	if (rain_intensity <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		vec2 uv = UV;
		// Apply slight wind slant to glass coordinates.
		vec2 slanted_uv = vec2(uv.x + uv.y * wind_slant, uv.y);
		float t = TIME * rain_speed;

		float layer1 = rain_layer(slanted_uv, t, drop_scale);
		float layer2 = rain_layer(slanted_uv + vec2(0.37, 0.19), t * 1.25, drop_scale * 1.65) * 0.65;
		float drops = clamp(layer1 + layer2, 0.0, 1.0);

		// Subtle condensation mist concentrated toward windshield edges.
		float edge_dist = length(uv - vec2(0.5));
		float mist_mask = smoothstep(0.22, 0.76, edge_dist) * rain_intensity;

		vec3 final_rgb = mix(mist_color.rgb, drop_color.rgb, drops);
		float final_alpha = clamp(mist_mask * mist_color.a + drops * drop_color.a * rain_intensity, 0.0, 0.85);
		COLOR = vec4(final_rgb, final_alpha);
	}
}
