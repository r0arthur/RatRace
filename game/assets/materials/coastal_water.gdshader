shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float broad_wave = sin(dot(world_position.xz, vec2(0.071, 0.031)) + TIME * 0.25) * 0.45;
	broad_wave += sin(dot(world_position.xz, vec2(-0.016, 0.034)) - TIME * 0.18) * 0.3;
	broad_wave += sin(dot(world_position.xz, vec2(0.009, 0.013)) + TIME * 0.12) * 0.2;
	float ripple = pow(max(0.0, sin(world_position.x * 0.8 + world_position.z * 0.44 + TIME * 0.8)), 18.0);
	float pixel_coverage = max(length(dFdx(world_position.xz)), length(dFdy(world_position.xz)));
	float fine_detail = 1.0 - smoothstep(0.35, 1.8, pixel_coverage);
	ALBEDO = vec3(0.06, 0.28, 0.35) + vec3(0.01, 0.025, 0.03) * broad_wave;
	ALBEDO += vec3(0.055, 0.09, 0.08) * ripple * fine_detail;
	float horizon = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(ALBEDO, vec3(0.32, 0.47, 0.52), horizon * 0.45);
}
