shader_type spatial;
// Surface du chaudron : couleur de la recette, tourbillon qui suit la cuillère (angle « ang »), légère émission.
render_mode blend_mix, cull_disabled, specular_schlick_ggx;

uniform vec3 color : source_color = vec3(0.23, 0.44, 0.54);
uniform float ang = 0.0;
uniform float glow = 0.35;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + ang;
	float sw = 0.5 + 0.5 * sin(a * 3.0 + r * 9.0);
	sw = smoothstep(0.55, 1.0, sw) * (1.0 - r * 0.6);
	vec3 c = color * (0.85 + 0.35 * sw) + vec3(0.12) * sw;
	ALBEDO = c;
	EMISSION = color * glow;
	ROUGHNESS = 0.2;
	METALLIC = 0.0;
}
