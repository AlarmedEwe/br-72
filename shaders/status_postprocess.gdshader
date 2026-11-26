shader_type canvas_item;
render_mode unshaded;

// Unified critical survival status post-process shader for 72 Horas (BR 72).
// 100% compatible with Godot 4.6 GL Compatibility (no screen mipmaps required).
// Normalized effect uniforms (0.0 to 1.0):
//   - blur_amount     : Dehydration blurred vision (Thirst < 15%)
//   - shake_amount    : Cold shivering screen shake (Temperature < 30%)
//   - blackout_amount : Fatigue 2s micro-blackout & heavy eyelids (Fatigue < 15%)
//   - panic_amount    : Chromatic aberration + pulsing vignette (Stress > 80%)

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

group_uniforms StatusIntensities;
uniform float blur_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shake_amount : hint_range(0.0, 1.0) = 0.0;
uniform float blackout_amount : hint_range(0.0, 1.0) = 0.0;
uniform float panic_amount : hint_range(0.0, 1.0) = 0.0;

group_uniforms Tuning;
uniform float max_blur_radius : hint_range(0.001, 0.03) = 0.0085;
uniform float max_shake_offset : hint_range(0.001, 0.025) = 0.0065;
uniform float max_chromatic_aberration : hint_range(0.001, 0.03) = 0.011;
uniform float panic_pulse_speed : hint_range(1.0, 12.0) = 5.2;
uniform vec4 panic_vignette_color : source_color = vec4(0.18, 0.02, 0.03, 1.0);
uniform vec4 cold_tint_color : source_color = vec4(0.72, 0.85, 0.98, 1.0);
uniform vec4 blackout_color : source_color = vec4(0.01, 0.01, 0.015, 1.0);

vec3 sample_blurred(vec2 uv, float radius) {
	// Lightweight 9-tap circular kernel (center + 8 ring samples), GLES3-friendly.
	vec3 col = texture(screen_texture, uv).rgb * 0.20;
	const float DIAG = 0.70710678;
	col += texture(screen_texture, clamp(uv + vec2(radius, 0.0), vec2(0.001), vec2(0.999))).rgb * 0.10;
	col += texture(screen_texture, clamp(uv + vec2(-radius, 0.0), vec2(0.001), vec2(0.999))).rgb * 0.10;
	col += texture(screen_texture, clamp(uv + vec2(0.0, radius), vec2(0.001), vec2(0.999))).rgb * 0.10;
	col += texture(screen_texture, clamp(uv + vec2(0.0, -radius), vec2(0.001), vec2(0.999))).rgb * 0.10;
	col += texture(screen_texture, clamp(uv + vec2(radius * DIAG, radius * DIAG), vec2(0.001), vec2(0.999))).rgb * 0.10;
	col += texture(screen_texture, clamp(uv + vec2(-radius * DIAG, radius * DIAG), vec2(0.001), vec2(0.999))).rgb * 0.10;
	col += texture(screen_texture, clamp(uv + vec2(radius * DIAG, -radius * DIAG), vec2(0.001), vec2(0.999))).rgb * 0.10;
	col += texture(screen_texture, clamp(uv + vec2(-radius * DIAG, -radius * DIAG), vec2(0.001), vec2(0.999))).rgb * 0.10;
	return col;
}

void fragment() {
	vec2 uv = SCREEN_UV;

	// Fast bypass when all status effects are inactive.
	if (blur_amount <= 0.001 && shake_amount <= 0.001 && blackout_amount <= 0.001 && panic_amount <= 0.001) {
		COLOR = texture(screen_texture, uv);
	} else {
		// 1. Cold shiver screen shake (Temperature < 30%).
		if (shake_amount > 0.001) {
			float burst = 0.55 + 0.45 * sin(TIME * 6.3 + sin(TIME * 2.1));
			float jitter_x = sin(TIME * 49.0) * 0.65 + cos(TIME * 73.0) * 0.35;
			float jitter_y = cos(TIME * 53.0) * 0.65 + sin(TIME * 67.0) * 0.35;
			vec2 shake_delta = vec2(jitter_x, jitter_y) * (shake_amount * max_shake_offset * burst);
			uv = clamp(uv + shake_delta, vec2(0.002), vec2(0.998));
		}

		// Radial vector from screen center for vignette & chromatic aberration.
		vec2 centered = uv - vec2(0.5);
		float radial_dist = length(centered);

		// 2. Dehydration blurred vision (Thirst < 15%).
		vec3 color;
		if (blur_amount > 0.001) {
			float woozy = 0.85 + 0.15 * sin(TIME * 2.4);
			color = sample_blurred(uv, blur_amount * max_blur_radius * woozy);
		} else {
			color = texture(screen_texture, uv).rgb;
		}

		// Subtle cold edge tint when shivering.
		if (shake_amount > 0.001) {
			float cold_edge = smoothstep(0.28, 0.78, radial_dist) * shake_amount * 0.25;
			color = mix(color, color * cold_tint_color.rgb, cold_edge);
		}

		// 3. Stress / Panic: radial chromatic aberration + heartbeat pulsing vignette (Stress > 80%).
		if (panic_amount > 0.001) {
			float beat = pow(0.5 + 0.5 * sin(TIME * panic_pulse_speed), 2.0);
			float pulse_factor = mix(0.65, 1.15, beat);
			vec2 ca_dir = radial_dist > 0.0001 ? normalize(centered) : vec2(0.0);
			float ca_strength = panic_amount * max_chromatic_aberration * radial_dist * pulse_factor;

			vec2 uv_r = clamp(uv + ca_dir * ca_strength, vec2(0.001), vec2(0.999));
			vec2 uv_b = clamp(uv - ca_dir * ca_strength, vec2(0.001), vec2(0.999));
			float r_chan = texture(screen_texture, uv_r).r;
			float b_chan = texture(screen_texture, uv_b).b;
			color.r = mix(color.r, r_chan, clamp(panic_amount * 0.9, 0.0, 1.0));
			color.b = mix(color.b, b_chan, clamp(panic_amount * 0.9, 0.0, 1.0));

			float vig_inner = mix(0.52, 0.24, panic_amount * (0.75 + 0.25 * beat));
			float vig_mask = smoothstep(vig_inner, 0.82, radial_dist);
			color = mix(color, panic_vignette_color.rgb, vig_mask * panic_amount * (0.55 + 0.28 * beat));
		}

		// 4. Fatigue micro-blackout & heavy closing eyelids (Fatigue < 15%).
		if (blackout_amount > 0.001) {
			float lid_radius = mix(0.95, 0.0, clamp(blackout_amount * 1.15, 0.0, 1.0));
			float lid_mask = smoothstep(lid_radius - 0.18, lid_radius + 0.12, radial_dist);
			float total_dark = max(lid_mask * blackout_amount, smoothstep(0.35, 0.95, blackout_amount));
			color = mix(color, blackout_color.rgb, clamp(total_dark, 0.0, 1.0));
		}

		COLOR = vec4(color, 1.0);
	}
}
