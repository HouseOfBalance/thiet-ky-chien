shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform vec4 unexplored_color : source_color = vec4(0.04, 0.06, 0.10, 0.86);
uniform vec4 explored_color : source_color = vec4(0.08, 0.11, 0.17, 0.46);

void fragment() {
	float mod_alpha = COLOR.a;
	vec4 tex = texture(TEXTURE, UV);
	float exp_f = smoothstep(0.18, 0.82, tex.r);
	float vis_f = smoothstep(0.22, 0.85, tex.g);

	vec4 fog = mix(unexplored_color, explored_color, max(exp_f, vis_f));
	fog.a *= (1.0 - vis_f) * mod_alpha;
	COLOR = fog;
}
