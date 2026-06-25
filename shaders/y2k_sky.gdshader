// ─────────────────────────────────────────────────────────────────────────
// y2k_sky.gdshader  —  procedural sixth-generation sky.
//
// A sky shader (shader_type sky) that paints a time-of-day gradient with
// deliberately low-fi presentation:
//   • vertical gradient horizon→zenith, recoloured by time of day
//   • fake atmospheric scattering: warm glow piled around the sun on the horizon
//   • a soft sun disc and a paler moon disc
//   • cheap procedural clouds from layered value-noise (no textures needed)
//   • a star field that fades in at night
//   • colour QUANTISATION + ordered DITHER so gradients band the way 16/24-bit
//     console framebuffers did — the signature look of the era
//
// All driven by uniforms set from SkyController.gd. Costs are intentionally
// low: a couple of noise octaves, no raymarching, no HDR cubemap passes.
// ─────────────────────────────────────────────────────────────────────────
shader_type sky;
render_mode use_quarter_res_pass;

// ── time / lights (pushed from SkyController) ───────────────────────────────
uniform float u_time_of_day : hint_range(0.0, 1.0) = 0.7; // 0=midnight .5=noon
uniform float u_anim_time = 0.0;                            // seconds, for clouds
uniform vec3  u_sun_dir = vec3(0.0, 0.3, -1.0);
uniform vec3  u_moon_dir = vec3(0.0, 0.3, 1.0);
uniform float u_sun_energy = 1.0;
uniform float u_moon_energy = 0.0;
uniform vec3  u_sun_color : source_color = vec3(1.0, 0.9, 0.75);

// ── look knobs ──────────────────────────────────────────────────────────────
uniform bool  u_clouds_enabled = true;
uniform float u_cloud_coverage : hint_range(0.0, 1.0) = 0.45;
uniform float u_cloud_scroll = 0.004;
uniform float u_star_intensity : hint_range(0.0, 2.0) = 0.8;
uniform float u_quantize_steps : hint_range(1.0, 64.0) = 24.0;

// ── day/night gradient palette ──────────────────────────────────────────────
// Authored to read as "that era": slightly desaturated, warm horizons.
uniform vec3 day_zenith    : source_color = vec3(0.27, 0.45, 0.72);
uniform vec3 day_horizon   : source_color = vec3(0.74, 0.82, 0.88);
uniform vec3 dusk_zenith   : source_color = vec3(0.20, 0.20, 0.38);
uniform vec3 dusk_horizon  : source_color = vec3(0.95, 0.52, 0.34);
uniform vec3 night_zenith  : source_color = vec3(0.02, 0.03, 0.09);
uniform vec3 night_horizon : source_color = vec3(0.06, 0.08, 0.18);
uniform vec3 cloud_color   : source_color = vec3(0.92, 0.90, 0.88);

// ── cheap hash / value noise ────────────────────────────────────────────────
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);            // smoothstep interpolation
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {          // 3 octaves — cheap, period-correct
		v += amp * value_noise(p);
		p *= 2.0;
		amp *= 0.5;
	}
	return v;
}

// 4x4 ordered (Bayer) dither matrix → 0..1. Gives the era's framebuffer grain.
float bayer4(vec2 frag) {
	int x = int(mod(frag.x, 4.0));
	int y = int(mod(frag.y, 4.0));
	int idx = x + y * 4;
	float m[16] = float[16](
		 0.0,  8.0,  2.0, 10.0,
		12.0,  4.0, 14.0,  6.0,
		 3.0, 11.0,  1.0,  9.0,
		15.0,  7.0, 13.0,  5.0);
	return (m[idx] + 0.5) / 16.0;
}

void sky() {
	// EYEDIR is the per-pixel view ray on the sky dome.
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);           // 0 horizon .. 1 zenith

	// ── time weights ────────────────────────────────────────────────────────
	// Reuse the same sun-elevation curve the GD controllers use so sky and
	// lights agree. day_w 1 at noon → 0 at night; dusk_w peaks at the band.
	float sun_elev = sin((u_time_of_day - 0.25) * 6.2831853);
	float day_w  = smoothstep(-0.15, 0.20, sun_elev);
	float dusk_w = 1.0 - abs(day_w * 2.0 - 1.0);

	// ── base vertical gradient, recoloured by time ───────────────────────────
	vec3 zenith  = mix(night_zenith,  day_zenith,  day_w);
	vec3 horizon = mix(night_horizon, day_horizon, day_w);
	zenith  = mix(zenith,  dusk_zenith,  dusk_w * 0.7);
	horizon = mix(horizon, dusk_horizon, dusk_w * 0.7);
	// Bias the gradient toward the horizon (curved falloff reads better).
	float grad = pow(1.0 - up, 2.2);
	vec3 col = mix(zenith, horizon, grad);

	// ── fake atmospheric scattering around the sun ────────────────────────────
	// No real Rayleigh/Mie; just pile warm glow where the view ray nears the
	// sun direction, strongest low on the horizon. Convincing and nearly free.
	float sun_d = max(dot(dir, normalize(u_sun_dir)), 0.0);
	float halo = pow(sun_d, 6.0) * 0.6 + pow(sun_d, 64.0) * 0.4;
	float horizon_boost = (1.0 - up);
	col += u_sun_color * halo * u_sun_energy * (0.5 + horizon_boost);

	// Sun disc — soft-edged, era-appropriately fuzzy.
	float sun_disc = smoothstep(0.9975, 0.9990, sun_d);
	col += u_sun_color * sun_disc * u_sun_energy * 2.0;

	// Moon disc — small, pale, only when the moon is lit.
	float moon_d = max(dot(dir, normalize(u_moon_dir)), 0.0);
	float moon_disc = smoothstep(0.9985, 0.9995, moon_d);
	col += vec3(0.85, 0.88, 1.0) * moon_disc * u_moon_energy * 6.0;
	// Faint moon glow.
	col += vec3(0.4, 0.45, 0.6) * pow(moon_d, 32.0) * u_moon_energy;

	// ── stars (night only) ────────────────────────────────────────────────────
	float night_w = 1.0 - day_w;
	if (night_w > 0.01) {
		// Project the ray to a stable 2D field; sparse threshold = few stars.
		vec2 sgrid = dir.xz / max(up + 0.15, 0.15) * 60.0;
		float s = hash21(floor(sgrid));
		float star = step(0.985, s) * smoothstep(0.0, 0.4, up);
		// Gentle twinkle.
		star *= 0.6 + 0.4 * sin(u_anim_time * 2.0 + s * 100.0);
		col += vec3(0.9, 0.93, 1.0) * star * u_star_intensity * night_w;
	}

	// ── clouds ────────────────────────────────────────────────────────────────
	if (u_clouds_enabled) {
		// Sample noise on a plane projected from the view ray. Scrolls slowly.
		vec2 cuv = dir.xz / max(up + 0.05, 0.05);
		cuv = cuv * 1.5 + vec2(u_anim_time * u_cloud_scroll, u_anim_time * u_cloud_scroll * 0.5);
		float n = fbm(cuv);
		// Coverage threshold carves puffs out of the noise.
		float c = smoothstep(1.0 - u_cloud_coverage, 1.0 - u_cloud_coverage + 0.25, n);
		c *= smoothstep(0.0, 0.25, up);     // hide the seam at the horizon
		// Clouds catch the dominant light colour; greyer at night.
		vec3 lit_cloud = mix(cloud_color * 0.25, cloud_color, day_w);
		lit_cloud = mix(lit_cloud, u_sun_color, dusk_w * 0.4);
		col = mix(col, lit_cloud, c * (0.4 + 0.4 * day_w));
	}

	// ── limited dynamic range (era authenticity) ──────────────────────────────
	// Console output was LDR; clamp hard so nothing blooms unrealistically
	// except via the Environment glow pass.
	col = clamp(col, vec3(0.0), vec3(1.0));

	// ── colour quantisation + ordered dither ──────────────────────────────────
	// Dither BEFORE quantising so banding breaks into the era's stipple rather
	// than hard steps. FRAGCOORD drives the Bayer pattern in screen space.
	float dither = (bayer4(FRAGCOORD.xy) - 0.5) / u_quantize_steps;
	col += dither;
	col = floor(col * u_quantize_steps + 0.5) / u_quantize_steps;

	COLOR = col;
}
