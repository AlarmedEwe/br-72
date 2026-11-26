shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Lightweight 3-band Cel-Shading shader for 72 Horas (BR 72).
// 100% compatible with Godot 4.6 GL Compatibility renderer and 640x360 Nearest-Neighbor look.
// Preserves full contrast between warm local candlelight and pitch-black rooms (ATTENUATION = 0).

group_uniforms Albedo;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform vec2 uv1_scale = vec2(1.0, 1.0);
uniform vec2 uv1_offset = vec2(0.0, 0.0);

group_uniforms ToonBands;
// Thresholds for the 3 quantized lighting bands (shadow, midtone, highlight).
uniform float band_shadow_threshold : hint_range(0.005, 0.3) = 0.04;
uniform float band_mid_threshold : hint_range(0.1, 0.7) = 0.36;
uniform float band_highlight_threshold : hint_range(0.4, 0.95) = 0.72;
// Controls edge sharpness between bands (lower = crisper pixel-art cel look).
uniform float band_smoothness : hint_range(0.002, 0.15) = 0.025;
// Output brightness levels for the 3 lit bands.
uniform float shadow_band_level : hint_range(0.05, 0.5) = 0.26;
uniform float mid_band_level : hint_range(0.3, 0.85) = 0.60;
uniform float highlight_band_level : hint_range(0.7, 1.2) = 1.0;
// Subtle tint applied to the darkest lit band (penumbra); pitch-black (0 light) remains pure black.
uniform vec4 shadow_tint : source_color = vec4(0.68, 0.64, 0.76, 1.0);

group_uniforms Rim;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.12;
uniform float rim_threshold : hint_range(0.1, 0.95) = 0.62;

group_uniforms Emission;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 0.0;

void vertex() {
	UV = UV * uv1_scale + uv1_offset;
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = tex.rgb * albedo_color.rgb;
	ALPHA = tex.a * albedo_color.a;
	METALLIC = 0.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = emission_color.rgb * emission_energy;
}

void light() {
	float ndotl = max(dot(NORMAL, LIGHT), 0.0);
	float raw_lit = ndotl * ATTENUATION;

	// Quantize into 3 lit bands while keeping unlit / pitch-dark areas at 0.0.
	float s = band_smoothness;
	float b1 = smoothstep(band_shadow_threshold - s, band_shadow_threshold + s, raw_lit);
	float b2 = smoothstep(band_mid_threshold - s, band_mid_threshold + s, raw_lit);
	float b3 = smoothstep(band_highlight_threshold - s, band_highlight_threshold + s, raw_lit);

	float toon_level = b1 * shadow_band_level;
	toon_level = mix(toon_level, mid_band_level, b2);
	toon_level = mix(toon_level, highlight_band_level, b3);

	// Tint only the shadow penumbra band so midtones/highlights stay true to light color (e.g. candle warm glow).
	vec3 band_tint = mix(shadow_tint.rgb, vec3(1.0), b2);

	// Optional rim accent gated by light attenuation so silhouettes never glow in total darkness.
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 1.0 - ndotv;
	float rim_mask = smoothstep(rim_threshold - s, rim_threshold + s, fresnel * raw_lit);
	float rim_term = rim_mask * rim_strength * b1;

	// Godot 4 multiplies DIFFUSE_LIGHT by ALBEDO automatically; divide by PI for physical light energy parity.
	DIFFUSE_LIGHT += (band_tint * toon_level + vec3(rim_term)) * (LIGHT_COLOR / 3.14159265);
}
