shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Pixel-art card face with a subtle printed-card look: soft bevel at the
// edges, a faint paper gradient and a view-dependent varnish sheen.

uniform sampler2D tex : source_color, filter_nearest;
uniform vec3 tint = vec3(0.92, 0.9, 0.86);
// rgb = outline colour, a = strength (0 = off).
uniform vec4 highlight = vec4(0.0);
// Adds the card's own colour as emission so it reads outside the lamp light.
uniform float self_lit = 0.0;
uniform vec2 card_size = vec2(0.12, 0.198);

void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) {
		discard;
	}
	vec2 e = min(UV, 1.0 - UV) * card_size;
	float d = min(e.x, e.y);
	float bevel = smoothstep(0.0, 0.007, d);
	float paper = 0.96 + 0.06 * (1.0 - UV.y);
	vec3 col = c.rgb * tint * mix(0.72, 1.0, bevel) * paper;
	ALBEDO = col;

	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float band = sin((UV.x * 1.3 + UV.y) * 5.0 + facing * 9.0);
	float sheen = pow(max(band, 0.0), 16.0) * 0.02 * bevel;

	float outline = 1.0 - smoothstep(0.0015, 0.0045, d);
	vec3 glow = highlight.rgb * highlight.a * (outline * 2.2 + 0.06);
	EMISSION = col * self_lit + vec3(sheen) + glow;
}

// Lambert with a soft knee so cards right under the lamp don't blow out to
// white, plus a faint broad specular for a printed-varnish feel.
void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 l = LIGHT_COLOR * ATTENUATION * ndl / PI;
	DIFFUSE_LIGHT += l / (1.0 + l * 0.8);
	vec3 h = normalize(VIEW + LIGHT);
	float spec = pow(clamp(dot(NORMAL, h), 0.0, 1.0), 20.0) * 0.04;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * ndl * spec / PI;
}
