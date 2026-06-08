shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, ambient_light_disabled;

// Graphic-novel post-process: bold outlines (depth + luminance edge
// detection) plus banded colour quantisation for that printed,
// hand-shaded look. Lives on a fullscreen quad parented to the camera.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D depth_tex  : hint_depth_texture, filter_nearest;

uniform vec4  outline_color : source_color = vec4(0.01, 0.02, 0.03, 1.0);
uniform float thickness = 1.3;          // outline width in pixels
uniform float depth_sensitivity = 28.0; // how eagerly depth steps draw lines
uniform float luma_sensitivity  = 3.0;  // catches emissive / texture borders
uniform float color_bands = 7.0;        // posterisation steps
uniform float band_mix = 0.45;          // how strongly to apply banding

void vertex() {
	// Force the quad to cover the screen at the far plane
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
	vec4 view = inv_proj * vec4(ndc, 1.0);
	return -(view.xyz / view.w).z;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = thickness / VIEWPORT_SIZE;

	vec3 col = texture(screen_tex, uv).rgb;

	// ── depth edges (silhouettes, where surfaces step in distance) ──
	float dc = linear_depth(uv, INV_PROJECTION_MATRIX);
	float dl = linear_depth(uv - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float dr = linear_depth(uv + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float du = linear_depth(uv - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float dd = linear_depth(uv + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float depth_edge = abs(dc - dl) + abs(dc - dr) + abs(dc - du) + abs(dc - dd);
	depth_edge = clamp(depth_edge * depth_sensitivity / max(dc, 0.4), 0.0, 1.0);

	// ── luminance edges (interior detail, neon borders) ──
	float lc = luma(col);
	float ll = luma(texture(screen_tex, uv - vec2(px.x, 0.0)).rgb);
	float lr = luma(texture(screen_tex, uv + vec2(px.x, 0.0)).rgb);
	float lu = luma(texture(screen_tex, uv - vec2(0.0, px.y)).rgb);
	float ld = luma(texture(screen_tex, uv + vec2(0.0, px.y)).rgb);
	float luma_edge = (abs(lc - ll) + abs(lc - lr) + abs(lc - lu) + abs(lc - ld)) * luma_sensitivity;
	luma_edge = clamp(luma_edge, 0.0, 1.0);

	float edge = max(depth_edge, luma_edge * 0.55);

	// ── posterise for printed / banded shading ──
	vec3 banded = floor(col * color_bands) / color_bands;
	col = mix(col, banded, band_mix);

	// ── stamp the outline ──
	col = mix(col, outline_color.rgb, edge);

	ALBEDO = col;
}
