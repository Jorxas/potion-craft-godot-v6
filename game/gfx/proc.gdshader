shader_type spatial;
// Matières procédurales en coordonnées monde (aucune texture importée) : enduit, planches, pierre,
// pavés, tuiles, herbe, terre, bois sombre, tissu. La couleur de sommet teinte la matière (lots fusionnés).
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform int pattern = 0;
uniform vec3 base : source_color = vec3(1.0);
uniform float scale = 1.0;
uniform float rough = 0.85;

varying vec3 wpos;
varying vec3 wnor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vnoise(p) * 0.5 + vnoise(p * 2.03) * 0.3 + vnoise(p * 4.1) * 0.2; }

void fragment() {
	vec3 n = abs(wnor);
	vec2 uv;
	bool top = n.y >= n.x && n.y >= n.z;
	if (top) { uv = wpos.xz; } else if (n.x >= n.z) { uv = vec2(wpos.z, wpos.y); } else { uv = vec2(wpos.x, wpos.y); }
	uv /= scale;
	vec3 c = base;
	float r = rough;
	if (pattern == 0) {            // enduit
		float v = fbm(uv * 3.0);
		c *= 0.86 + 0.2 * v;
	} else if (pattern == 1 || pattern == 7) {   // planches (claires / sombres)
		vec2 q = top ? uv : uv.yx;
		float row = floor(q.y * 4.0);
		float off = hash(vec2(row, 3.0)) * 3.0;
		float seam = smoothstep(0.0, 0.04, fract(q.y * 4.0)) * smoothstep(0.0, 0.015, fract((q.x + off) * 0.5));
		float grain = vnoise(vec2(q.x * 2.0, q.y * 40.0)) * 0.5 + vnoise(vec2(q.x * 0.5 + row, q.y * 12.0)) * 0.5;
		float tone = 0.82 + 0.22 * hash(vec2(row, floor((q.x + off) * 0.5)));
		c *= tone * (0.82 + 0.25 * grain) * (0.55 + 0.45 * seam);
		if (pattern == 7) c *= 0.75;
	} else if (pattern == 2) {     // pierre appareillée
		vec2 q = uv * vec2(1.4, 2.4);
		float row = floor(q.y);
		q.x += mod(row, 2.0) * 0.5;
		vec2 f = fract(q);
		float joint = smoothstep(0.0, 0.06, f.x) * smoothstep(1.0, 0.94, f.x) * smoothstep(0.0, 0.08, f.y) * smoothstep(1.0, 0.92, f.y);
		float tone = 0.8 + 0.25 * hash(floor(q));
		c *= tone * (0.62 + 0.38 * joint) * (0.9 + 0.15 * fbm(uv * 6.0));
	} else if (pattern == 3) {     // pavés
		vec2 q = uv * 2.2;
		q.x += mod(floor(q.y), 2.0) * 0.5;
		vec2 f = fract(q) - 0.5;
		float d = max(abs(f.x), abs(f.y));
		float stone = smoothstep(0.5, 0.36, d);
		float tone = 0.75 + 0.3 * hash(floor(q));
		c *= mix(0.45, tone, stone) * (0.9 + 0.12 * vnoise(uv * 9.0));
	} else if (pattern == 4) {     // tuiles
		vec2 q = uv * vec2(2.2, 3.2);
		q.x += mod(floor(q.y), 2.0) * 0.5;
		vec2 f = fract(q);
		float edge = smoothstep(0.0, 0.12, f.y) * (0.75 + 0.25 * sin(f.x * 3.14159));
		c *= (0.7 + 0.3 * hash(floor(q))) * (0.6 + 0.4 * edge);
	} else if (pattern == 5) {     // herbe
		float v = fbm(uv * 2.0) * 0.6 + vnoise(uv * 25.0) * 0.4;
		c *= 0.72 + 0.45 * v;
	} else if (pattern == 6) {     // terre labourée
		float rows = 0.75 + 0.25 * sin(uv.y * 26.0);
		c *= rows * (0.8 + 0.3 * fbm(uv * 8.0));
	} else if (pattern == 8) {     // tissu
		float w = 0.9 + 0.1 * sin(uv.x * 120.0) * sin(uv.y * 120.0);
		c *= w;
	}
	ALBEDO = c * COLOR.rgb;
	ROUGHNESS = r;
	METALLIC = 0.0;
}
