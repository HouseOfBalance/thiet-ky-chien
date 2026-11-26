shader_type canvas_item;

// Shared 2-team palette swap + per-unit hit flash shader for gl_compatibility (OpenGL ES 3.0).
// Allows batching up to 140 units using just 2 shared ShaderMaterials (Blue & Red).
uniform vec4 team_primary : source_color = vec4(0.16, 0.56, 0.95, 1.0);
uniform vec4 team_secondary : source_color = vec4(0.08, 0.32, 0.68, 1.0);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;

varying vec4 v_vertex_color;

void vertex() {
	// Capture raw vertex/modulate color before Godot 4 multiplies COLOR by TEXTURE in fragment().
	v_vertex_color = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);

	// Branchless Magenta Armor Key mask:
	// Full 1.0 inside (tex.r > 0.65 && tex.b > 0.55 && tex.g < 0.35),
	// with a tight smooth feather just outside to handle RGBA8 rounding & linear filtering cleanly.
	float key_r = smoothstep(0.62, 0.65, tex.r);
	float key_b = smoothstep(0.52, 0.55, tex.b);
	float key_g = 1.0 - smoothstep(0.35, 0.38, tex.g);
	float key_mask = key_r * key_b * key_g;

	// Remap magenta brightness smoothly from team_secondary to team_primary while preserving shading.
	float shade = clamp((tex.r + tex.b) * 0.5, 0.0, 1.0);
	vec3 key_rgb = mix(team_secondary.rgb, team_primary.rgb, smoothstep(0.45, 0.95, shade));

	// Multiply non-key pixels by clamped vertex/modulate RGB (0..1).
	vec3 vertex_tint = clamp(v_vertex_color.rgb, vec3(0.0), vec3(1.0));
	vec3 non_key_rgb = tex.rgb * vertex_tint;

	vec3 base_rgb = mix(non_key_rgb, key_rgb, key_mask);

	// Support both uniform hit_flash and per-node overbright vertex modulate
	// (e.g. modulate = Color(3.0, 3.0, 3.0, 1.0)) without breaking single-material GLES3 batching.
	float v_flash = clamp(max(hit_flash, (v_vertex_color.r - 1.0) * 0.5), 0.0, 1.0);
	vec3 final_rgb = mix(base_rgb, vec3(1.0), v_flash);
	float final_alpha = tex.a * clamp(v_vertex_color.a, 0.0, 1.0);

	COLOR = vec4(final_rgb, final_alpha);
}
